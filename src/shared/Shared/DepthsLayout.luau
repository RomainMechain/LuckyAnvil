--!strict
-- Plan d'une salle des Profondeurs : fonction pure (RNG injecté), différente à chaque descente.
-- Une salle est une union de cercles creusés dans la roche, moins quelques piliers. Le joueur arrive en (0, 0) et
-- marche vers -Z ; les trois portes et la corde sont dans la paroi du dernier cercle.
-- Le serveur transforme ce plan en terrain et en modèles (DepthsRooms).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Depths = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Depths"))

export type Rng = () -> number
export type Circle = { x: number, z: number, r: number }
export type Spot = { x: number, z: number, angle: number } -- angle en radians, 0 = regarde vers -Z
export type Layout = {
	template: string,
	circles: { Circle },
	pillars: { Circle }, -- roche laissée au milieu
	doors: { Spot }, -- toujours trois, de gauche à droite
	rope: Spot,
	centre: Spot, -- gardien, coffre
	nodes: { Spot },
	decor: { Spot }, -- le long des parois
	height: number, -- hauteur de voûte
}

type Template = { name: string, circles: { Circle }, pillars: { Circle }?, height: number }

local DOOR_ANGLES = { math.rad(38), 0, math.rad(-38) } -- vus depuis l'entrée : gauche, face, droite
local ROPE_ANGLE = math.rad(84)
local NODE_WALL = 6 -- distances minimales d'un nœud
local NODE_DOOR = 13
local NODE_SPAWN = 11
local DECOR_SPAWN = 9
local NODE_SPACING = 9.5
local TUNNEL = 7 -- longueur du couloir derrière chaque porte

-- Deux cercles qui se suivent se recouvrent d'au moins 9 studs : le passage reste large, même au pouce sur mobile
local VEINS: { Template } = {
	{
		name = "Hall",
		circles = { { x = 0, z = -4, r = 15 }, { x = 4, z = -30, r = 22 }, { x = 0, z = -62, r = 27 } },
		height = 24,
	},
	{
		name = "Snake",
		circles = {
			{ x = 0, z = -4, r = 15 },
			{ x = 13, z = -22, r = 18 },
			{ x = -8, z = -42, r = 20 },
			{ x = 0, z = -72, r = 27 },
		},
		height = 20,
	},
	{
		name = "Fork",
		circles = {
			{ x = 0, z = -4, r = 17 },
			{ x = -15, z = -25, r = 18 },
			{ x = 15, z = -25, r = 18 },
			{ x = 0, z = -58, r = 28 },
		},
		pillars = { { x = 0, z = -30, r = 6 } },
		height = 20,
	},
	{
		name = "Pillars",
		circles = { { x = 0, z = -4, r = 16 }, { x = 0, z = -44, r = 33 } },
		pillars = { { x = -13, z = -32, r = 5 }, { x = 14, z = -40, r = 6 }, { x = -10, z = -56, r = 5 } },
		height = 26,
	},
}
local ARENA: Template = {
	name = "Arena",
	circles = { { x = 0, z = -4, r = 14 }, { x = 0, z = -44, r = 34 } },
	height = 30,
}
local NOOK: Template = {
	name = "Nook",
	circles = { { x = 0, z = -4, r = 13 }, { x = 0, z = -34, r = 26 } },
	height = 20,
}

local DepthsLayout = { TunnelLength = TUNNEL }

local function distance(ax: number, az: number, bx: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

-- Distance à la paroi la plus proche : positive dans la salle, négative dans la roche
function DepthsLayout.clearance(layout: Layout, x: number, z: number): number
	local best = -math.huge
	for _, circle in layout.circles do
		best = math.max(best, circle.r - distance(x, z, circle.x, circle.z))
	end
	for _, pillar in layout.pillars do
		best = math.min(best, distance(x, z, pillar.x, pillar.z) - pillar.r)
	end
	return best
end

function DepthsLayout.generate(kind: Depths.DoorKind, nodeCount: number, rng: Rng): Layout
	local template = if kind == "Guardian"
		then ARENA
		elseif kind == "Mystery" then NOOK
		else VEINS[math.min(#VEINS, 1 + math.floor(rng() * #VEINS))]
	local mirror = if rng() < 0.5 then -1 else 1
	local function copy(circles: { Circle }?): { Circle }
		local list = {}
		for _, circle in circles or {} do
			table.insert(list, { x = circle.x * mirror, z = circle.z, r = circle.r })
		end
		return list
	end
	local circles = copy(template.circles)
	local last = circles[#circles]

	-- Point de la paroi du dernier cercle, dans la direction donnée ; la façade regarde le centre
	local function onWall(angle: number, inset: number): Spot
		local radius = last.r - inset
		return { x = last.x - math.sin(angle) * radius, z = last.z - math.cos(angle) * radius, angle = angle + math.pi }
	end
	local doors = {}
	for i, angle in DOOR_ANGLES do
		doors[i] = onWall(angle, 1)
	end
	local layout: Layout = {
		template = template.name,
		circles = circles,
		pillars = copy(template.pillars),
		doors = doors,
		rope = onWall(ROPE_ANGLE * mirror, 6),
		centre = { x = last.x, z = last.z, angle = math.pi },
		nodes = {},
		decor = {},
		height = template.height,
	}

	local minX, maxX, minZ = math.huge, -math.huge, math.huge
	for _, circle in circles do
		minX = math.min(minX, circle.x - circle.r)
		maxX = math.max(maxX, circle.x + circle.r)
		minZ = math.min(minZ, circle.z - circle.r)
	end
	local function farFrom(spots: { Spot }, x: number, z: number, min: number): boolean
		for _, spot in spots do
			if distance(x, z, spot.x, spot.z) < min then
				return false
			end
		end
		return true
	end
	local function free(x: number, z: number, doorGap: number): boolean
		return distance(x, z, 0, 0) >= NODE_SPAWN
			and farFrom(layout.doors, x, z, doorGap)
			and distance(x, z, layout.rope.x, layout.rope.z) >= 8
			and (kind == "Vein" or distance(x, z, layout.centre.x, layout.centre.z) >= 13)
	end

	-- Nœuds : au hasard, en relâchant l'espacement si la salle est trop pleine
	local spacing = NODE_SPACING
	for attempt = 1, 600 do
		if #layout.nodes >= nodeCount then
			break
		end
		if attempt % 150 == 0 then
			spacing -= 1
		end
		local x = minX + rng() * (maxX - minX)
		local z = minZ + rng() * -minZ
		if
			DepthsLayout.clearance(layout, x, z) >= NODE_WALL
			and free(x, z, NODE_DOOR)
			and farFrom(layout.nodes, x, z, spacing)
		then
			table.insert(layout.nodes, { x = x, z = z, angle = rng() * math.pi * 2 })
		end
	end

	-- Décor : contre les parois, sans gêner les nœuds ni les portes, et jamais devant la caméra à l'arrivée
	for _ = 1, 260 do
		if #layout.decor >= 18 then
			break
		end
		local x = minX + rng() * (maxX - minX)
		local z = minZ + rng() * (-DECOR_SPAWN - minZ)
		local clear = DepthsLayout.clearance(layout, x, z)
		if
			clear >= 1.5
			and clear <= 5
			and farFrom(layout.doors, x, z, 10)
			and distance(x, z, layout.rope.x, layout.rope.z) >= 9
			and farFrom(layout.nodes, x, z, 6)
			and farFrom(layout.decor, x, z, 7.5)
		then
			table.insert(layout.decor, { x = x, z = z, angle = rng() * math.pi * 2 })
		end
	end
	return layout
end

return DepthsLayout
