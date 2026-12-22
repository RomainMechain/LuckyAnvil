--!strict
-- Commerce du hub : le Marchand achète ressources et objets (remote Sell), la Boutique vend contre des pièces
-- les agrandissements du sac, la potion mineure et le parchemin d'indice (remote Buy).
-- Les prix sont calculés ici (docs/03_economie_v1.md) et envoyés au client dans sa vue, pour affichage.
--
-- Le Marchand et la Boutique sont trouvés par tags dans la map ("Merchant", "Shop") : un ProximityPrompt
-- y est ajouté ; le client l'écoute pour ouvrir la fenêtre. Chaque remote vérifie la distance au stand,
-- la cadence et les quantités.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local Resources = require(Config:WaitForChild("Resources"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Traits = require(Config:WaitForChild("Traits"))
local Consumables = require(Config:WaitForChild("Consumables"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local MERCHANT_TAG = "Merchant"
local SHOP_TAG = "Shop"
local MAX_DISTANCE = 16 -- studs entre le joueur et le stand (marge réseau comprise)
local COOLDOWN = 0.3

export type SellResult = { ok: boolean, coins: number?, message: string? }
export type BuyResult = { ok: boolean, message: string? }

local ShopService = {}

local lastAction: { [Player]: number } = {}

-- ===== Prix =====

-- Valeur en pièces des ressources brutes contenues dans un objet ou un intermédiaire (récursif).
local rawValueCache: { [string]: number } = {}
local function rawValue(id: string): number
	local cached = rawValueCache[id]
	if cached then
		return cached
	end
	local total = 0
	local resource = Resources[id]
	if resource then
		total = resource.value
	else
		total = Recipes.ById[id].value or 0 -- objet exclusif : pas d'ingrédients, valeur propre
		for ingredientId, qty in Recipes.ById[id].ingredients do
			total += qty * rawValue(ingredientId)
		end
	end
	rawValueCache[id] = total
	return total
end

-- Prix d'une unité de pile : valeur des ressources × variante (Pure, Ancienne). Les intermédiaires se vendent
-- sans le bonus ×1,5 des objets finis : forger rapporte toujours plus.
function ShopService.stackPrice(stackId: string): number
	local info = CraftService.parseStack(stackId)
	if not info then
		return 0
	end
	return math.max(1, math.floor(rawValue(info.baseId) * info.variant.sellMult + 0.5))
end

-- Prix d'un objet fini : 1,5 × valeur des ressources × rareté (× 2 pour une recette cachée,
-- + 20 % avec le trait Prosperous).
function ShopService.itemPrice(item: DataService.Item): number
	local recipe = Recipes.ById[item.id]
	local rarity = Rarities.ById[item.rarity]
	if not recipe or not rarity then
		return 0
	end
	local price = Economy.Sell.ItemValueMult * rawValue(item.id) * rarity.sellMult
	if recipe.hidden then
		price *= Economy.Sell.HiddenRecipeMult
	end
	if table.find(item.traits, "Prosperous") then
		price *= 1 + Traits.ById.Prosperous.value
	end
	return math.max(1, math.floor(price))
end

-- Objet impossible à vendre : équipé (il faut d'abord en équiper un autre) ou protégé par le joueur.
function ShopService.isLocked(profile: DataService.Profile, item: DataService.Item): boolean
	return item.protected == true or EquipmentService.isEquipped(profile, item)
end

-- Prix de la boutique pour ce joueur (nil = plus disponible).
function ShopService.offers(profile: DataService.Profile)
	local shop = Economy.Shop
	return {
		BagUpgrade = shop.BagUpgrades[profile.bagLevel + 1],
		MinorLuckPotion = shop.MinorLuckPotion,
		HintScroll = shop.HintScrollBasePrice + shop.HintScrollPriceStep * profile.hintPurchases,
	}
end

-- ===== Vérifications communes =====

local function near(player: Player, tag: string): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, stand in CollectionService:GetTagged(tag) do
		local position = if stand:IsA("BasePart")
			then stand.Position
			elseif stand:IsA("Model") then stand:GetPivot().Position
			else nil
		if position and (position - root.Position).Magnitude <= MAX_DISTANCE then
			return true
		end
	end
	return false
end

local function tooFast(player: Player): boolean
	local now = os.clock()
	if lastAction[player] and now - lastAction[player] < COOLDOWN then
		return true
	end
	lastAction[player] = now
	return false
end

-- ===== Vente =====

-- payload = { stacks = { [stackId] = quantité }, items = { uid, ... } }
function ShopService.sell(player: Player, payload: unknown): SellResult
	if tooFast(player) then
		return { ok = false }
	end
	local profile = DataService.get(player)
	if not profile or typeof(payload) ~= "table" then
		return { ok = false, message = "Something went wrong." }
	end
	if not near(player, MERCHANT_TAG) then
		return { ok = false, message = "Get closer to the merchant." }
	end
	local request = payload :: { stacks: unknown, items: unknown }

	-- 1. Lecture et vérification de toute la demande avant de retirer quoi que ce soit
	local stacks: { [string]: number } = {}
	local uids: { [string]: boolean } = {}
	if typeof(request.stacks) == "table" then
		for id, qty in request.stacks :: { [unknown]: unknown } do
			if
				typeof(id) ~= "string"
				or typeof(qty) ~= "number"
				or qty ~= qty -- NaN
				or qty < 1
				or qty % 1 ~= 0
				or DataService.getStack(profile, id) < qty
				or ShopService.stackPrice(id) <= 0
			then
				return { ok = false, message = "You don't have that." }
			end
			stacks[id] = qty
		end
	end
	if typeof(request.items) == "table" then
		for _, uid in request.items :: { unknown } do
			if typeof(uid) ~= "string" then
				return { ok = false, message = "You don't have that." }
			end
			uids[uid] = true
		end
	end

	local total = 0
	local keptItems: { DataService.Item } = {}
	local soldItems = 0
	for _, item in profile.items do
		if uids[item.uid] then
			if ShopService.isLocked(profile, item) then
				return { ok = false, message = "This item is equipped or protected." }
			end
			total += ShopService.itemPrice(item)
			soldItems += 1
			uids[item.uid] = nil
		else
			table.insert(keptItems, item)
		end
	end
	if next(uids) then
		return { ok = false, message = "You don't have that." }
	end
	local soldUnits = 0
	for id, qty in stacks do
		total += ShopService.stackPrice(id) * qty
		soldUnits += qty
	end
	if total <= 0 then
		return { ok = false, message = "Nothing to sell." }
	end

	total = math.floor(total * (1 + DataService.secretBonuses(profile).sell)) -- bonus des pages retrouvées

	-- 2. Retrait puis paiement
	for id, qty in stacks do
		DataService.addStack(profile, id, -qty)
	end
	profile.items = keptItems
	DataService.addCoins(profile, total, "Shop", "SoldToMerchant")
	print(`[Shop] {player.Name} vend {soldUnits} unité(s) et {soldItems} objet(s) pour {total} pièces`)
	QuestService.event(player, profile, "Sell")
	return { ok = true, coins = total }
end

-- ===== Boutique =====

function ShopService.buy(player: Player, offerId: unknown): BuyResult
	if tooFast(player) then
		return { ok = false }
	end
	local profile = DataService.get(player)
	if not profile or typeof(offerId) ~= "string" then
		return { ok = false, message = "Something went wrong." }
	end
	if not near(player, SHOP_TAG) then
		return { ok = false, message = "Get closer to the shop." }
	end
	local price = (ShopService.offers(profile) :: any)[offerId] :: number?
	if not price then
		return {
			ok = false,
			message = if offerId == "BagUpgrade" then "Your bag is already maxed out!" else "Not for sale.",
		}
	end
	if profile.coins < price then
		return { ok = false, message = `You need {price - profile.coins} more coins.` }
	end

	DataService.addCoins(profile, -price, "Shop", offerId)
	local message
	if offerId == "BagUpgrade" then
		profile.bagLevel += 1
		DataService.markDirty(profile)
		message = `Bag upgraded! {DataService.bagSize(profile)} slots.`
	elseif offerId == "MinorLuckPotion" then
		DataService.addConsumable(profile, "MinorLuckPotion", 1)
		message = `{Consumables.ById.MinorLuckPotion.name} added to your bag.`
	elseif offerId == "HintScroll" then
		profile.hintPurchases += 1
		DataService.addConsumable(profile, "HintScroll", 1)
		message = "Hint Scroll added to your bag. Use it from the BOOSTS tab!"
	end
	print(`[Shop] {player.Name} achète {offerId} pour {price} pièces`)
	return { ok = true, message = message }
end

-- ===== Stands =====

local function addPrompt(stand: Instance, name: string, action: string, object: string)
	local anchor = if stand:IsA("BasePart")
		then stand
		elseif stand:IsA("Model") then stand.PrimaryPart or stand:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if not anchor or anchor:FindFirstChild(name) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = MAX_DISTANCE - 4
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = anchor
end

function ShopService:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local sellRemote = remotes:WaitForChild("Sell") :: RemoteFunction
	sellRemote.OnServerInvoke = function(player: Player, payload: unknown)
		return ShopService.sell(player, payload)
	end
	local buyRemote = remotes:WaitForChild("Buy") :: RemoteFunction
	buyRemote.OnServerInvoke = function(player: Player, offerId: unknown)
		return ShopService.buy(player, offerId)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
	end)
end

function ShopService:Start()
	local function setup(tag: string, name: string, action: string, object: string)
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(stand)
			addPrompt(stand, name, action, object)
		end)
		for _, stand in CollectionService:GetTagged(tag) do
			addPrompt(stand, name, action, object)
		end
	end
	setup(MERCHANT_TAG, "MerchantPrompt", "Sell", "Merchant")
	setup(SHOP_TAG, "ShopPrompt", "Shop", "General Store")
end

return ShopService
