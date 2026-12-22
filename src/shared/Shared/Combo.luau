--!strict
-- Combo de récolte : fonctions pures, utilisées par le serveur (règles, dégâts) et par le client (cadence,
-- geste à jouer). Chaque coup porté avant la fin de la fenêtre allonge le combo et accélère la cadence ;
-- un coup sur le point faible compte double ; un coup sur HeavyEvery est un coup lourd.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy")).Harvest.Combo

export type State = {
	count: number, -- longueur du combo (0 = pas de combo)
	hits: number, -- coups portés dans ce combo : choisit le geste
	last: number, -- heure du dernier coup
}

local Combo = {}

function Combo.new(): State
	return { count = 0, hits = 0, last = -math.huge }
end

-- Combo encore en cours à cette heure ?
function Combo.active(state: State, now: number): boolean
	return state.count > 0 and now - state.last <= Rules.Window
end

-- Secondes minimales entre le dernier coup et le suivant
function Combo.interval(state: State, now: number, base: number): number
	local count = if Combo.active(state, now) then state.count else 0
	return base * (1 - Rules.Speedup * math.min(count, Rules.Max) / Rules.Max)
end

-- Numéro du geste du prochain coup (1..HeavyEvery) ; HeavyEvery = coup lourd
function Combo.nextGesture(state: State, now: number): number
	local hits = if Combo.active(state, now) then state.hits else 0
	return hits % Rules.HeavyEvery + 1
end

function Combo.isHeavy(gesture: number): boolean
	return gesture == Rules.HeavyEvery
end

-- Nouvel état après un coup
function Combo.hit(state: State, now: number, weak: boolean): State
	local active = Combo.active(state, now)
	local count = (if active then state.count else 0) + (if weak then 2 else 1)
	return {
		count = math.min(count, Rules.Max),
		hits = (if active then state.hits else 0) + 1,
		last = now,
	}
end

return Combo
