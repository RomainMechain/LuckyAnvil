--!strict
-- Profondeurs : huile, butin gardé, tirages, zones de frappe, et salles toujours praticables.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Depths = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Depths"))
local DepthsRules = require(Shared:WaitForChild("DepthsRules"))
local DepthsLayout = require(Shared:WaitForChild("DepthsLayout"))

type Check = (ok: boolean, message: string) -> ()

-- Inonde la salle depuis l'arrivée en gardant 3 studs de marge aux parois : renvoie un test « ce point est atteint »
local function reachable(layout: DepthsLayout.Layout): (x: number, z: number, near: number) -> boolean
	local STEP = 2
	local seen: { [string]: boolean } = { ["0,0"] = true }
	local points = { { 0, 0 } }
	local head = 1
	while head <= #points do
		local x, z = points[head][1], points[head][2]
		head += 1
		for _, move in { { STEP, 0 }, { -STEP, 0 }, { 0, STEP }, { 0, -STEP } } do
			local nx, nz = x + move[1], z + move[2]
			local key = `{nx},{nz}`
			if not seen[key] and DepthsLayout.clearance(layout, nx, nz) >= 3 then
				seen[key] = true
				table.insert(points, { nx, nz })
			end
		end
	end
	return function(x, z, near)
		for _, point in points do
			if math.sqrt((point[1] - x) ^ 2 + (point[2] - z) ^ 2) <= near then
				return true
			end
		end
		return false
	end
end

return function(check: Check)
	local random = Random.new(11)
	local function rng(): number
		return random:NextNumber()
	end

	-- Huile
	check(math.abs(DepthsRules.secondsLeft(1, 1) - Depths.OilSeconds) < 0.01, "Profondeurs : durée de base de l'huile")
	check(DepthsRules.burnPerSecond(6) > DepthsRules.burnPerSecond(1), "Profondeurs : l'huile brûle plus vite en bas")
	check(DepthsRules.secondsLeft(-1, 3) == 0, "Profondeurs : jamais de temps négatif")

	-- Butin gardé
	local value = { Copper = 3, Silver = 20, AncientShard = 500 }
	local function valueOf(id: string): number
		return value[id] or 0
	end
	local loot = { Copper = 5, Silver = 7, AncientShard = 1 }
	local kept = DepthsRules.keepHalf(loot, valueOf)
	check(DepthsRules.count(kept) == 7, "Profondeurs : la moitié du butin est gardée (13 -> 7)")
	check(kept.AncientShard == 1, "Profondeurs : l'unité impaire la plus précieuse est gardée")
	check(next(DepthsRules.keepHalf({}, valueOf)) == nil, "Profondeurs : rien à garder")
	local fair = true
	for _ = 1, 200 do
		local bag = { Copper = math.floor(rng() * 9), Silver = math.floor(rng() * 9), Iron = math.floor(rng() * 9) }
		local half = DepthsRules.keepHalf(bag, valueOf)
		fair = fair and DepthsRules.count(half) == math.ceil(DepthsRules.count(bag) / 2)
		for id, qty in half do
			fair = fair and qty <= bag[id]
		end
	end
	check(fair, "Profondeurs : toujours la moitié, jamais plus que le butin")

	-- Record
	check(DepthsRules.recordCoins(0, 2) == Depths.RecordCoins * 3, "Profondeurs : pièces des étages 1 et 2")
	check(DepthsRules.recordCoins(4, 3) == 0, "Profondeurs : rien sans nouveau record")
	check(DepthsRules.recordFlasks(0, 4) == 0, "Profondeurs : pas de fiole avant l'étage 5")
	check(DepthsRules.recordFlasks(4, 5) == 1, "Profondeurs : une fiole au record de l'étage 5")
	check(DepthsRules.recordFlasks(5, 9) == 0, "Profondeurs : la même fiole n'est pas redonnée")
	check(DepthsRules.recordFlasks(3, 11) == 2, "Profondeurs : deux paliers d'un coup")
	check(DepthsRules.recordFlasks(12, 6) == 0, "Profondeurs : rien sans record")
	check(
		DepthsRules.secondsLeft(Depths.Flask.Oil, 10) > 45,
		"Profondeurs : une fiole laisse le temps de remonter, même en bas"
	)

	-- Tirages
	local pures = { 0, 0 }
	for _ = 1, 20000 do
		for i, floor in { 1, 8 } do
			if DepthsRules.variant(floor, 1, 1, rng) ~= "Normal" then
				pures[i] += 1
			end
		end
	end
	check(pures[2] > pures[1] * 2, "Profondeurs : bien plus de nœuds Purs en bas")
	local ores = DepthsRules.nodeOres(4, "Iron", 8, rng)
	local iron = 0
	for _, id in ores do
		iron += if id == "Iron" then 1 else 0
	end
	check(#ores == 8 and iron >= 6, "Profondeurs : le minerai annoncé domine")
	check(DepthsRules.theme(1).id == "Caves" and DepthsRules.theme(40).id == "Ruins", "Profondeurs : thèmes")
	check(
		DepthsRules.telegraph(99) == Depths.Guardian.TelegraphMin
			and DepthsRules.attackInterval(99, 1) == Depths.Guardian.IntervalMin,
		"Profondeurs : le gardien reste esquivable"
	)

	-- Zones de frappe
	local circle: DepthsRules.Shape = { kind = "Circle", x = 0, z = 0, r = 5 }
	check(DepthsRules.hits(circle, 4, 0, 0) and not DepthsRules.hits(circle, 6, 0, 0), "Zone : cercle")
	check(not DepthsRules.hits(circle, 4.5, 0, -1), "Zone : marge en faveur du joueur")
	local ring: DepthsRules.Shape = { kind = "Ring", x = 0, z = 0, r = 20, inner = 10 }
	check(DepthsRules.hits(ring, 15, 0, 0) and not DepthsRules.hits(ring, 5, 0, 0), "Zone : anneau")
	local strip: DepthsRules.Shape = { kind = "Strip", x = 0, z = 0, r = 20, inner = 3, angle = 0 }
	check(DepthsRules.hits(strip, 2, -10, 0), "Zone : la bande part vers -Z")
	check(not DepthsRules.hits(strip, 0, 10, 0) and not DepthsRules.hits(strip, 5, -10, 0), "Zone : hors de la bande")
	local turned: DepthsRules.Shape = { kind = "Strip", x = 0, z = 0, r = 20, inner = 3, angle = math.pi / 2 }
	check(DepthsRules.hits(turned, -10, 0, 0), "Zone : bande tournée d'un quart de tour vers -X")

	-- Attaques du gardien
	local fair2, aimed = true, true
	local previous: string? = nil
	for i = 1, 200 do
		local attack = DepthsRules.pickAttack(1 + i % 9, previous, rng)
		fair2 = fair2 and attack.id ~= previous and attack.fromFloor <= 1 + i % 9
		previous = attack.id
		local shapes = DepthsRules.attack(attack, 0, 0, 6, -8, rng)
		if attack.id ~= "Wave" then -- le joueur doit bouger ; l'anneau, lui, laisse le corps à corps à l'abri
			local hit = false
			for _, shape in shapes do
				hit = hit or DepthsRules.hits(shape, 6, -8, 0)
			end
			aimed = aimed and hit
		else
			aimed = aimed and not DepthsRules.hits(shapes[1], 6, -8, -Depths.Guardian.Leniency)
		end
	end
	check(fair2, "Gardien : attaques de l'étage, jamais deux fois de suite")
	check(aimed, "Gardien : les zones visent bien le joueur")

	-- Salles : tout est placé et accessible à pied
	local placed, walkable, templates = true, true, {} :: { [string]: boolean }
	for i = 1, 90 do
		local kind: Depths.DoorKind = if i % 3 == 0 then "Vein" elseif i % 3 == 1 then "Guardian" else "Mystery"
		if i > 45 then
			kind = "Vein"
		end
		local count = DepthsRules.nodeCount(5, kind, rng)
		local layout = DepthsLayout.generate(kind, count, rng)
		templates[layout.template] = true
		placed = placed and #layout.nodes == count and #layout.doors == 3 and #layout.decor >= 3
		local reach = reachable(layout)
		for _, node in layout.nodes do
			walkable = walkable and reach(node.x, node.z, 5)
		end
		for _, door in layout.doors do
			walkable = walkable and reach(door.x, door.z, 4)
		end
		walkable = walkable and reach(layout.rope.x, layout.rope.z, 4)
	end
	check(placed, "Salles : tous les nœuds trouvent leur place")
	check(walkable, "Salles : nœuds, portes et corde accessibles")
	local seen = 0
	for _ in templates do
		seen += 1
	end
	check(seen == 6, "Salles : les six plans sortent")
end
