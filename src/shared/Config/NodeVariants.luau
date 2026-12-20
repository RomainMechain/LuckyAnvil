--!strict
-- Variantes des nœuds de récolte (docs/01_game_design.md, docs/03_economie_v1.md).
-- Un nœud tire sa variante à chaque apparition. La ressource récoltée garde la variante (« Copper_Pure »)
-- et peut remplacer la ressource normale à l'établi, en ajoutant `luckBonus` au multiplicateur de chance
-- POUR CHAQUE UNITÉ posée. Les intermédiaires héritent de la variante (voir Recipes.variantSources)
-- et valent le bonus de toutes les unités qu'ils contiennent : un Lingot de cuivre Pur = 3 × 0,05.

export type VariantDef = {
	id: string,
	name: string, -- préfixe affiché : « Pure Copper »
	rank: number, -- ordre : Normal 0 < Pur 1 < Ancien 2 (un intermédiaire prend le rang le plus bas de ses porteurs)
	chance: number, -- probabilité d'apparition d'un nœud
	xpMult: number, -- multiplicateur d'XP de Mineur
	luckBonus: number, -- ajouté au multiplicateur de chance, par unité posée à l'établi
	shardDrop: number, -- Éclats anciens donnés en plus
	sellMult: number, -- prix de vente d'une ressource de cette variante (PROVISOIRE : non défini dans les docs)
	color: Color3?, -- couleur de l'effet visuel
}

local Variants: { [string]: VariantDef } = {
	Normal = table.freeze({
		id = "Normal",
		name = "",
		rank = 0,
		chance = 0,
		xpMult = 1,
		luckBonus = 0,
		shardDrop = 0,
		sellMult = 1,
	}),
	Pure = table.freeze({
		id = "Pure",
		name = "Pure",
		rank = 1,
		chance = 0.05,
		xpMult = 2,
		luckBonus = 0.05, -- PROVISOIRE : non défini dans les docs
		shardDrop = 0,
		sellMult = 2,
		color = Color3.fromRGB(179, 225, 255), -- « Lueur » (docs/05)
	}),
	Ancient = table.freeze({
		id = "Ancient",
		name = "Ancient",
		rank = 2,
		chance = 0.005,
		xpMult = 10,
		luckBonus = 0.25, -- PROVISOIRE : non défini dans les docs
		shardDrop = 1,
		sellMult = 5,
		color = Color3.fromRGB(89, 237, 225), -- « Turquoise », réservé à l'ancien (docs/05)
	}),
}

return table.freeze(Variants)
