--!strict
-- Tirage des traits d'un objet. Fonction pure, RNG injecté (même principe que RarityRoll).
-- Tirage pondéré SANS remise : un objet n'a jamais deux fois le même trait.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Traits = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Traits"))

export type Rng = () -> number -- renvoie un nombre dans [0, 1)

local TraitRoll = {}

-- Traits possibles pour une catégorie de recette (Weapon, Tool, Trinket).
function TraitRoll.candidates(category: string): { Traits.TraitDef }
	local result: { Traits.TraitDef } = {}
	for _, trait in Traits.List do
		if trait.appliesTo[category] then
			table.insert(result, trait)
		end
	end
	return result
end

-- Tire `count` traits distincts (moins s'il n'y a pas assez de candidats). Renvoie leurs ids.
function TraitRoll.roll(count: number, category: string, rng: Rng): { string }
	local pool = TraitRoll.candidates(category)
	local picked: { string } = {}
	for _ = 1, count do
		local total = 0
		for _, trait in pool do
			total += trait.weight
		end
		if total <= 0 then
			break
		end
		local r = rng() * total
		local index = #pool -- par défaut le dernier (arrondis flottants)
		for i, trait in pool do
			r -= trait.weight
			if r < 0 then
				index = i
				break
			end
		end
		table.insert(picked, pool[index].id)
		table.remove(pool, index)
	end
	return picked
end

return TraitRoll
