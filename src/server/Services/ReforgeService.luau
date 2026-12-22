--!strict
-- Reforge : à l'enclume, retirer au sort les traits d'un objet contre des pièces et des Débris. Le nombre de traits ne
-- change pas (il vient de la rareté). Le joueur voit le résultat, puis choisit : prendre les nouveaux ou garder
-- les anciens. La proposition reste en mémoire du serveur : le client ne peut pas inventer des traits.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Rules = require(Config:WaitForChild("Economy")).Reforge
local Rarities = require(Config:WaitForChild("Rarities"))
local Traits = require(Config:WaitForChild("Traits"))
local TraitRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TraitRoll"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))

export type Result = { ok: boolean, message: string?, traits: { string }?, damage: number? }

local ReforgeService = {}

local rng = Random.new()
local offers: { [Player]: { uid: string, traits: { string } } } = {}
local lastAction: { [Player]: number } = {}

-- Prix d'une reforge (nil : objet sans trait, ou exclusif)
function ReforgeService.costOf(item: DataService.Item): { coins: number, debris: number }?
	local recipe, rarity = Recipes.ById[item.id], Rarities.ById[item.rarity]
	if not recipe or not rarity or recipe.exclusive or #item.traits == 0 then
		return nil
	end
	return {
		coins = Rules.Coins + Rules.CoinsPerRarity * rarity.index,
		debris = Rules.Debris + Rules.DebrisPerRarity * rarity.index,
	}
end

local function sameTraits(a: { string }, b: { string }): boolean
	for _, id in a do
		if not table.find(b, id) then
			return false
		end
	end
	return #a == #b
end

local function roll(player: Player, profile: DataService.Profile, item: DataService.Item): Result
	local cost = ReforgeService.costOf(item)
	if not cost then
		return { ok = false, message = "This item has no traits to reforge." }
	end
	if profile.coins < cost.coins then
		return { ok = false, message = `You need {cost.coins - profile.coins} more coins.` }
	end
	if not DataService.removeStacks(profile, { Debris = cost.debris }) then
		return { ok = false, message = "Not enough Debris. Salvage old gear or experiment!" }
	end
	DataService.addCoins(profile, -cost.coins, "Shop", "Reforge")
	local category = Recipes.ById[item.id].category
	local traits = item.traits
	for _ = 1, 8 do -- payer pour retrouver exactement les mêmes serait trop frustrant
		traits = TraitRoll.roll(#item.traits, category, function()
			return rng:NextNumber()
		end)
		if not sameTraits(traits, item.traits) then
			break
		end
	end
	offers[player] = { uid = item.uid, traits = traits }
	print(`[Reforge] {player.Name} : {item.id} [{table.concat(item.traits, ", ")}] → [{table.concat(traits, ", ")}]`)
	return {
		ok = true,
		traits = traits,
		damage = EquipmentService.damageOf({ uid = item.uid, id = item.id, rarity = item.rarity, traits = traits }),
	}
end

local function take(player: Player, profile: DataService.Profile, item: DataService.Item): Result
	local offer = offers[player]
	if not offer or offer.uid ~= item.uid then
		return { ok = false }
	end
	offers[player] = nil
	item.traits = offer.traits
	DataService.markDirty(profile)
	if table.find(item.traits, "Divine") then
		AnnounceService.announce(
			`{player.DisplayName} reforged a <font color="#ffbf1f">{string.upper(Traits.ById.Divine.name)}</font> {Recipes.ById[item.id].name}!`,
			Color3.fromHex("#ffbf1f")
		)
	end
	return { ok = true }
end

local function request(player: Player, action: unknown, uid: unknown): Result
	local now = os.clock()
	if now - (lastAction[player] or 0) < Rules.Cooldown then
		return { ok = false }
	end
	lastAction[player] = now
	local profile = DataService.get(player)
	if not profile or typeof(uid) ~= "string" then
		return { ok = false }
	end
	if not CraftService.nearWorkbench(player) then
		return { ok = false, message = "Get closer to the anvil!" }
	end
	for _, item in profile.items do
		if item.uid == uid then
			if action == "roll" then
				return roll(player, profile, item)
			elseif action == "take" then
				return take(player, profile, item)
			end
		end
	end
	return { ok = false }
end

function ReforgeService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Reforge") :: RemoteFunction
	remote.OnServerInvoke = request
	Players.PlayerRemoving:Connect(function(player)
		offers[player] = nil
		lastAction[player] = nil
	end)
end

return ReforgeService
