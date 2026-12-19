--!strict
-- Métiers de la V1 et courbe d'XP (docs/01_game_design.md, docs/03_economie_v1.md).

export type ProfessionDef = {
	id: string,
	name: string,
}

local List: { ProfessionDef } = {
	table.freeze({ id = "Miner", name = "Miner" }),
	table.freeze({ id = "Blacksmith", name = "Blacksmith" }),
}

local ById: { [string]: ProfessionDef } = {}
for _, def in List do
	ById[def.id] = def
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(ById),

	MaxLevel = 100,
	-- XP pour passer du niveau n à n+1 = XpBase × n^XpExponent (arrondi à l'entier le plus proche).
	XpBase = 25,
	XpExponent = 1.5,
	-- Paliers : petite récompense tous les 5 niveaux, gros palier tous les 25.
	MinorMilestoneEvery = 5,
	MajorMilestoneEvery = 25,
})
