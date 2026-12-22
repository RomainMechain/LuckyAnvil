--!strict
-- Formule de chance (docs/01_game_design.md, « Système de rareté »).
--   chance  = min(Max, Base + PerLevel × niveau + bonus)
--   poids_i = base_i × chance^i   (Commun i = 0 ... Mythique i = 5), puis normalisation.
--
-- Fonctions pures : aucun état, aucun appel au hasard caché. Le tirage reçoit son RNG en paramètre,
-- ce qui permet de le tester avec une graine fixe ou un RNG truqué (toujours 0, toujours 0.9999...).
-- Côté serveur : RarityRoll.roll(niveau, bonus, function() return rng:NextNumber() end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))

export type Rng = () -> number -- renvoie un nombre dans [0, 1)

local RarityRoll = {}

-- Multiplicateur de chance, plafonné.
function RarityRoll.luck(level: number, bonus: number): number
	local luck = Rarities.Luck.Base + Rarities.Luck.PerLevel * level + bonus
	return math.min(luck, Rarities.Luck.Max)
end

-- Probabilités de chaque rareté (même ordre que Rarities.List), somme = 1.
function RarityRoll.probabilities(level: number, bonus: number): { number }
	return RarityRoll.probabilitiesForLuck(RarityRoll.luck(level, bonus))
end

-- Même calcul à partir d'un multiplicateur de chance déjà connu (ex. renvoyé par le serveur après un craft).
function RarityRoll.probabilitiesForLuck(luck: number): { number }
	local weights: { number } = {}
	local total = 0
	for i, rarity in Rarities.List do
		local w = rarity.baseChance * luck ^ rarity.index
		weights[i] = w
		total += w
	end
	for i, w in weights do
		weights[i] = w / total
	end
	return weights
end

-- Chances réelles d'un objet forgé, telles que CraftService le tire : `rerollCommon` = chance de relancer un Commun
-- (Talisman), `minIndex` = rareté minimale garantie par la recette.
function RarityRoll.odds(level: number, bonus: number, rerollCommon: number?, minIndex: number?): { number }
	local base = RarityRoll.probabilities(level, bonus)
	local rerolled = base[1] * (rerollCommon or 0)
	local odds: { number } = {}
	for i, p in base do
		odds[i] = p + rerolled * p
	end
	odds[1] -= rerolled
	local floor = (minIndex or 0) + 1
	for i = 1, floor - 1 do
		odds[floor] += odds[i]
		odds[i] = 0
	end
	return odds
end

-- « 0.11163% » : précision demandée par Roblox quand de la chance a été achetée (4 chiffres après le premier non nul)
function RarityRoll.formatExact(p: number): string
	return string.format("%.5f%%", p * 100)
end

-- Tire une rareté.
function RarityRoll.roll(level: number, bonus: number, rng: Rng): Rarities.RarityDef
	local probs = RarityRoll.probabilities(level, bonus)
	local r = rng()
	local cumulative = 0
	for i, p in probs do
		cumulative += p
		if r < cumulative then
			return Rarities.List[i]
		end
	end
	-- Arrondis flottants : si r tombe au-delà de la somme (≈ 1), on renvoie la dernière rareté.
	return Rarities.List[#Rarities.List]
end

return RarityRoll
