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

	Hub = {
		center = Vector3.new(0, 0, 0),
		radius = 36, -- place pavée
		lampCount = 8,
		spawn = Vector3.new(0, 0, -16),
		workbench = { position = Vector3.new(0, 0, 10), size = 20, yaw = 180 }, -- size : largeur (four + table + enclume)
	},

	-- Chemins de terre (du hub vers la Prairie et vers la mine), en segments au sol
	Paths = {
		{ from = Vector3.new(0, 0, -36), to = Vector3.new(0, 0, -118) }, -- vers la mine (nord)
		{ from = Vector3.new(36, 0, 0), to = Vector3.new(120, 0, 30) }, -- vers l'est
		{ from = Vector3.new(-36, 0, 0), to = Vector3.new(-120, 0, 40) }, -- vers l'ouest
		{ from = Vector3.new(0, 0, 36), to = Vector3.new(20, 0, 130) }, -- vers le sud
	},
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
