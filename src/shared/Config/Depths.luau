--!strict
-- Les Profondeurs : expédition sous le vieux puits du village, éclairée par une lanterne qui se vide.
-- Toutes les valeurs d'équilibrage du mode sont ici (PROVISOIRES : à ajuster avec les mesures de TrackingService).
-- Repère visé : 3 à 5 minutes et 5 à 8 étages pour un joueur équipé pour sa profondeur.

export type DoorKind = "Vein" | "Guardian" | "Mystery"

export type OreWeight = { id: string, weight: number }

export type Attack = {
	id: string,
	fromFloor: number,
	r: number, -- rayon, ou longueur d'une faille
	inner: number?, -- rayon à l'abri (anneau) ou demi-largeur (faille)
	count: number?,
	spread: number?, -- angle entre deux failles, ou dispersion des rochers
}

export type Theme = {
	id: string,
	name: string, -- texte affiché
	fromFloor: number,
	color: Color3, -- couleur des titres et de la lumière d'ambiance
}

local Depths = {
	-- ===== Entrée =====
	RequiredMinerLevel = 3,
	LanternId = "MinersLantern", -- recette de l'établi ; ses variantes brûlent plus longtemps
	Well = Vector3.new(-84, 4, 24), -- le vieux puits du village (modèle « Puits » le plus proche)
	EnterDistance = 14,

	-- ===== Huile =====
	OilSeconds = 240, -- durée d'une lanterne normale au premier étage
	BurnPerFloor = 0.12, -- +12 % de consommation par étage
	LanternOil = { Normal = 1, Pure = 1.2, Ancient = 1.5 } :: { [string]: number },
	LowOil = 0.25, -- en dessous, l'interface et la lumière préviennent
	HitCost = 0.12, -- part du réservoir perdue quand un coup touche
	GuardianOil = 0.2, -- rendue par un gardien vaincu
	ChestOil = 0.15,

	-- ===== Fiole d'huile : lanterne éteinte, la rallumer sur place au lieu de remonter =====
	-- Se gagne (cadeau de Bram, records) ou s'achète en Robux (Monetization.Products.OilFlask).
	Flask = {
		Id = "OilFlask", -- Config/Consumables
		Oil = 0.5, -- part de réservoir rendue
		PerRun = 1, -- une seule relance par expédition : on ne paie pas en boucle, et les records gardent un sens
		Grace = 3, -- secondes d'invulnérabilité en reprenant
		ChoiceSeconds = 120, -- l'expédition est en pause ; sans réponse au bout de ce temps, le joueur remonte
		GiftEvery = 5, -- une fiole offerte à chaque record multiple de 5 étages
	},

	-- ===== Étages =====
	Themes = {
		{ id = "Caves", name = "The Old Caves", fromFloor = 1, color = Color3.fromRGB(255, 196, 120) },
		{ id = "Crystals", name = "Crystal Caverns", fromFloor = 3, color = Color3.fromRGB(150, 170, 255) },
		{ id = "Ruins", name = "Aldric's Ruins", fromFloor = 6, color = Color3.fromRGB(110, 235, 225) },
	} :: { Theme },
	-- Minerai annoncé sur une porte « filon » : tirage pondéré, la dernière ligne sert pour toute la suite
	Ores = {
		{ fromFloor = 1, list = { { id = "Copper", weight = 1 } } },
		{
			fromFloor = 3,
			list = { { id = "Iron", weight = 5 }, { id = "Quartz", weight = 3 }, { id = "Copper", weight = 2 } },
		},
		{
			fromFloor = 6,
			list = { { id = "Silver", weight = 5 }, { id = "Quartz", weight = 3 }, { id = "Iron", weight = 2 } },
		},
	} :: { { fromFloor: number, list: { OreWeight } } },
	FillerOre = "Stone", -- premiers étages : un peu de pierre entre les filons
	MainOreShare = 0.65, -- part des nœuds du minerai annoncé
	Nodes = { First = 6, VeinMin = 7, VeinMax = 9, Mystery = 3 },
	ExtraYield = { { fromFloor = 4, extra = 1 }, { fromFloor = 8, extra = 2 } },
	PurePerFloor = 0.4, -- chance de nœud Pur × (1 + 0,4 × étage)
	AncientPerFloor = 0.5,
	GateNodes = 3, -- salle « filon » : nœuds à casser pour ouvrir les portes (descendre se mérite)
	MinRoomSeconds = 2, -- titre de l'étage : ni porte ni huile qui brûle pendant ce temps

	-- ===== Gardien =====
	Guardian = {
		BaseHp = 90,
		HpPerFloor = 45,
		PickaxeFactor = 0.5, -- sans arme équipée : la pioche, à moitié des dégâts
		FirstAttack = 3, -- secondes avant le premier coup
		Interval = 3, -- entre deux attaques, au premier étage
		IntervalPerFloor = -0.12,
		IntervalMin = 1.9,
		Telegraph = 1.35, -- temps pour sortir de la zone rouge
		TelegraphPerFloor = -0.05,
		TelegraphMin = 0.9,
		EnragedAt = 0.4, -- sous 40 % de PV, il frappe plus vite
		EnragedSpeed = 1.3,
		HitGrace = 1.2, -- secondes d'invulnérabilité après un coup
		Leniency = 0.8, -- studs : au bord de la zone, le joueur n'est pas touché
		OreMin = 6,
		OreMax = 8,
		ShardChance = 0.05,
		ShardPerFloor = 0.02,
		Xp = 40,
		XpPerFloor = 10,
	},

	-- Attaques : dégagent toutes une zone annoncée au sol (DepthsRules.attack)
	Attacks = {
		{ id = "Slam", fromFloor = 1, r = 9 }, -- poing sur le joueur
		{ id = "Stomp", fromFloor = 1, r = 14 }, -- autour du gardien : reculer
		{ id = "Cracks", fromFloor = 1, r = 42, inner = 3.2, count = 3, spread = math.rad(27) }, -- trois failles
		{ id = "Rain", fromFloor = 3, r = 6, count = 5, spread = 15 }, -- rochers autour du joueur
		{ id = "Wave", fromFloor = 5, r = 33, inner = 11.5 }, -- anneau : se coller au gardien
	} :: { Attack },

	-- ===== Mystère =====
	Mystery = {
		{ id = "Treasure", weight = 45 },
		{ id = "Mural", weight = 30 },
		{ id = "Trap", weight = 25 },
	} :: { { id: string, weight: number } },
	Chest = { OreBase = 4, OrePerFloor = 1, Coins = 25, CoinsPerFloor = 15 },
	Trap = { Waves = 5, Interval = 1.4, OreShare = 0.5 }, -- éboulement quand le coffre était piégé
	MuralReveal = 0.35, -- énigme déjà connue : chance de révéler un ingrédient, comme un parchemin d'indice
	MuralCoins = 60, -- sinon

	-- ===== Fin =====
	KeptWhenLost = 0.5, -- lanterne éteinte : la moitié du butin est perdue
	RecordCoins = 25, -- par étage jamais atteint : 25 × étage

	DoorColors = {
		Vein = Color3.fromRGB(255, 190, 70),
		Guardian = Color3.fromRGB(255, 78, 92),
		Mystery = Color3.fromRGB(184, 120, 255),
	} :: { [DoorKind]: Color3 },
}

for _, theme in Depths.Themes do
	table.freeze(theme)
end
return table.freeze(Depths)
