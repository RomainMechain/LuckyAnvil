--!strict
-- Forme du terrain, calculée à partir de MapLayout : fonctions pures (hauteur et matériau d'un point), puis
-- écriture par blocs de voxels (Terrain:WriteVoxelChannels). Utilisé par MapBuilder en mode édition.

local ServerStorage = game:GetService("ServerStorage")

local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))

local M = Enum.Material
local T = MapLayout.Terrain
local CELL = 4

local TerrainShape = {}

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function distance(x: number, z: number, p: Vector3): number
	return math.sqrt((x - p.X) ^ 2 + (z - p.Z) ^ 2)
end

local function segmentDistance(x: number, z: number, a: Vector3, b: Vector3): number
	local dx, dz = b.X - a.X, b.Z - a.Z
	local t = math.clamp(((x - a.X) * dx + (z - a.Z) * dz) / math.max(dx * dx + dz * dz, 1e-6), 0, 1)
	return math.sqrt((x - a.X - dx * t) ^ 2 + (z - a.Z - dz * t) ^ 2)
end

function TerrainShape.lineDistance(x: number, z: number, points: { Vector3 }): number
	local best = math.huge
	for i = 1, #points - 1 do
		best = math.min(best, segmentDistance(x, z, points[i], points[i + 1]))
	end
	return best
end

local lineDistance = TerrainShape.lineDistance

local function fbm(x: number, z: number, size: number): number
	return math.noise(x / size, z / size, 7.3) + 0.5 * math.noise(x / size * 2.1, z / size * 2.1, 3.1)
end

-- Distance à l'eau (bord de la rivière ou du lac) : négative dans l'eau
function TerrainShape.waterDistance(x: number, z: number): number
	local wobble = math.noise(x / 24, z / 24, 1.7) * 6
	local river = lineDistance(x, z, T.river) - T.riverWidth + wobble
	local lake = distance(x, z, T.lake.center) - T.lake.radius + wobble * 1.6
	return math.min(river, lake)
end

local function canyonDistance(x: number, z: number): number
	local c = T.canyon
	return math.min(lineDistance(x, z, c.path), lineDistance(x, z, c.branch)) + math.noise(x / 13, z / 13, 9.2) * 6
end

function TerrainShape.height(x: number, z: number): number
	local d = math.sqrt(x * x + z * z)
	-- Collines douces hors du village
	local open = smooth(T.village, T.village + 50, d)
	local h = 2 + open * math.max(-0.5, fbm(x, z, 95) * 10 + 1)
	-- Montagnes qui ferment la vallée : crêtes
	local edge = T.edge + math.noise(x / 120, z / 120, 5.5) * 34
	local up = smooth(-12, 95, d - edge)
	if up > 0 then
		local ridge = 1 - math.abs(math.noise(x / 85, z / 85, 2.2)) * 2
		h += up * (58 + 72 * ridge + math.noise(x / 22, z / 22, 4.4) * 12)
	end

	-- Montagne de la mine : face abrupte au-dessus du portail
	local mine = T.mine
	local dm = distance(x, z, mine.center)
	local bulk = 1 - smooth(mine.radius * 0.45, mine.radius * 1.25, dm + math.noise(x / 26, z / 26, 8.8) * 14)
	if bulk > 0 then
		local behind = smooth(0, 34, mine.face - z + math.noise(x / 11, 0, 3.3) * 2)
		h = math.max(h, bulk * mine.height * (0.25 + 0.75 * behind) * smooth(-2, 6, mine.face - z))
	end

	for _, flat in T.flats do
		local t = 1 - smooth(flat.radius, flat.radius + 26, distance(x, z, flat.center))
		h = lerp(h, flat.height, t)
	end

	-- Carrière : gradins taillés dans la montagne, à l'est du carreau
	local q = T.quarry
	local dq = distance(x, z, q.center) + math.noise(x / 17, z / 17, 6.1) * 5
	if dq < q.radius then
		h = 2
	elseif dq < q.radius + q.tread * q.steps + 20 then
		local east = (x - q.center.X) / math.max(dq, 1)
		local step = math.min(math.floor((dq - q.radius) / q.tread) + 1, q.steps) * q.step + 2
		h = lerp(h, math.max(2, step), smooth(-0.45, -0.05, east))
	end

	-- Canyon : plateau ocre entaillé par un chemin sinueux
	local c = T.canyon
	local plateau = 1 - smooth(c.radius - 26, c.radius, distance(x, z, c.center) + math.noise(x / 30, z / 30, 1.1) * 12)
	if plateau > 0 then
		local wall = smooth(17, 25, canyonDistance(x, z))
		local top = c.wall + math.noise(x / 28, z / 28, 6.6) * 12
		-- la paroi monte en deux marches (strates)
		local strata = if wall < 0.5 then wall else wall * 0.85 + 0.15
		h = lerp(h, math.max(lerp(2.5, top, strata), if wall > 0.95 then h else 0), plateau)
	end

	-- Rivière et lac
	local w = TerrainShape.waterDistance(x, z)
	if w < 14 then
		h = lerp(-9, h, smooth(-7, 14, w))
	end
	return h
end

local function isPlaza(x: number, z: number): boolean
	return distance(x, z, MapLayout.Hub.center) < MapLayout.Hub.radius + math.noise(x / 9, z / 9, 2) * 2
end

-- Route au point (x, z) : la route et la distance au bord (négative dessus)
function TerrainShape.road(x: number, z: number): (MapLayout.Road?, number)
	local best: MapLayout.Road?, bestDistance = nil, math.huge
	for _, road in MapLayout.Roads do
		local d = lineDistance(x, z, road.points) - road.width / 2
		if d < bestDistance then
			best, bestDistance = road, d
		end
	end
	return best, bestDistance
end

function TerrainShape.material(x: number, z: number, h: number, slope: number): Enum.Material
	local water = TerrainShape.waterDistance(x, z)
	if water < 14 and h < 0.8 then
		return if water < -4 then M.Mud else M.Sand
	end
	if isPlaza(x, z) then
		return M.Cobblestone
	end
	local road, roadDistance = TerrainShape.road(x, z)
	if road and slope < 1 then
		if road.paved and roadDistance < 1 then
			return M.Cobblestone
		elseif roadDistance < math.noise(x / 7, z / 7, 4) * 3 + 0.5 then
			return M.Ground
		end
	end
	local canyon = distance(x, z, T.canyon.center)
	if canyon < T.canyon.radius + 6 then
		return if slope > 0.8 or h > 14 then M.Sandstone else M.Sand
	end
	local quarry = distance(x, z, T.quarry.center)
	if quarry < T.quarry.radius + 2 then
		return if math.noise(x / 14, z / 14, 1) > 0.1 then M.Slate else M.Limestone
	elseif quarry < T.quarry.radius + T.quarry.tread * T.quarry.steps + 16 and x > T.quarry.center.X - 20 then
		return if slope > 0.7 then M.Rock else M.Limestone
	end
	if h > 116 + math.noise(x / 20, z / 20, 3) * 24 and slope < 1.8 then
		return M.Snow
	elseif slope > 1.05 or h > 74 then
		return M.Rock
	end
	if distance(x, z, Vector3.new(0, 0, -200)) < 36 + math.noise(x / 9, z / 9, 5) * 8 then
		return M.Ground -- cour de la mine
	end
	if x > -36 and x < 36 and z > 238 and z < 272 then
		return M.Mud -- champ de blé
	end
	local forest =
		math.min(distance(x, z, Vector3.new(-262, 0, 45)) - 78, distance(x, z, Vector3.new(-96, 0, -196)) - 62)
	if forest < math.noise(x / 12, z / 12, 6) * 16 then
		return if math.noise(x / 10, z / 10, 9) > 0.28 then M.Ground else M.LeafyGrass
	end
	-- village : herbe rase (le gazon haut du matériau Grass cacherait les rues)
	if math.sqrt(x * x + z * z) < T.village - 8 + math.noise(x / 14, z / 14, 7) * 16 then
		return M.LeafyGrass
	end
	return M.Grass
end

type Column = {
	floor: number,
	ceiling: number?,
	material: Enum.Material,
	ceilingMaterial: Enum.Material?,
	water: number?,
}

-- Écrit un volume colonne par colonne : solide sous `floor` (et au-dessus de `ceiling` pour une caverne),
-- eau jusqu'à `water`. Un task.wait par bloc : Studio reste réactif.
local function write(
	x0: number,
	x1: number,
	z0: number,
	z1: number,
	y0: number,
	y1: number,
	column: (number, number) -> Column
)
	local CHUNK = 128
	for cx = x0, x1 - 1, CHUNK do
		for cz = z0, z1 - 1, CHUNK do
			local ex, ez = math.min(cx + CHUNK, x1), math.min(cz + CHUNK, z1)
			local nx, ny, nz = (ex - cx) / CELL, (y1 - y0) / CELL, (ez - cz) / CELL
			local materials, solids, liquids = table.create(nx), table.create(nx), table.create(nx)
			for i = 1, nx do
				materials[i], solids[i], liquids[i] = table.create(ny), table.create(ny), table.create(ny)
				for j = 1, ny do
					materials[i][j] = table.create(nz, M.Air)
					solids[i][j] = table.create(nz, 0)
					liquids[i][j] = table.create(nz, 0)
				end
				for k = 1, nz do
					local c = column(cx + (i - 0.5) * CELL, cz + (k - 0.5) * CELL)
					for j = 1, ny do
						local bottom = y0 + (j - 1) * CELL
						local solid = math.clamp((c.floor - bottom) / CELL, 0, 1)
						local material = c.material
						if c.ceiling and solid < 1 then
							local above = math.clamp((bottom + CELL - c.ceiling) / CELL, 0, 1)
							if above > solid then
								solid = above
								material = c.ceilingMaterial or material
							end
						end
						if solid > 0 then
							materials[i][j][k] = material
							solids[i][j][k] = solid
						end
						if c.water and solid < 1 then
							liquids[i][j][k] = math.clamp((c.water - bottom) / CELL, 0, 1)
						end
					end
				end
			end
			workspace.Terrain:WriteVoxelChannels(
				Region3.new(Vector3.new(cx, y0, cz), Vector3.new(ex, y1, ez)),
				CELL,
				{ SolidMaterial = materials, SolidOccupancy = solids, LiquidOccupancy = liquids }
			)
			task.wait()
		end
	end
end

function TerrainShape.writeSurface()
	local half = T.half
	-- Hauteurs calculées une fois (avec une marge pour les pentes)
	local heights: { [number]: number } = {}
	local side = half * 2 / CELL + 2
	for i = 0, side - 1 do
		for k = 0, side - 1 do
			heights[i * side + k] = TerrainShape.height(-half + (i - 0.5) * CELL, -half + (k - 0.5) * CELL)
		end
		if i % 24 == 0 then
			task.wait()
		end
	end
	local fall = T.waterfall
	write(-half, half, -half, half, -28, 160, function(x, z)
		local i, k = (x + half) / CELL + 0.5, (z + half) / CELL + 0.5
		local index = i * side + k
		local h = heights[index]
		local slope = math.max(
			math.abs(heights[index + side] - heights[index - side]),
			math.abs(heights[index + 1] - heights[index - 1])
		) / (2 * CELL)
		local water: number? = nil
		if TerrainShape.waterDistance(x, z) < 10 and h < T.waterLevel + 1 then
			water = T.waterLevel
		end
		-- Cascade : colonne d'eau contre la falaise, à la source de la rivière
		if math.abs(x - fall.position.X) < fall.width / 2 and math.abs(z - fall.position.Z) < 5 then
			h = math.min(h, -4)
			water = fall.height
		end
		return { floor = h, material = TerrainShape.material(x, z, h, slope), water = water }
	end)
end

-- ===== Caverne de la Mine profonde =====

-- Hauteur libre au point (x, z) : 0 dans la roche
function TerrainShape.caveClearance(x: number, z: number): (number, string?)
	local cave = MapLayout.Cave
	local wobble = math.noise(x / 17, z / 17, 3.7) * 0.2
	local best, name = 0, nil :: string?
	for _, chamber in cave.chambers do
		local r = math.sqrt(((x - chamber.x) / chamber.rx) ^ 2 + ((z - chamber.z) / chamber.rz) ^ 2) + wobble
		if r < 1 then
			local h = chamber.h * (1 - r ^ 3) ^ 0.7 + math.noise(x / 9, z / 9, 8.1) * 3
			if h > best then
				best, name = h, chamber.name
			end
		end
	end
	for _, tunnel in cave.tunnels do
		local r = lineDistance(x, z, tunnel) / cave.tunnelWidth + wobble * 0.6
		if r < 1 then
			best = math.max(best, 18 * (1 - r ^ 4) ^ 0.6)
		end
	end
	return best, name
end

function TerrainShape.writeCave()
	local cave = MapLayout.Cave
	local floors: { [string]: Enum.Material } = { Silver = M.Limestone, Quartz = M.Basalt, Arrival = M.Ground }
	write(-224, 224, -184, 168, cave.floor - 26, cave.floor + 74, function(x, z)
		local clear, name = TerrainShape.caveClearance(x, z)
		if clear < 3 then
			return { floor = cave.floor + 74, material = M.Rock }
		end
		local floor = cave.floor + math.noise(x / 15, z / 15, 2.5) * 1.2
		local water: number? = nil
		local lake = distance(x, z, Vector3.new(cave.lake.x, 0, cave.lake.z)) + math.noise(x / 9, z / 9, 4) * 5
		if lake < cave.lake.radius then
			floor -= 9 * smooth(0, 12, cave.lake.radius - lake)
			water = cave.floor - 2.5
		end
		return {
			floor = floor,
			ceiling = cave.floor + clear,
			material = floors[name or ""] or M.Slate,
			ceilingMaterial = if name == "Quartz" then M.Basalt else M.Rock,
			water = water,
		}
	end)
end

return TerrainShape
