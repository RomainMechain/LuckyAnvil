--!strict
-- Plan de la map (lu par Tools/MapBuilder et Tools/TerrainShape, en mode édition seulement).
-- Coordonnées en studs : X vers l'est, Z vers le sud. Sol du village à Y = 2.
--
-- Vue d'ensemble (vallée d'environ 700 studs fermée par des montagnes) :
--   centre      le village : place, forge, marchand, boutique, taverne, beffroi, maisons
--   ouest       rivière, pont, forêt de chênes et camp de bûcherons (bois)
--   nord-ouest  sapinière au bord de l'eau (bois)
--   nord        montagne de la Mine profonde (fer, argent, quartz dans les galeries)
--   est         carrière en gradins (pierre)
--   sud-est     canyon ocre et camp de mineurs (cuivre)
--   sud         ferme, champs et moulin ; sud-ouest : lac
--
-- Une graine fixe : la même map à chaque génération. Changer `Seed` redistribue nœuds et décor.

export type Circle = { center: Vector3, radius: number }

export type NodeGroup = {
	resource: string, -- id de Config/Resources
	models: { string }, -- variantes (assets/modeles/)
	scale: { number }, -- studs par unité Blender : min, max
	count: number,
	regions: { Circle },
	trunk: number?, -- arbres : rayon du tronc (seul à bloquer le joueur)
}

-- Bâtiment : la façade regarde `facing` (par défaut le centre du village).
export type Building = {
	model: string,
	position: Vector3,
	facing: Vector3?,
	scale: number?, -- studs par unité Blender (Scale.Building par défaut)
	role: string?, -- "Forge" (établi dessous), "Merchant", "Shop", "Records", "Tavern", "Orders"
	walls: boolean?, -- true : seuls les murs bloquent (maisons fermées), sinon collision précise
	sign: { title: string, subtitle: string, offset: Vector3 }?, -- repère du bâtiment (+Z = façade)
	interact: Vector3?, -- point d'interaction dans le repère du bâtiment
}

export type Prop = {
	model: string,
	position: Vector3,
	yaw: number?,
	scale: number?,
	ghost: boolean?, -- pas de collision
}

export type Road = { points: { Vector3 }, width: number, paved: boolean?, lamps: boolean? }

export type Scatter = {
	models: { string },
	scale: { number },
	count: number,
	regions: { Circle },
	spacing: number?,
	solid: boolean?,
	slope: number?, -- pente maximale (0.6 par défaut)
	maxHeight: number?,
}

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 2, z)
end

local function circle(x: number, z: number, radius: number, y: number?): Circle
	return { center = Vector3.new(x, y or 2, z), radius = radius }
end

local CAVE_FLOOR = -210

return table.freeze({
	Seed = 2027,
	MinNodeSpacing = 9, -- distance minimale entre les bords de deux objets placés au hasard

	Scale = { Building = 4.6, Prop = 4.2 }, -- studs par unité Blender (une porte fait environ 9 studs)

	Terrain = {
		half = 480, -- terrain écrit de -480 à +480
		edge = 345, -- rayon où commencent les montagnes
		wall = 408, -- mur invisible (on ne sort pas de la vallée)
		waterLevel = -1,
		village = 122, -- rayon plat du village
		-- zones aplanies { centre, rayon, hauteur }
		flats = {
			{ center = v(-250, 60), radius = 38, height = 3 }, -- camp de bûcherons
			{ center = v(-168, 30), radius = 26, height = 2 }, -- pont
			{ center = v(-172, -140), radius = 22, height = 2 }, -- pont nord
			{ center = v(0, -196), radius = 38, height = 3 }, -- cour de la mine
			{ center = v(-25, 225), radius = 62, height = 2 }, -- ferme
			{ center = v(72, 232), radius = 18, height = 13 }, -- butte du moulin
			{ center = v(128, 128), radius = 24, height = 3 }, -- camp des mineurs
			{ center = v(170, -60), radius = 24, height = 3 }, -- entrée de la carrière
		},
		river = {
			v(-222, -300),
			v(-190, -225),
			v(-172, -140),
			v(-150, -60),
			v(-168, 30),
			v(-150, 110),
			v(-178, 180),
			v(-196, 250),
		},
		riverWidth = 11,
		lake = { center = v(-200, 262), radius = 56 },
		waterfall = { position = v(-228, -314), height = 46, width = 18 },
		quarry = { center = v(262, -52), radius = 50, step = 7, tread = 17, steps = 6 },
		canyon = {
			center = v(216, 214),
			radius = 104,
			wall = 32,
			path = { v(132, 134), v(166, 172), v(212, 170), v(236, 206), v(212, 246), v(246, 280) },
			branch = { v(212, 170), v(262, 152) },
		},
		mine = { center = v(0, -318), radius = 84, height = 96, face = -236 },
	},

	Hub = {
		center = v(0, 0),
		radius = 34, -- place pavée
		spawn = v(0, 24), -- regarde vers le nord (la Grande Enclume, puis la mine)
		-- Rotonde des secrets : échelle de la rotonde, de l'enclume et des socles, rayon du cercle de socles
		secrets = { position = v(0, 0), rotunda = 4.4, anvil = 2.9, pedestal = 2.7, radius = 10.4 },
		fountain = { size = 15, position = v(-32, 27) },
		workbench = { scale = 3.4, offset = Vector3.new(0, 0, 1.5) },
		buildings = {
			{
				model = "Forge",
				position = v(-56, -4),
				role = "Forge",
				sign = { title = "FORGE", subtitle = "Craft · Discover", offset = Vector3.new(0, 19.5, 13) },
			},
			{
				model = "Marchand",
				position = v(53, 15),
				role = "Merchant",
				sign = { title = "MERCHANT", subtitle = "Sell your loot", offset = Vector3.new(0, 15.5, 8) },
				interact = Vector3.new(0, 3, 9),
			},
			{
				model = "Boutique",
				position = v(40, -45),
				role = "Shop",
				sign = {
					title = "GENERAL STORE",
					subtitle = "Bags · Potions · Hints",
					offset = Vector3.new(0, 21, 11),
				},
				interact = Vector3.new(0, 3, 14),
			},
			{ model = "TableauRecords", position = v(-42, -44), role = "Records" },
			{ model = "TableauCommandes", position = v(-15, -35), role = "Orders", scale = 4 },
			{
				model = "Taverne",
				position = v(88, 44),
				facing = v(62, 70),
				role = "Tavern",
				sign = {
					title = "THE RUSTY PICK",
					subtitle = "Rumors · Good company",
					offset = Vector3.new(0, 24.5, 15),
				},
			},
			{ model = "Beffroi", position = v(24, -78), facing = v(0, -78) },
			-- rue du sud
			{ model = "Maison2", position = v(-28, 64), facing = v(0, 64), walls = true },
			{ model = "Maison1", position = v(28, 62), facing = v(0, 62), walls = true },
			{ model = "Maison3", position = v(-28, 95), facing = v(0, 95), walls = true },
			{ model = "Maison4", position = v(29, 95), facing = v(0, 95), walls = true },
			-- route du sud-est
			{ model = "Maison1", position = v(68, 102), facing = v(86, 84), walls = true },
			-- route de l'ouest
			{ model = "Maison4", position = v(-68, 72), facing = v(-66, 42), walls = true },
			{ model = "Maison3", position = v(-104, 66), facing = v(-100, 40), walls = true },
			{ model = "Maison2", position = v(-104, 12), facing = v(-102, 40), walls = true },
			-- nord et est
			{ model = "Maison1", position = v(-30, -84), facing = v(0, -84), walls = true },
			{ model = "Maison2", position = v(-76, -50), walls = true },
			{ model = "Maison3", position = v(82, -54), facing = v(80, -18), walls = true },
			{ model = "Maison4", position = v(114, -56), facing = v(108, -22), walls = true },
			{ model = "Maison1", position = v(108, 6), facing = v(106, -22), walls = true },
			{ model = "PorteVille", position = v(0, 122), facing = v(0, 200) },
			-- hors du village
			{ model = "Scierie", position = v(-262, 82), facing = v(-248, 50) },
			{ model = "Moulin", position = v(72, 234), facing = v(20, 200) },
			{ model = "Grange", position = v(-72, 214), facing = v(-30, 214), walls = true },
			{ model = "Maison1", position = v(-48, 262), facing = v(-20, 226), walls = true },
		} :: { Building },
	},

	Roads = {
		{ points = { v(0, 30), v(0, 124) }, width = 14, paved = true, lamps = true },
		{ points = { v(0, -30), v(0, -108) }, width = 12, paved = true, lamps = true },
		{ points = { v(-18, 22), v(-46, 40), v(-112, 40) }, width = 10, paved = true, lamps = true },
		{ points = { v(26, -10), v(70, -16), v(120, -24) }, width = 10, paved = true, lamps = true },
		{ points = { v(20, 24), v(64, 66), v(98, 98) }, width = 10, paved = true, lamps = true },
		{ points = { v(-28, -4), v(-42, -4) }, width = 18, paved = true },
		{ points = { v(30, 10), v(42, 12) }, width = 14, paved = true },
		{ points = { v(22, -24), v(31, -34) }, width = 12, paved = true },
		-- chemins de terre
		{ points = { v(0, -108), v(8, -150), v(0, -196), v(0, -232) }, width = 10 },
		{ points = { v(-112, 40), v(-146, 30), v(-168, 30), v(-196, 34), v(-250, 58) }, width = 9 },
		{ points = { v(120, -24), v(170, -58), v(225, -52), v(262, -52) }, width = 10 },
		{ points = { v(98, 98), v(132, 134), v(166, 172) }, width = 10 },
		{ points = { v(0, 124), v(10, 160), v(-10, 200), v(-24, 226) }, width = 9 },
		{ points = { v(-4, 192), v(40, 208), v(62, 222) }, width = 7 },
		{ points = { v(0, -140), v(-60, -152), v(-120, -146), v(-172, -140), v(-232, -132) }, width = 7 },
		{ points = { v(-60, 236), v(-110, 246), v(-142, 250) }, width = 6 }, -- ponton du lac
	} :: { Road },

	MineEntrance = {
		gate = v(0, -236), -- pied du portail
		meadowSpawn = v(0, -212), -- arrivée quand on sort de la mine
	},

	Cave = {
		floor = CAVE_FLOOR,
		-- salles : centre, demi-axes, hauteur
		chambers = {
			{ name = "Arrival", x = 0, z = 104, rx = 34, rz = 32, h = 28 },
			{ name = "IronHall", x = 0, z = 8, rx = 66, rz = 52, h = 46 },
			{ name = "IronNorth", x = 14, z = -110, rx = 44, rz = 36, h = 34 },
			{ name = "Silver", x = -140, z = -26, rx = 50, rz = 46, h = 38 },
			{ name = "Quartz", x = 140, z = -34, rx = 48, rz = 50, h = 44 },
		},
		tunnels = {
			{ Vector3.new(0, CAVE_FLOOR, 90), Vector3.new(0, CAVE_FLOOR, 40) },
			{ Vector3.new(8, CAVE_FLOOR, -30), Vector3.new(14, CAVE_FLOOR, -90) },
			{ Vector3.new(-52, CAVE_FLOOR, 0), Vector3.new(-105, CAVE_FLOOR, -18) },
			{ Vector3.new(52, CAVE_FLOOR, 0), Vector3.new(105, CAVE_FLOOR, -24) },
			{ Vector3.new(-20, CAVE_FLOOR, -112), Vector3.new(-118, CAVE_FLOOR, -56) },
			{ Vector3.new(44, CAVE_FLOOR, -108), Vector3.new(122, CAVE_FLOOR, -70) },
		},
		tunnelWidth = 11, -- demi-largeur
		lake = { x = -152, z = -44, radius = 24 },
		rails = {
			{ Vector3.new(6, CAVE_FLOOR, 112), Vector3.new(6, CAVE_FLOOR, 20) },
			{ Vector3.new(6, CAVE_FLOOR, 20), Vector3.new(12, CAVE_FLOOR, -112) },
		},
		spawn = Vector3.new(0, CAVE_FLOOR, 104),
		exitGate = Vector3.new(0, CAVE_FLOOR, 130),
	},

	Nodes = {
		{
			resource = "Wood",
			models = { "Chene1", "Chene2", "Chene1", "Bouleau" },
			scale = { 2.7, 3.3 },
			count = 34,
			trunk = 1.6,
			regions = { circle(-262, 40, 74), circle(-225, 100, 45), circle(-232, -30, 48) },
		},
		{
			resource = "Wood",
			models = { "Sapin1", "Sapin2" },
			scale = { 2.6, 3.4 },
			count = 30,
			trunk = 1.4,
			regions = { circle(-96, -196, 62), circle(-250, -150, 46), circle(-110, -110, 30) },
		},
		{ -- pré derrière la forge : premières quêtes à deux pas de l'enclume
			resource = "Wood",
			models = { "Bouleau", "Chene2" },
			scale = { 2.4, 2.8 },
			count = 5,
			trunk = 1.4,
			regions = { circle(-104, -30, 26) },
		},
		{
			resource = "Stone",
			models = { "Rocher2", "Rocher3" },
			scale = { 1.9, 2.3 },
			count = 4,
			regions = { circle(-98, -34, 24) },
		},
		{ -- bosquet des débutants, à la sortie du village
			resource = "Wood",
			models = { "Bouleau", "Chene2" },
			scale = { 2.5, 3 },
			count = 12,
			trunk = 1.4,
			regions = { circle(-118, 118, 34), circle(48, 152, 26), circle(120, 48, 24) },
		},
		{
			resource = "Stone",
			models = { "Rocher1", "Rocher2", "Rocher3" },
			scale = { 2.2, 2.9 },
			count = 22,
			regions = { circle(262, -52, 50), circle(296, -52, 60), circle(262, -110, 40), circle(268, 10, 40) },
		},
		{ -- quelques rochers pour débuter, en bord de route
			resource = "Stone",
			models = { "Rocher2", "Rocher3" },
			scale = { 2, 2.4 },
			count = 7,
			regions = { circle(150, -78, 30), circle(64, -128, 34) },
		},
		{
			resource = "Copper",
			models = { "FilonCuivre1", "FilonCuivre2" },
			scale = { 2.4, 3 },
			count = 24,
			regions = {
				circle(170, 172, 34),
				circle(214, 180, 38),
				circle(222, 240, 36),
				circle(250, 160, 22),
				circle(244, 278, 20),
			},
		},
		{
			resource = "Iron",
			models = { "FilonFer1", "FilonFer2" },
			scale = { 2.4, 3 },
			count = 24,
			regions = { circle(0, 8, 54, CAVE_FLOOR), circle(0, 8, 54, CAVE_FLOOR), circle(14, -110, 36, CAVE_FLOOR) },
		},
		{
			resource = "Silver",
			models = { "FilonArgent1", "FilonArgent2" },
			scale = { 2.3, 2.8 },
			count = 12,
			regions = { circle(-140, -26, 42, CAVE_FLOOR) },
		},
		{
			resource = "Quartz",
			models = { "Quartz1", "Quartz2" },
			scale = { 2.4, 3.1 },
			count = 12,
			regions = { circle(140, -34, 40, CAVE_FLOOR) },
		},
	} :: { NodeGroup },

	-- Décor posé à la main (lieux de vie et de travail)
	Props = {
		-- place et marché
		{ model = "EtalLegumes", position = v(-15, 44), yaw = -90 },
		{ model = "EtalPain", position = v(15, 44), yaw = 90 },
		{ model = "EtalTissus", position = v(88, -30), yaw = 172 },
		{ model = "Banc", position = v(-18, 17), yaw = -50 },
		{ model = "Banc", position = v(18, 17), yaw = 50 },
		{ model = "Banc", position = v(-18, -18), yaw = -130 },
		{ model = "Banc", position = v(18, -18), yaw = 130 },
		{ model = "Puits", position = v(-84, 24) },
		{ model = "Charrette", position = v(66, 34), yaw = 200 },
		{ model = "Marchandises", position = v(66, 0), yaw = 90 },
		{ model = "Marchandises", position = v(20, -52), yaw = 20 },
		{ model = "TasDeBois", position = v(-58, -26), yaw = 0 },
		{ model = "TasMinerai", position = v(-38, -22), yaw = 30, scale = 3 },
		{ model = "PoteauIndicateur", position = v(25, 13), scale = 3.6 },
		{ model = "CordeLinge", position = v(-52, 92), yaw = 80 },
		{ model = "CordeLinge", position = v(52, 86), yaw = 95 },
		{ model = "CordeLinge", position = v(128, 8), yaw = 60 },
		{ model = "Potager", position = v(-52, 112), yaw = 0, ghost = true },
		{ model = "Potager", position = v(-88, 94), yaw = 15, ghost = true },
		{ model = "Potager", position = v(58, -86), yaw = 90, ghost = true },
		{ model = "Potager", position = v(-52, -74), yaw = 40, ghost = true },
		{ model = "Fanions", position = Vector3.new(0, 26, 52), scale = 3.6, ghost = true },
		{ model = "Fanions", position = Vector3.new(0, 26, 80), scale = 3.6, ghost = true },
		{ model = "Fanions", position = Vector3.new(0, 24, -58), scale = 3.6, ghost = true },
		-- ponts
		{ model = "Pont", position = Vector3.new(-168, 1, 31), yaw = 88, scale = 5.6 },
		{ model = "Pont", position = Vector3.new(-172, 1, -140), yaw = 94, scale = 5.6 },
		-- camp de bûcherons
		{ model = "TasDeBois", position = v(-238, 84), yaw = 30 },
		{ model = "TasDeBois", position = v(-282, 56), yaw = 80 },
		{ model = "FeuDeCamp", position = v(-240, 44) },
		{ model = "Tente", position = v(-256, 30), yaw = 200 },
		{ model = "Charrette", position = v(-228, 66), yaw = 20 },
		{ model = "Souche", position = v(-262, 52), scale = 3.4 },
		{ model = "Souche", position = v(-276, 38), scale = 3 },
		{ model = "TroncCouche", position = v(-284, 74), yaw = 40, scale = 3.6 },
		{ model = "LanterneMine", position = v(-234, 54), yaw = 180 },
		-- carrière
		{ model = "Grue", position = v(246, -78), yaw = -120, scale = 5 },
		{ model = "Echafaudage", position = v(306, -36), yaw = -80 },
		{ model = "WagonnetFer", position = v(238, -36), yaw = 30 },
		{ model = "TasMinerai", position = v(230, -72), scale = 3.6 },
		{ model = "Marchandises", position = v(222, -40), yaw = 70 },
		{ model = "LanterneMine", position = v(216, -62), yaw = 90 },
		{ model = "Tente", position = v(178, -82), yaw = 160 },
		{ model = "FeuDeCamp", position = v(192, -78), scale = 3.6 },
		-- camp des mineurs et canyon
		{ model = "Tente", position = v(112, 142), yaw = 120 },
		{ model = "Tente", position = v(142, 112), yaw = -50 },
		{ model = "FeuDeCamp", position = v(124, 126), scale = 3.6 },
		{ model = "WagonnetCuivre", position = v(148, 136), yaw = 45 },
		{ model = "WagonnetCuivre", position = v(222, 196), yaw = 10 },
		{ model = "TasMinerai", position = v(136, 150), scale = 3.2 },
		{ model = "Echafaudage", position = v(196, 232), yaw = 100 },
		{ model = "LanterneMine", position = v(158, 158), yaw = 45 },
		{ model = "LanterneMine", position = v(204, 162), yaw = 0 },
		{ model = "LanterneMine", position = v(226, 224), yaw = -90 },
		-- cour de la mine
		{ model = "WagonnetFer", position = v(16, -204), yaw = 15 },
		{ model = "WagonnetFer", position = v(22, -192), yaw = 70 },
		{ model = "TasMinerai", position = v(26, -210) },
		{ model = "Marchandises", position = v(-18, -210), yaw = 30 },
		{ model = "Etai", position = v(-28, -190), yaw = 60, scale = 3 },
		{ model = "LanterneMine", position = v(-13, -186), yaw = 0 },
		{ model = "LanterneMine", position = v(13, -182), yaw = 180 },
		{ model = "TasDeBois", position = v(-30, -204), yaw = 100 },
		-- ferme
		{ model = "Ble", position = v(-18, 246), ghost = true, scale = 5 },
		{ model = "Ble", position = v(0, 246), ghost = true, scale = 5 },
		{ model = "Ble", position = v(18, 246), ghost = true, scale = 5 },
		{ model = "Ble", position = v(-18, 260), ghost = true, scale = 5 },
		{ model = "Ble", position = v(0, 260), ghost = true, scale = 5 },
		{ model = "Ble", position = v(18, 260), ghost = true, scale = 5 },
		{ model = "Epouvantail", position = v(8, 253), yaw = 180 },
		{ model = "Potager", position = v(16, 224), ghost = true, scale = 4.6 },
		{ model = "Potager", position = v(-48, 238), yaw = 90, ghost = true, scale = 4.6 },
		{ model = "BotteFoin", position = v(-52, 200), yaw = 20 },
		{ model = "BotteFoin", position = v(-50, 209), yaw = 110 },
		{ model = "BotteFoin", position = v(30, 262), yaw = 60 },
		{ model = "Charrette", position = v(-40, 222), yaw = 150 },
		{ model = "Puits", position = v(-26, 208) },
		{ model = "BotteFoin", position = v(56, 224), yaw = 30 },
		-- lac
		{ model = "Barque", position = Vector3.new(-160, -1.6, 256), yaw = 60, ghost = true, scale = 4.6 },
		{ model = "Barque", position = Vector3.new(-214, -1.6, 270), yaw = -20, ghost = true, scale = 4.6 },
		{ model = "Banc", position = v(-134, 242), yaw = 90 },
	} :: { Prop },

	-- Clôtures : lignes de points
	Fences = {
		{ v(-108, 186), v(-108, 150), v(-60, 150), v(-60, 186) }, -- pré des moutons
		{ v(-60, 186), v(-94, 186) },
		{ v(-30, 238), v(-30, 270), v(30, 270), v(30, 238) }, -- champ de blé
		{ v(-128, 58), v(-128, 88), v(-112, 104) },
		{ v(100, 118), v(80, 124), v(44, 122) },
		{ v(132, -44), v(134, -70) },
	},

	Pasture = circle(-84, 168, 20), -- pré des moutons

	Decor = {
		{ -- buissons
			models = { "Buisson1", "Buisson2", "Buisson1" },
			scale = { 1.6, 2.6 },
			count = 110,
			regions = { circle(0, 0, 330) },
			spacing = 3,
		},
		{
			models = { "Fleurs1", "Fleurs2" },
			scale = { 1.8, 2.8 },
			count = 170,
			regions = { circle(0, 0, 330) },
			spacing = 1.5,
		},
		{ -- abords du village plus fleuris
			models = { "Fleurs1", "Fleurs2", "Buisson2" },
			scale = { 1.6, 2.2 },
			count = 60,
			regions = { circle(0, 0, 125) },
			spacing = 1.5,
		},
		{
			models = { "Champignons", "Souche", "TroncCouche", "Champignons" },
			scale = { 2, 2.8 },
			count = 40,
			regions = { circle(-262, 40, 80), circle(-96, -196, 62), circle(-250, -150, 46) },
			spacing = 2,
		},
		{ models = { "Roseaux" }, scale = { 2.2, 3.2 }, count = 0, regions = {} }, -- voir placeWaterside
		{ -- sapins des montagnes : décor, hors de portée
			models = { "Sapin1", "Sapin2" },
			scale = { 2.6, 4 },
			count = 130,
			regions = { circle(0, 0, 440) },
			spacing = 5,
			slope = 2.2,
			maxHeight = 62,
		},
		{
			models = { "Falaise1" },
			scale = { 6, 9 },
			count = 7,
			regions = { circle(270, -52, 110) },
			spacing = 4,
			solid = true,
			slope = 1.4,
		},
		{
			models = { "Falaise2" },
			scale = { 5, 8 },
			count = 9,
			regions = { circle(216, 214, 110) },
			spacing = 4,
			solid = true,
			slope = 1.4,
		},
	} :: { Scatter },

	CaveDecor = {
		{ models = { "Stalagmites1" }, scale = { 2.4, 5 }, count = 34, spacing = 3, solid = true },
		{ models = { "ChampignonsLueur" }, scale = { 2, 3.4 }, count = 26, spacing = 2 },
	},
})
