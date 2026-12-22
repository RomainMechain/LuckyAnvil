--!strict
-- Événement « filon ancien » : un filon géant apparaît, tout le serveur le casse ensemble. PROVISOIRE.
-- (docs/01 : « Nœuds Anciens partagés qui créent des petites courses entre joueurs »)
return table.freeze({
	FirstDelay = 4 * 60, -- premier événement après l'ouverture du serveur
	Period = 12 * 60,
	Duration = 150, -- secondes pour le casser
	Hp = 550,
	HpPerExtraPlayer = 350,
	Scale = 2.1,
	MinDamage = 10, -- participation minimale pour être récompensé
	ShardChance = 0.3, -- chance d'un Éclat ancien par participant ; sinon des ressources Pures
	PureAmount = 3,
	MinerXp = 80,
	-- Bonus du podium (1er, 2e, 3e en dégâts), en plus de la récompense de base
	TopBonus = table.freeze({
		table.freeze({ pure = 3, coins = 200 }),
		table.freeze({ pure = 2, coins = 120 }),
		table.freeze({ pure = 1, coins = 60 }),
	}),
	Places = table.freeze({ "Forest", "Quarry", "Canyon", "Farm", "Pines" }), -- ids de Config/World.Places
})
