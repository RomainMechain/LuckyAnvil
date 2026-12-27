--!strict
-- Achats en Robux côté client : prix réel, droit d'acheter, ouverture de la fenêtre d'achat de Roblox.
-- Le prix est demandé à Roblox par le client : c'est celui de ce joueur (prix régional, réduction d'abonné).
-- Les produits passent par le serveur (remote BuyRobux), qui vérifie les règles sur le hasard payant.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RarityRoll = require(Shared:WaitForChild("RarityRoll"))
local ServerLuck = require(Shared:WaitForChild("ServerLuck"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("UIController"))

export type Kind = "GamePasses" | "Products"
export type Price = { now: number, base: number, forSale: boolean }
-- Buy : achetable ; Owned : pass déjà acquis ; Restricted : interdit à ce compte ; Maxed : n'apporterait rien ;
-- Soon : pas en vente
export type Status = "Buy" | "Owned" | "Restricted" | "Maxed" | "Soon"

local player = Players.LocalPlayer
local prices: { [number]: Price } = {}
local loading: { [number]: boolean } = {}
local listeners: { () -> () } = {}
local asking = false

local RobuxStore = {}

RobuxStore.Robux = utf8.char(0xE002) -- symbole officiel, dans toutes les polices de Roblox

local function itemOf(kind: Kind, key: string): any
	return (Monetization :: any)[kind][key]
end

-- Appelé quand un prix arrive ou quand le droit d'acheter change
function RobuxStore.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

local function notify()
	for _, listener in listeners do
		task.spawn(listener)
	end
end

-- Prix du joueur, ou nil tant que Roblox n'a pas répondu (la demande part toute seule, et repart après un échec).
function RobuxStore.price(kind: Kind, key: string): Price?
	local id = itemOf(kind, key).id
	if id ~= 0 and not prices[id] and not loading[id] then
		loading[id] = true
		task.spawn(function()
			local infoType = if kind == "GamePasses" then Enum.InfoType.GamePass else Enum.InfoType.Product
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, id, infoType)
			loading[id] = nil
			if ok and info then
				local now = info.PriceInRobux or 0
				prices[id] = {
					now = now,
					base = info.UserBasePriceInRobux or now,
					forSale = info.IsForSale == true and now > 0,
				}
				notify()
			else
				warn(`[Boutique] Prix de {key} inconnu : {info}`)
			end
		end)
	end
	return prices[id]
end

function RobuxStore.status(kind: Kind, key: string): Status
	local item = itemOf(kind, key)
	if kind == "GamePasses" and player:GetAttribute(`Pass_{key}`) == true then
		return "Owned"
	end
	local price = RobuxStore.price(kind, key)
	if item.id == 0 or (price and not price.forSale) then
		return "Soon"
	end
	if item.random and player:GetAttribute("PaidLuckAllowed") ~= true then
		return "Restricted"
	end
	if item.random then
		-- Chance déjà au plafond sans aide : on ne vend pas un achat inutile
		if RarityRoll.luck(ClientState.level("Blacksmith"), ClientState.personalLuck()) >= Rarities.Luck.Max then
			return "Maxed"
		end
	end
	return "Buy"
end

-- Bonus de chance du joueur sans puis avec un article (potion ou boost de serveur), le reste étant égal.
-- Sert à chiffrer l'effet avant l'achat : obligatoire pour ce qui agit sur un tirage.
function RobuxStore.luckEffect(key: string): (number, number)
	local product = itemOf("Products", key) :: Monetization.Product
	local personal = ClientState.personalLuck()
	if product.serverLuck then
		local others = personal + (ClientState.luckBoost())
		return others, others + product.serverLuck.bonus
	end
	local potion = Consumables.ById[product.consumable or ""]
	local others = personal + (ServerLuck.current())
	return others, others + (potion and potion.luckBonus or 0)
end

-- Ouvre la fenêtre d'achat de Roblox
function RobuxStore.buy(kind: Kind, key: string)
	if asking or RobuxStore.status(kind, key) ~= "Buy" then
		return
	end
	asking = true
	local ok, prompted
	if kind == "GamePasses" then
		ok = pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, itemOf(kind, key).id)
		prompted = ok
	else
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyRobux") :: RemoteFunction
		ok, prompted = pcall(remote.InvokeServer, remote, key)
	end
	asking = false
	if not ok or prompted ~= true then
		UIController.toast("Not available right now, try again later.", Theme.Colors.Orange)
	end
end

player.AttributeChanged:Connect(function(name)
	if name == "PaidLuckAllowed" or string.sub(name, 1, 5) == "Pass_" then
		notify()
	end
end)

return RobuxStore
