--!strict
-- Vie du monde : durée du jour, lieux de la vallée. PROVISOIRE : à ajuster après les tests.

export type Place = {
	id: string,
	name: string, -- affiché à l'arrivée et sur les repères
	subtitle: string,
	center: Vector3,
	radius: number,
	color: Color3,
	resources: { string }, -- ressources que l'on y trouve (Config/Resources)
}

local function place(
	id: string,
	name: string,
	subtitle: string,
	x: number,
	z: number,
	radius: number,
	color: Color3,
	resources: { string },
	y: number?
): Place
	return table.freeze({
		id = id,
		name = name,
		subtitle = subtitle,
		center = Vector3.new(x, y or 4, z),
		radius = radius,
		color = color,
		resources = resources,
	})
end

local CAVE = -205

return table.freeze({
	-- Un jour complet dure DaySeconds ; la nuit (18 h → 6 h) en occupe NightShare
	DaySeconds = 14 * 60,
	NightShare = 0.3,
	-- Une nuit sur StarfallEvery, les étoiles filantes multiplient les chances de nœuds Purs, pour tout le serveur
	StarfallEvery = 2,
	StarfallPureMult = 3,

	-- Du plus précis au plus général : le premier lieu qui contient le joueur est le bon
	Places = table.freeze({
		place("Village", "ANVIL VILLAGE", "Forge, trade and rumors", 0, 0, 112, Color3.fromHex("#ffbf1f"), {}),
		place(
			"Forest",
			"OAK FOREST",
			"Good wood for good handles",
			-250,
			50,
			88,
			Color3.fromHex("#4fd65a"),
			{ "Wood" }
		),
		place(
			"Pines",
			"WHISPERING PINES",
			"Tall trees by the river",
			-100,
			-190,
			72,
			Color3.fromHex("#3fbf8a"),
			{ "Wood" }
		),
		place(
			"Quarry",
			"OLD QUARRY",
			"Stone, as far as you can see",
			262,
			-52,
			92,
			Color3.fromHex("#c8ccd4"),
			{ "Stone" }
		),
		place(
			"Canyon",
			"COPPER CANYON",
			"The rock glows orange here",
			216,
			214,
			106,
			Color3.fromHex("#ff9420"),
			{ "Copper" }
		),
		place("Farm", "SUNNY FARM", "Wheat, sheep and a windmill", 0, 220, 84, Color3.fromHex("#ffd75e"), {}),
		place("Lake", "MIRROR LAKE", "Quiet water, loud frogs", -200, 262, 74, Color3.fromHex("#3aa0ff"), {}),
		place(
			"Quartz",
			"CRYSTAL GROTTO",
			"It hums when nobody speaks",
			140,
			-34,
			54,
			Color3.fromHex("#ff8fd8"),
			{ "Quartz" },
			CAVE
		),
		place(
			"Silver",
			"SILVER GALLERY",
			"An underground lake",
			-140,
			-26,
			56,
			Color3.fromHex("#c9d6ea"),
			{ "Silver" },
			CAVE
		),
		place("DeepMine", "DEEP MINE", "Iron in the dark", 0, 0, 150, Color3.fromHex("#a865ff"), { "Iron" }, CAVE),
	}) :: { Place },
})
