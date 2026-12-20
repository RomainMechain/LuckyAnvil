--!strict
-- OUTILS DE DÉVELOPPEMENT — actifs uniquement dans Studio, jamais dans le jeu publié.
--  1. Construit une scène de test (filon de cuivre, arbre, rocher, établi) si le Workspace n'a aucun nœud.
--  2. Commandes de chat pour tester sans interface :
--       !inv                         affiche l'inventaire et les niveaux dans l'Output
--       !give <Id> <quantité>        ex. !give Copper 10  (ou un consommable : !give MinorLuckPotion 2)
--       !level <Métier> <niveau>     ex. !level Blacksmith 4
--       !craft <Id:qte> [Id:qte] ... ex. !craft CopperIngot:2 WoodenHandle:1 (mêmes vérifications que l'établi)
--       !node <Pure|Ancient|Normal>  change la variante du nœud le plus proche
--       !xp <Métier> <quantité>      ex. !xp Miner 700 (avec les messages de palier)
--       !lock [Zone]                reverrouille une zone (DeepMine par défaut)
--       !daily next|skip|reset       simule le jour suivant, un jour raté, ou efface la série
--       !pass DoubleXp on|off        simule la possession d'un gamepass
--       !buy LuckPotion              simule l'achat d'un dev product
--       !reset                       remet le profil à zéro (sauvegardé)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsStudio() then
	return
end

local Services = script.Parent.Parent:WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local ProgressionService = require(Services:WaitForChild("ProgressionService"))
local CraftService = require(Services:WaitForChild("CraftService"))
local HarvestService = require(Services:WaitForChild("HarvestService"))
local DailyRewardService = require(Services:WaitForChild("DailyRewardService"))
local MonetizationService = require(Services:WaitForChild("MonetizationService"))
local Monetization = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("Monetization"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local Consumables = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("Consumables"))

-- ===== Scène de test =====

local function makePart(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Parent = parent
	return part
end

local function addLabel(part: BasePart, text: string)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(160, 40)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = billboard
	billboard.Parent = part
end

-- Mine profonde de test : plateforme en hauteur (inaccessible à pied), porte d'entrée dans la Prairie,
-- porte de sortie sur la plateforme.
local function buildDeepMine(folder: Instance)
	local gateColor = Color3.fromRGB(90, 60, 160)
	local stone = Color3.fromRGB(70, 65, 80)

	local gate = makePart(folder, "DeepMineGate", Vector3.new(6, 6, 1), Vector3.new(0, 3, -28), gateColor)
	gate:SetAttribute("Zone", "DeepMine")
	CollectionService:AddTag(gate, "ZoneGate")
	addLabel(gate, "DEEP MINE")

	local meadowSpawn = makePart(folder, "MeadowSpawn", Vector3.new(4, 1, 4), Vector3.new(0, 0.5, -22), stone)
	meadowSpawn.Transparency = 0.5
	meadowSpawn.CanCollide = false
	meadowSpawn:SetAttribute("Zone", "Meadow")
	CollectionService:AddTag(meadowSpawn, "ZoneSpawn")

	makePart(folder, "DeepMineFloor", Vector3.new(60, 2, 60), Vector3.new(0, 100, -60), stone)
	local mineSpawn = makePart(folder, "DeepMineSpawn", Vector3.new(4, 1, 4), Vector3.new(0, 101.5, -45), gateColor)
	mineSpawn:SetAttribute("Zone", "DeepMine")
	CollectionService:AddTag(mineSpawn, "ZoneSpawn")

	local exit = makePart(folder, "ExitGate", Vector3.new(6, 6, 1), Vector3.new(0, 104, -36), gateColor)
	exit:SetAttribute("Zone", "Meadow")
	CollectionService:AddTag(exit, "ZoneGate")
	addLabel(exit, "MEADOW")

	local ores = {
		{ "IronNode", "Iron", Vector3.new(-12, 103, -65), Color3.fromRGB(120, 135, 160) },
		{ "SilverNode", "Silver", Vector3.new(0, 103, -72), Color3.fromRGB(225, 230, 240) },
		{ "QuartzNode", "Quartz", Vector3.new(12, 103, -65), Color3.fromRGB(240, 160, 200) },
	}
	for _, ore in ores do
		local part = makePart(folder, ore[1] :: string, Vector3.new(4, 4, 4), ore[3] :: Vector3, ore[4] :: Color3)
		part:SetAttribute("Resource", ore[2])
		CollectionService:AddTag(part, "HarvestNode")
	end
end

local function buildScene()
	if #CollectionService:GetTagged("HarvestNode") > 0 or #CollectionService:GetTagged("Workbench") > 0 then
		return -- une vraie scène existe déjà
	end
	local folder = Instance.new("Folder")
	folder.Name = "DevScene"
	folder.Parent = workspace

	local nodes = {
		{
			name = "CopperNode",
			resource = "Copper",
			size = Vector3.new(4, 4, 4),
			pos = Vector3.new(14, 2, 0),
			color = Color3.fromRGB(205, 120, 60),
		},
		{
			name = "Tree",
			resource = "Wood",
			size = Vector3.new(2, 10, 2),
			pos = Vector3.new(-14, 5, 0),
			color = Color3.fromRGB(110, 70, 40),
		},
		{
			name = "Rock",
			resource = "Stone",
			size = Vector3.new(4, 3, 4),
			pos = Vector3.new(0, 1.5, -14),
			color = Color3.fromRGB(130, 130, 135),
		},
	}
	for _, def in nodes do
		local part = makePart(folder, def.name, def.size, def.pos, def.color)
		part:SetAttribute("Resource", def.resource)
		CollectionService:AddTag(part, "HarvestNode")
	end

	local bench =
		makePart(folder, "Workbench", Vector3.new(8, 3, 4), Vector3.new(0, 1.5, 14), Color3.fromRGB(140, 95, 55))
	CollectionService:AddTag(bench, "Workbench")
	addLabel(bench, "WORKBENCH")

	buildDeepMine(folder)

	print(
		"[DevTools] Scène de test créée : cuivre (est), arbre (ouest), rocher et porte de la Mine profonde (nord),"
			.. " établi (sud)"
	)
end

-- ===== Commandes de chat =====

local function nameOf(id: string): string
	return CraftService.stackName(id)
end

local function printInventory(player: Player, profile: DataService.Profile)
	print(`[DevTools] ===== {player.Name} =====`)
	for id, progress in profile.professions do
		print(`  {id} niv. {progress.level} ({progress.xp} / {ProgressionService.xpToNext(progress.level)} XP)`)
	end
	print("  Ressources et intermédiaires :")
	for id, qty in profile.stacks do
		print(`    {nameOf(id)} x{qty}`)
	end
	print("  Objets :")
	for _, item in profile.items do
		local traits = if #item.traits > 0 then ` ({table.concat(item.traits, ", ")})` else ""
		print(`    {nameOf(item.id)} [{item.rarity}]{traits}`)
	end
end

local function onChat(player: Player, message: string)
	local args = string.split(message, " ")
	local command = string.lower(args[1] or "")
	if string.sub(command, 1, 1) ~= "!" then
		return
	end
	local profile = DataService.get(player)
	if not profile then
		return
	end

	if command == "!inv" then
		printInventory(player, profile)
	elseif command == "!give" then
		local id, qty = args[2], tonumber(args[3]) or 1
		local recipe = id and Recipes.ById[id]
		if id and Consumables.ById[id] then
			DataService.addConsumable(profile, id, qty)
			print(`[DevTools] +{qty} {id}`)
			return
		end
		if not id or (not CraftService.parseStack(id) and not recipe) then
			warn(`[DevTools] Id inconnu : {id}`)
			return
		end
		if recipe and recipe.category ~= "Intermediate" then
			for _ = 1, qty do
				DataService.addItem(profile, id, "Common", {}) -- objet fini : unique, Commun, sans trait
			end
		else
			DataService.addStack(profile, id, qty)
		end
		print(`[DevTools] +{qty} {nameOf(id)}`)
	elseif command == "!level" then
		local professionId, level = args[2], tonumber(args[3])
		if not professionId or not profile.professions[professionId] or not level then
			warn("[DevTools] Usage : !level Miner|Blacksmith <niveau>")
			return
		end
		ProgressionService.setLevel(profile, professionId, level)
		print(`[DevTools] {professionId} niveau {profile.professions[professionId].level}`)
	elseif command == "!craft" then
		local ingredients: { [string]: number } = {}
		for i = 2, #args do
			local pair = string.split(args[i], ":")
			ingredients[pair[1]] = tonumber(pair[2]) or 1
		end
		local result = CraftService.craft(player, ingredients)
		print(`[DevTools] Résultat : {result.status}`, result)
	elseif command == "!node" then
		local position = player.Character and player.Character:GetPivot().Position
		local nodeName = position and HarvestService.forceVariant(position, args[2] or "")
		if nodeName then
			print(`[DevTools] {nodeName} devient {args[2]}`)
		else
			warn("[DevTools] Usage : !node Normal|Pure|Ancient (près d'un nœud)")
		end
	elseif command == "!xp" then
		local professionId, amount = args[2], tonumber(args[3])
		if not professionId or not profile.professions[professionId] or not amount then
			warn("[DevTools] Usage : !xp Miner|Blacksmith <quantité>")
			return
		end
		ProgressionService.addXp(player, profile, professionId, amount) -- déclenche les messages de palier
	elseif command == "!lock" then
		local zoneId = args[2] or "DeepMine"
		profile.zones[zoneId] = nil
		print(`[DevTools] Zone {zoneId} reverrouillée`)
	elseif command == "!daily" then
		local action = args[2] or "next"
		if action == "next" then
			DailyRewardService.shiftDays(profile, 1) -- comme si un jour était passé : la série continue
		elseif action == "skip" then
			DailyRewardService.shiftDays(profile, 2) -- un jour raté : la série repart au jour 1
		elseif action == "reset" then
			profile.daily = { lastDay = 0, streak = 0 }
			DataService.markDirty(profile)
		else
			warn("[DevTools] Usage : !daily next|skip|reset")
			return
		end
		local status = DailyRewardService.status(profile)
		print(`[DevTools] Récompense quotidienne : jour {status.day}, disponible : {status.available}`)
	elseif command == "!pass" then
		-- Simule la possession d'un gamepass (sans achat) : !pass DoubleXp on|off
		local pass = (Monetization.GamePasses :: any)[args[2] or ""]
		if not pass then
			warn("[DevTools] Usage : !pass DoubleXp on|off")
			return
		end
		local owned = args[3] ~= "off"
		MonetizationService.setPass(player, pass, owned)
		print(`[DevTools] Gamepass {pass.key} : {if owned then "actif" else "inactif"}`)
	elseif command == "!buy" then
		-- Simule l'achat d'un dev product (sans Robux ni ProcessReceipt) : !buy LuckPotion
		local product = (Monetization.Products :: any)[args[2] or ""]
		if not product then
			warn("[DevTools] Usage : !buy LuckPotion")
			return
		end
		MonetizationService.simulateProduct(player, product)
	elseif command == "!reset" then
		if DataService.reset(player) then
			print(`[DevTools] Profil de {player.Name} remis à zéro`)
		end
	end
end

buildScene()
Players.PlayerAdded:Connect(function(player)
	player.Chatted:Connect(function(message)
		onChat(player, message)
	end)
end)
for _, player in Players:GetPlayers() do
	player.Chatted:Connect(function(message)
		onChat(player, message)
	end)
end
