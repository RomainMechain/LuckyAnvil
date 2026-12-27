--!strict
-- Gamepasses et produits Robux (docs/01_game_design.md « Monétisation »). Prix fixés sur le Creator Hub.
-- id = 0 : pas encore créé sur le Creator Hub (le bouton d'achat affiche alors un message, sans erreur).

export type GamePass = {
	key: string, -- nom de l'attribut posé sur le joueur : `Pass_{key}`
	id: number, -- id du gamepass (Creator Hub → Monetization → Passes)
	name: string,
	xpMult: number?,
	bagMult: number?, -- multiplie la taille du sac (DataService.bagSize)
}

-- Dev product : achat répétable (Creator Hub → Monetization → Developer Products)
export type Product = {
	key: string,
	id: number,
	name: string,
	random: boolean, -- agit sur un tirage : vente interdite à certains joueurs (PolicyService)
	consumable: string?, -- id de Config/Consumables donné à l'achat (une potion est bue tout de suite)
	serverLuck: { bonus: number, seconds: number }?, -- chance pour tout le serveur (ServerLuckService)
}

local doubleXp: GamePass = {
	key = "DoubleXp",
	id = 2130131287,
	name = "2× XP",
	xpMult = 2, -- toute l'XP gagnée en jouant (récolte, craft, découvertes), dans les deux métiers
}

local bigBag: GamePass = {
	key = "BigBag",
	id = 2133616008,
	name = "Big Bag",
	bagMult = 2, -- tout compte double : place de base, agrandissements en pièces et pages retrouvées
}

local luckPotion: Product = {
	key = "LuckPotion",
	id = 3748910508,
	name = "Luck Potion",
	random = true,
	consumable = "LuckPotion", -- +0,25 de chance pendant 15 min (Config/Consumables)
}

local serverLuck: Product = {
	key = "ServerLuck",
	id = 3753775344,
	name = "Server Luck",
	random = true,
	-- Additif, comme les potions : ×2 rendrait le Mythique trop courant (docs/01_game_design.md « Monétisation »)
	serverLuck = table.freeze({ bonus = 0.25, seconds = 600 }),
}

local oilFlask: Product = {
	key = "OilFlask",
	id = 3753775350,
	name = "Oil Flask",
	random = false,
	consumable = "OilFlask", -- va dans le sac ; DepthsService la consomme pour rallumer la lanterne
}

return table.freeze({
	GamePasses = table.freeze({
		DoubleXp = table.freeze(doubleXp),
		BigBag = table.freeze(bigBag),
	}),
	Products = table.freeze({
		LuckPotion = table.freeze(luckPotion),
		ServerLuck = table.freeze(serverLuck),
		OilFlask = table.freeze(oilFlask),
	}),
})
