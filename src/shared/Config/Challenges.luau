--!strict
-- Défis du jour : modèles de tâches (docs/03_economie_v1.md, « Défis du jour »). Chaque joueur en reçoit trois par jour,
-- un par groupe (récolte, forge, village), tirés par Shared/ChallengeRoll. PROVISOIRE : quantités à ajuster.

export type Group = "Harvest" | "Forge" | "Village"

export type Challenge = {
	id: string,
	group: Group,
	title: string,
	kind: string, -- événement signalé par les services (QuestService.event)
	target: string?, -- ressource demandée (nil : n'importe laquelle)
	qty: number,
	minMiner: number, -- niveau de Mineur minimum, pour ne jamais demander l'impossible
}

local List: { Challenge } = {
	{
		id = "Wood",
		group = "Harvest",
		title = "Gather 12 Wood",
		kind = "Gather",
		target = "Wood",
		qty = 12,
		minMiner = 1,
	},
	{
		id = "Stone",
		group = "Harvest",
		title = "Gather 12 Stone",
		kind = "Gather",
		target = "Stone",
		qty = 12,
		minMiner = 1,
	},
	{
		id = "Copper",
		group = "Harvest",
		title = "Gather 16 Copper",
		kind = "Gather",
		target = "Copper",
		qty = 16,
		minMiner = 3,
	},
	{
		id = "Iron",
		group = "Harvest",
		title = "Gather 16 Iron",
		kind = "Gather",
		target = "Iron",
		qty = 16,
		minMiner = 11,
	},
	{
		id = "Quartz",
		group = "Harvest",
		title = "Gather 12 Quartz",
		kind = "Gather",
		target = "Quartz",
		qty = 12,
		minMiner = 13,
	},
	{
		id = "Silver",
		group = "Harvest",
		title = "Gather 12 Silver",
		kind = "Gather",
		target = "Silver",
		qty = 12,
		minMiner = 16,
	},
	{
		id = "Pure",
		group = "Harvest",
		title = "Break 2 Pure or Ancient nodes",
		kind = "Special",
		qty = 2,
		minMiner = 5,
	},
	{ id = "Forge", group = "Forge", title = "Forge 6 things", kind = "Forge", qty = 6, minMiner = 1 },
	{ id = "Rare", group = "Forge", title = "Forge a Rare item or better", kind = "Rare", qty = 1, minMiner = 5 },
	{
		id = "Experiment",
		group = "Forge",
		title = "Try 3 unknown combinations",
		kind = "Experiment",
		qty = 3,
		minMiner = 1,
	},
	{ id = "Sell", group = "Village", title = "Sell to Mira twice", kind = "Sell", qty = 2, minMiner = 1 },
	{ id = "Deliver", group = "Village", title = "Deliver a village order", kind = "Deliver", qty = 1, minMiner = 1 },
}

local byId: { [string]: Challenge } = {}
for _, challenge in List do
	byId[challenge.id] = table.freeze(challenge)
end

return table.freeze({
	Groups = table.freeze({ "Harvest", "Forge", "Village" } :: { Group }),
	List = table.freeze(List),
	ById = table.freeze(byId),
	-- Récompenses : pièces de chaque défi, puis coffre quand les trois sont finis (niveau = le plus haut métier)
	TaskCoins = 40,
	TaskCoinsPerLevel = 6,
	ChestCoins = 120,
	ChestCoinsPerLevel = 12,
	ChestDebris = 6,
	ChestPotion = "MinorLuckPotion",
	ChestScrollChance = 0.25, -- chance d'y trouver aussi un parchemin d'indice
})
