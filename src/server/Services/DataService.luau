--!strict
-- Profil des joueurs, gardé EN MÉMOIRE pour l'instant (perdu en quittant). La sauvegarde viendra à l'étape suivante.
--
-- L'inventaire a deux parties :
--   stacks : ressources et intermédiaires, simples compteurs (« Wood = 12 », « CopperIngot = 2 »)
--   items  : objets finis, chacun unique (rareté, plus tard traits), avec un identifiant
-- Les recettes ne prennent que des stacks en ingrédients (vérifié par ConfigValidator).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Professions = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Professions"))

export type Item = {
	uid: string,
	id: string, -- id de la recette / de l'objet
	rarity: string, -- id de Config/Rarities
}

export type ProfessionProgress = {
	level: number,
	xp: number, -- XP accumulée dans le niveau en cours
}

export type Profile = {
	coins: number,
	stacks: { [string]: number },
	items: { Item },
	professions: { [string]: ProfessionProgress },
	discovered: { [string]: boolean }, -- recettes cachées découvertes
}

local DataService = {}

local profiles: { [Player]: Profile } = {}

local function newProfile(): Profile
	local professions: { [string]: ProfessionProgress } = {}
	for _, profession in Professions.List do
		professions[profession.id] = { level = 1, xp = 0 }
	end
	return {
		coins = 0,
		stacks = {},
		items = {},
		professions = professions,
		discovered = {},
	}
end

-- Les profils sont créés dans Init : ils existent avant que les autres services démarrent.
function DataService:Init()
	Players.PlayerAdded:Connect(function(player)
		profiles[player] = newProfile()
	end)
	for _, player in Players:GetPlayers() do
		profiles[player] = profiles[player] or newProfile()
	end
	Players.PlayerRemoving:Connect(function(player)
		profiles[player] = nil
	end)
end

function DataService.get(player: Player): Profile?
	return profiles[player]
end

function DataService.getStack(profile: Profile, id: string): number
	return profile.stacks[id] or 0
end

function DataService.addStack(profile: Profile, id: string, qty: number)
	local newQty = DataService.getStack(profile, id) + qty
	profile.stacks[id] = if newQty > 0 then newQty else nil
end

function DataService.hasStacks(profile: Profile, wanted: { [string]: number }): boolean
	for id, qty in wanted do
		if DataService.getStack(profile, id) < qty then
			return false
		end
	end
	return true
end

-- Retire tout ou rien : renvoie false (sans rien retirer) s'il manque quelque chose.
function DataService.removeStacks(profile: Profile, wanted: { [string]: number }): boolean
	if not DataService.hasStacks(profile, wanted) then
		return false
	end
	for id, qty in wanted do
		DataService.addStack(profile, id, -qty)
	end
	return true
end

function DataService.addItem(profile: Profile, id: string, rarity: string): Item
	local item: Item = { uid = HttpService:GenerateGUID(false), id = id, rarity = rarity }
	table.insert(profile.items, item)
	return item
end

return DataService
