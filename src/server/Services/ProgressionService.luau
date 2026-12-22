--!strict
-- XP, niveaux, paliers et déblocage des zones.
--
-- Paliers : à chaque niveau, le joueur reçoit un message avec ce qui se débloque (titre tous les 5 niveaux,
-- recettes connues de ce niveau, zones). Les recettes cachées ne sont jamais citées.
--
-- Zones : on entre par une porte (tag "ZoneGate", attribut Zone) qui téléporte vers le point d'arrivée
-- (tag "ZoneSpawn", même attribut Zone). La première entrée vérifie les conditions (outil + niveau de Mineur)
-- et débloque la zone pour toujours (sauvegardé). La récolte revérifie l'accès : passer à travers un mur
-- ne permet pas de miner.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Professions = require(Config:WaitForChild("Professions"))
local Zones = require(Config:WaitForChild("Zones"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))
local MonetizationService = require(script.Parent:WaitForChild("MonetizationService"))

local GATE_TAG = "ZoneGate"
local SPAWN_TAG = "ZoneSpawn"
local GATE_DISTANCE = 14
local DISTANCE_TOLERANCE = 6
local LEVEL_COLOR = Color3.fromHex("#4fd65a")
local MILESTONE_COLOR = Color3.fromHex("#ffbf1f")
local REFUSED_COLOR = Color3.fromHex("#ff3b5c")

local ProgressionService = {}

-- ===== XP et niveaux =====

-- XP pour passer du niveau n à n+1 = 25 × n^1.5 (arrondi : niveau 10 → 791, comme dans les docs).
function ProgressionService.xpToNext(level: number): number
	return math.round(Professions.XpBase * level ^ Professions.XpExponent)
end

function ProgressionService.getLevel(profile: DataService.Profile, professionId: string): number
	return profile.professions[professionId].level
end

-- Titre actuel d'un métier : celui du dernier palier atteint.
function ProgressionService.getTitle(profile: DataService.Profile, professionId: string): string?
	local level = ProgressionService.getLevel(profile, professionId)
	local best: number, title: string? = 0, nil
	for milestoneLevel, milestone in Professions.ById[professionId].milestones do
		if milestoneLevel <= level and milestoneLevel > best then
			best, title = milestoneLevel, milestone.title
		end
	end
	return title
end

-- Message de passage de niveau, avec ce qui se débloque.
local function onLevelUp(player: Player, professionId: string, level: number)
	local profession = Professions.ById[professionId]
	AnnounceService.tell(player, `{profession.name} level {level}!`, LEVEL_COLOR)

	local milestone = profession.milestones[level]
	if milestone then
		AnnounceService.tell(player, `New title: {milestone.title}`, MILESTONE_COLOR)
		if milestone.reward then
			AnnounceService.tell(player, milestone.reward, MILESTONE_COLOR)
		end
	end

	if professionId == "Blacksmith" then
		local names: { string } = {}
		for _, recipe in Recipes.List do
			if not recipe.hidden and recipe.minLevel == level then
				table.insert(names, recipe.name)
			end
		end
		if #names > 0 then
			AnnounceService.tell(player, `New recipes: {table.concat(names, ", ")}`, MILESTONE_COLOR)
		end
	elseif professionId == "Miner" then
		for _, zone in Zones do
			if zone.requiredMinerLevel == level and level > 1 then
				local tool = zone.requiredTool and Recipes.ById[zone.requiredTool]
				local withTool = if tool then ` with a {tool.name}` else ""
				AnnounceService.tell(player, `You can now enter the {zone.name}{withTool}!`, MILESTONE_COLOR)
			end
		end
	end
end

-- Ajoute de l'XP et gère les passages de niveau. Renvoie le nombre de niveaux gagnés.
function ProgressionService.addXp(
	player: Player,
	profile: DataService.Profile,
	professionId: string,
	amount: number
): number
	local progress = profile.professions[professionId]
	assert(progress, `Métier inconnu : {professionId}`)
	progress.xp += amount
	local gained = 0
	while progress.level < Professions.MaxLevel and progress.xp >= ProgressionService.xpToNext(progress.level) do
		progress.xp -= ProgressionService.xpToNext(progress.level)
		progress.level += 1
		gained += 1
		onLevelUp(player, professionId, progress.level)
	end
	DataService.markDirty(profile)
	return gained
end

-- XP gagnée en jouant (récolte, craft) : applique les multiplicateurs (gamepass 2× XP) puis l'ajoute.
-- addXp, lui, ajoute l'XP brute (outils de développement). Renvoie l'XP réellement gagnée, pour l'affichage.
function ProgressionService.grantXp(
	player: Player,
	profile: DataService.Profile,
	professionId: string,
	baseAmount: number
): number
	local amount = baseAmount * MonetizationService.xpMultiplier(player)
	if professionId == "Blacksmith" then
		amount *= 1 + EquipmentService.effects(profile).blacksmithXpBonus -- Smith's Hammer
		amount = math.floor(amount * 10 + 0.5) / 10
	end
	ProgressionService.addXp(player, profile, professionId, amount)
	return amount
end

-- Fixe directement un niveau (outils de développement : pas de message de palier).
function ProgressionService.setLevel(profile: DataService.Profile, professionId: string, level: number)
	local progress = profile.professions[professionId]
	assert(progress, `Métier inconnu : {professionId}`)
	progress.level = math.clamp(math.floor(level), 1, Professions.MaxLevel)
	progress.xp = 0
	DataService.markDirty(profile)
end

-- ===== Zones =====

-- Le joueur remplit-il les conditions de la zone ? Renvoie aussi la raison d'un refus (texte affiché).
function ProgressionService.meetsZoneRequirements(profile: DataService.Profile, zoneId: string): (boolean, string?)
	local zone = Zones[zoneId]
	if not zone then
		return false, "Unknown zone"
	end
	local missing: { string } = {}
	if ProgressionService.getLevel(profile, "Miner") < zone.requiredMinerLevel then
		table.insert(missing, `Miner level {zone.requiredMinerLevel}`)
	end
	local toolId = zone.requiredTool
	if toolId then
		local hasTool = false
		for _, item in profile.items do
			if item.id == toolId then
				hasTool = true
				break
			end
		end
		if not hasTool then
			local tool = Recipes.ById[toolId]
			table.insert(missing, `a {if tool then tool.name else toolId}`)
		end
	end
	if #missing > 0 then
		return false, `Requires {table.concat(missing, " and ")}`
	end
	return true, nil
end

-- Accès à une zone : déjà débloquée, ou zone sans condition (la Prairie).
function ProgressionService.hasZoneAccess(profile: DataService.Profile, zoneId: string): boolean
	if profile.zones[zoneId] then
		return true
	end
	local zone = Zones[zoneId]
	return zone ~= nil and zone.requiredTool == nil and zone.requiredMinerLevel <= 1
end

local function findSpawn(zoneId: string): BasePart?
	for _, spawn in CollectionService:GetTagged(SPAWN_TAG) do
		if spawn:IsA("BasePart") and spawn:GetAttribute("Zone") == zoneId then
			return spawn
		end
	end
	return nil
end

local function enterZone(player: Player, gate: BasePart, zoneId: string)
	local profile = DataService.get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not profile or not character or not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - gate.Position).Magnitude > GATE_DISTANCE + DISTANCE_TOLERANCE then
		return
	end

	if not ProgressionService.hasZoneAccess(profile, zoneId) then
		local ok, reason = ProgressionService.meetsZoneRequirements(profile, zoneId)
		if not ok then
			AnnounceService.tell(player, reason or "You cannot enter yet", REFUSED_COLOR)
			return
		end
		profile.zones[zoneId] = true
		DataService.markDirty(profile)
		AnnounceService.tell(player, `{Zones[zoneId].name} unlocked!`, MILESTONE_COLOR)
	end

	local spawn = findSpawn(zoneId)
	if not spawn then
		warn(`[Progression] Aucun ZoneSpawn pour la zone {zoneId}`)
		return
	end
	character:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
end

local function setupGate(gate: Instance)
	local zoneId = gate:GetAttribute("Zone")
	if not gate:IsA("BasePart") or typeof(zoneId) ~= "string" or not Zones[zoneId] then
		warn(`[Progression] {gate:GetFullName()} : ZoneGate invalide (BasePart avec attribut Zone attendu)`)
		return
	end
	local part: BasePart = gate
	local zone: string = zoneId
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Enter"
	prompt.ObjectText = Zones[zone].name
	prompt.MaxActivationDistance = GATE_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		enterZone(player, part, zone)
	end)
end

function ProgressionService:Start()
	CollectionService:GetInstanceAddedSignal(GATE_TAG):Connect(setupGate)
	for _, gate in CollectionService:GetTagged(GATE_TAG) do
		setupGate(gate)
	end
end

return ProgressionService
