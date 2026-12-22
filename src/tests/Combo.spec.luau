--!strict
-- Test du combo de récolte : cadence, coup lourd, point faible, fin du combo.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Combo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combo"))
local Rules = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy")).Harvest.Combo

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	local state = Combo.new()
	check(Combo.interval(state, 0, 1) == 1, "Combo : cadence normale sans combo")
	check(Combo.nextGesture(state, 0) == 1, "Combo : premier geste")

	local gestures = {}
	for i = 1, 6 do
		table.insert(gestures, Combo.nextGesture(state, i * 0.1))
		state = Combo.hit(state, i * 0.1, false)
	end
	check(state.count == 6 and state.hits == 6, "Combo : un coup = +1")
	check(table.concat(gestures) == "123123", "Combo : gestes 1, 2, 3 (lourd) en boucle")
	check(Combo.isHeavy(3) and not Combo.isHeavy(1), "Combo : le dernier geste est lourd")
	check(Combo.interval(state, 0.7, 1) < 1, "Combo : la cadence accélère")

	local weak = Combo.hit(state, 0.7, true)
	check(weak.count == 8 and weak.hits == 7, "Combo : le point faible compte double")
	for i = 1, 30 do
		weak = Combo.hit(weak, 0.7 + i * 0.1, true)
	end
	check(weak.count == Rules.Max, "Combo : plafonné")
	check(math.abs(Combo.interval(weak, weak.last, 1) - (1 - Rules.Speedup)) < 1e-9, "Combo : cadence maximale")

	local late = weak.last + Rules.Window + 0.01
	check(not Combo.active(weak, late) and Combo.interval(weak, late, 1) == 1, "Combo : fini après la fenêtre")
	check(Combo.hit(weak, late, false).count == 1, "Combo : repart à 1")
end
