--!strict
-- Heure du jeu, calculée à partir de l'heure du serveur : fonctions pures (sauf now). Tous les clients et le serveur
-- trouvent la même heure sans rien échanger.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local World = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"))

local DAWN, DUSK = 6, 18 -- le soleil de Roblox se lève à 6 h et se couche à 18 h

local DayCycle = {}

-- serverTime (secondes, workspace:GetServerTimeNow()) → heure 0..24
function DayCycle.clock(serverTime: number): number
	local progress = (serverTime % World.DaySeconds) / World.DaySeconds
	local dayShare = 1 - World.NightShare
	if progress < dayShare then
		return DAWN + (DUSK - DAWN) * progress / dayShare
	end
	return (DUSK + (24 - DUSK + DAWN) * (progress - dayShare) / World.NightShare) % 24
end

-- Secondes de nuit d'étoiles filantes restantes (0 : pas d'étoiles). Une nuit tient dans un seul cycle : le cycle
-- commence à l'aube.
function DayCycle.starfall(serverTime: number): number
	local cycle = serverTime // World.DaySeconds
	local elapsed = serverTime % World.DaySeconds
	if cycle % World.StarfallEvery ~= 0 or elapsed < World.DaySeconds * (1 - World.NightShare) then
		return 0
	end
	return World.DaySeconds - elapsed
end

-- Temps du serveur décalé par la commande de test !time
function DayCycle.time(): number
	return workspace:GetServerTimeNow() + (tonumber(workspace:GetAttribute("DayOffset")) or 0)
end

-- Heure actuelle. L'attribut DayOffset de workspace (secondes, répliqué) décale l'heure : commande de test !time.
function DayCycle.now(): number
	return DayCycle.clock(DayCycle.time())
end

function DayCycle.isNight(clock: number): boolean
	return clock >= DUSK or clock < DAWN
end

-- 0 en plein jour, 1 en pleine nuit, transitions d'environ une heure de jeu à l'aube et au crépuscule
function DayCycle.darkness(clock: number): number
	local function smooth(a: number, b: number, x: number): number
		local t = math.clamp((x - a) / (b - a), 0, 1)
		return t * t * (3 - 2 * t)
	end
	if clock > 12 then
		return smooth(17.1, 18.5, clock)
	end
	return 1 - smooth(5.5, 6.8, clock)
end

return DayCycle
