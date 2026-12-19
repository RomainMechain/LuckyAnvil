--!strict
-- Établi côté serveur. Le client envoie seulement les ingrédients posés : { [id] = quantité }, 3 types maximum.
-- Le serveur vérifie tout (distance, délai, format, possession, niveau), cherche la recette,
-- tire la rareté et donne l'objet. Le client ne reçoit que le résultat.
-- Version minimale : pas encore de traits, d'annonce serveur ni de « tu es proche ».

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Economy = require(Config:WaitForChild("Economy"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local ResourceId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ResourceId"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local WORKBENCH_TAG = "Workbench"
local MAX_DISTANCE = 14 -- studs entre le joueur et l'établi
local COOLDOWN = 0.5 -- secondes entre deux crafts
local MAX_SLOTS = 3
local MAX_QTY = 99 -- par emplacement

export type CraftResult = {
	status: "Crafted" | "Failed" | "LevelTooLow" | "MissingIngredients" | "TooFar" | "TooFast" | "Invalid",
	itemId: string?,
	itemName: string?,
	rarity: string?,
	uid: string?,
	xp: number?,
	firstDiscovery: boolean?,
	requiredLevel: number?,
	refunded: { [string]: number }?,
	debris: number?,
	luck: number?, -- multiplicateur de chance utilisé pour le tirage
}

local CraftService = {}

local rng = Random.new()
local function nextNumber(): number
	return rng:NextNumber()
end

local lastCraft: { [Player]: number } = {}

-- XP « brute » d'un ingrédient : XP de récolte d'une ressource, ou somme (récursive) de ses ingrédients.
-- Ex. Épée en cuivre = 6 cuivres + 5 bois = 73.
local rawXpCache: { [string]: number } = {}
local function rawXp(id: string): number
	local cached = rawXpCache[id]
	if cached then
		return cached
	end
	local total = 0
	local resource = Resources[id]
	if resource then
		total = resource.harvestXp
	else
		for ingredientId, qty in Recipes.ById[id].ingredients do
			total += qty * rawXp(ingredientId)
		end
	end
	rawXpCache[id] = total
	return total
end

local function nearWorkbench(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, bench in CollectionService:GetTagged(WORKBENCH_TAG) do
		local position = if bench:IsA("BasePart")
			then bench.Position
			elseif bench:IsA("Model") then bench:GetPivot().Position
			else nil
		if position and (position - root.Position).Magnitude <= MAX_DISTANCE then
			return true
		end
	end
	return false
end

type Ingredients = {
	stacks: { [string]: number }, -- ce qui sera retiré de l'inventaire (« Copper_Pure = 2, Copper = 1 »)
	base: { [string]: number }, -- variantes ramenées à leur ressource (« Copper = 3 ») : sert à trouver la recette
	luckBonus: number, -- somme des bonus des ressources Pures / Anciennes, par unité
}

-- Ne jamais faire confiance au client : on reconstruit une table propre à partir de ce qu'il envoie.
-- Une ressource Pure ou Ancienne compte comme sa version normale : Copper_Pure ×1 + Copper ×2 = Copper ×3.
local function parseIngredients(payload: unknown): Ingredients?
	if typeof(payload) ~= "table" then
		return nil
	end
	local stacks: { [string]: number } = {}
	local base: { [string]: number } = {}
	local luckBonus = 0
	for id, qty in payload :: { [unknown]: unknown } do
		if typeof(id) ~= "string" or typeof(qty) ~= "number" then
			return nil
		end
		-- Entier entre 1 et MAX_QTY (rejette aussi NaN et l'infini)
		if not (qty >= 1 and qty <= MAX_QTY and qty % 1 == 0) then
			return nil
		end
		local baseId: string
		local resource, variant = ResourceId.parse(id)
		if resource and variant then
			baseId = resource.id
			luckBonus += qty * variant.luckBonus
		elseif Recipes.ById[id] then
			baseId = id
		else
			return nil
		end
		stacks[id] = qty
		base[baseId] = (base[baseId] or 0) + qty
	end
	-- Les emplacements se comptent sur les types de base
	local slots = 0
	for _, qty in base do
		slots += 1
		if qty > MAX_QTY then
			return nil
		end
	end
	if slots < 1 or slots > MAX_SLOTS then
		return nil
	end
	return { stacks = stacks, base = base, luckBonus = luckBonus }
end

-- Combinaison inconnue : tout est consommé, la moitié est rendue, plus 1 Débris par emplacement utilisé.
local function failCraft(player: Player, profile: DataService.Profile, ingredients: Ingredients): CraftResult
	DataService.removeStacks(profile, ingredients.stacks)
	local refunded: { [string]: number } = {}
	for id, qty in ingredients.stacks do
		local back = math.floor(qty * Economy.Craft.FailedRefundFraction)
		if back > 0 then
			DataService.addStack(profile, id, back)
			refunded[id] = back
		end
	end
	local debris = 0
	for _ in ingredients.base do
		debris += Economy.Craft.FailedDebrisPerIngredient
	end
	DataService.addStack(profile, "Debris", debris)
	ProgressionService.addXp(player, profile, "Blacksmith", Economy.Craft.FailedXp)
	print(`[Craft] {player.Name} : combinaison inconnue, +{debris} Débris, +{Economy.Craft.FailedXp} XP`)
	return { status = "Failed", refunded = refunded, debris = debris, xp = Economy.Craft.FailedXp }
end

function CraftService.craft(player: Player, payload: unknown): CraftResult
	local profile = DataService.get(player)
	if not profile then
		return { status = "Invalid" }
	end

	local now = os.clock()
	if lastCraft[player] and now - lastCraft[player] < COOLDOWN then
		return { status = "TooFast" }
	end
	lastCraft[player] = now

	if not nearWorkbench(player) then
		return { status = "TooFar" }
	end

	local ingredients = parseIngredients(payload)
	if not ingredients then
		return { status = "Invalid" }
	end
	if not DataService.hasStacks(profile, ingredients.stacks) then
		return { status = "MissingIngredients" }
	end

	local recipe = Recipes.BySignature[Recipes.signature(ingredients.base)]
	if not recipe then
		return failCraft(player, profile, ingredients)
	end

	local level = ProgressionService.getLevel(profile, "Blacksmith")
	if level < recipe.minLevel then
		-- Rien n'est consommé. Le nom n'est pas envoyé, pour ne pas révéler une recette cachée.
		return { status = "LevelTooLow", requiredLevel = recipe.minLevel }
	end

	DataService.removeStacks(profile, ingredients.stacks)

	local baseXp = 0
	for id, qty in ingredients.base do
		baseXp += qty * rawXp(id)
	end

	local result: CraftResult = { status = "Crafted", itemId = recipe.id, itemName = recipe.name }
	local xp: number
	if recipe.category == "Intermediate" then
		-- Intermédiaire : pas de rareté, s'empile, moitié de l'XP
		DataService.addStack(profile, recipe.id, 1)
		xp = baseXp * Economy.Craft.IntermediateXpFactor
	else
		local rarity = RarityRoll.roll(level, ingredients.luckBonus, nextNumber)
		result.luck = RarityRoll.luck(level, ingredients.luckBonus)
		local minRarityId = recipe.effects and recipe.effects.minRarity
		local minRarity = minRarityId and Rarities.ById[minRarityId]
		if minRarity and rarity.index < minRarity.index then
			rarity = minRarity
		end
		local item = DataService.addItem(profile, recipe.id, rarity.id)
		result.rarity = rarity.id
		result.uid = item.uid
		xp = baseXp * rarity.craftXpMult
	end

	-- Première découverte d'une recette cachée
	if recipe.hidden and not profile.discovered[recipe.id] then
		profile.discovered[recipe.id] = true
		result.firstDiscovery = true
		xp += Economy.Craft.DiscoveryXpBase + Economy.Craft.DiscoveryXpPerLevel * recipe.minLevel
	end

	ProgressionService.addXp(player, profile, "Blacksmith", xp)
	result.xp = xp
	print(
		`[Craft] {player.Name} forge {recipe.name}{if result.rarity
			then ` ({result.rarity}, chance {string.format("%.2f", result.luck or 1)})`
			else ""}, +{xp} XP Forgeron{if result.firstDiscovery then " — PREMIÈRE DÉCOUVERTE !" else ""}`
	)
	return result
end

function CraftService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Craft") :: RemoteFunction
	remote.OnServerInvoke = function(player: Player, payload: unknown)
		return CraftService.craft(player, payload)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastCraft[player] = nil
	end)
end

return CraftService
