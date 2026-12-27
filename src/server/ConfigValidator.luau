--!strict
-- Vérifie la cohérence des configs au démarrage du serveur.
-- Une faute de frappe dans une recette (ingrédient inconnu, doublon...) arrête le serveur avec un message clair,
-- au lieu de produire un bug silencieux en jeu.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Zones = require(Config:WaitForChild("Zones"))
local Economy = require(Config:WaitForChild("Economy"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))
local Consumables = require(Config:WaitForChild("Consumables"))
local Challenges = require(Config:WaitForChild("Challenges"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local Equipment = require(ServerStorage:WaitForChild("Equipment"))
local Quests = require(ServerStorage:WaitForChild("Quests"))
local Depths = require(Config:WaitForChild("Depths"))
local Badges = require(Config:WaitForChild("Badges"))
local LuckyShop = require(Config:WaitForChild("LuckyShop"))
local Monetization = require(Config:WaitForChild("Monetization"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local Secrets = require(Config:WaitForChild("Secrets"))

local MAX_SLOTS = 3

local ConfigValidator = {}

function ConfigValidator.run()
	local errors: { string } = {}
	local function fail(msg: string)
		table.insert(errors, msg)
	end

	-- Raretés : somme des chances de base = 1
	local total = 0
	for i, r in Rarities.List do
		total += r.baseChance
		if r.index ~= i - 1 then
			fail(`Rareté {r.id} : index {r.index} au lieu de {i - 1}`)
		end
	end
	if math.abs(total - 1) > 1e-9 then
		fail(`Somme des chances de base = {total} (attendu 1)`)
	end

	-- Ressources et variantes de nœuds
	for id in Resources do
		if string.find(id, "_", 1, true) then
			fail(`Ressource {id} : "_" est réservé aux variantes (Copper_Pure)`)
		end
	end
	local variantChance = 0
	for _, variant in NodeVariants do
		variantChance += variant.chance
	end
	if variantChance >= 1 then
		fail(`NodeVariants : somme des chances = {variantChance} (doit rester < 1)`)
	end

	-- Recettes
	local signatures: { [string]: string } = {}
	local hiddenCount = 0
	for _, recipe in Recipes.List do
		if Resources[recipe.id] then
			fail(`Recette {recipe.id} : même id qu'une ressource`)
		end
		if string.find(recipe.id, "_", 1, true) then
			fail(`Recette {recipe.id} : "_" est réservé aux variantes (Copper_Pure)`)
		end
		if recipe.hidden then
			hiddenCount += 1
		end
		local slots = 0
		for id, qty in recipe.ingredients do
			slots += 1
			local ingredientRecipe = Recipes.ById[id]
			if not Resources[id] and not ingredientRecipe then
				fail(`Recette {recipe.id} : ingrédient inconnu "{id}"`)
			elseif ingredientRecipe and ingredientRecipe.category ~= "Intermediate" then
				-- L'inventaire empile ressources et intermédiaires ; les objets finis (rareté, traits) sont uniques.
				fail(`Recette {recipe.id} : l'ingrédient {id} doit être une ressource ou un intermédiaire`)
			end
			if qty < 1 or qty % 1 ~= 0 then
				fail(`Recette {recipe.id} : quantité invalide {qty} pour {id}`)
			end
			if id == recipe.id then
				fail(`Recette {recipe.id} : s'utilise elle-même`)
			end
		end
		if slots < 1 or slots > MAX_SLOTS then
			fail(`Recette {recipe.id} : {slots} types d'ingrédients (1 à {MAX_SLOTS})`)
		end
		-- Deux recettes avec la même signature seraient indiscernables à l'établi.
		local sig = Recipes.signature(recipe.ingredients)
		if signatures[sig] then
			fail(`Recettes {signatures[sig]} et {recipe.id} : mêmes ingrédients ({sig})`)
		end
		signatures[sig] = recipe.id
		-- Porteurs de variante : intermédiaire seulement, ingrédients de la recette, eux-mêmes capables de variante
		for _, sourceId in recipe.variantSources or {} do
			local sourceResource, sourceRecipe = Resources[sourceId], Recipes.ById[sourceId]
			if recipe.category ~= "Intermediate" then
				fail(`Recette {recipe.id} : variantSources réservé aux intermédiaires`)
			elseif not recipe.ingredients[sourceId] then
				fail(`Recette {recipe.id} : porteur {sourceId} absent des ingrédients`)
			elseif
				not (sourceResource and sourceResource.harvestXp > 0)
				and not (sourceRecipe and sourceRecipe.variantSources)
			then
				fail(`Recette {recipe.id} : le porteur {sourceId} ne peut pas avoir de variante`)
			end
		end
		local minRarity = recipe.effects and recipe.effects.minRarity
		if minRarity and not Rarities.ById[minRarity] then
			fail(`Recette {recipe.id} : rareté minimale inconnue "{minRarity}"`)
		end
	end

	-- Pas de cycle entre recettes (A utilise B qui utilise A)
	local state: { [string]: string } = {}
	local function visit(id: string, path: string)
		if state[id] == "done" or not Recipes.ById[id] then
			return
		end
		if state[id] == "visiting" then
			fail(`Cycle de recettes : {path}`)
			return
		end
		state[id] = "visiting"
		for ingredientId in Recipes.ById[id].ingredients do
			visit(ingredientId, `{path} -> {ingredientId}`)
		end
		state[id] = "done"
	end
	for _, recipe in Recipes.List do
		visit(recipe.id, recipe.id)
	end

	-- Quêtes : chaque id cité existe, et une quête « Talk » a un dialogue
	local function known(id: string): boolean
		return Resources[id] ~= nil or Recipes.ById[id] ~= nil
	end
	local questIds: { [string]: boolean } = {}
	for index, quest in Quests.List do
		local goal: any = quest.goal
		if questIds[quest.id] then
			fail(`Quête {quest.id} : id en double`)
		end
		questIds[quest.id] = true
		if not Quests.Chapters[quest.chapter] then
			fail(`Quête {quest.id} : chapitre {quest.chapter} inconnu`)
		end
		if (goal.kind == "Gather" or goal.kind == "Forge") and not known(goal.id) then
			fail(`Quête {quest.id} : objet inconnu "{goal.id}"`)
		end
		local recipe = if goal.kind == "Forge" then Recipes.ById[goal.id] else nil
		if recipe and recipe.hidden then
			fail(`Quête {quest.id} : révèle la recette cachée {goal.id}`)
		end
		if goal.kind == "Talk" and not quest.talk then
			fail(`Quête {quest.id} (n° {index}) : dialogue manquant`)
		end
		for id in quest.gift or {} do
			if not known(id) then
				fail(`Quête {quest.id} : cadeau inconnu "{id}"`)
			end
		end
		for id in quest.consumables or {} do
			if not Consumables.ById[id] then
				fail(`Quête {quest.id} : consommable inconnu "{id}"`)
			end
		end
	end
	for _, milestone in Secrets.Milestones do
		if milestone.count > #Recipes.Hidden then
			fail(`Secrets : palier {milestone.count} impossible, {#Recipes.Hidden} recettes cachées`)
		end
	end

	-- Références vers des objets
	for _, zone in Zones do
		if zone.requiredTool and not Recipes.ById[zone.requiredTool] then
			fail(`Zone {zone.id} : outil requis inconnu "{zone.requiredTool}"`)
		end
	end
	-- Équipement : chaque outil et arme a un emplacement et des dégâts, et seulement eux
	local validSlots = {}
	for _, slot in Equipment.Slots do
		validSlots[slot] = true
	end
	for itemId, def in Equipment.ById do
		local recipe = Recipes.ById[itemId]
		if not recipe or recipe.category == "Intermediate" then
			fail(`Equipment : "{itemId}" n'est pas un objet équipable`)
		end
		if not validSlots[def.slot] or (def.damage <= 0 and def.slot ~= "Trinket") then
			fail(`Equipment : {itemId} : emplacement ou dégâts invalides`)
		end
	end
	for _, recipe in Recipes.List do
		if (recipe.category == "Tool" or recipe.category == "Weapon") and not Equipment.ById[recipe.id] then
			fail(`Equipment : {recipe.id} ({recipe.category}) n'a ni emplacement ni dégâts`)
		end
	end
	if not Rarities.ById[Economy.Craft.FirstItemRarity] then
		fail(`Economy.Craft.FirstItemRarity : rareté inconnue "{Economy.Craft.FirstItemRarity}"`)
	end
	for key, product in Monetization.Products :: { [string]: Monetization.Product } do
		local potion = product.consumable and Consumables.ById[product.consumable]
		if product.consumable and not potion then
			fail(`Monetization {key} : consommable inconnu "{product.consumable}"`)
		end
		if (product.serverLuck or (potion and potion.kind == "LuckPotion")) and not product.random then
			fail(`Monetization {key} : agit sur un tirage, donc random = true`)
		end
	end
	for _, entry in LuckyShop.List do
		local item = (Monetization :: any)[entry.kind][entry.key]
		if not item then
			fail(`LuckyShop : {entry.kind}.{entry.key} n'existe pas dans Monetization`)
		elseif item.random and (entry.proof ~= "Odds" or not entry.wide) then
			fail(`LuckyShop {entry.key} : un article lié au hasard doit afficher ses chances`)
		end
		if not (UiIcons :: any)[entry.icon] then
			fail(`LuckyShop {entry.key} : icône inconnue`)
		end
	end
	local badgeIds: { [string]: boolean } = {}
	for _, badge in Badges.List do
		local goal = badge.goal
		if badgeIds[badge.id] then
			fail(`Badges : id en double "{badge.id}"`)
		end
		badgeIds[badge.id] = true
		if goal.kind == "Rarity" and not Rarities.ById[goal.rarity] then
			fail(`Badges {badge.id} : rareté inconnue "{goal.rarity}"`)
		elseif goal.kind == "Zone" and not Zones[goal.zone] then
			fail(`Badges {badge.id} : zone inconnue "{goal.zone}"`)
		elseif goal.kind == "Secrets" and goal.count > #Recipes.Hidden then
			fail(`Badges {badge.id} : plus de recettes que le jeu n'en cache`)
		elseif goal.kind == "Streak" and goal.days > #Economy.DailyRewards then
			fail(`Badges {badge.id} : la série de cadeaux s'arrête avant`)
		end
	end
	if Economy.Friends.XpPerFriend <= 0 or Economy.Friends.MaxFriends < 1 then
		fail("Economy.Friends : bonus et nombre d'amis doivent être positifs")
	end
	if Economy.Harvest.BareHandsDamage <= 0 then
		fail("Economy.Harvest.BareHandsDamage doit être positif")
	end
	for id, resource in Resources do
		if resource.harvestXp > 0 and not (resource.hp and resource.hp > 0) then
			fail(`Ressource {id} : récoltable sur un nœud mais sans PV (hp)`)
		end
	end

	-- Consommables et récompenses quotidiennes
	for _, consumable in Consumables.List do
		if Resources[consumable.id] or Recipes.ById[consumable.id] then
			fail(`Consommable {consumable.id} : même id qu'une ressource ou une recette`)
		end
		if consumable.kind == "LuckPotion" and not (consumable.luckBonus and consumable.durationSeconds) then
			fail(`Consommable {consumable.id} : luckBonus et durationSeconds obligatoires pour une potion`)
		end
	end
	for day, reward in Economy.DailyRewards do
		local item = (reward :: any).item
		if item and not Consumables.ById[item] and not Resources[item] then
			fail(`Economy.DailyRewards jour {day} : objet inconnu "{item}"`)
		end
		local gear = (reward :: any).gear
		if gear and not (Equipment.ById[gear] and Rarities.ById[(reward :: any).rarity]) then
			fail(`Economy.DailyRewards jour {day} : équipement ou rareté inconnus "{gear}"`)
		end
	end

	-- Défis du jour : cible connue, et toujours au moins un défi faisable au niveau 1 dans chaque groupe
	local startable: { [string]: boolean } = {}
	for _, challenge in Challenges.List do
		if challenge.target and not Resources[challenge.target] then
			fail(`Challenges : {challenge.id} : ressource inconnue "{challenge.target}"`)
		end
		if challenge.minMiner <= 1 then
			startable[challenge.group] = true
		end
	end
	for _, group in Challenges.Groups do
		if not startable[group] then
			fail(`Challenges : aucun défi de niveau 1 dans le groupe {group}`)
		end
	end
	if not Consumables.ById[Challenges.ChestPotion] then
		fail(`Challenges : potion du coffre inconnue "{Challenges.ChestPotion}"`)
	end

	-- Profondeurs : lanterne forgeable, minerais récoltables, étages dans l'ordre
	local lantern = Recipes.ById[Depths.LanternId]
	if not lantern or lantern.hidden then
		fail(`Depths.LanternId : "{Depths.LanternId}" doit être une recette connue`)
	end
	local function harvestable(id: string)
		local resource = Resources[id]
		if not resource or not resource.hp then
			fail(`Depths : "{id}" n'est pas une ressource récoltable`)
		end
	end
	harvestable(Depths.FillerOre)
	for _, step in Depths.Ores do
		for _, ore in step.list do
			harvestable(ore.id)
		end
	end
	for name, steps in { Themes = Depths.Themes, Ores = Depths.Ores, Attacks = Depths.Attacks } :: { [string]: any } do
		if steps[1].fromFloor ~= 1 then
			fail(`Depths.{name} : la première ligne doit commencer à l'étage 1`)
		end
		for i = 2, #steps do
			if steps[i].fromFloor < steps[i - 1].fromFloor then
				fail(`Depths.{name} : lignes à ranger par étage croissant`)
			end
		end
	end
	if not Consumables.ById[Depths.Flask.Id] then
		fail(`Depths.Flask.Id : consommable inconnu "{Depths.Flask.Id}"`)
	end
	for variant in NodeVariants do
		if not Depths.LanternOil[variant] then
			fail(`Depths.LanternOil : variante {variant} absente`)
		end
	end

	if #errors > 0 then
		error(`[ConfigValidator] {#errors} erreur(s) :\n  ` .. table.concat(errors, "\n  "))
	end
	print(`[ConfigValidator] OK : {#Recipes.List} recettes ({hiddenCount} cachées), {#Rarities.List} raretés`)
end

return ConfigValidator
