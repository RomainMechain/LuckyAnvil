--!strict
-- Habitants du village : apparence, lieu, répliques. Affichés par VillagerController (client).
-- Aucune information sur les recettes cachées ici (ce module est lisible par le client) : les rumeurs
-- viennent du serveur (VillagerService), une par une.

export type Look = {
	skin: Color3,
	shirt: Color3,
	sleeves: Color3?, -- couleur du haut des bras (shirt par défaut)
	pants: Color3,
	shoes: Color3,
	head: { string }, -- modèles Acc_* posés sur la tête
	torso: { string }?, -- modèles Acc_* posés sur le buste
	hand: string?, -- modèle tenu dans la main droite
	scale: number?,
}

export type Villager = {
	id: string,
	name: string,
	title: string,
	look: Look,
	position: Vector3?, -- habitant fixe : place (posée par MapBuilder, déplaçable dans Studio)
	facing: Vector3?,
	lift: number?, -- hauteur de l'estrade posée sous ses pieds (derrière un comptoir haut)
	route: { Vector3 }?, -- habitant qui se promène : points de passage (en boucle)
	activity: string?, -- "Smith" : martèle l'enclume
	rumors: boolean?, -- connaît des rumeurs sur les recettes cachées
	nightOnly: boolean?,
	dayOnly: boolean?,
	lines: { string }, -- petites phrases
}

local rgb = Color3.fromRGB

local SKIN = {
	light = rgb(245, 208, 172),
	tan = rgb(224, 172, 126),
	brown = rgb(160, 108, 74),
	dark = rgb(108, 72, 52),
}
local BROWN, NAVY, GREY, BLACK = rgb(96, 70, 50), rgb(52, 62, 96), rgb(92, 94, 104), rgb(44, 40, 48)

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 2, z)
end

local List: { Villager } = {
	{
		id = "Bram",
		name = "Bram",
		title = "Blacksmith",
		look = {
			skin = SKIN.tan,
			shirt = rgb(196, 184, 160),
			sleeves = SKIN.tan,
			pants = BROWN,
			shoes = BLACK,
			head = { "Acc_BarbeRousse" },
			torso = { "Acc_TablierCuir" },
			hand = "MarteauDuForgeron",
			scale = 1.1,
		},
		position = v(-57.4, -11.4),
		facing = v(-40, -11.4),
		lift = 1,
		activity = "Smith",
		lines = {
			"Two of this, three of that... quantities matter!",
			"A failed craft still teaches you something.",
			"Pure ore? Now we're talking.",
			"The anvil never lies. It just laughs sometimes.",
		},
	},
	{
		id = "Mira",
		name = "Mira",
		title = "Merchant",
		look = {
			skin = SKIN.brown,
			shirt = rgb(255, 196, 64),
			pants = rgb(120, 62, 96),
			shoes = BROWN,
			head = { "Acc_CheveuxChignon" },
			torso = { "Acc_Sac" },
		},
		position = v(55, 15.6),
		facing = v(0, 0),
		lift = 0.8,
		lines = {
			"Weapons sell better than raw ore, darling.",
			"Hidden recipes? I pay double for those.",
			"Everything has a price. Mostly mine.",
		},
	},
	{
		id = "Fenn",
		name = "Fenn",
		title = "Shopkeeper",
		look = {
			skin = SKIN.light,
			shirt = rgb(82, 168, 92),
			pants = GREY,
			shoes = BLACK,
			head = { "Acc_CheveuxGris" },
			torso = { "Acc_TablierBlanc" },
		},
		position = v(26, -34),
		facing = v(0, 0),
		lines = {
			"Bigger bag, bigger dreams!",
			"A Hint Scroll shows you what the anvil hides.",
			"Drink it before you forge, not after!",
		},
	},
	{
		id = "Olga",
		name = "Olga",
		title = "Innkeeper",
		look = {
			skin = SKIN.light,
			shirt = rgb(188, 72, 62),
			pants = rgb(70, 54, 84),
			shoes = BROWN,
			head = { "Acc_CheveuxLongs" },
			torso = { "Acc_TablierBlanc" },
		},
		position = v(72, 56),
		facing = v(58, 70),
		rumors = true,
		lines = {
			"Sit down! Miners talk a lot after two pints.",
			"I hear things. That's what taverns are for.",
		},
	},
	{
		id = "Grimble",
		name = "Old Grimble",
		title = "Retired miner",
		look = {
			skin = SKIN.tan,
			shirt = rgb(110, 92, 74),
			pants = NAVY,
			shoes = BLACK,
			head = { "Acc_CasqueMineur", "Acc_BarbeGrise" },
			torso = { "Acc_Sac" },
			scale = 0.92,
		},
		position = v(-12, -198),
		facing = v(4, -180),
		rumors = true,
		lines = {
			"Fifty years down there. Knees gone, stories left.",
			"Turquoise light in the rock? Drop everything and dig.",
		},
	},
	{
		id = "Stranger",
		name = "The Stranger",
		title = "???",
		look = {
			skin = BLACK,
			shirt = rgb(92, 58, 140),
			pants = rgb(60, 40, 92),
			shoes = BLACK,
			head = { "Acc_Capuche" },
			scale = 1.05,
		},
		position = v(-92, 28),
		facing = v(-80, 40),
		rumors = true,
		nightOnly = true,
		lines = { "...the moon knows more recipes than you do.", "You came back. They always come back." },
	},
	{
		id = "Wren",
		name = "Wren",
		title = "Village clerk",
		look = {
			skin = SKIN.dark,
			shirt = rgb(86, 126, 184),
			pants = rgb(62, 52, 72),
			shoes = BLACK,
			head = { "Acc_CheveuxChignon" },
		},
		position = v(-22.5, -27),
		facing = v(0, -4),
		lines = {
			"Orders are on the board. Coins are in my pocket.",
			"The village needs things made. You make things!",
		},
	},
	{
		id = "Tova",
		name = "Tova",
		title = "Lumberjack",
		look = {
			skin = SKIN.light,
			shirt = rgb(196, 69, 63),
			pants = NAVY,
			shoes = BROWN,
			head = { "Acc_BarbeRousse" },
			hand = "HacheEnCuivre",
			scale = 1.12,
		},
		position = v(-243, 58),
		facing = v(-226, 50),
		lines = { "Hit the notch, not the bark!", "Birch, oak, pine... it all burns the same. Don't burn it." },
	},
	{
		id = "Dorn",
		name = "Dorn",
		title = "Quarry foreman",
		look = {
			skin = SKIN.brown,
			shirt = rgb(150, 150, 158),
			pants = BROWN,
			shoes = BLACK,
			head = { "Acc_CasqueMineur" },
			hand = "PiocheEnFer",
			scale = 1.06,
		},
		position = v(224, -62),
		facing = v(206, -56),
		lines = { "Look for the glowing spot. Strike there!", "Keep the rhythm. Rock respects rhythm." },
	},
	{
		id = "Sella",
		name = "Sella",
		title = "Prospector",
		look = {
			skin = SKIN.tan,
			shirt = rgb(214, 138, 74),
			pants = rgb(92, 74, 58),
			shoes = BLACK,
			head = { "Acc_ChapeauPaille", "Acc_CheveuxLongs" },
			torso = { "Acc_Sac" },
		},
		position = v(136, 124),
		facing = v(118, 112),
		lines = { "Copper runs deep in this canyon.", "Sparkling rock means pure ore. Trust me." },
	},
	{
		id = "Pip",
		name = "Farmer Pip",
		title = "Farmer",
		look = {
			skin = SKIN.light,
			shirt = rgb(76, 116, 206),
			sleeves = rgb(240, 232, 214),
			pants = rgb(76, 116, 206),
			shoes = BROWN,
			head = { "Acc_ChapeauPaille", "Acc_BarbeGrise" },
		},
		position = v(-14, 231),
		facing = v(-10, 210),
		lines = {
			"My sheep once ate an Ancient Shard. Lovely wool since.",
			"Windmill's older than the village, they say.",
		},
	},
	-- Promeneurs
	{
		id = "Lia",
		name = "Lia",
		title = "Villager",
		look = {
			skin = SKIN.light,
			shirt = rgb(245, 140, 190),
			pants = rgb(96, 70, 120),
			shoes = BROWN,
			head = { "Acc_CheveuxLongs" },
			hand = "Acc_Panier",
			scale = 0.95,
		},
		route = { v(4, 108), v(5, 60), v(20, 24), v(29, 0), v(5, -30), v(-22, -20), v(-27, 8), v(-8, 34), v(-5, 80) },
		dayOnly = true,
		lines = { "Fresh bread by the main street!", "I love the bells at noon." },
	},
	{
		id = "Otto",
		name = "Otto",
		title = "Villager",
		look = {
			skin = SKIN.tan,
			shirt = rgb(80, 164, 100),
			pants = GREY,
			shoes = BLACK,
			head = { "Acc_CheveuxEpis" },
		},
		route = {
			v(-108, 37),
			v(-60, 37),
			v(-24, 36),
			v(6, 32),
			v(30, 28),
			v(62, 60),
			v(92, 96),
			v(60, 66),
			v(2, 34),
			v(-50, 44),
		},
		lines = { "Someone found a secret recipe today. Not me.", "Lovely evening for a walk. Or morning. Whichever." },
	},
	{
		id = "Nell",
		name = "Nell",
		title = "Villager",
		look = {
			skin = SKIN.dark,
			shirt = rgb(255, 214, 102),
			pants = rgb(66, 92, 128),
			shoes = BROWN,
			head = { "Acc_CheveuxChignon" },
			hand = "Acc_Panier",
			scale = 0.97,
		},
		route = {
			v(112, -20),
			v(72, -12),
			v(28, -6),
			v(6, -28),
			v(4, -98),
			v(-4, -60),
			v(-5, -28),
			v(24, -14),
			v(74, -19),
		},
		dayOnly = true,
		lines = { "The mine road gives me chills.", "Buying or browsing?" },
	},
	{
		id = "Hugo",
		name = "Hugo",
		title = "Miner",
		look = {
			skin = SKIN.brown,
			shirt = rgb(112, 112, 124),
			pants = BROWN,
			shoes = BLACK,
			head = { "Acc_CasqueMineur" },
			torso = { "Acc_Sac" },
		},
		route = {
			v(4, -190),
			v(8, -150),
			v(3, -104),
			v(4, -40),
			v(24, 12),
			v(60, 62),
			v(20, 28),
			v(-4, -36),
			v(-3, -100),
			v(5, -150),
		},
		lines = { "My bag is heavy. That's a good day.", "Lucky hit! Did you see that?" },
	},
	{
		id = "Ada",
		name = "Ada",
		title = "Guard",
		look = {
			skin = SKIN.light,
			shirt = rgb(150, 98, 214),
			sleeves = rgb(170, 178, 190),
			pants = rgb(120, 126, 140),
			shoes = BLACK,
			head = { "Acc_CheveuxEpis" },
			hand = "LanceEnFer",
			scale = 1.05,
		},
		route = { v(4, 116), v(-4, 60), v(-26, 10), v(-24, -16), v(3, -34), v(26, -12), v(27, 12), v(4, 34) },
		lines = { "Move along, forge something.", "All quiet. Except the hammer." },
	},
}

local ById: { [string]: Villager } = {}
for _, villager in List do
	ById[villager.id] = villager
end

return table.freeze({
	List = List,
	ById = ById,
	TalkDistance = 12,
	RumorSeconds = 10 * 60, -- chaque habitant change de rumeur toutes les dix minutes
	RumorPool = 4, -- rumeur tirée parmi les recettes cachées les plus accessibles pour le joueur
})
