--!strict
-- Établi côté serveur. Le client envoie seulement les ingrédients posés : { [id] = quantité }, 3 types maximum.
-- Le serveur vérifie tout (distance, délai, format, possession, niveau), cherche la recette,
-- tire la rareté et les traits, et donne l'objet. Le client ne reçoit que le résultat.
-- Annonces à tout le serveur : première découverte d'une recette cachée, objets Légendaires et Mythiques.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Economy = require(Config:WaitForChild("Economy"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local TraitRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TraitRoll"))
local StackId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StackId"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local Icons = require(ServerStorage:WaitForChild("Icons"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))
local ConsumableService = require(script.Parent:WaitForChild("ConsumableService"))

local DISCOVERY_COLOR = Color3.fromHex("#ffbf1f")
local WORKBENCH_TAG = "Workbench"
local MAX_DISTANCE = 14 -- studs entre le joueur et l'établi
local COOLDOWN = 0.5 -- secondes entre deux crafts
local MAX_SLOTS = 3
local MAX_QTY = 99 -- par emplacement

export type CraftResult = {
	status: "Crafted" | "Failed" | "LevelTooLow" | "MissingIngredients" | "TooFar" | "TooFast" | "Invalid",
	itemId: string?,
	itemName: string?,
	category: string?,
	icon: string?,
	rarity: string?,
	traits: { string }?,
	uid: string?,
	xp: number?,
	firstDiscovery: boolean?,
	requiredLevel: number?,
	refunded: { [string]: number }?,
	debris: number?,
	luck: number?, -- multiplicateur de chance utilisé pour le tirage
	close: boolean?, -- échec : « tu es proche » d'une recette cachée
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

-- Nombre d'unités « porteuses » contenues dans une pile : 1 pour une ressource, et pour un intermédiaire
-- la somme de ses porteurs (Lingot de cuivre = 3 cuivres, Acier léger = 3 fers + 3 cuivres = 6).
-- Un intermédiaire Pur vaut ainsi le bonus de toutes les ressources Pures qu'il contient.
local sourceUnitsCache: { [string]: number } = {}
local function sourceUnits(id: string): number
	local cached = sourceUnitsCache[id]
	if cached then
		return cached
	end
	local total = 0
	if Resources[id] then
		total = 1
	else
		local recipe = Recipes.ById[id]
		for _, sourceId in recipe.variantSources or {} do
			total += recipe.ingredients[sourceId] * sourceUnits(sourceId)
		end
	end
	sourceUnitsCache[id] = total
	return total
end

type StackInfo = {
	baseId: string, -- « Copper » pour « Copper_Pure », « CopperIngot » pour « CopperIngot_Ancient »
	variant: NodeVariants.VariantDef,
	luckPerUnit: number, -- bonus de chance apporté par une unité posée à l'établi
}

-- Décompose un id de pile (ressource ou intermédiaire, avec ou sans variante). nil si invalide.
function CraftService.parseStack(id: string): StackInfo?
	local resource, resourceVariant = StackId.parseResource(id)
	if resource and resourceVariant then
		return { baseId = resource.id, variant = resourceVariant, luckPerUnit = resourceVariant.luckBonus }
	end
	local baseId, variantId = StackId.split(id)
	local recipe, variant = Recipes.ById[baseId], NodeVariants[variantId]
	if not recipe or not variant or id ~= StackId.make(baseId, variantId) then
		return nil
	end
	if variant.id ~= "Normal" and not recipe.variantSources then
		return nil -- seuls les intermédiaires avec porteurs ont des variantes
	end
	return { baseId = baseId, variant = variant, luckPerUnit = variant.luckBonus * sourceUnits(baseId) }
end

-- Icône d'un objet ou d'une ressource (ServerStorage/Icons), nil si pas encore importée.
function CraftService.iconOf(baseId: string): string?
	local icon = Icons[baseId]
	return if icon and icon ~= "" then icon else nil
end

-- Nom affiché d'une pile : « Pure Copper », « Ancient Copper Ingot ».
function CraftService.stackName(id: string): string
	local info = CraftService.parseStack(id)
	if not info then
		return id
	end
	local resource = Resources[info.baseId]
	local name = if resource then resource.name else Recipes.ById[info.baseId].name
	return if info.variant.name == "" then name else `{info.variant.name} {name}`
end

type Ingredients = {
	stacks: { [string]: StackInfo }, -- piles posées, par id
	quantities: { [string]: number }, -- ce qui sera retiré de l'inventaire (« Copper_Pure = 2, Copper = 1 »)
	base: { [string]: number }, -- variantes ramenées à leur type (« Copper = 3 ») : sert à trouver la recette
	luckBonus: number, -- somme des bonus des piles Pures / Anciennes, par unité
}

-- Variante héritée par un intermédiaire : le rang le plus bas parmi les piles de ses porteurs.
-- Copper_Pure ×3 → Lingot Pur ; Copper_Pure ×2 + Copper ×1 → Lingot normal.
local function inheritedVariant(recipe: Recipes.Recipe, ingredients: Ingredients): NodeVariants.VariantDef
	local sources = recipe.variantSources
	if not sources then
		return NodeVariants.Normal
	end
	local result = NodeVariants.Ancient
	for _, sourceId in sources do
		for _, info in ingredients.stacks do
			if info.baseId == sourceId and info.variant.rank < result.rank then
				result = info.variant
			end
		end
	end
	return result
end

-- Ne jamais faire confiance au client : on reconstruit une table propre à partir de ce qu'il envoie.
-- Une pile Pure ou Ancienne compte comme sa version normale : Copper_Pure ×1 + Copper ×2 = Copper ×3.
local function parseIngredients(payload: unknown): Ingredients?
	if typeof(payload) ~= "table" then
		return nil
	end
	local stacks: { [string]: StackInfo } = {}
	local quantities: { [string]: number } = {}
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
		local info = CraftService.parseStack(id)
		if not info then
			return nil
		end
		stacks[id] = info
		quantities[id] = qty
		base[info.baseId] = (base[info.baseId] or 0) + qty
		luckBonus += qty * info.luckPerUnit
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
	return { stacks = stacks, quantities = quantities, base = base, luckBonus = luckBonus }
end

-- « Tu es proche » : la combinaison contient-elle une bonne part (type ET quantité) des ingrédients
-- d'une recette cachée que le joueur n'a pas encore découverte ? Seul un booléen part au client.
local function isClose(profile: DataService.Profile, base: { [string]: number }): boolean
	for _, recipe in Recipes.List do
		if recipe.hidden and not profile.discovered[recipe.id] then
			local slots, correct = 0, 0
			for id, qty in recipe.ingredients do
				slots += 1
				if base[id] == qty then
					correct += 1
				end
			end
			if correct / slots >= Economy.Craft.CloseHintThreshold then
				return true
			end
		end
	end
	return false
end

-- Combinaison inconnue : tout est consommé, la moitié est rendue, plus 1 Débris par emplacement utilisé.
local function failCraft(player: Player, profile: DataService.Profile, ingredients: Ingredients): CraftResult
	DataService.removeStacks(profile, ingredients.quantities)
	local refunded: { [string]: number } = {}
	for id, qty in ingredients.quantities do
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
	local failedXp = ProgressionService.grantXp(player, profile, "Blacksmith", Economy.Craft.FailedXp)
	local close = isClose(profile, ingredients.base)
	print(
		`[Craft] {player.Name} : combinaison inconnue, +{debris} Débris, +{failedXp} XP{if close
			then " — l'établi brille : tu es proche !"
			else ""}`
	)
	return { status = "Failed", refunded = refunded, debris = debris, xp = failedXp, close = close }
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
	if not DataService.hasStacks(profile, ingredients.quantities) then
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

	DataService.removeStacks(profile, ingredients.quantities)

	local baseXp = 0
	for id, qty in ingredients.base do
		baseXp += qty * rawXp(id)
	end

	local result: CraftResult = {
		status = "Crafted",
		itemId = recipe.id,
		itemName = recipe.name,
		category = recipe.category,
		icon = CraftService.iconOf(recipe.id),
	}
	local xp: number
	if recipe.category == "Intermediate" then
		-- Intermédiaire : pas de rareté, s'empile, moitié de l'XP, hérite de la variante de ses porteurs
		local stackId = StackId.make(recipe.id, inheritedVariant(recipe, ingredients).id)
		DataService.addStack(profile, stackId, 1)
		result.itemId = stackId
		result.itemName = CraftService.stackName(stackId)
		xp = baseXp * Economy.Craft.IntermediateXpFactor
	else
		-- Bonus additifs : ressources Pures / Anciennes + potion de chance active + bijou (plafond appliqué par RarityRoll)
		local bonus = ingredients.luckBonus
			+ ConsumableService.luckBonus(profile)
			+ EquipmentService.effects(profile).luckBonus -- Talisman
		local rarity = RarityRoll.roll(level, bonus, nextNumber)
		result.luck = RarityRoll.luck(level, bonus)
		local minRarityId = recipe.effects and recipe.effects.minRarity
		local minRarity = minRarityId and Rarities.ById[minRarityId]
		if minRarity and rarity.index < minRarity.index then
			rarity = minRarity
		end
		-- Nombre de traits : imposé par la recette, sinon celui de la rareté (avec un minimum éventuel)
		local effects = recipe.effects
		local traitCount = if effects and effects.fixedTraits
			then effects.fixedTraits
			else math.max(rarity.traitCount, effects and effects.minTraits or 0)
		local traits = TraitRoll.roll(traitCount, recipe.category, nextNumber)

		local item = DataService.addItem(profile, recipe.id, rarity.id, traits)
		result.rarity = rarity.id
		result.traits = traits
		result.uid = item.uid
		xp = baseXp * rarity.craftXpMult

		if rarity.announce then
			AnnounceService.announce(
				`{player.DisplayName} forged a <font color="#{rarity.color:ToHex()}">{string.upper(rarity.name)}</font> {recipe.name}!`,
				rarity.color
			)
		end
	end

	-- Première fois que le joueur réussit cette recette : elle compte dans « Discovered x / 30 » du livre.
	-- Pour une recette cachée, c'est une découverte : bonus d'XP et annonce à tout le serveur.
	if not profile.discovered[recipe.id] then
		profile.discovered[recipe.id] = true
		DataService.markDirty(profile)
		if recipe.hidden then
			result.firstDiscovery = true
			xp += Economy.Craft.DiscoveryXpBase + Economy.Craft.DiscoveryXpPerLevel * recipe.minLevel
			AnnounceService.announce(
				`{player.DisplayName} discovered the <font color="#{DISCOVERY_COLOR:ToHex()}">{recipe.name}</font>!`,
				DISCOVERY_COLOR
			)
		end
	end

	xp = ProgressionService.grantXp(player, profile, "Blacksmith", xp)
	result.xp = xp
	print(
		`[Craft] {player.Name} forge {result.itemName}{if result.rarity
			then ` ({result.rarity}, chance {string.format("%.2f", result.luck or 1)}, traits : {if result.traits
					and #result.traits > 0
				then table.concat(result.traits, ", ")
				else "aucun"})`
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

-- Prompt « Use Anvil » sur chaque établi : le client l'écoute pour ouvrir l'interface de l'établi.
local function setupWorkbench(bench: Instance)
	local anchor = if bench:IsA("BasePart")
		then bench
		elseif bench:IsA("Model") then bench.PrimaryPart or bench:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if not anchor then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "AnvilPrompt"
	prompt.ActionText = "Use Anvil"
	prompt.ObjectText = "Lucky Anvil"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = MAX_DISTANCE - 4
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = anchor
end

function CraftService:Start()
	CollectionService:GetInstanceAddedSignal(WORKBENCH_TAG):Connect(setupWorkbench)
	for _, bench in CollectionService:GetTagged(WORKBENCH_TAG) do
		setupWorkbench(bench)
	end
end

return CraftService
