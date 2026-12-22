--!strict
-- Objets équipables : emplacement et dégâts de base de chaque outil et arme.
-- Dans ServerStorage (comme Recipes) : la liste contient les recettes cachées, le client ne doit pas la lire.
-- Le client reçoit seulement les dégâts calculés de SES objets (ClientStateService).
--
-- Dégâts d'un objet = base × rareté (Config/Rarities.statMult : +20 % par rang)
--                     × (1 + bonus de dégâts de ses traits, Config/Traits.damageBonus)
-- Pioche : minerais, pierre, cristaux. Hache : bois (sans hache, la pioche coupe le bois à moitié dégâts,
-- Economy.Harvest.WrongToolMult). Arme : en main au repos, pour les monstres plus tard.
-- PROVISOIRE : bases des armes proposées en attendant le combat (aucun chiffre dans les docs).

export type Slot = "Pickaxe" | "Axe" | "Weapon" | "Trinket"

export type EquipmentDef = {
	slot: Slot,
	damage: number, -- dégâts de base (rareté Commune, sans trait)
}

local function def(slot: Slot, damage: number): EquipmentDef
	return table.freeze({ slot = slot, damage = damage })
end

local ById: { [string]: EquipmentDef } = {
	-- Pioches : chaque métal se sent nettement (les PV des nœuds sont dans Config/Resources)
	StonePickaxe = def("Pickaxe", 2),
	CopperPickaxe = def("Pickaxe", 3.2),
	IronPickaxe = def("Pickaxe", 5.5),
	ProspectorsPickaxe = def("Pickaxe", 6.5),
	SilverPickaxe = def("Pickaxe", 10),
	AncientPickaxe = def("Pickaxe", 17),
	LuckyPickaxe = def("Pickaxe", 4), -- récompense du 2e jour, toujours Épique (donc 6,4)
	-- Haches (bois)
	CopperAxe = def("Axe", 5),
	-- Armes
	WoodenSword = def("Weapon", 2),
	WoodenShield = def("Weapon", 1),
	StoneMace = def("Weapon", 3),
	CopperDagger = def("Weapon", 3),
	CopperSword = def("Weapon", 4),
	IronShield = def("Weapon", 2),
	IronSword = def("Weapon", 6),
	IronSpear = def("Weapon", 6),
	IronWarAxe = def("Weapon", 8),
	SilverSword = def("Weapon", 8),
	DebrisDagger = def("Weapon", 5),
	SteelBlade = def("Weapon", 9),
	SmithsHammer = def("Weapon", 6), -- son bonus d'XP de Forgeron compte quand il est équipé
	BimetalSword = def("Weapon", 10),
	QuartzSword = def("Weapon", 10),
	AncientBlade = def("Weapon", 14),
	-- Bijou : porté, jamais en main ; seuls ses effets comptent
	LuckTalisman = def("Trinket", 0),
}

return table.freeze({
	Slots = table.freeze({ "Pickaxe", "Axe", "Weapon", "Trinket" } :: { Slot }),
	ById = table.freeze(ById),
})
