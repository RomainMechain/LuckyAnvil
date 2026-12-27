--!strict
-- Vitrine de la boutique Robux (fenêtre LUCKY SHOP), de gauche à droite.
--
-- Ajouter un article : 1. le créer sur le Creator Hub, 2. son id et son effet dans Config/Monetization,
-- 3. sa fiche ici. Le prix vient de Roblox : jamais écrit dans le code.
-- Règle Roblox : un article lié au hasard (random = true) doit afficher ses chances → proof = "Odds".

export type Entry = {
	kind: "GamePasses" | "Products", -- table de Config/Monetization
	key: string,
	title: string, -- deux lignes au plus sur une grande carte
	pitch: string,
	ribbon: string?, -- ruban dans le coin : toujours une information vraie
	icon: string, -- clé de Config/UiIcons
	sparkle: Color3, -- éclats qui flottent autour de l'icône
	light: Color3, -- dégradé de la carte, du centre vers le bas
	dark: Color3,
	wide: boolean, -- grande carte (la moitié de la fenêtre) ou petite
	proof: ("XpRace" | "Odds")?, -- démonstration sous l'icône, grandes cartes seulement
	thanks: string, -- carte de remerciement après l'achat
}

local List: { Entry } = {
	{
		kind = "GamePasses",
		key = "DoubleXp",
		title = "DOUBLE\nXP",
		pitch = "Every swing and every craft counts twice. Miner and Smith!",
		ribbon = "FOREVER",
		icon = "DoubleXp",
		sparkle = Color3.fromHex("#fff2a8"),
		light = Color3.fromHex("#4fb4ff"),
		dark = Color3.fromHex("#3a2fd6"),
		wide = true,
		proof = "XpRace",
		thanks = "All the XP you earn is now doubled, forever!",
	},
	{
		kind = "Products",
		key = "LuckPotion",
		title = "LUCK\nPOTION",
		pitch = "+0.25 luck at the anvil for 15 minutes. Go for a Mythic!",
		ribbon = "15 MINUTES",
		icon = "BigPotion",
		sparkle = Color3.fromHex("#f4ffb8"),
		light = Color3.fromHex("#8ee84a"),
		dark = Color3.fromHex("#0f8a4b"),
		wide = true,
		proof = "Odds",
		thanks = "Quick, to the anvil!",
	},
	{
		kind = "GamePasses",
		key = "BigBag",
		title = "BIG\nBAG",
		pitch = "Every slot counts double, forever. Even the ones you buy with coins!",
		ribbon = "FOREVER",
		icon = "BigBag",
		sparkle = Color3.fromHex("#fff2a8"),
		light = Color3.fromHex("#ffb84d"),
		dark = Color3.fromHex("#d9480f"),
		wide = false,
		thanks = "Your bag is now twice as big, forever!",
	},
	{
		kind = "Products",
		key = "ServerLuck",
		title = "SERVER\nLUCK",
		pitch = "+0.25 luck for EVERYONE here, for 10 minutes. Adds up with potions!",
		ribbon = "FOR ALL",
		icon = "ServerLuck",
		sparkle = Color3.fromHex("#fff2a8"),
		light = Color3.fromHex("#ff8fd8"),
		dark = Color3.fromHex("#7b1fa8"),
		wide = true,
		proof = "Odds",
		thanks = "Everyone here is luckier, and they know it's thanks to you!",
	},
	{
		kind = "Products",
		key = "OilFlask",
		title = "OIL\nFLASK",
		pitch = "Lantern out in the Depths? Relight it on the spot and keep all your loot. Once per trip.",
		ribbon = "DEPTHS",
		icon = "OilFlask",
		sparkle = Color3.fromHex("#ffe9a0"),
		light = Color3.fromHex("#6d7bd1"),
		dark = Color3.fromHex("#1f1a4d"),
		wide = false,
		thanks = "It relights your lantern in the Depths, once per trip.",
	},
}

local ByKey: { [string]: Entry } = {}
for _, entry in List do
	ByKey[entry.key] = table.freeze(entry)
end

return table.freeze({ List = table.freeze(List), ByKey = table.freeze(ByKey) })
