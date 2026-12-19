--!strict
-- Zones de la V1. Les zones suivantes (Volcan, Grotte de cristal, Abysses) viendront en V2+.

export type ZoneDef = {
	id: string,
	name: string,
	order: number,
	requiredTool: string?, -- id d'objet (voir Recipes) que le joueur doit posséder
	requiredMinerLevel: number,
}

local Zones: { [string]: ZoneDef } = {
	Meadow = table.freeze({ id = "Meadow", name = "Meadow", order = 1, requiredMinerLevel = 1 }),
	DeepMine = table.freeze({
		id = "DeepMine",
		name = "Deep Mine",
		order = 2,
		requiredTool = "CopperPickaxe",
		requiredMinerLevel = 10,
	}),
}

return table.freeze(Zones)
