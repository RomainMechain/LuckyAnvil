--!strict
-- Test de DayCycle : l'heure avance sans saut, et la part de nuit est celle de Config/World.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DayCycle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DayCycle"))
local World = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	local night, continuous, inRange = 0, true, true
	local previous = DayCycle.clock(0)
	for second = 1, World.DaySeconds do
		local clock = DayCycle.clock(second)
		local step = (clock - previous) % 24
		continuous = continuous and step > 0 and step < 0.1
		inRange = inRange and clock >= 0 and clock < 24
		if DayCycle.isNight(clock) then
			night += 1
		end
		previous = clock
	end
	check(continuous, "DayCycle : l'heure avance sans saut")
	check(inRange, "DayCycle : heure toujours entre 0 et 24")
	check(
		math.abs(night / World.DaySeconds - World.NightShare) < 0.01,
		`DayCycle : part de nuit {night / World.DaySeconds}`
	)
	-- Étoiles filantes : seulement la nuit, une nuit sur StarfallEvery
	local onlyNight, starry = true, 0
	for second = 0, World.DaySeconds * World.StarfallEvery - 1, 5 do
		if DayCycle.starfall(second) > 0 then
			starry += 5
			onlyNight = onlyNight and DayCycle.isNight(DayCycle.clock(second))
		end
	end
	check(onlyNight, "Étoiles filantes : seulement la nuit")
	check(
		math.abs(starry - World.DaySeconds * World.NightShare) <= 10,
		`Étoiles filantes : une nuit entière par cycle ({starry} s)`
	)
	check(DayCycle.darkness(12) == 0 and DayCycle.darkness(0) == 1, "DayCycle : plein jour à midi, nuit à minuit")
end
