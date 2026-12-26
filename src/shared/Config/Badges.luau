--!strict
-- Badges Roblox, dans l'ordre d'affichage voulu sur la page du jeu. Images : assets/badges/<id>.png
-- (outils/badges_icones.py). Ids remplis par outils/badges_ids.sh une fois les badges créés sur le Creator Hub.
-- badgeId = 0 : pas encore créé, le badge est simplement ignoré.
--
-- Chaque but se lit dans le profil : un joueur qui l'a déjà atteint reçoit le badge à sa prochaine connexion.

export type Goal =
	{ kind: "Rarity", rarity: string } -- objet forgé de cette rareté ou mieux
	| { kind: "Secrets", count: number } -- recettes cachées découvertes
	| { kind: "Zone", zone: string } -- zone ouverte
	| { kind: "Depths", floor: number } -- étage atteint dans les Profondeurs
	| { kind: "Streak", days: number } -- jours de suite de cadeau quotidien

export type Badge = {
	id: string,
	badgeId: number,
	name: string,
	description: string,
	goal: Goal,
}

local List: { Badge } = {
	{
		id = "FirstForge",
		badgeId = 0,
		name = "First Spark",
		description = "Forge your very first item at the anvil.",
		goal = { kind = "Rarity", rarity = "Common" },
	},
	{
		id = "LostPage",
		badgeId = 0,
		name = "A Lost Page",
		description = "Discover one of the 10 secret recipes.",
		goal = { kind = "Secrets", count = 1 },
	},
	{
		id = "DeepMine",
		badgeId = 0,
		name = "Deep Miner",
		description = "Open the gate of the Deep Mine.",
		goal = { kind = "Zone", zone = "DeepMine" },
	},
	{
		id = "DepthsFive",
		badgeId = 0,
		name = "Into the Dark",
		description = "Reach floor 5 of the Depths, under the old well.",
		goal = { kind = "Depths", floor = 5 },
	},
	{
		id = "Mythic",
		badgeId = 0,
		name = "MYTHIC!",
		description = "Forge a Mythic item. The luckiest hammer blow there is!",
		goal = { kind = "Rarity", rarity = "Mythic" },
	},
	{
		id = "Legendary",
		badgeId = 0,
		name = "Legendary Smith",
		description = "Forge a Legendary item, or better.",
		goal = { kind = "Rarity", rarity = "Legendary" },
	},
	{
		id = "Loyal",
		badgeId = 0,
		name = "Loyal Apprentice",
		description = "Claim your daily gift 7 days in a row.",
		goal = { kind = "Streak", days = 7 },
	},
	{
		id = "GreatAnvil",
		badgeId = 0,
		name = "Keeper of the Great Anvil",
		description = "Find all 10 secret recipes and relight the Great Anvil.",
		goal = { kind = "Secrets", count = 10 },
	},
}

return table.freeze({ List = table.freeze(List) })
