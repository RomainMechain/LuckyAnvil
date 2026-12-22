--!strict
-- Commandes du village (tableau près de la forge) : livrer des ressources ou des objets contre des pièces et de
-- l'XP. PROVISOIRE : les docs ne donnent que l'idée de « quêtes simples », sans chiffres.
return table.freeze({
	Count = 3, -- commandes affichées en même temps
	NewOrderSeconds = 180, -- attente avant la commande suivante, après une livraison
	RewardMult = 1.8, -- pièces = prix de vente × ce multiplicateur
	XpPerCoin = 0.25, -- XP (Mineur pour une ressource, Forgeron pour un objet forgé) par pièce gagnée
	MinXp = 10,
	-- Quantité demandée : entre Min et Max unités pour les ressources, moins pour ce qui se forge
	Resource = table.freeze({ Min = 8, Max = 20 }),
	Intermediate = table.freeze({ Min = 2, Max = 5 }),
	Clients = table.freeze({ "Bram", "Olga", "Fenn", "Pip", "Mira", "Tova", "Dorn" }),
})
