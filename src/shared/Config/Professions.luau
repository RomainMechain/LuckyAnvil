--!strict
-- Métiers de la V1, courbe d'XP et paliers (docs/01_game_design.md, docs/03_economie_v1.md).

-- Palier : titre débloqué (affiché plus tard dans la vitrine / au-dessus du joueur) et texte de récompense.
-- Les recettes connues et les zones débloquées à un niveau sont annoncées automatiquement
-- (à partir de Recipes.minLevel et Zones.requiredMinerLevel) : pas besoin de les répéter ici.
export type Milestone = {
	title: string,
	reward: string?, -- gros palier : texte de la récompense
}

export type ProfessionDef = {
	id: string,
	name: string,
	milestones: { [number]: Milestone },
}

-- PROVISOIRE : les docs disent « titre, recette, effet sur l'outil » tous les 5 niveaux et « nouvelle zone
-- ou nouvel établi » tous les 25, sans détail. Titres proposés jusqu'au niveau 25 (fin du contenu V1).
local List: { ProfessionDef } = {
	table.freeze({
		id = "Miner",
		name = "Miner",
		milestones = table.freeze({
			[5] = { title = "Rock Breaker" },
			[10] = { title = "Cave Delver" },
			[15] = { title = "Ore Hunter" },
			[20] = { title = "Vein Seeker" },
			[25] = { title = "Master Miner", reward = "The Volcano awaits (coming soon)" },
		}),
	}),
	table.freeze({
		id = "Blacksmith",
		name = "Blacksmith",
		milestones = table.freeze({
			[5] = { title = "Apprentice Smith" },
			[10] = { title = "Journeyman Smith" },
			[15] = { title = "Skilled Smith" },
			[20] = { title = "Expert Smith" },
			[25] = { title = "Master Smith", reward = "A new workbench (coming soon)" },
		}),
	}),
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
})
