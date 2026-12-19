--!strict
-- Les 6 raretés, dans l'ordre (index 0 = Commun ... 5 = Mythique).
-- L'index sert d'exposant dans la formule : poids_i = base_i × chance^i.

export type RarityDef = {
	id: string,
	name: string,
	index: number, -- 0..5
	baseChance: number, -- en fraction (0.6 = 60 %)
	color: Color3,
	craftXpMult: number, -- bonus d'XP de Forgeron
	sellMult: number, -- multiplicateur du prix de vente
	traitCount: number, -- nombre de traits tirés (proposition, voir questions ouvertes)
	statMult: number, -- environ +20 % de stats par niveau de rareté
	announce: boolean, -- annonce à tout le serveur quand un joueur forge cette rareté
}

local function rarity(
	id: string,
	name: string,
	index: number,
	baseChance: number,
	hex: string,
	craftXpMult: number,
	sellMult: number,
	traitCount: number,
	announce: boolean
): RarityDef
	return table.freeze({
		id = id,
		name = name,
		index = index,
		baseChance = baseChance,
		color = Color3.fromHex(hex),
		craftXpMult = craftXpMult,
		sellMult = sellMult,
		traitCount = traitCount,
		statMult = 1 + 0.2 * index,
		announce = announce,
	})
end

-- Liste ordonnée : Rarities.List[1] = Commun, Rarities.List[6] = Mythique.
local List: { RarityDef } = {
	rarity("Common", "Common", 0, 0.60, "#b4bcc6", 1, 1, 0, false),
	rarity("Uncommon", "Uncommon", 1, 0.25, "#4fd65a", 1.5, 1.5, 1, false),
	rarity("Rare", "Rare", 2, 0.10, "#3aa0ff", 2, 2.5, 1, false),
	rarity("Epic", "Epic", 3, 0.04, "#c27aff", 3, 5, 2, false),
	rarity("Legendary", "Legendary", 4, 0.009, "#ffbf1f", 5, 15, 2, true),
	rarity("Mythic", "Mythic", 5, 0.001, "#ff3b5c", 10, 50, 3, true),
}

local ById: { [string]: RarityDef } = {}
for _, def in List do
	ById[def.id] = def
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(ById),

	-- Multiplicateur de chance : chance = Base + PerLevel × niveau + bonus, plafonné à Max.
	Luck = table.freeze({
		Base = 1,
		PerLevel = 0.02,
		-- PROVISOIRE (décision ouverte) : 3.0 = valeur au niveau 100 sans bonus (Mythique ≈ 5,7 %).
		Max = 3.0,
	}),
})
