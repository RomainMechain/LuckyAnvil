--!strict
-- Test de RarityRoll : valeurs théoriques vs docs, cas limites, et 100 000 tirages par niveau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))

type Check = (ok: boolean, message: string) -> ()

local DRAWS = 100_000
local SEED = 12345

-- Table de docs/01_game_design.md (en %, arrondie à 0,1).
local DOC_TABLE: { [number]: { number } } = {
	[1] = { 59.3, 25.2, 10.3, 4.2, 1.0, 0.1 },
	[25] = { 43.2, 27.0, 16.2, 9.7, 3.3, 0.6 },
	[50] = { 30.1, 25.1, 20.0, 16.0, 7.2, 1.6 },
	[100] = { 14.0, 17.4, 20.9, 25.1, 17.0, 5.7 },
}
local DOC_TOLERANCE = 0.06 -- points de %, l'arrondi à 0,1 donne au plus 0,05

local function pct(x: number): string
	return string.format("%6.2f%%", x * 100)
end

return function(check: Check)
	-- 1. Les probabilités font 100 %
	for _, level in { 1, 25, 50, 100 } do
		local sum = 0
		for _, p in RarityRoll.probabilities(level, 0) do
			sum += p
		end
		check(math.abs(sum - 1) < 1e-9, `niveau {level} : somme des probabilités = 1`)
	end

	-- 2. Cas de contrôle de CLAUDE.md
	local mythicIndex = #Rarities.List
	local p50 = RarityRoll.probabilities(50, 0)[mythicIndex]
	check(math.abs(p50 - 0.016) < 0.0005, `niveau 50 sans bonus : Mythique {pct(p50)} ≈ 1,6 %`)
	local p9 = RarityRoll.probabilities(9, 0.06)[mythicIndex]
	check(math.abs(p9 - 0.0025) < 0.0001, `niveau 9 + Talisman (chance 1,24) : Mythique {pct(p9)} ≈ 0,25 %`)

	-- Chances affichées = vrai tirage, avec la relance des Communs et la rareté minimale
	local function same(a: { number }, b: { number }): boolean
		for i, p in a do
			if math.abs(p - b[i]) > 1e-9 then
				return false
			end
		end
		return true
	end
	check(same(RarityRoll.odds(9, 0.1), RarityRoll.probabilities(9, 0.1)), "odds sans effet = probabilités")
	local reroll = RarityRoll.odds(9, 0.06, 0.25)
	local base = RarityRoll.probabilities(9, 0.06)
	check(math.abs(reroll[1] - base[1] * (0.75 + 0.25 * base[1])) < 1e-9, "odds : Commun relancé une fois sur quatre")
	local floored = RarityRoll.odds(9, 0.06, 0.25, 2)
	check(
		floored[1] == 0 and floored[2] == 0 and math.abs(floored[3] - reroll[1] - reroll[2] - reroll[3]) < 1e-9,
		"odds : rareté minimale garantie"
	)
	local sum = 0
	for _, p in floored do
		sum += p
	end
	check(math.abs(sum - 1) < 1e-9, "odds : somme = 1")

	-- 3. Plafond et RNG truqués
	check(RarityRoll.luck(100, 5) == Rarities.Luck.Max, `chance plafonnée à {Rarities.Luck.Max}`)
	check(RarityRoll.roll(50, 0, function()
		return 0
	end).id == "Common", "rng = 0 → Common")
	check(RarityRoll.roll(1, 0, function()
		return 0.9999999
	end).id == "Mythic", "rng = 0,9999999 → Mythic")

	-- 4. Comparaison avec la table des docs, puis 100 000 tirages par niveau
	local rng = Random.new(SEED)
	local nextNumber = function()
		return rng:NextNumber()
	end

	for _, level in { 1, 25, 50, 100 } do
		local probs = RarityRoll.probabilities(level, 0)
		local counts: { number } = table.create(#Rarities.List, 0)
		for _ = 1, DRAWS do
			local rarity = RarityRoll.roll(level, 0, nextNumber)
			counts[rarity.index + 1] += 1
		end

		print(`\n  Niveau {level} ({DRAWS} tirages, graine {SEED})`)
		print("  Rareté       Théorique   Observé    Docs   Écart (σ)")
		for i, rarity in Rarities.List do
			local p = probs[i]
			local observed = counts[i] / DRAWS
			-- Écart en nombre d'écarts-types : au-delà de 4σ, le tirage est presque sûrement faux.
			local sigma = math.sqrt(p * (1 - p) / DRAWS)
			local z = (observed - p) / sigma
			local doc = DOC_TABLE[level][i]
			print(string.format("  %-10s  %s  %s  %5.1f%%   %+5.2f", rarity.name, pct(p), pct(observed), doc, z))
			check(math.abs(z) < 4, `niveau {level}, {rarity.name} : écart de {string.format("%.2f", z)}σ (< 4σ)`)
			check(
				math.abs(p * 100 - doc) <= DOC_TOLERANCE,
				`niveau {level}, {rarity.name} : théorique {pct(p)} vs docs {doc} %`
			)
		end
	end
end
