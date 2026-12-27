--!strict
-- TEST À PLUSIEURS JOUEURS, sans avoir besoin de personne : 3 joueurs simulés par Studio.
-- Pour le lancer, Play arrêté, dans la barre de commande de Studio :
--   print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(3, "Multi"))
-- Et pour un nouveau joueur qui suit l'histoire jusqu'à sa première vente :
--   print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "Tutorial"))
-- Et pour les Profondeurs (descente, portes, gardien, lanterne éteinte) :
--   print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "Depths"))
-- Les joueurs simulés ont leur propre profil (UserId négatif) : ta sauvegarde n'est pas touchée.

local CollectionService = game:GetService("CollectionService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsStudio() then
	return
end
local StudioTestService = game:GetService("StudioTestService")
local mode = StudioTestService:GetTestArgs()
if mode ~= "Multi" and mode ~= "Tutorial" and mode ~= "Depths" then
	return
end

local serverErrors: { string } = {}
local tracked: { string } = {} -- mesures envoyées (TrackingService)
LogService.MessageOut:Connect(function(message, kind)
	if string.find(message, "[Track]", 1, true) == 1 then
		table.insert(tracked, message)
	end
	if kind == Enum.MessageType.MessageError then
		table.insert(serverErrors, message)
	end
end)

local Quests = require(ServerStorage:WaitForChild("Quests"))
local Depths = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Depths"))
local bot = Instance.new("RemoteFunction")
bot.Name = "MultiBot"
bot.Parent = ReplicatedStorage

local Services = script.Parent.Parent:WaitForChild("Services")
local AnnounceService = require(Services:WaitForChild("AnnounceService"))
local DataService = require(Services:WaitForChild("DataService"))
local ProgressionService = require(Services:WaitForChild("ProgressionService"))
local EquipmentService = require(Services:WaitForChild("EquipmentService"))
local AncientEventService = require(Services:WaitForChild("AncientEventService"))

local report: { string } = {}
local failures = 0
local function check(ok: boolean, message: string)
	if not ok then
		failures += 1
	end
	table.insert(report, `{if ok then "OK   " else "ÉCHEC"} {message}`)
end

local function untilTrue(seconds: number, test: () -> boolean): boolean
	local stop = os.clock() + seconds
	while os.clock() < stop do
		if test() then
			return true
		end
		task.wait(0.2)
	end
	return test()
end

local function profileOf(player: Player): DataService.Profile
	return DataService.get(player) :: DataService.Profile
end

local function ready(player: Player): boolean
	return DataService.get(player) ~= nil and player.Character ~= nil
end

local function ask(player: Player, ...: any): any
	return (bot :: any):InvokeClient(player, ...)
end

-- Place les joueurs autour d'un nœud, puis les fait frapper en même temps
local function hitTogether(node: Model, players: { Player }, seconds: number): { [Player]: number }
	local anchor = node.PrimaryPart :: BasePart
	local reach = math.max(anchor.Size.X, anchor.Size.Z) / 2 + 3
	local hits: { [Player]: number } = {}
	local running = #players
	for i, player in players do
		task.spawn(function()
			local angle = i / #players * 2 * math.pi
			local spot = anchor.Position + Vector3.new(math.cos(angle) * reach, 2, math.sin(angle) * reach)
			local character = player.Character :: Model
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
			root.Anchored = true
			character:PivotTo(CFrame.new(spot))
			local stop = os.clock() + seconds
			while os.clock() < stop and player.Parent and node:GetAttribute("Alive") do
				local ok, count = pcall(ask, player, "hit", node, stop - os.clock())
				if ok and count then
					hits[player] = (hits[player] or 0) + count
				end
				task.wait(0.3)
			end
			root.Anchored = false
			running -= 1
		end)
	end
	untilTrue(seconds + 5, function()
		return running == 0
	end)
	return hits
end

local function stack(player: Player, id: string): number
	return profileOf(player).stacks[id] or 0
end

local function woodNode(): Model?
	for _, node in CollectionService:GetTagged("HarvestNode") do
		if
			node:IsA("Model")
			and node.PrimaryPart
			and node:GetAttribute("Resource") == "Wood"
			and node:GetAttribute("Variant") == "Normal"
			and node:GetAttribute("Alive")
		then
			return node
		end
	end
	return nil
end

local function wood(player: Player): number
	return stack(player, "Wood") + stack(player, "Wood_Pure") + stack(player, "Wood_Ancient")
end

local function give(player: Player, command: string)
	(ServerStorage:WaitForChild("DevCommand") :: BindableFunction):Invoke(command, player.UserId)
end

local function recaps(player: Player): { any }
	local found = {}
	for _, popup in ask(player, "seen").popups do
		if popup.kind == "EventRecap" then
			table.insert(found, popup.data)
		end
	end
	return found
end

local function currentVein(): Model?
	return workspace:FindFirstChild("AncientVein") :: Model?
end

local function run()
	-- 1. Trois joueurs arrivent
	check(
		untilTrue(40, function()
			return #Players:GetPlayers() == 3
		end),
		"3 joueurs connectés"
	)
	local a, b, c = table.unpack(Players:GetPlayers())
	check(
		untilTrue(30, function()
			return ready(a) and ready(b) and ready(c)
		end),
		"3 profils chargés"
	)
	for _, player in { a, b, c } do
		DataService.reset(player)
	end
	task.wait(4)

	-- 1 bis. Un outil en main pour tout le monde, sinon la récolte est impossible (barre d'outils masquée)
	local armed = untilTrue(6, function()
		return EquipmentService.isHolding(a) and EquipmentService.isHolding(b) and EquipmentService.isHolding(c)
	end)
	local views = {}
	for _, player in { a, b, c } do
		local names = {}
		for _, container in { player.Character :: Instance, player:FindFirstChildOfClass("Backpack") :: Instance } do
			for _, child in container:GetChildren() do
				if child:IsA("Tool") then
					table.insert(names, `{child.Name} ({container.Name})`)
				end
			end
		end
		table.insert(views, `{player.Name} serveur [{table.concat(names, ", ")}] client {ask(player, "hands")}`)
	end
	check(armed, `un outil en main pour chacun : {table.concat(views, " / ")}`)

	-- 2. Chacun ne voit que ses affaires
	give(a, "!give Copper 3")
	task.wait(1)
	local function hasCopper(player: Player): boolean
		for _, entry in ask(player, "seen").state.stacks do
			if entry.id == "Copper" then
				return true
			end
		end
		return false
	end
	check(hasCopper(a) and not hasCopper(b) and not hasCopper(c), "l'inventaire n'est envoyé qu'à son propriétaire")

	-- 3. Nœud cassé à deux : les deux sont payés, pas le troisième
	local node = woodNode()
	assert(node, "aucun arbre")
	local hits = hitTogether(node, { a, b }, 25)
	local detail = {}
	for _, player in { a, b } do
		local offset = (player.Character :: Model):GetPivot().Position - (node.PrimaryPart :: BasePart).Position
		table.insert(
			detail,
			`{hits[player] or 0} coups, outil en main : {EquipmentService.isHolding(player)}, écart {offset}`
		)
	end
	task.wait(0.5)
	check(not node:GetAttribute("Alive"), "un arbre cassé à deux")
	check(
		wood(a) > 0 and wood(b) > 0,
		`les deux bûcherons sont payés ({wood(a)} et {wood(b)} bois ; {table.concat(detail, " / ")})`
	)
	check(wood(c) == 0, "celui qui n'a pas aidé n'a rien")
	check(ask(c, "seen").breaks > 0, "les autres voient l'arbre tomber")

	-- 4. Deux forges en même temps, avec chacun ses ingrédients
	local bench = CollectionService:GetTagged("Workbench")[1] :: PVInstance
	for i, player in { a, b } do
		give(player, "!give Wood 3")
		local pivot = bench:GetPivot();
		(player.Character :: Model):PivotTo(pivot * CFrame.new(i * 4 - 6, 3, -7))
	end
	task.wait(1.5)
	local results: { any } = {}
	for i, player in { a, b } do
		task.spawn(function()
			results[i] = ask(player, "invoke", "Craft", { Wood = 3 })
		end)
	end
	untilTrue(5, function()
		return results[1] ~= nil and results[2] ~= nil
	end)
	check(
		results[1] ~= nil
			and results[2] ~= nil
			and results[1].status == "Crafted"
			and results[2].status == "Crafted"
			and stack(a, "WoodenHandle") == 1
			and stack(b, "WoodenHandle") == 1,
		`deux forges simultanées ({results[1] and results[1].status}, {results[2] and results[2].status})`
	)

	-- 5. Annonce reçue par tout le serveur
	AnnounceService.announce("multi-test", Color3.new(1, 1, 1))
	task.wait(0.5)
	local heard = 0
	for _, player in Players:GetPlayers() do
		if table.find(ask(player, "seen").announces, "multi-test") then
			heard += 1
		end
	end
	check(heard == 3, `annonce reçue par {heard} joueurs sur 3`)

	-- 6. Filon ancien à trois
	for _, player in { a, b, c } do
		give(player, "!give SilverPickaxe Epic")
		ask(player, "invoke", "Equip", "best")
	end
	task.wait(1)
	local coinsBefore = { profileOf(a).coins, profileOf(b).coins, profileOf(c).coins }
	check(AncientEventService.run() ~= nil, "filon ancien lancé")
	local vein = currentVein()
	assert(vein, "pas de filon")
	local started = os.clock()
	hitTogether(vein, { a, b, c }, 60)
	check(
		workspace:GetAttribute("AncientEventEnds") == nil,
		string.format("filon cassé à trois en %.0f s", os.clock() - started)
	)
	task.wait(1)
	local allRecaps, allPaid = true, true
	for i, player in { a, b, c } do
		local list = recaps(player)
		allRecaps = allRecaps and #list == 1 and #list[1].rows == 3
		allPaid = allPaid and profileOf(player).coins > coinsBefore[i]
	end
	check(allRecaps, "le bilan montre les 3 participants à chacun")
	check(allPaid, "les 3 sont payés (podium)")

	-- 7. Un joueur quitte en plein filon, un autre arrive
	task.wait(4)
	check(AncientEventService.run() ~= nil, "deuxième filon lancé")
	vein = currentVein()
	assert(vein, "pas de filon")
	hitTogether(vein, { c }, 3)
	ask(c, "leave")
	check(
		untilTrue(10, function()
			return #Players:GetPlayers() == 2
		end),
		"un joueur est parti"
	)
	StudioTestService:AddPlayers(1)
	check(
		untilTrue(40, function()
			return #Players:GetPlayers() == 3
		end),
		"un joueur est arrivé en cours de partie"
	)
	hitTogether(vein, { a, b }, 60)
	check(workspace:GetAttribute("AncientEventEnds") == nil, "filon cassé malgré le départ")
	task.wait(1)
	local list = recaps(a)
	check(#list == 2 and #list[2].rows == 2, "le joueur parti n'est plus dans le bilan")

	-- 8. L'histoire d'un joueur ne fait pas avancer celle d'un autre
	check(ProgressionService.getLevel(profileOf(a), "Miner") >= 1 and profileOf(a) ~= profileOf(b), "profils séparés")

	-- 9. Aucune erreur de script
	check(#serverErrors == 0, `erreurs serveur : {#serverErrors} {table.concat(serverErrors, " | ")}`)
	for _, player in Players:GetPlayers() do
		local errors = untilTrue(20, function()
			return ready(player)
		end) and ask(player, "seen").errors
		check(
			errors ~= false and #errors == 0,
			`erreurs chez {player.Name} : {if errors then table.concat(errors, " | ") else "pas prêt"}`
		)
	end
end

-- Nouveau joueur : toute l'histoire du chapitre 1, dans l'ordre. Les trajets sont remplacés par des
-- téléportations, et comptés à part (distance à vol d'oiseau, 20 % de détours).
local function tutorial()
	check(
		untilTrue(40, function()
			local player = Players:GetPlayers()[1]
			return player ~= nil and ready(player)
		end),
		"joueur prêt"
	)
	local player = Players:GetPlayers()[1]
	DataService.reset(player)
	task.wait(3)
	local character = player.Character :: Model

	-- Roblox peut vider le sac à dos à l'apparition du personnage : le serveur doit rendre un outil
	check(EquipmentService.isHolding(player), "un outil en main au départ")
	for _, container in { character :: Instance, player:FindFirstChildOfClass("Backpack") :: Instance } do
		for _, child in container:GetChildren() do
			if child:IsA("Tool") then
				child:Destroy()
			end
		end
	end
	check(not EquipmentService.isHolding(player), "outils retirés pour le test")
	check(
		untilTrue(3, function()
			return EquipmentService.isHolding(player)
		end),
		"outil rendu par le serveur"
	)
	task.wait(1)
	check(EquipmentService.isHolding(player), `outil toujours en main (client {ask(player, "hands")})`)

	local started = os.clock()
	local walked = 0
	local function goTo(position: Vector3)
		walked += (position - character:GetPivot().Position).Magnitude * 1.2
		character:PivotTo(CFrame.new(position + Vector3.new(0, 3, 0)))
		task.wait(0.6)
	end
	local function done(questId: string)
		local passed = untilTrue(5, function()
			local index = 0
			for i, quest in Quests.List do
				if quest.id == questId then
					index = i
				end
			end
			return profileOf(player).quest.index > index
		end)
		local walk = walked / (character:FindFirstChildOfClass("Humanoid") :: Humanoid).WalkSpeed
		check(passed, string.format("%s : %.0f s de jeu + %.0f s de marche", questId, os.clock() - started, walk))
	end
	local function near(tag: string, distance: number): Vector3
		local instance = CollectionService:GetTagged(tag)[1] :: PVInstance
		local pivot = instance:GetPivot()
		return pivot.Position + pivot.LookVector * distance
	end
	local function bram(): Vector3
		for _, spot in CollectionService:GetTagged("NpcSpot") do
			if spot:GetAttribute("NpcId") == "Bram" and spot:IsA("BasePart") then
				return spot.Position + spot.CFrame.LookVector * 4
			end
		end
		return near("Workbench", 7)
	end
	local function gather(resourceId: string, count: number)
		for _ = 1, count do
			local best: Model?, bestDistance = nil, math.huge
			for _, node in CollectionService:GetTagged("HarvestNode") do
				if
					node:IsA("Model")
					and node.PrimaryPart
					and node:GetAttribute("Resource") == resourceId
					and node:GetAttribute("Alive")
				then
					local distance = (node:GetPivot().Position - character:GetPivot().Position).Magnitude
					if distance < bestDistance then
						best, bestDistance = node, distance
					end
				end
			end
			assert(best, `aucun nœud {resourceId}`)
			walked += bestDistance * 1.2
			hitTogether(best, { player }, 40)
		end
	end

	-- Prend les ressources normales, puis les Pures ou Anciennes trouvées en route
	local function forge(wanted: { [string]: number }): any
		local payload: { [string]: number } = {}
		for id, qty in wanted do
			local left = qty
			for _, stackId in { id, `{id}_Pure`, `{id}_Ancient` } do
				local used = math.min(left, stack(player, stackId))
				if used > 0 then
					payload[stackId] = used
					left -= used
				end
			end
		end
		return ask(player, "invoke", "Craft", payload)
	end

	goTo(bram())
	ask(player, "invoke", "Talk", "Bram")
	done("MeetBram")
	gather("Wood", 3)
	done("FirstWood")
	gather("Stone", 3)
	done("FirstStone")
	goTo(near("Workbench", 7))
	forge({ Wood = 3 })
	done("FirstHandle")
	check(ask(player, "seen").state.firstItem == true, "le client annonce la première rareté garantie")
	task.wait(1.2)
	local result = forge({ Stone = 3, WoodenHandle = 1 })
	local rarity = if result then result.rarity else nil
	check(
		rarity ~= nil and rarity ~= "Common" and rarity ~= "Uncommon",
		`première rareté : {rarity} ({result and result.status})`
	)
	done("FirstPickaxe")
	check(ask(player, "seen").state.firstItem == false, "la garantie ne sert qu'une fois")
	goTo(bram())
	task.wait(1)
	ask(player, "invoke", "Talk", "Bram")
	done("TheSecret")
	goTo(near("Workbench", 7))
	task.wait(1.2)
	forge({ Debris = 10, WoodenHandle = 1 })
	done("FirstSecret")
	goTo(near("GreatAnvil", 14))
	done("GreatAnvil")
	gather("Stone", 1)
	goTo(near("Merchant", 5))
	local sold: { [string]: number } = {}
	for _, id in { "Stone", "Stone_Pure" } do
		sold[id] = if stack(player, id) > 0 then 1 else nil
	end
	ask(player, "invoke", "Sell", { stacks = sold })
	done("FirstSale")
	check(#serverErrors == 0, `erreurs serveur : {#serverErrors} {table.concat(serverErrors, " | ")}`)
	local steps = 0
	for _, message in tracked do
		if string.find(message, "étape", 1, true) then
			steps += 1
		end
	end
	check(steps == 11, `mesures : {steps} étapes sur 11 (de l'arrivée à la première vente)`)
	local errors = ask(player, "seen").errors
	check(#errors == 0, `erreurs client : {table.concat(errors, " | ")}`)
end

-- Les Profondeurs, du puits au retour : chaque fin possible, et ce que le joueur garde
local function depths()
	check(
		untilTrue(40, function()
			local player = Players:GetPlayers()[1]
			return player ~= nil and ready(player)
		end),
		"joueur prêt"
	)
	local player = Players:GetPlayers()[1]
	DataService.reset(player)
	task.wait(2)
	local lantern = Depths.LanternId

	local function floor(): number?
		return player:GetAttribute("DepthsFloor") :: number?
	end
	local function oil(): number
		return (player:GetAttribute("DepthsOil") :: number?) or -1
	end
	local function room(): Model?
		return workspace:FindFirstChild("DepthsRoom") :: Model?
	end
	local function satchel(): number
		local total = 0
		for _, qty in profileOf(player).depths.satchel do
			total += qty
		end
		return total
	end
	local function bag(): number
		return DataService.bagUsed(profileOf(player))
	end
	local function moveTo(frame: CFrame)
		(player.Character :: Model):PivotTo(frame)
	end
	local function promptOf(action: string): ProximityPrompt?
		local current = room()
		for _, descendant in if current then current:GetDescendants() else {} do
			if descendant:IsA("ProximityPrompt") and descendant.ActionText == action then
				return descendant
			end
		end
		return nil
	end
	local function use(prompt: ProximityPrompt)
		-- devant l'objet : un prompt hors de l'écran ne s'active pas
		moveTo((prompt.Parent :: BasePart).CFrame * CFrame.new(0, 0, -6))
		task.wait(0.8)
		ask(player, "prompt", prompt)
	end
	local function climb(): boolean
		local rope = promptOf("Climb up")
		if not rope then
			return false
		end
		local lamp = rope.Parent :: BasePart
		moveTo(CFrame.new(lamp.Position - Vector3.new(0, 3, 0)))
		task.wait(0.8)
		ask(player, "prompt", rope)
		return untilTrue(6, function()
			return floor() == nil
		end)
	end

	-- 1. Entrée
	check(bag() == 0, "sac vide au départ")
	give(player, "!level Miner 3")
	check(
		untilTrue(4, function()
			return stack(player, lantern) == 1
		end),
		"Bram offre la première lanterne au niveau 3"
	)
	local far = ask(player, "invoke", "DepthsAction", lantern)
	check(far.ok == false and stack(player, lantern) == 1, `refusé loin du puits ({far.message})`)
	local entrance = workspace:WaitForChild("DepthsEntrance", 5) :: BasePart
	check(entrance ~= nil, `puits trouvé en {entrance.Position}`)
	moveTo(entrance.CFrame * CFrame.new(9, 0, 0))
	task.wait(1.2)
	check(ask(player, "invoke", "DepthsAction", "Wood").ok == false, "refusé sans lanterne")
	task.wait(1.1)
	local entered = ask(player, "invoke", "DepthsAction", lantern)
	check(entered.ok == true and stack(player, lantern) == 0, "la descente consomme la lanterne")
	check(
		untilTrue(8, function()
			return floor() == 1
		end),
		"premier étage atteint"
	)
	check((player.Character :: Model):FindFirstChild("DepthsLantern") ~= nil, "lanterne en main")
	check(ask(player, "invoke", "Recall").ok == false, "la cloche de rappel est refusée en bas")
	task.wait(Depths.MinRoomSeconds + 1)
	check(oil() < 1 and oil() > 0.95, `l'huile baisse ({oil()})`)

	-- 2. Récolte dans la sacoche
	local first = room() :: Model
	local ores = {}
	for _, node in first:GetChildren() do
		if CollectionService:HasTag(node, "HarvestNode") then
			table.insert(ores, node)
		end
	end
	check(#ores == Depths.Nodes.First, `{#ores} nœuds au premier étage`)
	hitTogether(ores[1] :: Model, { player }, 40)
	check(satchel() > 0 and bag() == 0, `récolte dans la sacoche ({satchel()}), sac intact`)

	local function throughDoor(from: Model, kind: string)
		for _, child in from:GetChildren() do
			if CollectionService:HasTag(child, "DepthsDoor") and child:GetAttribute("Kind") == kind then
				moveTo((child :: Model):GetPivot() * CFrame.new(0, 3.5, 4))
				return
			end
		end
		check(false, `porte {kind} absente`)
	end
	throughDoor(first, "Vein")
	task.wait(1)
	check(floor() == 1, "porte fermée tant que la salle n'est pas gagnée")
	for i = 2, Depths.GateNodes do
		hitTogether(ores[i] :: Model, { player }, 40)
	end
	task.wait(0.3)
	-- 3. Porte : le joueur passe sous une arche
	throughDoor(first, "Vein")
	check(
		untilTrue(8, function()
			return floor() == 2
		end),
		"la porte mène à l'étage 2"
	)
	task.wait(0.5)
	check(first.Parent == nil, "l'ancienne salle est supprimée")
	local character = player.Character :: Model
	local height = character:GetPivot().Position.Y - (room() :: Model):GetPivot().Position.Y
	check(height > 2 and height < 12, `le joueur est posé au sol ({math.floor(height * 10) / 10})`)

	-- 4. Remonter garde tout
	local found = satchel()
	check(climb(), "la corde ramène au village")
	task.wait(0.5)
	check(bag() == found and satchel() == 0, `tout le butin est gardé ({bag()} sur {found})`)
	local depthsData = profileOf(player).depths
	check(depthsData.best == 2 and profileOf(player).coins >= Depths.RecordCoins * 3, "record et pièces du record")
	check((character:GetPivot().Position - entrance.Position).Magnitude < 30, "retour près du puits")
	check(room() == nil and character:FindFirstChild("DepthsLantern") == nil, "salle et lanterne rangées")

	-- 5. Gardien : portes fermées, coups qui coûtent de l'huile, puis victoire
	task.wait(1)
	give(player, "!give IronSword Rare")
	give(player, "!depths 3 Guardian")
	check(
		untilTrue(8, function()
			return floor() == 3
		end),
		"salle du gardien"
	)
	local arena = room() :: Model
	local guardian = arena:WaitForChild("Guardian", 5) :: Model
	check(guardian ~= nil and guardian:GetAttribute("Hp") ~= nil, `gardien, {guardian:GetAttribute("Hp")} PV`)
	local rope = promptOf("Climb up")
	check(rope ~= nil and not rope.Enabled, "corde hors d'atteinte pendant le combat")
	hitTogether(guardian, { player }, 9)
	local seen = ask(player, "depths")
	check((seen.Telegraph or 0) >= 2, `{seen.Telegraph} attaques annoncées`)
	check((seen.Struck or 0) >= 1, `immobile, le joueur est touché ({seen.Struck or 0} fois, huile {oil()})`)
	hitTogether(guardian, { player }, 60)
	check(not guardian:GetAttribute("Alive"), "gardien vaincu")
	task.wait(0.3)
	check(rope ~= nil and rope.Enabled and satchel() >= Depths.Guardian.OreMin, `butin du gardien ({satchel()})`)

	-- 6. Lanterne éteinte avec la fiole de Bram : pause, puis on repart sans rien perdre
	local flask = Depths.Flask.Id
	local function flasks(): number
		return DataService.getConsumable(profileOf(player), flask)
	end
	check(flasks() == 1, "Bram offre une fiole d'huile")
	local loaded = satchel()
	give(player, "!oil 0")
	check(
		untilTrue(4, function()
			return (ask(player, "depths").LightsOut or 0) == 1
		end),
		"lanterne éteinte : le choix est proposé"
	)
	task.wait(1.5)
	check(floor() == 3 and satchel() == loaded, "l'expédition attend la réponse")
	check(ask(player, "invoke", "DepthsRelight", true) == true, "fiole acceptée")
	task.wait(0.3)
	check(flasks() == 0 and floor() == 3 and satchel() == loaded, "fiole consommée, butin intact")
	check(oil() > Depths.Flask.Oil - 0.05 and oil() <= Depths.Flask.Oil, `demi-réservoir ({oil()})`)
	check(ask(player, "invoke", "DepthsRelight", true) == false, "rien à rallumer : demande refusée")

	-- Seconde extinction : plus de relance, même avec une fiole. La moitié du butin, rien de plus
	give(player, `!give {flask} 1`)
	local before, half = bag(), math.ceil(satchel() / 2)
	give(player, "!oil 0")
	check(
		untilTrue(8, function()
			return floor() == nil
		end),
		"lanterne éteinte : fin de l'expédition"
	)
	check(bag() - before == half, `la moitié est gardée ({bag() - before} sur {half} attendus)`)
	check(flasks() == 1, "une seule relance par expédition")

	-- Refuser la relance : fin normale, la fiole reste
	task.wait(1)
	give(player, "!depths 2")
	untilTrue(8, function()
		return floor() == 2
	end)
	task.wait(1)
	give(player, "!oil 0")
	task.wait(1)
	check(ask(player, "invoke", "DepthsRelight", false) == true, "remontée choisie")
	check(untilTrue(8, function()
		return floor() == nil
	end) and flasks() == 1, "retour au village, fiole gardée")
	give(player, `!give {flask} -1`)

	-- 7. Les trois mystères
	for _, mystery in { "Treasure", "Mural", "Trap" } do
		task.wait(1)
		give(player, `!depths 4 {mystery}`)
		untilTrue(8, function()
			return floor() == 4
		end)
		task.wait(1)
		local prompt = promptOf(if mystery == "Mural" then "Study" else "Open")
		check(prompt ~= nil, `{mystery} : objet au centre de la salle`)
		if prompt then
			local key = if mystery == "Mural" then "Mural" else "Chest"
			local already = ask(player, "depths")[key] or 0
			use(prompt)
			check(
				untilTrue(16, function()
					return (ask(player, "depths")[key] or 0) > already
				end),
				`{mystery} : récompense reçue (sacoche {satchel()})`
			)
		end
		if mystery ~= "Trap" then
			-- la salle est gagnée : une porte s'ouvre, et ce n'est jamais un second Mystère
			local current = room() :: Model
			local opened, mysteries = 0, 0
			for _, child in current:GetChildren() do
				if CollectionService:HasTag(child, "DepthsDoor") then
					opened += if child:GetAttribute("Open") then 1 else 0
					mysteries += if child:GetAttribute("Kind") == "Mystery" then 1 else 0
				end
			end
			check(opened == 3 and mysteries == 0, `{mystery} : {opened} portes ouvertes, {mysteries} Mystère`)
		end
		check(climb(), `{mystery} : retour au village`)
	end
	check(next(profileOf(player).hints) ~= nil, "la fresque ajoute une énigme au livre")

	-- 8. Mort pendant une expédition : on ne reste pas bloqué
	task.wait(1)
	give(player, "!depths 2")
	untilTrue(8, function()
		return floor() == 2
	end)
	local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.Health = 0
	check(
		untilTrue(12, function()
			return floor() == nil and room() == nil and player.Character ~= nil and player.Character ~= character
		end),
		"mort : expédition finie, réapparition"
	)
	check(#serverErrors == 0, `erreurs serveur : {#serverErrors} {table.concat(serverErrors, " | ")}`)
	local errors = ask(player, "seen").errors
	check(#errors == 0, `erreurs client : {table.concat(errors, " | ")}`)
end

local ok, err = pcall(if mode == "Tutorial" then tutorial elseif mode == "Depths" then depths else run)
if not ok then
	failures += 1
	table.insert(report, `ARRÊT {err}`)
	table.insert(report, `erreurs serveur : {table.concat(serverErrors, " | ")}`)
end
table.insert(report, 1, `[MultiTest] {failures} échec(s)`)
if mode == "Tutorial" then
	table.insert(report, table.concat(tracked, "\n"))
end
StudioTestService:EndTest(table.concat(report, "\n"))
