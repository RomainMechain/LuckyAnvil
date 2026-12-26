--!strict
-- Économie V1 (docs/03_economie_v1.md). Valeurs de départ, à ajuster après les tests.
-- La valeur et l'XP de chaque ressource sont dans Config/Resources, les multiplicateurs de rareté dans Config/Rarities.

return table.freeze({
	Harvest = table.freeze({
		-- Nœuds Purs / Anciens : voir Config/NodeVariants.
		YieldPerNode = 1, -- ressources données par nœud, sauf valeur propre (Config/Resources.yield)
		-- Nœud cassé à plusieurs : chaque joueur qui a infligé au moins cette part des PV reçoit tout le butin
		ShareThreshold = 0.2,
		-- Les nœuds sont longs à casser : l'XP de Mineur par nœud compense, pour garder la Mine vers 1 h de jeu
		NodeXpMult = 1.5,
		-- Cœur caché : un nœud normal qui passe sous cette part de ses PV peut se révéler Pur, ou même Ancien.
		-- Chances multipliées par l'équipement et les nuits d'étoiles filantes, comme à l'apparition.
		RevealAt = 0.5,
		RevealPure = 0.06,
		RevealAncient = 0.004,
		RespawnSeconds = 5, -- PROVISOIRE : « quelques secondes » dans les docs
		-- Récolte par coups : chaque nœud a des PV (Config/Resources, champ hp) ; chaque coup retire les
		-- dégâts de l'outil équipé (ServerStorage/Equipment). Temps de casse = ceil(hp / dégâts) × SwingInterval.
		-- Repères : bois et pierre à mains nues 7 s ; cuivre 12 s à mains nues, 6 s avec la pioche en pierre ;
		-- argent 13 s avec la pioche en cuivre.
		SwingInterval = 0.5, -- secondes entre deux coups, sans combo
		-- Combo (Shared/Combo) : enchaîner les coups, même d'un nœud à l'autre, accélère la cadence
		Combo = table.freeze({
			Window = 2.5, -- secondes sans coup avant de perdre le combo
			Max = 12,
			Speedup = 0.36, -- cadence au combo maximal : intervalle réduit de 36 %
			HeavyEvery = 3, -- un coup sur trois est un coup lourd
			HeavyMult = 1.5,
		}),
		-- Point faible : marque lumineuse sur le nœud, à viser. Le serveur ne peut pas vérifier la visée du
		-- joueur : il limite donc le bonus et l'intervalle entre deux points faibles.
		WeakSpotMult = 1.5,
		WeakSpotInterval = 0.45,
		HitRange = 11, -- distance max (studs) entre le joueur et le bord du nœud, à plat
		HitHeight = 30, -- écart de hauteur max : la surface et les galeries se superposent
		LuckyHitChance = 0.1, -- « LUCKY HIT » : dégâts multipliés
		LuckyHitMult = 2,
		HpResetSeconds = 8, -- un nœud entamé et laissé tranquille retrouve tous ses PV
		BareHandsDamage = 1, -- sans pioche équipée
		WrongToolMult = 0.5, -- bois coupé à la pioche, faute de hache équipée
	}),

	-- Sac : nombre total d'unités de ressources et d'intermédiaires (les objets finis n'y comptent pas).
	-- Sac plein = plus de récolte : il faut vendre ou forger. Agrandissements : Shop.BagUpgrades.
	Bag = table.freeze({
		BaseSize = 30,
	}),

	Craft = table.freeze({
		IntermediateXpFactor = 0.5, -- un intermédiaire donne la moitié de l'XP de ses ressources
		FailedXp = 5,
		FailedRefundFraction = 0.5, -- part des ressources rendue après un échec
		FailedDebrisPerIngredient = 1,
		DiscoveryXpBase = 200, -- 1re découverte d'une recette cachée : 200 + 25 × niveau requis
		DiscoveryXpPerLevel = 25,
		-- « Tu es proche » : après un échec, l'établi brille si la combinaison contient au moins cette part des
		-- ingrédients (type ET quantité) d'une recette cachée pas encore découverte. PROVISOIRE.
		CloseHintThreshold = 0.5,
		-- Tout premier objet forgé par un joueur : rareté minimale garantie, pour vivre un beau tirage dès le début
		FirstItemRarity = "Rare",
		MaxBatch = 20, -- intermédiaires forgés en une fois
		-- « Chaleur de l'enclume » : chaque objet forgé sans atteindre Épique ajoute un peu de chance au suivant ;
		-- un Épique (ou mieux) la remet à zéro. Personne ne reste malchanceux longtemps.
		JournalSize = 30, -- essais ratés gardés dans le journal
		HeatPerCraft = 0.01,
		HeatMax = 0.2,
		-- Maîtrise : pièces offertes la première fois qu'une recette sort dans une nouvelle rareté (Commun → Mythique)
		MasteryCoins = table.freeze({ 5, 15, 40, 150, 600, 3000 }),
		-- Recyclage d'un objet : part des ingrédients directs rendue, et Débris (base + par rang de rareté)
		SalvageFraction = 0.5,
		SalvageDebris = 2,
		SalvageDebrisPerRarity = 2,
		-- Bonus de chance des ressources Pures / Anciennes : voir Config/NodeVariants.
	}),

	-- Reforge des traits à l'enclume (PROVISOIRE) : prix selon la rareté (index 0 à 5)
	Reforge = table.freeze({
		Coins = 40,
		CoinsPerRarity = 60,
		Debris = 1,
		DebrisPerRarity = 1,
		Cooldown = 0.4,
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
		MinorLuckPotion = 400, -- effet et durée : Config/Consumables
		ImprovedWorkbench = 2500,
		ExtraShowcaseSlot = 1500,
	}),

	-- Jouer entre amis (FriendService) : XP en plus par ami présent sur le serveur, pour chacun des deux. PROVISOIRE.
	Friends = table.freeze({ XpPerFriend = 0.1, MaxFriends = 3 }),

	-- Cloche de rappel : retour au village
	Recall = table.freeze({ CastSeconds = 3, CooldownSeconds = 45, MaxMove = 4 }),

	-- Potion vendue en Robux (dev product) : effet dans Config/Consumables, prix à définir.

	-- Récompense quotidienne : série de 7 jours, repart au jour 1 si un jour est raté.
	DailyRewards = table.freeze({
		table.freeze({ coins = 150 }),
		-- Le grand cadeau du 2e jour : une pioche exclusive, Épique garantie (ServerStorage/Recipes, Exclusives)
		table.freeze({ gear = "LuckyPickaxe", rarity = "Epic", traits = table.freeze({ "Lucky" }) }),
		table.freeze({ item = "HintScroll", amount = 2 }),
		table.freeze({ coins = 750 }),
		table.freeze({ item = "MinorLuckPotion", amount = 2 }),
		table.freeze({ item = "LuckPotion", amount = 1 }),
		table.freeze({ item = "AncientShard", amount = 2, coins = 1000 }),
	}),
	-- À la place d'un objet exclusif que le joueur possède déjà (semaines suivantes)
	DailyDuplicate = table.freeze({ coins = 1000 }),
})
