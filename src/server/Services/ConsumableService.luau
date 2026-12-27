--!strict
-- Consommables (Config/Consumables) : utilisation depuis le sac (remote UseConsumable) et potion de chance active.
--
-- Le client demande seulement « utiliser tel id » : le serveur vérifie que le joueur en possède un,
-- retire l'objet et applique l'effet. Le bonus de chance est lu par CraftService au moment du tirage.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Consumables = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Consumables"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local HintService = require(script.Parent:WaitForChild("HintService"))

local COOLDOWN = 0.5 -- secondes entre deux utilisations
local EXPIRY_CHECK = 1 -- secondes entre deux vérifications de fin de potion
local POTION_COLOR = Color3.fromHex("#44d354")

export type UseResult = {
	status: string, -- Used, TooFast, Invalid, NotOwned, NotUsable, StrongerActive, NothingToReveal
	message: string?,
}

local ConsumableService = {}

local lastUse: { [Player]: number } = {}

local function boostActive(profile: DataService.Profile): boolean
	return profile.luckBoost.bonus > 0 and profile.luckBoost.expiresAt > os.time()
end

-- Bonus de chance de la potion active (0 sans potion). S'ajoute au multiplicateur avant le plafond.
function ConsumableService.luckBonus(profile: DataService.Profile): number
	return if boostActive(profile) then profile.luckBoost.bonus else 0
end

-- Secondes restantes de la potion active (0 sans potion).
function ConsumableService.boostRemaining(profile: DataService.Profile): number
	return if boostActive(profile) then profile.luckBoost.expiresAt - os.time() else 0
end

local function drinkLuckPotion(profile: DataService.Profile, consumable: Consumables.Consumable): UseResult?
	local bonus = consumable.luckBonus or 0
	local duration = consumable.durationSeconds or 0
	local boost = profile.luckBoost
	local now = os.time()
	if boostActive(profile) then
		if bonus < boost.bonus then
			return { status = "StrongerActive", message = "A stronger potion is already active!" }
		elseif bonus == boost.bonus then
			boost.expiresAt += duration -- même potion : on prolonge
			return nil
		end
	end
	-- Pas de potion, ou une plus faible : la nouvelle la remplace
	profile.luckBoost = { bonus = bonus, expiresAt = now + duration, source = consumable.id }
	return nil
end

function ConsumableService.use(player: Player, id: unknown): UseResult
	local now = os.clock()
	if lastUse[player] and now - lastUse[player] < COOLDOWN then
		return { status = "TooFast" }
	end
	lastUse[player] = now

	local profile = DataService.get(player)
	local consumable = if typeof(id) == "string" then Consumables.ById[id] else nil
	if not profile or not consumable then
		return { status = "Invalid" }
	end
	if DataService.getConsumable(profile, consumable.id) < 1 then
		return { status = "NotOwned" }
	end
	if not consumable.usable then
		return { status = "NotUsable", message = "Keep it for the Depths: it relights your lantern." }
	end

	local message = `{consumable.name} activated!`
	if consumable.kind == "LuckPotion" then
		local refused = drinkLuckPotion(profile, consumable)
		if refused then
			return refused
		end
	elseif consumable.kind == "HintScroll" then
		if not HintService.reveal(profile) then
			return { status = "NothingToReveal", message = "You already know every secret!" }
		end
		message = "A secret ingredient is revealed! Open your Recipe Book."
	end
	DataService.addConsumable(profile, consumable.id, -1) -- marque aussi le profil à renvoyer au client
	print(`[Consumable] {player.Name} utilise {consumable.id}`)
	return { status = "Used", message = message }
end

-- Donne un consommable acheté : une potion est bue tout de suite ; si une potion plus forte est déjà active,
-- elle va dans le sac (rien n'est perdu). Renvoie le message à afficher au joueur, s'il y en a un.
function ConsumableService.grantAndUse(profile: DataService.Profile, id: string): string?
	local consumable = Consumables.ById[id]
	assert(consumable, `Consommable inconnu : {id}`)
	if consumable.kind == "LuckPotion" and consumable.usable then
		if drinkLuckPotion(profile, consumable) == nil then
			DataService.markDirty(profile)
			return `{consumable.name} activated! {consumable.description}`
		end
	end
	DataService.addConsumable(profile, id, 1)
	if consumable.kind == "OilFlask" then
		return nil -- achetée en pleine expédition, elle sert aussitôt : « ajoutée au sac » serait faux
	end
	return `{consumable.name} added to your bag.`
end

-- Fin des potions : remet le bonus à zéro et prévient le joueur.
local function checkExpiry()
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		if profile and profile.luckBoost.bonus > 0 and not boostActive(profile) then
			profile.luckBoost = { bonus = 0, expiresAt = 0, source = "" }
			DataService.markDirty(profile)
			AnnounceService.tell(player, "Your luck potion wore off.", POTION_COLOR)
		end
	end
end

function ConsumableService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseConsumable") :: RemoteFunction
	remote.OnServerInvoke = function(player: Player, id: unknown)
		return ConsumableService.use(player, id)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

function ConsumableService:Start()
	while true do
		task.wait(EXPIRY_CHECK)
		checkExpiry()
	end
end

return ConsumableService
