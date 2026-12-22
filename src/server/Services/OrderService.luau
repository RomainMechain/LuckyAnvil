--!strict
-- Commandes du village : chaque joueur a ses propres commandes (sauvegardées), adaptées à son niveau.
-- Le serveur les tire, fixe la récompense à la création, et vérifie tout à la livraison (remote Deliver) :
-- distance au tableau (tag Orders), cadence, quantité possédée. Seules des recettes CONNUES sont demandées,
-- pour ne rien révéler des recettes cachées.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Orders = require(Config:WaitForChild("Orders"))
local Resources = require(Config:WaitForChild("Resources"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local TAG = "Orders"
local MAX_DISTANCE = 16
local COOLDOWN = 0.4

export type DeliverResult = { ok: boolean, message: string?, coins: number? }

local OrderService = {}

local rng = Random.new()
local lastDeliver: { [Player]: number } = {}

-- ===== Tirage =====

type Candidate = { id: string, kind: "Resource" | "Intermediate" | "Item" }

local function candidates(profile: DataService.Profile): { Candidate }
	local list: { Candidate } = {}
	for id, resource in Resources do
		if resource.hp and resource.zone and ProgressionService.hasZoneAccess(profile, resource.zone) then
			table.insert(list, { id = id, kind = "Resource" })
		end
	end
	local level = ProgressionService.getLevel(profile, "Blacksmith")
	for _, recipe in Recipes.List do
		if recipe.hidden or recipe.minLevel > level then
			continue
		end
		-- ingrédients accessibles : les métaux de la Mine demandent l'accès à la zone
		local reachable = true
		local function check(id: string)
			local resource = Resources[id]
			if resource then
				reachable = reachable
					and resource.zone ~= nil
					and ProgressionService.hasZoneAccess(profile, resource.zone)
			else
				for ingredientId in Recipes.ById[id].ingredients do
					check(ingredientId)
				end
			end
		end
		check(recipe.id)
		if reachable then
			table.insert(
				list,
				{ id = recipe.id, kind = if recipe.category == "Intermediate" then "Intermediate" else "Item" }
			)
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

local function unitPrice(candidate: Candidate): number
	if candidate.kind == "Item" then
		return ShopService.itemPrice({ uid = "", id = candidate.id, rarity = "Common", traits = {} })
	end
	return ShopService.stackPrice(candidate.id)
end

local function newOrder(profile: DataService.Profile, readyAt: number): DataService.Order
	-- Pas deux fois la même demande en même temps
	local taken: { [string]: boolean } = {}
	for _, order in profile.orders do
		taken[order.id] = true
	end
	local list: { Candidate } = {}
	for _, candidate in candidates(profile) do
		if not taken[candidate.id] then
			table.insert(list, candidate)
		end
	end
	local pick = list[rng:NextInteger(1, #list)]
	local qty = 1
	if pick.kind == "Resource" then
		qty = rng:NextInteger(Orders.Resource.Min, Orders.Resource.Max)
	elseif pick.kind == "Intermediate" then
		qty = rng:NextInteger(Orders.Intermediate.Min, Orders.Intermediate.Max)
	end
	local coins = math.max(5, math.ceil(unitPrice(pick) * qty * Orders.RewardMult))
	return {
		id = pick.id,
		qty = qty,
		coins = coins,
		xp = math.max(Orders.MinXp, math.floor(coins * Orders.XpPerCoin)),
		client = Orders.Clients[rng:NextInteger(1, #Orders.Clients)],
		readyAt = readyAt,
	}
end

-- Complète la liste (nouveau joueur, ou commande dont l'objet n'existe plus après une mise à jour du jeu)
local function ensure(profile: DataService.Profile)
	for i = #profile.orders, 1, -1 do
		local id = profile.orders[i].id
		if not Resources[id] and not Recipes.ById[id] then
			table.remove(profile.orders, i)
		end
	end
	while #profile.orders < Orders.Count do
		table.insert(profile.orders, newOrder(profile, 0))
	end
end

-- ===== Livraison =====

-- Objets du joueur utilisables pour cette commande : du moins cher au plus cher, jamais un objet équipé
local function deliverableItems(profile: DataService.Profile, id: string): { DataService.Item }
	local list = {}
	for _, item in profile.items do
		if item.id == id and not ShopService.isLocked(profile, item) then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		return ShopService.itemPrice(a) < ShopService.itemPrice(b)
	end)
	return list
end

local function isItem(id: string): boolean
	local recipe = Recipes.ById[id]
	return recipe ~= nil and recipe.category ~= "Intermediate"
end

local function owned(profile: DataService.Profile, id: string): number
	return if isItem(id) then #deliverableItems(profile, id) else DataService.getStack(profile, id)
end

local function nearBoard(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, board in CollectionService:GetTagged(TAG) do
		if board:IsA("BasePart") and (board.Position - root.Position).Magnitude <= MAX_DISTANCE then
			return true
		end
	end
	return false
end

function OrderService.deliver(player: Player, index: unknown, expectedId: unknown): DeliverResult
	local now = os.clock()
	if now - (lastDeliver[player] or 0) < COOLDOWN then
		return { ok = false }
	end
	lastDeliver[player] = now
	local profile = DataService.get(player)
	if not profile or typeof(index) ~= "number" then
		return { ok = false, message = "Something went wrong." }
	end
	if not nearBoard(player) then
		return { ok = false, message = "Get closer to the order board." }
	end
	local order = profile.orders[index]
	-- expectedId : la commande affichée au joueur est bien celle qu'il livre
	if not order or order.id ~= expectedId or order.readyAt > os.time() then
		return { ok = false, message = "This order is not available." }
	end
	if owned(profile, order.id) < order.qty then
		return { ok = false, message = "You don't have everything yet." }
	end

	if isItem(order.id) then
		for i, item in deliverableItems(profile, order.id) do
			if i <= order.qty then
				local position = table.find(profile.items, item)
				if position then
					table.remove(profile.items, position)
				end
			end
		end
	else
		DataService.addStack(profile, order.id, -order.qty)
	end
	DataService.addCoins(profile, order.coins, "Gameplay", "Order")
	local profession = if Resources[order.id] then "Miner" else "Blacksmith"
	local xp = ProgressionService.grantXp(player, profile, profession, order.xp)
	profile.orders[index] = newOrder(profile, os.time() + Orders.NewOrderSeconds)
	DataService.markDirty(profile)
	-- La commande suivante apparaît d'elle-même
	task.delay(Orders.NewOrderSeconds + 1, function()
		if DataService.get(player) == profile then
			DataService.markDirty(profile)
		end
	end)
	QuestService.event(player, profile, "Deliver")
	print(`[Orders] {player.Name} livre {order.qty} {order.id} : {order.coins} pièces, {xp} XP`)
	return { ok = true, coins = order.coins, message = `+{order.coins} coins, +{xp} {profession} XP` }
end

-- ===== Vue client =====

function OrderService.view(profile: DataService.Profile)
	ensure(profile)
	local view = {}
	for i, order in profile.orders do
		local resource = Resources[order.id]
		local recipe = Recipes.ById[order.id]
		table.insert(view, {
			index = i,
			id = order.id,
			name = if resource then resource.name else recipe.name,
			icon = CraftService.iconOf(order.id),
			category = if resource then "Resource" else recipe.category,
			qty = order.qty,
			have = owned(profile, order.id),
			coins = order.coins,
			xp = order.xp,
			client = order.client,
			wait = math.max(0, order.readyAt - os.time()),
		})
	end
	return view
end

local function setupBoard(board: Instance)
	if not board:IsA("BasePart") or board:FindFirstChild("OrdersPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OrdersPrompt"
	prompt.ActionText = "Read orders"
	prompt.ObjectText = "Village Orders"
	prompt.MaxActivationDistance = MAX_DISTANCE - 4
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = board
end

function OrderService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Deliver") :: RemoteFunction
	remote.OnServerInvoke = function(player: Player, index: unknown, expectedId: unknown)
		return OrderService.deliver(player, index, expectedId)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastDeliver[player] = nil
	end)
end

function OrderService:Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(setupBoard)
	for _, board in CollectionService:GetTagged(TAG) do
		setupBoard(board)
	end
end

return OrderService
