--!strict
-- Gamepasses et produits Robux (docs/01_game_design.md « Monétisation »). Prix fixés sur le Creator Hub.
-- id = 0 : pas encore créé sur le Creator Hub (le bouton d'achat affiche alors un message, sans erreur).

export type GamePass = {
	key: string, -- nom de l'attribut posé sur le joueur : `Pass_{key}`
	id: number, -- id du gamepass (Creator Hub → Monetization → Passes)
	name: string,
	xpMult: number?,
}

local doubleXp: GamePass = {
	key = "DoubleXp",
	id = 2130131287,
	name = "2× XP",
	xpMult = 2, -- toute l'XP gagnée en jouant (récolte, craft, découvertes), dans les deux métiers
}

return table.freeze({
	GamePasses = table.freeze({
		DoubleXp = table.freeze(doubleXp),
	}),
})
