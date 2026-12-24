--!strict
-- Envoie à chaque joueur la « vue client » de son profil (remote StateUpdated) quand il change.
-- La vue contient seulement ce que l'interface affiche : niveaux, piles, objets, et le livre de recettes
-- limité aux recettes connues et aux recettes cachées DÉJÀ découvertes (les autres ne sont qu'un nombre).
--
-- Les changements d'une même frame sont regroupés : un craft qui retire 3 piles et en ajoute une
-- n'envoie qu'une seule vue.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Resources = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Resources"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local ConsumableService = require(script.Parent:WaitForChild("ConsumableService"))
local DailyRewardService = require(script.Parent:WaitForChild("DailyRewardService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))
local OrderService = require(script.Parent:WaitForChild("OrderService"))
local HintService = require(script.Parent:WaitForChild("HintService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local SecretService = require(script.Parent:WaitForChild("SecretService"))
local ChallengeService = require(script.Parent:WaitForChild("ChallengeService"))
local ReforgeService = require(script.Parent:WaitForChild("ReforgeService"))
local Consumables = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Consumables"))
local Economy = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy"))

local ClientStateService = {}

local remote: RemoteEvent
local pending: { [Player]: boolean } = {}
local scheduled = false

local function displayName(id: string): string
	local resource = Resources[id]
	if resource then
		return resource.name
	end
	local recipe = Recipes.ById[id]
	return if recipe then recipe.name else id
end

-- Récompense quotidienne : état de la série + les 7 récompenses (nom et icône lisibles par l'interface)
local function dailyView(profile: DataService.Profile)
	local rewards = {}
	local status = DailyRewardService.status(profile)
	for day in Economy.DailyRewards do
		-- un jour déjà réclamé garde l'image de ce qui a été reçu
		local claimed = day < status.day or (day == status.day and not status.available)
		local entry: any = if claimed then Economy.DailyRewards[day] else DailyRewardService.rewardFor(profile, day)
		local gear = entry.gear and Recipes.ById[entry.gear]
		local item = entry.item
		local consumable = item and Consumables.ById[item]
		local resource = item and Resources[item]
		table.insert(rewards, {
			day = day,
			coins = entry.coins,
			item = item,
			amount = entry.amount,
			name = if gear
				then gear.name
				elseif consumable then consumable.name
				elseif resource then resource.name
				else nil,
			icon = if gear then CraftService.iconOf(gear.id) elseif item then CraftService.iconOf(item) else nil,
			rarity = if gear then entry.rarity else nil,
			description = if gear then gear.power or gear.description else nil,
		})
	end
	return {
		day = status.day,
		available = status.available,
		streak = status.streak,
		secondsToReset = status.secondsToReset,
		rewards = rewards,
	}
end

-- Indices des parchemins : seulement l'énigme et les ingrédients révélés (nom et icône lisibles)
local function hintsView(profile: DataService.Profile)
	local hints = {}
	for _, hint in HintService.view(profile) do
		local revealed = {}
		for _, ingredient in hint.revealed do
			table.insert(revealed, {
				id = ingredient.id,
				name = displayName(ingredient.id),
				qty = ingredient.qty,
				icon = CraftService.iconOf(ingredient.id),
			})
		end
		table.insert(hints, { riddle = hint.riddle, revealed = revealed, slots = hint.slots })
	end
	return hints
end

-- Journal des essais ratés à l'enclume
local function journalView(profile: DataService.Profile)
	local tries = {}
	for _, try in CraftService.journal(profile) do
		local items = {}
		for id, qty in try.base do
			table.insert(items, { id = id, name = displayName(id), qty = qty, icon = CraftService.iconOf(id) })
		end
		table.sort(items, function(a, b)
			return a.id < b.id
		end)
		table.insert(tries, { items = items, close = try.close })
	end
	return tries
end

local function buildView(profile: DataService.Profile)
	local professions = {}
	for id, progress in profile.professions do
		professions[id] = {
			level = progress.level,
			xp = progress.xp,
			xpToNext = ProgressionService.xpToNext(progress.level),
			title = ProgressionService.getTitle(profile, id),
		}
	end

	local stacks = {}
	for id, qty in profile.stacks do
		local info = CraftService.parseStack(id)
		if info then
			table.insert(stacks, {
				id = id,
				baseId = info.baseId,
				name = CraftService.stackName(id),
				qty = qty,
				variant = info.variant.id,
				luckPerUnit = info.luckPerUnit,
				category = if Resources[info.baseId] then "Resource" else "Intermediate",
				icon = CraftService.iconOf(info.baseId),
				price = ShopService.stackPrice(id), -- prix de vente d'une unité
			})
		end
	end

	local items = {}
	for _, item in profile.items do
		local recipe = Recipes.ById[item.id]
		table.insert(items, {
			uid = item.uid,
			id = item.id,
			name = if recipe then recipe.name else item.id,
			category = if recipe then recipe.category else "Weapon",
			rarity = item.rarity,
			traits = item.traits,
			icon = CraftService.iconOf(item.id),
			price = ShopService.itemPrice(item),
			locked = ShopService.isLocked(profile, item), -- objet équipé : invendable
			slot = EquipmentService.slotOf(item.id), -- Pickaxe, Axe, Weapon (nil : non équipable)
			damage = EquipmentService.damageOf(item),
			equipped = EquipmentService.isEquipped(profile, item),
			power = if recipe then recipe.power else nil,
			salvageable = CraftService.salvageOf(item) ~= nil,
			protected = item.protected == true,
			reforge = ReforgeService.costOf(item),
		})
	end

	local consumables = {}
	for _, consumable in Consumables.List do
		local qty = DataService.getConsumable(profile, consumable.id)
		if qty > 0 then
			table.insert(consumables, {
				id = consumable.id,
				name = consumable.name,
				description = consumable.description,
				qty = qty,
				usable = consumable.usable,
				icon = CraftService.iconOf(consumable.id),
			})
		end
	end

	-- Potion active : le client décompte lui-même les secondes restantes (pas d'horloge serveur à comparer)
	local remaining = ConsumableService.boostRemaining(profile)
	local source = Consumables.ById[profile.luckBoost.source]
	local luckBoost = if remaining > 0
		then {
			bonus = profile.luckBoost.bonus,
			remaining = remaining,
			name = if source then source.name else "Luck Potion",
		}
		else nil

	local entries = {}
	local hiddenTotal, hiddenDiscovered, discoveredCount = 0, 0, 0
	for _, recipe in Recipes.List do
		local discovered = profile.discovered[recipe.id] == true
		if discovered then
			discoveredCount += 1
		end
		if recipe.hidden then
			hiddenTotal += 1
			if discovered then
				hiddenDiscovered += 1
			end
		end
		-- Une recette cachée non découverte ne quitte jamais le serveur
		if not recipe.hidden or discovered then
			local ingredients = {}
			for id, qty in recipe.ingredients do
				table.insert(
					ingredients,
					{ id = id, name = displayName(id), qty = qty, icon = CraftService.iconOf(id) }
				)
			end
			table.sort(ingredients, function(a, b)
				return a.qty > b.qty
			end)
			table.insert(entries, {
				id = recipe.id,
				name = recipe.name,
				category = recipe.category,
				description = recipe.description,
				minLevel = recipe.minLevel,
				hidden = recipe.hidden,
				discovered = discovered,
				ingredients = ingredients,
				icon = CraftService.iconOf(recipe.id),
				power = recipe.power,
				minRarity = recipe.effects and recipe.effects.minRarity,
				best = profile.best[recipe.id], -- maîtrise : meilleure rareté obtenue (index)
			})
		end
	end
	local effects = EquipmentService.effects(profile)

	return {
		coins = profile.coins,
		professions = professions,
		stacks = stacks,
		items = items,
		consumables = consumables,
		luckBoost = luckBoost,
		gearLuck = effects.luckBonus,
		rerollCommon = effects.rerollCommon,
		firstItem = CraftService.isFirstItem(profile),
		secretLuck = DataService.secretBonuses(profile).luck,
		heat = CraftService.heatBonus(profile),
		effects = { swingSpeed = effects.swingSpeed, oreSense = effects.oreSense },
		quest = QuestService.view(profile),
		secrets = SecretService.view(profile),
		settings = table.clone(profile.settings),
		daily = dailyView(profile),
		bag = { used = DataService.bagUsed(profile), size = DataService.bagSize(profile) },
		shop = ShopService.offers(profile),
		equipped = table.clone(profile.equipped), -- emplacement -> uid
		hints = hintsView(profile),
		journal = journalView(profile),
		challenges = ChallengeService.view(profile),
		depths = { best = profile.depths.best, runs = profile.depths.runs },
		zones = table.clone(profile.zones),
		orders = OrderService.view(profile),
		book = {
			entries = entries,
			total = #Recipes.List,
			discoveredCount = discoveredCount,
			hiddenTotal = hiddenTotal,
			hiddenDiscovered = hiddenDiscovered,
		},
	}
end

local function flush()
	scheduled = false
	for player in pending do
		pending[player] = nil
		local profile = DataService.get(player)
		if profile and player.Parent then
			remote:FireClient(player, buildView(profile))
		end
	end
end

function ClientStateService:Init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateUpdated") :: RemoteEvent
	DataService.onDirty(function(player)
		pending[player] = true
		if not scheduled then
			scheduled = true
			task.defer(flush)
		end
	end)
end

-- Profils chargés avant l'abonnement ci-dessus : on leur envoie une première vue.
function ClientStateService:Start()
	for _, player in game:GetService("Players"):GetPlayers() do
		local profile = DataService.get(player)
		if profile then
			DataService.markDirty(profile)
		end
	end
end

return ClientStateService
