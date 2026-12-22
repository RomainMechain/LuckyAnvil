--!strict
-- Pages retrouvées du livre du maître : ce que rapporte CHAQUE recette cachée découverte, pour toujours.
-- Tout dépend seulement du NOMBRE de secrets trouvés : ce module est lisible par le client, il ne dit rien des
-- recettes elles-mêmes (celles-ci restent dans ServerStorage/Recipes). PROVISOIRE : chiffres à ajuster.

export type Milestone = {
	count: number,
	title: string, -- titre affiché au-dessus du joueur
	reward: string, -- texte affiché
	luck: number?,
	harvest: number?, -- 0,10 = +10 % de dégâts de récolte
	bag: number?, -- places de sac
	sell: number?, -- 0,25 = +25 % sur les ventes au marchand
}

export type Bonuses = { luck: number, harvest: number, bag: number, sell: number, title: string? }

local Secrets = {}

-- Bonus de chaque page
Secrets.PerPage = table.freeze({ luck = 0.01, harvest = 0.02 })

Secrets.Milestones = table.freeze({
	table.freeze({ count = 1, title = "Page Finder", reward = "+5 bag slots", bag = 5 }),
	table.freeze({
		count = 3,
		title = "Keeper of Pages",
		reward = "+10 bag slots, +10% mining power",
		bag = 10,
		harvest = 0.1,
	}),
	table.freeze({
		count = 6,
		title = "Flame Rekindler",
		reward = "+0.05 luck, +10% sell price",
		luck = 0.05,
		sell = 0.1,
	}),
	table.freeze({
		count = 10,
		title = "Master of the Great Anvil",
		reward = "+0.10 luck, +15% sell price, +15 bag slots",
		luck = 0.1,
		sell = 0.15,
		bag = 15,
	}),
} :: { Milestone })

-- Bonus cumulés pour `count` secrets trouvés
function Secrets.bonuses(count: number): Bonuses
	local total: Bonuses = {
		luck = Secrets.PerPage.luck * count,
		harvest = Secrets.PerPage.harvest * count,
		bag = 0,
		sell = 0,
		title = nil,
	}
	for _, milestone in Secrets.Milestones do
		if count >= milestone.count then
			total.luck += milestone.luck or 0
			total.harvest += milestone.harvest or 0
			total.bag += milestone.bag or 0
			total.sell += milestone.sell or 0
			total.title = milestone.title
		end
	end
	return total
end

-- Prochain palier (nil quand tout est trouvé)
function Secrets.nextMilestone(count: number): Milestone?
	for _, milestone in Secrets.Milestones do
		if count < milestone.count then
			return milestone
		end
	end
	return nil
end

return table.freeze(Secrets)
