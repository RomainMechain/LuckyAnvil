--!strict
-- Variantes des nœuds de récolte (docs/01_game_design.md, docs/03_economie_v1.md).
-- Un nœud tire sa variante à chaque apparition. La ressource récoltée garde la variante (« Copper_Pure »)
-- et peut remplacer la ressource normale à l'établi, en ajoutant `luckBonus` au multiplicateur de chance
-- POUR CHAQUE UNITÉ posée.

export type VariantDef = {
	id: string,
	name: string, -- préfixe affiché : « Pure Copper »
	chance: number, -- probabilité d'apparition d'un nœud
	xpMult: number, -- multiplicateur d'XP de Mineur
	luckBonus: number, -- ajouté au multiplicateur de chance, par unité posée à l'établi
	shardDrop: number, -- Éclats anciens donnés en plus
	color: Color3?, -- couleur de l'effet visuel
}

local Variants: { [string]: VariantDef } = {
	Normal = table.freeze({ id = "Normal", name = "", chance = 0, xpMult = 1, luckBonus = 0, shardDrop = 0 }),
	Pure = table.freeze({
		id = "Pure",
		name = "Pure",
		chance = 0.05,
		xpMult = 2,
		luckBonus = 0.05, -- PROVISOIRE : non défini dans les docs
		shardDrop = 0,
		color = Color3.fromRGB(179, 225, 255), -- « Lueur » (docs/05)
	}),
	Ancient = table.freeze({
		id = "Ancient",
		name = "Ancient",
		chance = 0.005,
		xpMult = 10,
		luckBonus = 0.25, -- PROVISOIRE : non défini dans les docs
		shardDrop = 1,
		color = Color3.fromRGB(89, 237, 225), -- « Turquoise », réservé à l'ancien (docs/05)
	}),
}

return table.freeze(Variants)
