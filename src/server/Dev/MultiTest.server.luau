--!strict
-- TEST À PLUSIEURS JOUEURS, sans avoir besoin de personne : 3 joueurs simulés par Studio.
-- Pour le lancer, Play arrêté, dans la barre de commande de Studio :
--   print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(3, "Multi"))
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
if StudioTestService:GetTestArgs() ~= "Multi" then
	return
end

local serverErrors: { string } = {}
LogService.MessageOut:Connect(function(message, kind)
	if kind == Enum.MessageType.MessageError then
		table.insert(serverErrors, message)
	end
end)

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

local ok, err = pcall(run)
if not ok then
	failures += 1
	table.insert(report, `ARRÊT {err}`)
	table.insert(report, `erreurs serveur : {table.concat(serverErrors, " | ")}`)
end
table.insert(report, 1, `[MultiTest] {failures} échec(s)`)
StudioTestService:EndTest(table.concat(report, "\n"))
