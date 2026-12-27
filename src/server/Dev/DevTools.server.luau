--!strict
-- OUTILS DE DÉVELOPPEMENT — actifs uniquement dans Studio, jamais dans le jeu publié.
--  (La scène de test a été remplacée par la vraie map : MapService.)
--  Commandes de chat pour tester sans interface :
--       !inv                         affiche l'inventaire et les niveaux dans l'Output
--       !give <Id> <quantité>        ex. !give Copper 10  (ou un consommable : !give MinorLuckPotion 2)
--       !give <Objet> <Rareté>       ex. !give IronSword Mythic (sans trait)
--       !level <Métier> <niveau>     ex. !level Blacksmith 4
--       !craft <Id:qte> [Id:qte] ... ex. !craft CopperIngot:2 WoodenHandle:1 (mêmes vérifications que l'établi)
--       !node <Pure|Ancient|Normal>  change la variante du nœud le plus proche
--       !xp <Métier> <quantité>      ex. !xp Miner 700 (avec les messages de palier)
--       !lock [Zone]                reverrouille une zone (DeepMine par défaut)
--       !daily next|skip|reset       simule le jour suivant, un jour raté, ou efface la série
--       !pass DoubleXp|BigBag on|off simule la possession d'un gamepass
--       !friends <n>                 simule n amis présents sur le serveur (bonus d'XP)
--       !badges                      liste les badges Roblox mérités (Studio ne les donne pas vraiment)
--       !buy LuckPotion              simule l'achat d'un dev product (LuckPotion, ServerLuck, OilFlask)
--       !tp hub|mine|cave            téléporte au hub, devant la mine ou dans la caverne
--       !time <0..24>                règle l'heure du jeu (ex. !time 21)
--       !tasks [done]                nouveaux défis du jour, ou les trois finis
--       !stars                       passe à la prochaine nuit d'étoiles filantes
--       !event                       lance l'événement « filon ancien »
--       !depths <étage> [salle]      descend dans les Profondeurs, sans lanterne (salle : Vein, Guardian, Mystery, Treasure, Mural, Trap)
--       !oil <0..1>                  huile de la lanterne pendant une expédition
--       !bag <niveau>                niveau d'agrandissement du sac (ex. !bag 3)
--       !quest <n>                   passe à la quête n° n (1 = début de l'histoire)
--       !secret <n>                  découvre les n premières recettes cachées (0 : les oublie toutes)
--       !reset                       remet le profil à zéro (sauvegardé)
--  Essayer sans toucher à sa sauvegarde : attribut MockProfiles = true sur ServerStorage avant Play (DataService).
--  Aussi sans chat : game.ServerStorage.DevCommand:Invoke("!give CopperPickaxe")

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
local AncientEventService = require(Services:WaitForChild("AncientEventService"))
local DepthsService = require(Services:WaitForChild("DepthsService"))
local ChallengeService = require(Services:WaitForChild("ChallengeService"))
local HarvestService = require(Services:WaitForChild("HarvestService"))
local DailyRewardService = require(Services:WaitForChild("DailyRewardService"))
local AchievementService = require(Services:WaitForChild("AchievementService"))
local FriendService = require(Services:WaitForChild("FriendService"))
local MonetizationService = require(Services:WaitForChild("MonetizationService"))
local Monetization = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("Monetization"))
local Rarities = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("Rarities"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local World = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("World"))
local DayCycle = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("DayCycle"))
local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))
local Consumables = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("Consumables"))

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
			local rarity = if Rarities.ById[args[3]] then args[3] else "Common"
			for _ = 1, qty do
				DataService.addItem(profile, id, rarity, {}) -- objet fini : unique, sans trait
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
	elseif command == "!friends" then
		FriendService.simulate(player, tonumber(args[2]) or 1)
		print(`[DevTools] XP entre amis : ×{FriendService.xpMultiplier(player)}`)
	elseif command == "!badges" then
		print(`[DevTools] Badges mérités : {table.concat(AchievementService.earnedList(profile), ", ")}`)
	elseif command == "!buy" then
		-- Simule l'achat d'un dev product (sans Robux ni ProcessReceipt) : !buy LuckPotion
		local product = (Monetization.Products :: any)[args[2] or ""]
		if not product then
			warn("[DevTools] Usage : !buy LuckPotion")
			return
		end
		MonetizationService.simulateProduct(player, product)
	elseif command == "!tp" then
		-- Téléporte sans vérifier l'accès : !tp hub|mine|cave
		local spots = {
			hub = MapLayout.Hub.spawn,
			mine = MapLayout.MineEntrance.meadowSpawn,
			cave = MapLayout.Cave.spawn,
		}
		local target = spots[args[2] or "hub"]
		local character = player.Character
		if not target or not character then
			warn("[DevTools] Usage : !tp hub|mine|cave")
			return
		end
		character:PivotTo(CFrame.new(target + Vector3.new(0, 5, 0)))
	elseif command == "!time" then
		-- Règle l'heure du jeu : !time 12
		local wanted = tonumber(args[2])
		if not wanted then
			warn("[DevTools] Usage : !time 0..24")
			return
		end
		workspace:SetAttribute("DayOffset", 0)
		local base = workspace:GetServerTimeNow()
		for offset = 0, World.DaySeconds do
			local gap = (DayCycle.clock(base + offset) - wanted) % 24
			if gap < 0.1 then
				workspace:SetAttribute("DayOffset", offset)
				break
			end
		end
	elseif command == "!tasks" then
		ChallengeService.debug(player, profile, args[2])
	elseif command == "!stars" then
		local base = workspace:GetServerTimeNow()
		for offset = 0, World.DaySeconds * World.StarfallEvery, 2 do
			if DayCycle.starfall(base + offset) > 0 then
				workspace:SetAttribute("DayOffset", offset)
				break
			end
		end
	elseif command == "!depths" then
		local kind: any = if table.find({ "Vein", "Guardian", "Mystery" }, args[3]) then args[3] else nil
		local mystery = if table.find({ "Treasure", "Mural", "Trap" }, args[3]) then args[3] else nil
		player:SetAttribute("DevMystery", mystery)
		if mystery then
			kind = "Mystery"
		end
		if not DepthsService.start(player, 1, math.max(1, tonumber(args[2]) or 1), kind) then
			warn("[DevTools] !depths : déjà en bas, ou personnage pas prêt")
		end
	elseif command == "!oil" then
		DepthsService.setOil(player, tonumber(args[2]) or 1)
	elseif command == "!event" then
		-- Lance tout de suite l'événement « filon ancien »
		print(`[DevTools] Filon ancien : {AncientEventService.run() or "déjà en cours ou pas de place"}`)
	elseif command == "!bag" then
		-- Niveau d'agrandissement du sac : !bag 3
		profile.bagLevel = math.max(0, tonumber(args[2]) or 0)
		DataService.markDirty(profile)
		print(`[DevTools] Sac : {DataService.bagUsed(profile)} / {DataService.bagSize(profile)}`)
	elseif command == "!quest" then
		profile.quest = { index = math.max(1, tonumber(args[2]) or 1), count = 0, fails = 0, started = false }
		DataService.markDirty(profile)
	elseif command == "!secret" then
		-- La carte de découverte n'apparaît pas : pour la voir, forger vraiment (!craft Debris:10 WoodenHandle:1)
		local wanted = tonumber(args[2]) or 0
		for index, recipe in Recipes.Hidden do
			profile.discovered[recipe.id] = if index <= wanted then true else nil
		end
		DataService.markDirty(profile)
	elseif command == "!reset" then
		if DataService.reset(player) then
			print(`[DevTools] Profil de {player.Name} remis à zéro`)
		end
	end
end

-- Même commandes sans le chat, pour les tests automatisés (outil MCP de Studio, barre de commande en Play) :
--   game.ServerStorage.DevCommand:Invoke("!give CopperPickaxe")   -- premier joueur
local devCommand = Instance.new("BindableFunction")
devCommand.Name = "DevCommand"
devCommand.OnInvoke = function(message: string, userId: number?)
	local player = if userId then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
	if not player then
		return "aucun joueur"
	end
	onChat(player, message)
	return "ok"
end
devCommand.Parent = ServerStorage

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
