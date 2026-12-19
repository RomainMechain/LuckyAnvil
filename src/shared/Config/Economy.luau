--!strict
-- Économie V1 (docs/03_economie_v1.md). Valeurs de départ, à ajuster après les tests.
-- La valeur et l'XP de chaque ressource sont dans Config/Resources, les multiplicateurs de rareté dans Config/Rarities.

return table.freeze({
	Harvest = table.freeze({
		-- Nœuds améliorés : chance d'apparition et multiplicateur d'XP.
		PureChance = 0.05,
		PureXpMult = 2,
		AncientChance = 0.005,
		AncientXpMult = 10,
		AncientShardDrop = 1, -- Éclats anciens donnés par un nœud Ancien
		YieldPerNode = 1, -- PROVISOIRE : ressources données par nœud, non défini dans les docs
		RespawnSeconds = 5, -- PROVISOIRE : « quelques secondes » dans les docs
		-- Temps pour casser un nœud (secondes) selon la pioche équipée (id d'objet).
		BreakTime = table.freeze({
			BareHands = 4, -- PROVISOIRE : non défini dans les docs
			StonePickaxe = 3,
			CopperPickaxe = 2.2,
			IronPickaxe = 1.6,
			SilverPickaxe = 1.2,
			AncientPickaxe = 1,
		}),
	}),

	Craft = table.freeze({
		IntermediateXpFactor = 0.5, -- un intermédiaire donne la moitié de l'XP de ses ressources
		FailedXp = 5,
		FailedRefundFraction = 0.5, -- part des ressources rendue après un échec
		FailedDebrisPerIngredient = 1,
		DiscoveryXpBase = 200, -- 1re découverte d'une recette cachée : 200 + 25 × niveau requis
		DiscoveryXpPerLevel = 25,
		-- Bonus ajoutés au multiplicateur de chance, par ressource Pure / Ancienne utilisée.
		-- PROVISOIRE : les docs ne donnent pas de valeur.
		PureLuckBonus = 0.05,
		AncientLuckBonus = 0.25,
	}),

	Sell = table.freeze({
		ItemValueMult = 1.5, -- prix = 1,5 × valeur des ressources × multiplicateur de rareté
		HiddenRecipeMult = 2,
	}),

	Shop = table.freeze({
		BagUpgrades = table.freeze({ 200, 1000, 5000 }), -- +10 places chacun
		BagSlotsPerUpgrade = 10,
		HintScrollBasePrice = 300, -- puis +300 à chaque achat
		HintScrollPriceStep = 300,
		MinorLuckPotion = table.freeze({ price = 400, luckMult = 1.25, durationSeconds = 600 }),
		ImprovedWorkbench = 2500,
		ExtraShowcaseSlot = 1500,
	}),

	-- Potion vendue en Robux (dev product), prix à définir.
	LuckPotion = table.freeze({ luckMult = 2, durationSeconds = 900 }),

	-- Récompense quotidienne : série de 7 jours, repart au jour 1 si un jour est raté.
	DailyRewards = table.freeze({
		table.freeze({ coins = 100 }),
		table.freeze({ coins = 200 }),
		table.freeze({ item = "HintScroll", amount = 1 }),
		table.freeze({ coins = 400 }),
		table.freeze({ item = "MinorLuckPotion", amount = 1 }),
		table.freeze({ coins = 600 }),
		table.freeze({ item = "AncientShard", amount = 1 }),
	}),
})
