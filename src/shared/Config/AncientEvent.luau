--!strict
-- Événement « filon ancien » : un filon géant apparaît, tout le serveur le casse ensemble. PROVISOIRE.
-- (docs/01 : « Nœuds Anciens partagés qui créent des petites courses entre joueurs »)
return table.freeze({
	FirstDelay = 4 * 60, -- premier événement après l'ouverture du serveur
	Period = 12 * 60,
	Duration = 150, -- secondes pour le casser
	Hp = 400,
	HpPerExtraPlayer = 250,
	Scale = 2.1,
	MinDamage = 10, -- participation minimale pour être récompensé
	ShardChance = 0.3, -- chance d'un Éclat ancien par participant ; sinon des ressources Pures
	PureAmount = 3,
	MinerXp = 80,
	Places = table.freeze({ "Forest", "Quarry", "Canyon", "Farm", "Pines" }), -- ids de Config/World.Places
})
