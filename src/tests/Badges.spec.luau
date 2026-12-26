--!strict
-- Badges : chaque but est lu dans le profil, ni trop tôt ni trop tard.

local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local AchievementService = require(ServerScriptService:WaitForChild("Services"):WaitForChild("AchievementService"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	-- Ids des badges mérités par un profil, dans l'ordre de la config
	local function earned(changes: { [string]: any }): string
		local profile: any = { best = {}, discovered = {}, zones = {}, depths = { best = 0 }, daily = { streak = 0 } }
		for key, value in changes do
			profile[key] = value
		end
		return table.concat(AchievementService.earnedList(profile), " ")
	end

	local pages: { [string]: boolean } = {}
	for _, recipe in Recipes.Hidden do
		pages[recipe.id] = true
	end

	check(earned({}) == "", "Badges : aucun au départ")
	check(earned({ best = { StonePickaxe = 0 } }) == "FirstForge", "Badges : premier objet, même Commun")
	check(earned({ best = { LuckyPickaxe = 3 } }) == "", "Badges : la pioche offerte n'est pas forgée")
	check(earned({ best = { StonePickaxe = 3 } }) == "FirstForge", "Badges : Épique ne suffit pas pour Legendary")
	check(earned({ best = { IronSword = 4 } }) == "FirstForge Legendary", "Badges : objet Légendaire")
	check(earned({ best = { IronSword = 5 } }) == "FirstForge Mythic Legendary", "Badges : objet Mythique")
	check(earned({ discovered = { DebrisDagger = true } }) == "LostPage", "Badges : première recette cachée")
	check(earned({ discovered = pages }) == "LostPage GreatAnvil", "Badges : toutes les recettes cachées")
	check(earned({ zones = { DeepMine = true } }) == "DeepMine", "Badges : Mine profonde")
	check(earned({ depths = { best = 4 } }) == "", "Badges : étage 4, pas encore")
	check(earned({ depths = { best = 5 } }) == "DepthsFive", "Badges : étage 5")
	check(earned({ daily = { streak = 6 } }) == "", "Badges : 6 jours, pas encore")
	check(earned({ daily = { streak = 7 } }) == "Loyal", "Badges : 7 jours de suite")
end
