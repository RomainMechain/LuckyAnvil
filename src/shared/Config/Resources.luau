--!strict
-- Ressources brutes de la V1 (docs/02_recettes_v1.md et docs/03_economie_v1.md).
-- Une seule source de vérité pour la valeur (prix de vente) et l'XP de récolte de chaque ressource.
-- L'XP de récolte sert aussi au calcul de l'XP de craft (somme de l'XP des ressources brutes).

export type ResourceDef = {
	id: string,
	name: string, -- texte affiché en jeu (anglais)
	value: number, -- valeur en pièces, base du prix de vente
	harvestXp: number, -- XP de Mineur par nœud normal (0 = ne se récolte pas sur un nœud)
	zone: string?, -- zone où se trouve le nœud (nil = obtenue autrement)
}

local Resources: { [string]: ResourceDef } = {
	Wood = { id = "Wood", name = "Wood", value = 1, harvestXp = 5, zone = "Meadow" },
	Stone = { id = "Stone", name = "Stone", value = 1, harvestXp = 5, zone = "Meadow" },
	Copper = { id = "Copper", name = "Copper", value = 3, harvestXp = 8, zone = "Meadow" },
	Iron = { id = "Iron", name = "Iron", value = 8, harvestXp = 15, zone = "DeepMine" },
	Quartz = { id = "Quartz", name = "Quartz", value = 12, harvestXp = 20, zone = "DeepMine" },
	Silver = { id = "Silver", name = "Silver", value = 20, harvestXp = 25, zone = "DeepMine" },
	-- Spéciales : pas de nœud dédié.
	-- XP à 0 faute de valeur dans les docs (voir questions ouvertes).
	AncientShard = { id = "AncientShard", name = "Ancient Shard", value = 500, harvestXp = 0 }, -- bonus d'un nœud Ancien
	Debris = { id = "Debris", name = "Debris", value = 0.5, harvestXp = 0 }, -- combinaison ratée à l'établi
}

for _, def in Resources do
	table.freeze(def)
end
return table.freeze(Resources)
