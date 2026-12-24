--!strict
-- Événement « filon ancien » : toutes les 12 minutes, un filon géant perce le sol dans un lieu de la vallée.
-- Tout le serveur est prévenu et le casse ensemble ; chaque participant tire SA récompense (Éclat ancien ou
-- ressources Pures). Règles et chiffres : Config/AncientEvent.
--
-- Les clients lisent les attributs de workspace AncientEventPosition et AncientEventEnds (heure du serveur) pour
-- afficher le repère et le compte à rebours (ObjectiveController).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Rules = require(Config:WaitForChild("AncientEvent"))
local World = require(Config:WaitForChild("World"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))
local StackId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StackId"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local HarvestService = require(script.Parent:WaitForChild("HarvestService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local TrackingService = require(script.Parent:WaitForChild("TrackingService"))

local COLOR = NodeVariants.Ancient.color or Color3.new(1, 1, 1)
local RESOURCE = "Copper" -- modèle du filon, et ressource Pure offerte (accessible à tous les niveaux)

local AncientEventService = {}

local rng = Random.new()
local running = false

-- Endroit plat et dégagé dans un lieu
local function findSpot(place: World.Place): Vector3?
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	for _ = 1, 60 do
		local angle, radius = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, place.radius * 0.7)
		local origin = place.center + Vector3.new(math.cos(angle) * radius, 150, math.sin(angle) * radius)
		local hit = workspace:Raycast(origin, Vector3.new(0, -300, 0), terrainOnly)
		if hit and hit.Normal.Y > 0.96 and hit.Material ~= Enum.Material.Water and hit.Position.Y < 40 then
			local blocked = false
			for _, part in workspace:GetPartBoundsInRadius(hit.Position + Vector3.new(0, 6, 0), 9) do
				if part.CanCollide and part ~= workspace.Terrain then
					blocked = true
					break
				end
			end
			if not blocked then
				return hit.Position
			end
		end
	end
	return nil
end

local function findTemplate(): Model?
	for _, node in CollectionService:GetTagged("HarvestNode") do
		if node:IsA("Model") and node:GetAttribute("Resource") == RESOURCE then
			return node
		end
	end
	return nil
end

local function buildVein(position: Vector3): Model?
	local source = findTemplate()
	if not source then
		return nil
	end
	local vein = source:Clone()
	for _, tag in CollectionService:GetTags(vein) do
		CollectionService:RemoveTag(vein, tag)
	end
	vein.Name = "AncientVein"
	-- la copie peut venir d'un nœud cassé (invisible) : on rétablit l'apparence d'origine
	for _, piece in vein:GetDescendants() do
		if piece:IsA("BasePart") then
			piece.Transparency = (piece:GetAttribute("OriginalTransparency") or piece.Transparency) :: number
			piece.CanCollide = (piece:GetAttribute("OriginalCanCollide") or false) :: boolean
		elseif not piece:IsA("Model") then
			piece:Destroy()
		end
	end
	vein:ScaleTo(vein:GetScale() * Rules.Scale)
	local anchor = vein.PrimaryPart
	if not anchor then
		vein:Destroy()
		return nil
	end
	local sink = Vector3.new(0, anchor.Size.Y / 2 - 0.4, 0)
	vein:PivotTo(CFrame.new(position + sink) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
	return vein
end

local function buildBeam(position: Vector3): Part
	local beam = Instance.new("Part")
	beam.Name = "AncientBeam"
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(260, 5, 5)
	beam.CFrame = CFrame.new(position + Vector3.new(0, 130, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Color = COLOR
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.6
	beam.CastShadow = false
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	return beam
end

local function reward(player: Player, rank: number): { [string]: any }?
	local profile = DataService.get(player)
	if not profile then
		return nil
	end
	local stackId, qty, name
	if rng:NextNumber() < Rules.ShardChance then
		stackId, qty = "AncientShard", 1
		name = "Ancient Shard"
	else
		stackId, qty = StackId.make(RESOURCE, "Pure"), Rules.PureAmount
		name = StackId.displayName(stackId) or stackId
	end
	-- Une récompense d'événement n'est jamais perdue : elle entre même si le sac est plein
	DataService.addStack(profile, stackId, qty)
	local xp = ProgressionService.grantXp(player, profile, "Miner", Rules.MinerXp)
	-- Le podium gagne en plus des ressources Pures et des pièces
	local bonus = Rules.TopBonus[rank]
	local bonusText = nil
	if bonus then
		DataService.addStack(profile, StackId.make(RESOURCE, "Pure"), bonus.pure)
		DataService.addCoins(profile, bonus.coins, "Gameplay", "AncientVein")
		bonusText = `+{bonus.coins} coins, +{bonus.pure} Pure {RESOURCE}`
	end
	return {
		text = `+{qty} {name}`,
		bonus = bonusText,
		name = name,
		qty = qty,
		xp = xp,
		icon = CraftService.iconOf(if stackId == "AncientShard" then stackId else RESOURCE),
		color = COLOR,
	}
end

-- Lance un événement (aussi appelé par la commande de test !event). Renvoie le nom du lieu.
function AncientEventService.run(): string?
	if running then
		return nil
	end
	local ids = Rules.Places
	local wanted = ids[rng:NextInteger(1, #ids)]
	local place: World.Place? = nil
	for _, candidate in World.Places do
		if candidate.id == wanted then
			place = candidate
		end
	end
	local spot = place and findSpot(place)
	local vein = spot and buildVein(spot)
	if not place or not spot or not vein then
		warn(`[Event] Aucun emplacement libre ({wanted})`)
		return nil
	end
	running = true
	local ends = workspace:GetServerTimeNow() + Rules.Duration
	local beam = buildBeam(spot)
	local fx = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HarvestFx") :: RemoteEvent
	local finished = false

	local function finish()
		if finished then
			return
		end
		finished = true
		running = false
		workspace:SetAttribute("AncientEventPosition", nil)
		workspace:SetAttribute("AncientEventEnds", nil)
		beam:Destroy()
		task.delay(3, function()
			vein:Destroy() -- laisse le temps aux clients de jouer l'explosion
		end)
	end

	vein.Parent = workspace
	beam.Parent = workspace
	HarvestService.addSpecialNode(vein, {
		variant = "Ancient",
		hp = Rules.Hp + Rules.HpPerExtraPlayer * math.max(0, #Players:GetPlayers() - 1),
		onBroken = function(breaker, contributions)
			-- Classement par dégâts : tout le monde est récompensé, le podium gagne un bonus
			local ranking: { { player: Player, damage: number } } = {}
			local total = 0
			for player, damage in contributions do
				if player.Parent and damage >= Rules.MinDamage then
					table.insert(ranking, { player = player, damage = damage })
					total += damage
				end
			end
			table.sort(ranking, function(a, b)
				return a.damage > b.damage
			end)
			local count = #ranking
			local infos: { [Player]: any } = {}
			local rows = {}
			for rank, entry in ranking do
				local info = reward(entry.player, rank)
				infos[entry.player] = info
				if info then
					TrackingService.veinBroken(entry.player, count)
					table.insert(rows, {
						userId = entry.player.UserId,
						name = entry.player.DisplayName,
						damage = math.floor(entry.damage + 0.5),
						share = entry.damage / total,
						reward = info.text,
						bonus = info.bonus,
						xp = info.xp,
					})
				end
			end
			for _, entry in ranking do
				AnnounceService.popup(
					entry.player,
					"EventRecap",
					{ rows = rows, seconds = math.floor(workspace:GetServerTimeNow() - ends + Rules.Duration) }
				)
			end
			for _, player in Players:GetPlayers() do
				local info = infos[player]
				-- chaque participant voit SA récompense voler vers lui
				fx:FireClient(
					player,
					"Break",
					vein,
					if info then player else breaker,
					info or { name = "", qty = 0, xp = 0, color = COLOR }
				)
			end
			AnnounceService.chat(
				`The Ancient Vein was broken by {count} {if count > 1 then "players" else "player"}!`,
				COLOR
			)
			finish()
		end,
	})
	vein:SetAttribute("DisplayName", "Ancient Vein")
	workspace:SetAttribute("AncientEventPosition", spot)
	workspace:SetAttribute("AncientEventEnds", ends)
	AnnounceService.chat(`An ANCIENT VEIN erupted: {place.name}! Break it together!`, COLOR)

	task.delay(Rules.Duration, function()
		if not finished then
			AnnounceService.announce("The Ancient Vein sank back into the ground...", COLOR)
			vein:SetAttribute("Alive", false)
			finish()
		end
	end)
	return place.name
end

function AncientEventService:Start()
	task.spawn(function()
		task.wait(Rules.FirstDelay)
		while true do
			if #Players:GetPlayers() > 0 then
				AncientEventService.run()
			end
			task.wait(Rules.Period)
		end
	end)
end

return AncientEventService
