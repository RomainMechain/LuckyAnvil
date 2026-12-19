--!strict
-- XP et niveaux des métiers. Version minimale : gain d'XP et passage de niveau.
-- Les paliers (tous les 5 / 25 niveaux) et l'accès aux zones viendront à l'étape Progression.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Professions = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Professions"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local ProgressionService = {}

-- XP pour passer du niveau n à n+1 = 25 × n^1.5 (arrondi : niveau 10 → 791, comme dans les docs).
function ProgressionService.xpToNext(level: number): number
	return math.round(Professions.XpBase * level ^ Professions.XpExponent)
end

function ProgressionService.getLevel(profile: DataService.Profile, professionId: string): number
	return profile.professions[professionId].level
end

-- Ajoute de l'XP et gère les passages de niveau. Renvoie le nombre de niveaux gagnés.
function ProgressionService.addXp(
	player: Player,
	profile: DataService.Profile,
	professionId: string,
	amount: number
): number
	local progress = profile.professions[professionId]
	assert(progress, `Métier inconnu : {professionId}`)
	progress.xp += amount
	local gained = 0
	while progress.level < Professions.MaxLevel and progress.xp >= ProgressionService.xpToNext(progress.level) do
		progress.xp -= ProgressionService.xpToNext(progress.level)
		progress.level += 1
		gained += 1
	end
	if gained > 0 then
		print(`[Progression] {player.Name} passe {professionId} niveau {progress.level} !`)
	end
	return gained
end

-- Fixe directement un niveau (outils de développement).
function ProgressionService.setLevel(profile: DataService.Profile, professionId: string, level: number)
	local progress = profile.professions[professionId]
	assert(progress, `Métier inconnu : {professionId}`)
	progress.level = math.clamp(math.floor(level), 1, Professions.MaxLevel)
	progress.xp = 0
end

return ProgressionService
