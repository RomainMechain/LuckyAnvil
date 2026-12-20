--!strict
-- Plan de la map V1 (lu par MapService) : hub au centre, Prairie autour, entrée de la Mine profonde au nord,
-- caverne de la Mine profonde sous la map (on y entre par une porte qui téléporte).
-- Coordonnées en studs : X vers l'est, Z vers le sud, sol de la surface à Y = 0.
--
-- Les nœuds sont placés au hasard dans leurs zones avec une graine fixe : la map est la même à chaque
-- lancement. Changer `Seed` redistribue tout.

export type Region = {
	center: Vector3, -- centre au sol
	size: Vector2, -- largeur (X) et profondeur (Z)
}

export type NodeGroup = {
	resource: string, -- id de Config/Resources
	model: string, -- nom du modèle (assets/modeles/)
	size: number, -- plus grande dimension en studs
	count: number,
	regions: { Region },
}

-- Bâtiment du hub (modèle de assets/modeles/, voir outils/blender/modeles_hub.py).
-- La façade regarde `facing` (par défaut le centre du hub).
export type Building = {
	model: string,
	size: number, -- plus grande dimension en studs
	position: Vector3,
	facing: Vector3?,
	role: string?, -- "Forge" (établi dessous), "Merchant", "Shop", "Records"
	sign: { title: string, subtitle: string, offset: Vector3 }?, -- offset dans le repère du bâtiment (+Z = façade)
	interact: Vector3?, -- point d'interaction (prompt) dans le repère du bâtiment
}

export type Path = {
	from: Vector3,
	to: Vector3,
	width: number?,
	paved: boolean?, -- rue pavée (ville) plutôt que chemin de terre
}

local function region(x: number, y: number, z: number, width: number, depth: number): Region
	return { center = Vector3.new(x, y, z), size = Vector2.new(width, depth) }
end

local CAVE_FLOOR = -210

return table.freeze({
	Seed = 2026,
	MinNodeSpacing = 11, -- distance minimale entre deux nœuds (et avec les chemins, le hub...)

	Surface = {
		halfSize = 230, -- la vallée va de -230 à +230 en X et en Z
		mountainRadius = 205, -- cercle des montagnes qui ferment la vallée
		mountainCount = 34,
	},

	-- La ville : place pavée avec la fontaine au centre, bâtiments tout autour, rue principale au sud.
	--   nord : chemin de la mine · nord-ouest : records · nord-est : boutique · est : marchand
	--   ouest : forge (établi dessous) · sud : arche « LUCKY ANVIL » et rue bordée de maisons
	Hub = {
		center = Vector3.new(0, 0, 0),
		radius = 34, -- place pavée
		townRadius = 82, -- ni collines ni nœuds dans ce rayon
		lampCount = 8,
		spawn = Vector3.new(0, 0, 20), -- regarde vers le nord (la fontaine, puis la mine)
		fountain = { size = 24, position = Vector3.new(0, 0, 0) },
		arch = Vector3.new(0, 0, 40), -- arche d'entrée au-dessus de la rue sud
		-- établi posé sous la forge : décalage dans le repère de la forge (+Z = façade)
		workbench = { size = 20, offset = Vector3.new(0, 0, 1.5) },
		buildings = {
			{
				model = "Forge",
				size = 40,
				position = Vector3.new(-54, 0, 0),
				role = "Forge",
				sign = { title = "FORGE", subtitle = "Craft · Discover", offset = Vector3.new(0, 19.5, 13) },
			},
			{
				model = "Marchand",
				size = 30,
				position = Vector3.new(52, 0, 6),
				role = "Merchant",
				sign = { title = "MERCHANT", subtitle = "Sell your loot", offset = Vector3.new(0, 14, 7) },
				interact = Vector3.new(0, 3, 9),
			},
			{
				model = "Boutique",
				size = 30,
				position = Vector3.new(38, 0, -42),
				role = "Shop",
				sign = {
					title = "GENERAL STORE",
					subtitle = "Bags · Potions · Hints",
					offset = Vector3.new(0, 19, 11),
				},
				interact = Vector3.new(0, 3, 14),
			},
			{ model = "TableauRecords", size = 26, position = Vector3.new(-34, 0, -38), role = "Records" },
			-- rue principale (sud)
			{ model = "Maison", size = 22, position = Vector3.new(24, 0, 58), facing = Vector3.new(0, 0, 58) },
			{ model = "MaisonHaute", size = 28, position = Vector3.new(-24, 0, 60), facing = Vector3.new(0, 0, 60) },
			{ model = "MaisonHaute", size = 28, position = Vector3.new(24, 0, 86), facing = Vector3.new(0, 0, 86) },
			{ model = "Maison", size = 22, position = Vector3.new(-24, 0, 88), facing = Vector3.new(0, 0, 88) },
			-- derrière la place
			{ model = "Maison", size = 22, position = Vector3.new(-72, 0, -38) },
			{ model = "MaisonHaute", size = 28, position = Vector3.new(76, 0, -30) },
		} :: { Building },
	},

	-- Rues pavées de la ville et chemins de terre (vers la Prairie et la mine), en segments au sol
	Paths = {
		{ from = Vector3.new(0, 0, -30), to = Vector3.new(0, 0, -118) }, -- vers la mine (nord)
		{ from = Vector3.new(0, 0, 30), to = Vector3.new(0, 0, 100), width = 13, paved = true }, -- rue principale
		{ from = Vector3.new(0, 0, 100), to = Vector3.new(20, 0, 140) }, -- vers le sud
		{ from = Vector3.new(24, 0, 24), to = Vector3.new(115, 0, 95) }, -- vers le sud-est (forêt)
		{ from = Vector3.new(-24, 0, 24), to = Vector3.new(-115, 0, 85) }, -- vers le sud-ouest (forêt)
		{ from = Vector3.new(30, 0, -14), to = Vector3.new(120, 0, -45) }, -- vers l'est (rochers, cuivre)
		{ from = Vector3.new(-30, 0, -14), to = Vector3.new(-120, 0, -60) }, -- vers l'ouest (forêt)
		-- parvis pavés devant les bâtiments
		{ from = Vector3.new(-30, 0, 0), to = Vector3.new(-40, 0, 0), width = 16, paved = true },
		{ from = Vector3.new(30, 0, 4), to = Vector3.new(40, 0, 5), width = 14, paved = true },
		{ from = Vector3.new(22, 0, -24), to = Vector3.new(30, 0, -32), width = 12, paved = true },
	} :: { Path },
	PathWidth = 9,

	MineEntrance = {
		mountain = Vector3.new(0, 4, -172), -- centre de la montagne
		mountainRadius = 52,
		gate = Vector3.new(0, 0, -126), -- bas de la porte (face sud de la montagne)
		meadowSpawn = Vector3.new(0, 0, -110), -- arrivée quand on sort de la mine
	},

	Cave = {
		floor = CAVE_FLOOR,
		center = Vector3.new(0, CAVE_FLOOR, 0),
		size = Vector3.new(170, 34, 170), -- volume creusé (largeur, hauteur, profondeur)
		pillarCount = 9,
		lanternCount = 14,
		spawn = Vector3.new(0, CAVE_FLOOR, 62),
		exitGate = Vector3.new(0, CAVE_FLOOR, 76),
	},

	Nodes = {
		{
			resource = "Wood",
			model = "Arbre",
			size = 17,
			count = 16,
			regions = { region(-110, 0, 90, 150, 110), region(110, 0, 100, 120, 90), region(-120, 0, -70, 90, 90) },
		},
		{
			resource = "Stone",
			model = "Rocher",
			size = 7,
			count = 10,
			regions = { region(110, 0, -40, 110, 110), region(-60, 0, 120, 100, 50) },
		},
		{
			resource = "Copper",
			model = "FilonDeCuivre",
			size = 7,
			count = 10,
			regions = { region(120, 0, -60, 100, 100), region(70, 0, 140, 90, 50) },
		},
		{
			resource = "Iron",
			model = "FilonDeFer",
			size = 7,
			count = 10,
			regions = { region(0, CAVE_FLOOR, -20, 150, 110) },
		},
		{
			resource = "Silver",
			model = "FilonDArgent",
			size = 7,
			count = 6,
			regions = { region(-45, CAVE_FLOOR, -45, 70, 70) },
		},
		{
			resource = "Quartz",
			model = "CristauxDeQuartz",
			size = 7,
			count = 6,
			regions = { region(45, CAVE_FLOOR, -45, 70, 70) },
		},
	} :: { NodeGroup },
})
