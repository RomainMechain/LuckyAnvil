--!strict
-- Traits des objets forgés (docs/01_game_design.md, « Traits des objets »).
-- Le nombre de traits dépend de la rareté (Config/Rarities.traitCount) et de certains effets de recette.
-- Les traits sont tirés sans doublon, pondérés par `weight`, parmi ceux qui s'appliquent à la catégorie de l'objet.
--
-- PROVISOIRE : les docs donnent des exemples sans chiffres. Poids et valeurs sont des propositions.
-- Les effets (dégâts, vitesse, prix de vente...) seront appliqués par les systèmes concernés quand ils existeront.

export type TraitDef = {
	id: string,
	name: string, -- texte affiché (anglais)
	description: string,
	weight: number, -- poids relatif au tirage
	appliesTo: { [string]: boolean }, -- catégories de recette : Weapon, Tool, Trinket
	value: number, -- intensité de l'effet (sens propre à chaque trait)
	damageBonus: number?, -- ajouté au multiplicateur de dégâts de l'objet (outil : récolte, arme : combat)
}

local WEAPON = { Weapon = true }
local TOOL = { Tool = true }
local WEAPON_TOOL = { Weapon = true, Tool = true }
local ALL = { Weapon = true, Tool = true, Trinket = true }

local List: { TraitDef } = {
	{
		id = "Burning",
		name = "Burning",
		description = "+10% fire damage",
		weight = 20,
		appliesTo = WEAPON,
		value = 0.10,
		damageBonus = 0.10,
	},
	{
		id = "Light",
		name = "Light",
		description = "+10% attack speed",
		weight = 20,
		appliesTo = WEAPON,
		value = 0.10,
		damageBonus = 0.10,
	},
	{
		id = "Swift",
		name = "Swift",
		description = "+10% harvest damage",
		weight = 20,
		appliesTo = TOOL,
		value = 0.10,
		damageBonus = 0.10,
	},
	{
		id = "Sturdy",
		name = "Sturdy",
		description = "+20% durability",
		weight = 20,
		appliesTo = WEAPON_TOOL,
		value = 0.20,
	},
	{
		id = "Prosperous",
		name = "Prosperous",
		description = "+20% sell price",
		weight = 15,
		appliesTo = ALL,
		value = 0.20,
	},
	{
		id = "Lucky",
		name = "Lucky",
		description = "Better chance of Pure and Ancient nodes",
		weight = 10,
		appliesTo = ALL,
		value = 0.10,
	},
	-- Ultra-rare : objet de prestige et d'échange
	{
		id = "Divine",
		name = "Divine",
		description = "A blessing from the old gods: +25% damage",
		weight = 0.5,
		appliesTo = ALL,
		value = 1,
		damageBonus = 0.25, -- PROVISOIRE
	},
}

local ById: { [string]: TraitDef } = {}
for _, def in List do
	table.freeze(def)
	ById[def.id] = def
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(ById),
})
