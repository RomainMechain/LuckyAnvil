--!strict
-- Donne les badges Roblox (Config/Badges). À chaque changement du profil, regarde quels buts sont atteints.
--
-- Les badges reçus sont notés dans le profil : un seul appel à Roblox par badge et par joueur, et un joueur qui
-- supprime un badge de son inventaire ne le revoit pas à chaque connexion.
-- Roblox ne donne pas de badge depuis Studio : ils y sont seulement affichés dans l'Output.

local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Badges = require(Config:WaitForChild("Badges"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local STUDIO = RunService:IsStudio()
local RETRY_DELAY = 60 -- secondes avant de redemander un badge refusé

local AchievementService = {}

-- Prochain essai permis, par joueur et par badge (math.huge : plus rien à faire pendant cette partie)
local nextTry: { [Player]: { [string]: number } } = {}

-- Le but est-il atteint ? Fonction pure du profil.
function AchievementService.earned(profile: DataService.Profile, goal: Badges.Goal): boolean
	if goal.kind == "Rarity" then
		local wanted = Rarities.ById[goal.rarity].index
		for id, best in profile.best do
			-- un objet offert (récompense quotidienne) n'a pas été forgé
			local recipe = Recipes.ById[id]
			if best >= wanted and recipe and not recipe.exclusive then
				return true
			end
		end
		return false
	elseif goal.kind == "Secrets" then
		return Recipes.secretCount(profile.discovered) >= goal.count
	elseif goal.kind == "Zone" then
		return profile.zones[goal.zone] == true
	elseif goal.kind == "Depths" then
		return profile.depths.best >= goal.floor
	elseif goal.kind == "Streak" then
		return profile.daily.streak >= goal.days
	end
	return false
end

-- Badges mérités, dans l'ordre de la config (commande !badges)
function AchievementService.earnedList(profile: DataService.Profile): { string }
	local ids = {}
	for _, badge in Badges.List do
		if AchievementService.earned(profile, badge.goal) then
			table.insert(ids, badge.id)
		end
	end
	return ids
end

local function award(player: Player, profile: DataService.Profile, badge: Badges.Badge)
	if STUDIO then
		print(`[Badges] {player.Name} mérite « {badge.name} »`)
		return
	end
	local ok, given = pcall(BadgeService.AwardBadgeAsync, BadgeService, player.UserId, badge.badgeId)
	if not (ok and given) then
		-- refusé : déjà possédé, ou badge désactivé, ou panne passagère
		local checked, owned = pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, badge.badgeId)
		if not (checked and owned) then
			warn(`[Badges] {badge.id} pas donné à {player.Name} : {if ok then "refusé par Roblox" else given}`)
			local tries = nextTry[player]
			if tries then
				tries[badge.id] = os.clock() + RETRY_DELAY
			end
			return
		end
	end
	profile.badges[badge.id] = true
end

local function check(player: Player)
	local profile, tries = DataService.get(player), nextTry[player]
	if not profile or not tries then
		return
	end
	for _, badge in Badges.List do
		if
			(badge.badgeId ~= 0 or STUDIO)
			and not profile.badges[badge.id]
			and os.clock() >= (tries[badge.id] or 0)
			and AchievementService.earned(profile, badge.goal)
		then
			tries[badge.id] = math.huge
			task.spawn(award, player, profile, badge)
		end
	end
end

function AchievementService:Start()
	local function onPlayer(player: Player)
		nextTry[player] = nextTry[player] or {}
		check(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		nextTry[player] = nil
	end)
	DataService.onDirty(function(player)
		task.defer(check, player)
	end)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return AchievementService
