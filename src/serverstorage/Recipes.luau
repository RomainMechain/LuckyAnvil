--!strict
-- TOUTES les recettes de la V1 (docs/02_recettes_v1.md).
-- Ce module vit dans ServerStorage : le client ne peut pas le lire. Ne JAMAIS le déplacer dans ReplicatedStorage,
-- ni l'envoyer tel quel au client : seules les recettes connues ou découvertes par le joueur lui sont transmises.
--
-- Une recette = un objet produit. L'id de la recette est aussi l'id de l'objet obtenu.
-- `ingredients` associe un id (ressource de Config/Resources ou objet produit par une autre recette) à une quantité.
-- Règle de l'établi : types ET quantités exacts, ordre indifférent, 3 types maximum.

export type Category = "Intermediate" | "Tool" | "Weapon" | "Trinket"

-- Effets particuliers (surtout pour les recettes cachées). Lus par les services concernés.
export type Effects = {
	minRarity: string?, -- rareté minimale garantie (id de Config/Rarities)
	minTraits: number?, -- nombre minimal de traits
	fixedTraits: number?, -- nombre de traits imposé, quelle que soit la rareté
	blacksmithXpBonus: number?, -- +10 % = 0.10, quand l'objet est équipé
	luckBonus: number?, -- ajouté au multiplicateur de chance quand l'objet est porté
	pureNodeChanceMult: number?,
	ancientNodeChanceMult: number?,
	glow: boolean?,
}

export type Recipe = {
	id: string,
	name: string, -- texte affiché (anglais)
	category: Category,
	ingredients: { [string]: number },
	-- Intermédiaires : ingrédients qui transmettent leur variante (Pur, Ancien). L'intermédiaire prend le rang le plus
	-- bas de ses porteurs : un lingot n'est Pur que si tous ses cuivres sont Purs (ou mieux). Le bois de combustion
	-- ne compte pas.
	variantSources: { string }?,
	minLevel: number, -- niveau de Forgeron minimum
	hidden: boolean,
	description: string,
	hint: string?, -- indice (PNJ, parchemin) pour les recettes cachées
	model: string?, -- nom du modèle dans assets/modeles/
	modelColor: string?, -- recoloration (le Lingot est un seul modèle)
	effects: Effects?,
}

local Recipes: { Recipe } = {
	-- ===== Recettes connues (20) =====
	-- Intermédiaires : pas de rareté ni de traits
	{
		id = "WoodenHandle",
		name = "Wooden Handle",
		category = "Intermediate",
		ingredients = { Wood = 3 },
		variantSources = { "Wood" },
		minLevel = 1,
		hidden = false,
		description = "The base of almost every weapon and tool.",
		model = "MancheEnBois",
	},
	{
		id = "CopperIngot",
		name = "Copper Ingot",
		category = "Intermediate",
		ingredients = { Copper = 3, Wood = 1 },
		variantSources = { "Copper" },
		minLevel = 1,
		hidden = false,
		description = "Your first metal.",
		model = "Lingot",
		modelColor = "Copper",
	},
	{
		id = "IronIngot",
		name = "Iron Ingot",
		category = "Intermediate",
		ingredients = { Iron = 3, Wood = 1 },
		variantSources = { "Iron" },
		minLevel = 8,
		hidden = false,
		description = "The metal of the Deep Mine.",
		model = "Lingot",
		modelColor = "Iron",
	},
	{
		id = "SilverIngot",
		name = "Silver Ingot",
		category = "Intermediate",
		ingredients = { Silver = 3, Wood = 1 },
		variantSources = { "Silver" },
		minLevel = 15,
		hidden = false,
		description = "A precious metal.",
		model = "Lingot",
		modelColor = "Silver",
	},
	{
		id = "CutQuartz",
		name = "Cut Quartz",
		category = "Intermediate",
		ingredients = { Quartz = 2, Stone = 1 },
		variantSources = { "Quartz" },
		minLevel = 12,
		hidden = false,
		description = "They say it is used in secret recipes...",
		model = "QuartzTaille",
	},
	-- Outils
	{
		id = "StonePickaxe",
		name = "Stone Pickaxe",
		category = "Tool",
		ingredients = { Stone = 3, WoodenHandle = 1 },
		minLevel = 1,
		hidden = false,
		description = "Basic mining.",
		model = "PiocheEnPierre",
	},
	{
		id = "CopperPickaxe",
		name = "Copper Pickaxe",
		category = "Tool",
		ingredients = { CopperIngot = 3, WoodenHandle = 1 },
		minLevel = 3,
		hidden = false,
		description = "Opens the Deep Mine (with Miner level 10).",
		model = "PiocheEnCuivre",
	},
	{
		id = "CopperAxe",
		name = "Copper Axe",
		category = "Tool",
		ingredients = { CopperIngot = 2, WoodenHandle = 1, Stone = 1 },
		minLevel = 3,
		hidden = false,
		description = "Chops wood faster.",
		model = "HacheEnCuivre",
	},
	{
		id = "IronPickaxe",
		name = "Iron Pickaxe",
		category = "Tool",
		ingredients = { IronIngot = 3, WoodenHandle = 1 },
		minLevel = 10,
		hidden = false,
		description = "Fast mining, better chance of Pure nodes.",
		model = "PiocheEnFer",
	},
	{
		id = "SilverPickaxe",
		name = "Silver Pickaxe",
		category = "Tool",
		ingredients = { SilverIngot = 3, WoodenHandle = 1 },
		minLevel = 18,
		hidden = false,
		description = "The best known pickaxe.",
		model = "PiocheEnArgent",
	},
	-- Armes
	{
		id = "WoodenSword",
		name = "Wooden Sword",
		category = "Weapon",
		ingredients = { Wood = 2, WoodenHandle = 1 },
		minLevel = 1,
		hidden = false,
		description = "Your first weapon.",
		model = "EpeeEnBois",
	},
	{
		id = "StoneMace",
		name = "Stone Mace",
		category = "Weapon",
		ingredients = { Stone = 4, WoodenHandle = 1 },
		minLevel = 2,
		hidden = false,
		description = "Slow but powerful.",
		model = "MasseEnPierre",
	},
	{
		id = "CopperDagger",
		name = "Copper Dagger",
		category = "Weapon",
		ingredients = { CopperIngot = 1, WoodenHandle = 1 },
		minLevel = 2,
		hidden = false,
		description = "Fast attacks.",
		model = "DagueEnCuivre",
	},
	{
		id = "CopperSword",
		name = "Copper Sword",
		category = "Weapon",
		ingredients = { CopperIngot = 2, WoodenHandle = 1 },
		minLevel = 4,
		hidden = false,
		description = "A balanced weapon.",
		model = "EpeeEnCuivre",
	},
	{
		id = "WoodenShield",
		name = "Wooden Shield",
		category = "Weapon",
		ingredients = { Wood = 5, CopperIngot = 1 },
		minLevel = 4,
		hidden = false,
		description = "Basic defense.",
		model = "BouclierEnBois",
	},
	{
		id = "IronSword",
		name = "Iron Sword",
		category = "Weapon",
		ingredients = { IronIngot = 2, WoodenHandle = 1 },
		minLevel = 10,
		hidden = false,
		description = "A sturdy weapon.",
		model = "EpeeEnFer",
	},
	{
		id = "IronSpear",
		name = "Iron Spear",
		category = "Weapon",
		ingredients = { IronIngot = 1, WoodenHandle = 2 },
		minLevel = 11,
		hidden = false,
		description = "Long reach.",
		model = "LanceEnFer",
	},
	{
		id = "IronWarAxe",
		name = "Iron War Axe",
		category = "Weapon",
		ingredients = { IronIngot = 3, WoodenHandle = 2 },
		minLevel = 12,
		hidden = false,
		description = "Heavy damage, slow.",
		model = "HacheDeGuerreEnFer",
	},
	{
		id = "IronShield",
		name = "Iron Shield",
		category = "Weapon",
		ingredients = { IronIngot = 3, Wood = 2 },
		minLevel = 12,
		hidden = false,
		description = "Good defense.",
		model = "BouclierEnFer",
	},
	{
		id = "SilverSword",
		name = "Silver Sword",
		category = "Weapon",
		ingredients = { SilverIngot = 2, WoodenHandle = 1 },
		minLevel = 18,
		hidden = false,
		description = "The best known weapon.",
		model = "EpeeEnArgent",
	},

	-- ===== Recettes cachées (10) =====
	{
		id = "LightSteel", -- H1
		name = "Light Steel",
		category = "Intermediate",
		ingredients = { IronIngot = 1, CopperIngot = 1 },
		variantSources = { "IronIngot", "CopperIngot" },
		minLevel = 12,
		hidden = true,
		description = "An intermediate alloy.",
		hint = "Iron grows softer when wed to copper.",
		model = "AcierLeger",
	},
	{
		id = "SteelBlade", -- H2
		name = "Steel Blade",
		category = "Weapon",
		ingredients = { LightSteel = 2, WoodenHandle = 1 },
		minLevel = 14,
		hidden = true,
		description = "A fast sword with a guaranteed trait.",
		hint = "A well-born alloy deserves its own blade.",
		model = "LameDAcier",
		effects = { minTraits = 1 },
	},
	{
		id = "DebrisDagger", -- H3
		name = "Debris Dagger",
		category = "Weapon",
		ingredients = { Debris = 10, WoodenHandle = 1 },
		minLevel = 5,
		hidden = true,
		description = "A weak weapon, but with 2 random traits.",
		hint = "Nothing is ever lost in a forge.",
		model = "DagueDeDebris",
		effects = { fixedTraits = 2 },
	},
	{
		id = "SmithsHammer", -- H4
		name = "Smith's Hammer",
		category = "Tool",
		ingredients = { IronIngot = 2, Stone = 3, WoodenHandle = 1 },
		minLevel = 8,
		hidden = true,
		description = "+10% Blacksmith XP when equipped.",
		hint = "A true smith first forges his own tool.",
		model = "MarteauDuForgeron",
		effects = { blacksmithXpBonus = 0.10 },
	},
	{
		id = "ProspectorsPickaxe", -- H5
		name = "Prospector's Pickaxe",
		category = "Tool",
		ingredients = { CopperIngot = 1, CutQuartz = 1, WoodenHandle = 1 },
		minLevel = 14,
		hidden = true,
		description = "Pure node chance x2.",
		hint = "Quartz shows what the rock hides.",
		model = "PiocheDuProspecteur",
		effects = { pureNodeChanceMult = 2 },
	},
	{
		id = "LuckTalisman", -- H6
		name = "Luck Talisman",
		category = "Trinket",
		ingredients = { SilverIngot = 1, CutQuartz = 1 },
		minLevel = 16,
		hidden = true,
		description = "Rarity luck bonus while worn.",
		hint = "Silver and crystal, lucky charm of the old miners.",
		model = "TalismanDeChance",
		-- Déduit du contrôle de CLAUDE.md : niveau 9 (chance 1,18) + Talisman → chance 1,24 → Mythique ≈ 0,25 %.
		effects = { luckBonus = 0.06 },
	},
	{
		id = "BimetalSword", -- H7
		name = "Bimetal Sword",
		category = "Weapon",
		ingredients = { IronIngot = 1, SilverIngot = 1, WoodenHandle = 1 },
		minLevel = 18,
		hidden = true,
		description = "High damage, unique color.",
		hint = "Two metals, one blade.",
		model = "EpeeBimetal",
	},
	{
		id = "QuartzSword", -- H8
		name = "Quartz Sword",
		category = "Weapon",
		ingredients = { CutQuartz = 2, SilverIngot = 1, WoodenHandle = 1 },
		minLevel = 20,
		hidden = true,
		description = "The best weapon of the realm. It glows.",
		hint = "Silver knows how to hold the light of quartz.",
		model = "EpeeDeQuartz",
		effects = { glow = true },
	},
	{
		id = "AncientBlade", -- H9
		name = "Ancient Blade",
		category = "Weapon",
		ingredients = { AncientShard = 1, IronIngot = 2, WoodenHandle = 1 },
		minLevel = 15,
		hidden = true,
		description = "Always at least Rare.",
		hint = "What the earth has kept for ages cuts deeper than steel.",
		model = "LameAncienne",
		effects = { minRarity = "Rare" },
	},
	{
		id = "AncientPickaxe", -- H10
		name = "Ancient Pickaxe",
		category = "Tool",
		ingredients = { AncientShard = 2, LightSteel = 2, CutQuartz = 1 },
		minLevel = 22,
		hidden = true,
		description = "Ancient node chance x2.",
		hint = "To find the ancient, you need a tool born of the ancient.",
		model = "PiocheAncienne",
		effects = { ancientNodeChanceMult = 2 },
	},
}

-- Signature canonique d'une liste d'ingrédients : "id1:qte1|id2:qte2", triée par id.
-- L'ordre des emplacements ne compte pas : deux combinaisons identiques ont la même signature.
local function signature(ingredients: { [string]: number }): string
	local parts: { string } = {}
	for id, qty in ingredients do
		table.insert(parts, `{id}:{qty}`)
	end
	table.sort(parts)
	return table.concat(parts, "|")
end

local ById: { [string]: Recipe } = {}
local BySignature: { [string]: Recipe } = {}
for _, recipe in Recipes do
	ById[recipe.id] = recipe
	BySignature[signature(recipe.ingredients)] = recipe -- les doublons sont détectés par ConfigValidator
end

return table.freeze({
	List = Recipes,
	ById = ById,
	BySignature = BySignature,
	signature = signature,
})
