--!strict
-- Ressources brutes de la V1 (docs/02_recettes_v1.md et docs/03_economie_v1.md).
-- Une seule source de vérité pour la valeur (prix de vente) et l'XP de récolte de chaque ressource.
-- L'XP de récolte sert aussi au calcul de l'XP de craft (somme de l'XP des ressources brutes).

export type ResourceDef = {
	id: string,
	name: string, -- texte affiché en jeu (anglais)
	value: number, -- valeur en pièces, base du prix de vente
	harvestXp: number, -- XP de Mineur par nœud normal (0 = ne se récolte pas sur un nœud)
	yield: number?, -- unités par nœud (Economy.Harvest.YieldPerNode par défaut)
	hitKind: string?, -- son et éclats des coups : "Wood", "Stone", "Ore" ou "Crystal"
	hp: number?, -- PV du nœud pour la récolte par coups (Economy.Harvest). PROVISOIRE : non défini dans les docs
	zone: string?, -- zone où se trouve le nœud (nil = obtenue autrement)
}

local Resources: { [string]: ResourceDef } = {
	Wood = { id = "Wood", name = "Wood", value = 1, harvestXp = 5, hp = 24, hitKind = "Wood", zone = "Meadow" },
	Stone = { id = "Stone", name = "Stone", value = 1, harvestXp = 5, hp = 24, hitKind = "Stone", zone = "Meadow" },
	Copper = {
		id = "Copper",
		name = "Copper",
		value = 3,
		harvestXp = 8,
		hp = 46,
		yield = 2,
		hitKind = "Ore",
		zone = "Meadow",
	},
	-- Mine profonde : des nœuds longs à casser, mais qui donnent 2 unités (le revenu par minute reste proche des docs).
	-- Repère : avec une pioche en cuivre commune, l'argent demande environ 13 s ; avec la pioche ancienne, 3 s.
	Iron = {
		id = "Iron",
		name = "Iron",
		value = 8,
		harvestXp = 15,
		hp = 95,
		yield = 2,
		hitKind = "Ore",
		zone = "DeepMine",
	},
	Quartz = {
		id = "Quartz",
		name = "Quartz",
		value = 12,
		harvestXp = 20,
		hp = 125,
		yield = 2,
		hitKind = "Crystal",
		zone = "DeepMine",
	},
	Silver = {
		id = "Silver",
		name = "Silver",
		value = 20,
		harvestXp = 25,
		hp = 155,
		yield = 2,
		hitKind = "Ore",
		zone = "DeepMine",
	},
	-- Spéciales : pas de nœud dédié.
	-- XP à 0 faute de valeur dans les docs (voir questions ouvertes).
	AncientShard = { id = "AncientShard", name = "Ancient Shard", value = 500, harvestXp = 0 }, -- bonus d'un nœud Ancien
	Debris = { id = "Debris", name = "Debris", value = 0.5, harvestXp = 0 }, -- combinaison ratée à l'établi
}

for _, def in Resources do
	table.freeze(def)
end
return table.freeze(Resources)
