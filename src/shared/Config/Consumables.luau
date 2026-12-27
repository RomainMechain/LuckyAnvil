--!strict
-- Consommables : objets qui s'empilent dans le sac et que le joueur utilise (potions, parchemins).
-- Gardés à part des ressources : ils ne vont pas à l'établi.
--
-- Potions de chance : bonus ADDITIF au multiplicateur de chance (comme les ressources Pures / Anciennes,
-- docs/01_game_design.md « Autres bonus qui s'ajoutent au multiplicateur »), toujours soumis au plafond
-- Rarities.Luck.Max. Les « ×1,25 » et « ×2 » de la boutique sont jugés trop forts en multiplicatif
-- (×2 → Mythique ≈ 2,8 % au niveau 9) : remplacés par +0,10 et +0,25 (décision du 20/12/2026, PROVISOIRE).
--
-- Une seule potion active à la fois : même force → durée prolongée ; plus forte → remplace ;
-- plus faible → refusée (pour ne pas gâcher une potion).

export type Consumable = {
	id: string,
	name: string,
	description: string,
	kind: "LuckPotion" | "HintScroll" | "OilFlask",
	luckBonus: number?, -- LuckPotion
	durationSeconds: number?, -- LuckPotion
	usable: boolean, -- false : se garde dans le sac et sert ailleurs (fiole d'huile : dans les Profondeurs)
}

local list: { Consumable } = {
	{
		id = "MinorLuckPotion",
		name = "Minor Luck Potion",
		description = "+0.10 luck at the anvil for 10 minutes.",
		kind = "LuckPotion",
		luckBonus = 0.10,
		durationSeconds = 600,
		usable = true,
	},
	{
		id = "LuckPotion",
		name = "Luck Potion",
		description = "+0.25 luck at the anvil for 15 minutes.",
		kind = "LuckPotion",
		luckBonus = 0.25,
		durationSeconds = 900,
		usable = true,
	},
	{
		id = "HintScroll",
		name = "Hint Scroll",
		description = "Reveals one ingredient of a secret recipe. Check your Recipe Book!",
		kind = "HintScroll",
		usable = true,
	},
	{
		id = "OilFlask",
		name = "Oil Flask",
		description = "Lantern out in the Depths? Relight it on the spot and keep all your loot. Once per trip.",
		kind = "OilFlask",
		usable = false,
	},
}

local byId: { [string]: Consumable } = {}
for _, consumable in list do
	byId[consumable.id] = table.freeze(consumable)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
