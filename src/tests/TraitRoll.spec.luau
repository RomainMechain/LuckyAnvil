--!strict
-- Test du tirage des traits : nombre, pas de doublon, filtre par catégorie, fréquence d'un trait rare.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Traits = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Traits"))
local TraitRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TraitRoll"))

type Check = (ok: boolean, message: string) -> ()

local DRAWS = 100_000

return function(check: Check)
	local rng = Random.new(777)
	local nextNumber = function()
		return rng:NextNumber()
	end

	check(#TraitRoll.roll(0, "Weapon", nextNumber) == 0, "0 trait demandé → aucun")
	check(#TraitRoll.roll(3, "Weapon", nextNumber) == 3, "3 traits demandés → 3")
	local trinketCount = #TraitRoll.candidates("Trinket")
	check(
		#TraitRoll.roll(10, "Trinket", nextNumber) == trinketCount,
		`plus de traits que de candidats → {trinketCount} (tous)`
	)
	check(#TraitRoll.roll(2, "Intermediate", nextNumber) == 0, "intermédiaire → aucun trait")

	-- Pas de doublon, et jamais de trait d'outil sur une arme
	local duplicates, wrongCategory = 0, 0
	for _ = 1, 10_000 do
		local seen: { [string]: boolean } = {}
		for _, id in TraitRoll.roll(3, "Weapon", nextNumber) do
			if seen[id] then
				duplicates += 1
			end
			seen[id] = true
			if not Traits.ById[id].appliesTo.Weapon then
				wrongCategory += 1
			end
		end
	end
	check(duplicates == 0, `aucun doublon sur 10 000 tirages de 3 traits ({duplicates})`)
	check(wrongCategory == 0, `aucun trait hors catégorie ({wrongCategory})`)

	-- Fréquence de Divine sur un tirage d'un trait d'arme ≈ poids / total
	local total = 0
	for _, trait in TraitRoll.candidates("Weapon") do
		total += trait.weight
	end
	local p = Traits.ById.Divine.weight / total
	local count = 0
	for _ = 1, DRAWS do
		if TraitRoll.roll(1, "Weapon", nextNumber)[1] == "Divine" then
			count += 1
		end
	end
	local observed = count / DRAWS
	local z = (observed - p) / math.sqrt(p * (1 - p) / DRAWS)
	print(
		string.format(
			"  Divine sur une arme : théorique %.3f%%, observé %.3f%% (%+.2fσ)",
			p * 100,
			observed * 100,
			z
		)
	)
	check(math.abs(z) < 4, `fréquence de Divine conforme ({string.format("%.2f", z)}σ)`)
end
