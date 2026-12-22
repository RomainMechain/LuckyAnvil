--!strict
-- TEST À PLUSIEURS JOUEURS, sans avoir besoin de personne : 3 joueurs simulés par Studio.
-- Pour le lancer, Play arrêté, dans la barre de commande de Studio :
--   print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(3, "Multi"))
-- Et pour un nouveau joueur qui suit l'histoire jusqu'à sa première vente :
--   print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "Tutorial"))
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
if mode ~= "Multi" and mode ~= "Tutorial" then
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

local ok, err = pcall(if mode == "Tutorial" then tutorial else run)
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
