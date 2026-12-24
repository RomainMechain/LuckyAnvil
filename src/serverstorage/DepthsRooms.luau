--!strict
-- Construit une salle des Profondeurs à partir de son plan (Shared/DepthsLayout) : roche creusée dans le terrain,
-- modèles de ServerStorage.Models (MapBuilder.prepareModels), portes, corde. Aucune règle de jeu ici : DepthsService
-- pose les nœuds, lance le gardien et surveille les portes.
--
-- Les salles sont loin de la vallée et de la Mine, sous terre. Le modèle d'une salle n'est envoyé qu'à son joueur
-- (ModelStreamingMode = PersistentPerPlayer) ; le terrain, lui, est chargé autour du personnage.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Depths = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Depths"))
local DepthsLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DepthsLayout"))
local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))

local M = Enum.Material
local CELL = 4
local FBX_UNIT = 0.01 -- échelle des modèles pour 1 stud par unité Blender (MapBuilder)
local DOOR_SCALE = 3.45
local GUARDIAN_SCALE = 3.4
local SHOULDER = Vector3.new(1.12, 2.1, 0) -- épaule du gardien, en unités du modèle

export type Door = {
	kind: Depths.DoorKind,
	ore: string?,
	frame: CFrame, -- au sol, tourné vers la salle
	model: Model,
	seal: BasePart,
}
-- Hauteurs du sol et de la voûte en un point du plan, comptées depuis l'origine de la salle
type Column = (x: number, z: number) -> (number, number)
export type Room = {
	model: Model,
	layout: DepthsLayout.Layout,
	origin: Vector3,
	spawn: CFrame,
	doors: { Door },
	rope: BasePart,
	column: Column,
	min: Vector3, -- bloc de terrain à effacer
	max: Vector3,
}
export type DoorPlan = { kind: Depths.DoorKind, ore: string?, title: string, detail: string }

type Prop = { name: string, scale: { number }, solid: boolean?, wall: boolean? } -- wall : dos à la paroi
type Theme = {
	floor: Enum.Material,
	patch: Enum.Material, -- taches au sol
	wall: Enum.Material,
	vault: Enum.Material,
	props: { Prop },
	hanging: { Prop },
	glow: Color3,
	dim: number?, -- atténue la lumière diffuse
}

local THEMES: { [string]: Theme } = {
	Caves = {
		floor = M.Slate,
		patch = M.Mud,
		wall = M.Rock,
		vault = M.Rock,
		props = {
			{ name = "LanterneMine", scale = { 1.7, 1.9 }, wall = true },
			{ name = "Stalagmites1", scale = { 1.6, 2.6 }, solid = true },
			{ name = "ChampignonsLueur", scale = { 1.6, 2.6 } },
			{ name = "WagonnetCuivre", scale = { 2, 2.2 }, solid = true },
			{ name = "LanterneMine", scale = { 1.7, 1.9 }, wall = true },
			{ name = "TasMinerai", scale = { 1.3, 1.6 }, solid = true },
			{ name = "Stalagmites1", scale = { 1.4, 2 }, solid = true },
		},
		hanging = { { name = "Stalactites1", scale = { 2, 3.4 } } },
		glow = Color3.fromRGB(255, 214, 170),
		dim = 0.3,
	},
	Crystals = {
		floor = M.Basalt,
		patch = M.Slate,
		wall = M.Basalt,
		vault = M.Basalt,
		props = {
			{ name = "CristauxDeQuartz", scale = { 2, 3.6 }, solid = true },
			{ name = "ChampignonsLueur", scale = { 2, 3.2 } },
			{ name = "Stalagmites1", scale = { 1.6, 2.8 }, solid = true },
			{ name = "CristauxDeQuartz", scale = { 1.4, 2.2 }, solid = true },
			{ name = "ChampignonsLueur", scale = { 1.4, 2.2 } },
		},
		hanging = { { name = "Stalactites1", scale = { 2, 3.6 } }, { name = "CristauxDeQuartz", scale = { 1.6, 2.6 } } },
		glow = Color3.fromRGB(165, 150, 255),
	},
	Ruins = {
		floor = M.Cobblestone,
		patch = M.Slate,
		wall = M.Limestone,
		vault = M.Basalt,
		props = {
			{ name = "ColonneRuine", scale = { 3, 3.6 }, solid = true },
			{ name = "ColonneBrisee", scale = { 2.6, 3.2 }, solid = true },
			{ name = "GardienCorps", scale = { 2.6, 3 }, solid = true, wall = true },
			{ name = "ColonneRuine", scale = { 3, 3.6 }, solid = true },
			{ name = "LanterneMine", scale = { 1.8, 2 }, wall = true },
			{ name = "ColonneBrisee", scale = { 2.4, 3 }, solid = true },
		},
		hanging = { { name = "Stalactites1", scale = { 1.8, 2.6 } } },
		glow = Color3.fromRGB(165, 214, 214),
		dim = 0.8,
	},
}

local DepthsRooms = { GuardianScale = GUARDIAN_SCALE }

local rng = Random.new()
local missing: { [string]: boolean } = {}

local function between(range: { number }): number
	return rng:NextNumber(range[1], range[2])
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

-- ===== Modèles =====

-- Copie d'un modèle ; `scale` en studs par unité. solid = nil ou false : on passe à travers.
function DepthsRooms.place(name: string, scale: number, cframe: CFrame, solid: boolean?, parent: Instance): Model?
	local folder = ServerStorage:FindFirstChild("Models")
	local source = folder and folder:FindFirstChild(name)
	if not source or not source:IsA("Model") then
		if not missing[name] then
			missing[name] = true
			warn(`[Profondeurs] Modèle {name} absent de ServerStorage.Models (MapBuilder.prepareModels)`)
		end
		return nil
	end
	local model = source:Clone()
	model:ScaleTo(scale * FBX_UNIT)
	model:PivotTo(cframe)
	for _, piece in model:GetDescendants() do
		if piece:IsA("BasePart") then
			local visible = piece.Transparency < 1
			piece.CanCollide = solid == true and visible
			piece.CanQuery = solid == true and visible
			piece.CanTouch = false
			if string.match(piece.Name, "^Lampe") then
				local light = Instance.new("PointLight")
				light.Color = Color3.fromRGB(255, 190, 130)
				light.Range = 22
				light.Brightness = 0.55
				light.Parent = piece
			end
		elseif piece:IsA("PointLight") then
			piece.Range = math.max(8, scale * 3)
		end
	end
	model.Parent = parent
	return model
end

-- Boîte de frappe invisible (PrimaryPart), comme sur les nœuds de la map
function DepthsRooms.addHitbox(model: Model)
	local cframe, extents = model:GetBoundingBox()
	model.PrimaryPart = part({
		Name = "Hitbox",
		Size = extents * 0.8,
		CFrame = cframe,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
end

-- ===== Terrain =====

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Roblox lisse le terrain : sa surface apparaît à cette hauteur au-dessus du volume plein demandé (mesuré dans Studio)
local SURFACE_LIFT = 2.28
local TUNNEL_HALF = 7.2 -- demi-largeur creusée derrière une porte ; la roche lissée en reprend 2 à 3 studs

local function carve(layout: DepthsLayout.Layout, origin: Vector3, theme: Theme): (Vector3, Vector3, Column)
	local seed = rng:NextNumber(0, 100)
	local last = layout.circles[#layout.circles]
	local bumps = if layout.template == "Arena" or layout.template == "Nook" then 0.3 else 1.1 -- zones de danger lisibles
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, circle in layout.circles do
		minX, maxX = math.min(minX, circle.x - circle.r), math.max(maxX, circle.x + circle.r)
		minZ, maxZ = math.min(minZ, circle.z - circle.r), math.max(maxZ, circle.z + circle.r)
	end
	local margin = DepthsLayout.TunnelLength + 8
	local function snap(value: number, up: boolean): number
		return (if up then math.ceil(value / CELL) else math.floor(value / CELL)) * CELL
	end
	local min = Vector3.new(snap(minX - margin, false), -8, snap(minZ - margin, false))
	local max = Vector3.new(snap(maxX + margin, true), snap(layout.height + 10, true), snap(maxZ + margin, true))

	-- Voûte sous le sol = roche pleine
	local function column(x: number, z: number): (number, number)
		local nearDoor, tunnel = math.huge, -math.huge
		for _, door in layout.doors do
			local dx, dz = x - door.x, z - door.z
			nearDoor = math.min(nearDoor, math.sqrt(dx * dx + dz * dz))
			-- la porte regarde la salle : le couloir part dans l'autre sens
			local outX, outZ = math.sin(door.angle), math.cos(door.angle)
			local along, across = dx * outX + dz * outZ, math.abs(dx * outZ - dz * outX)
			if along > -5 and along < DepthsLayout.TunnelLength + 2 then
				tunnel = math.max(tunnel, TUNNEL_HALF - across)
			end
		end
		local calm = smooth(5, 15, nearDoor)
		local floor = math.noise(x / 13, z / 13, seed) * bumps * calm
		local clear = DepthsLayout.clearance(layout, x, z) + math.noise(x / 8, z / 8, seed + 9) * 3.2 * calm
		local vault = -4
		if clear > 0 then
			local t = 1 - math.min(1, clear / (last.r * 0.6))
			vault = 7 + (layout.height - 7) * math.sqrt(1 - t * t) + math.noise(x / 9, z / 9, seed + 30) * 3 * calm
		elseif clear > -2.5 then
			vault = 7 * (1 + clear / 2.5)
		end
		if tunnel > 0 then
			floor = 0
			vault = math.max(vault, 11.5 * math.min(1, tunnel / 1.5))
		end
		return floor, vault
	end

	local size = (max - min) / CELL
	local nx, ny, nz = size.X, size.Y, size.Z
	local materials, solids, liquids = table.create(nx), table.create(nx), table.create(nx)
	for i = 1, nx do
		materials[i], solids[i], liquids[i] = table.create(ny), table.create(ny), table.create(ny)
		for j = 1, ny do
			materials[i][j], solids[i][j], liquids[i][j] =
				table.create(nz, M.Air), table.create(nz, 0), table.create(nz, 0)
		end
		for k = 1, nz do
			local x, z = min.X + (i - 0.5) * CELL, min.Z + (k - 0.5) * CELL
			local floor, vault = column(x, z)
			local floorMaterial = if math.noise(x / 10, z / 10, seed + 60) > 0.18 then theme.patch else theme.floor
			local wallMaterial = if math.noise(x / 7, z / 7, seed + 80) > 0.3 then theme.patch else theme.wall
			for j = 1, ny do
				local bottom = min.Y + (j - 1) * CELL
				local solid = math.clamp((floor - SURFACE_LIFT - bottom) / CELL, 0, 1)
				local material = if vault <= floor + 1 then wallMaterial else floorMaterial
				local above = math.clamp((bottom + CELL - vault - SURFACE_LIFT) / CELL, 0, 1)
				if above > solid then
					solid = above
					material = if bottom > layout.height * 0.6 then theme.vault else wallMaterial
				end
				if solid > 0 then
					materials[i][j][k] = material
					solids[i][j][k] = solid
				end
			end
		end
	end
	local region = Region3.new(origin + min, origin + max)
	workspace.Terrain:WriteVoxelChannels(
		region,
		CELL,
		{ SolidMaterial = materials, SolidOccupancy = solids, LiquidOccupancy = liquids } :: any
	)
	return origin + min, origin + max, column
end

-- ===== Salle =====

-- Point du sol, en coordonnées du monde. Calculé et non mesuré : un raycast ne voit le nouveau terrain qu'à l'image
-- suivante.
function DepthsRooms.ground(room: Room, x: number, z: number): Vector3
	local floor = room.column(x, z)
	return room.origin + Vector3.new(x, floor, z)
end

local function ceiling(room: Room, x: number, z: number): number
	local _, vault = room.column(x, z)
	return vault
end

local function spotFrame(room: Room, spot: DepthsLayout.Spot): CFrame
	return CFrame.new(DepthsRooms.ground(room, spot.x, spot.z)) * CFrame.Angles(0, spot.angle, 0)
end
DepthsRooms.spotFrame = spotFrame

local function buildDoor(room: Room, spot: DepthsLayout.Spot, plan: DoorPlan): Door
	local frame = CFrame.new(room.origin + Vector3.new(spot.x, 0, spot.z)) * CFrame.Angles(0, spot.angle, 0)
	local color = Depths.DoorColors[plan.kind]
	local model = DepthsRooms.place("PorteProfondeurs", DOOR_SCALE, frame, true, room.model) or Instance.new("Model")
	model.Name = "Door"
	model.Parent = room.model
	CollectionService:AddTag(model, "DepthsDoor")
	model:SetAttribute("Kind", plan.kind)
	model:SetAttribute("Title", plan.title)
	model:SetAttribute("Detail", plan.detail)
	-- Dalle qui ferme l'arche tant que la salle retient le joueur
	local seal = part({
		Name = "Seal",
		Size = Vector3.new(6.4, 10.8, 1),
		CFrame = frame * CFrame.new(0, 5.9, 0.4),
		Color = Color3.fromRGB(74, 70, 84),
		Material = M.Slate,
		Parent = model,
	})
	-- Lueur au fond du couloir : la couleur dit ce qui attend derrière
	local glow = part({
		Name = "Glow",
		Size = Vector3.new(8, 10.4, 0.4),
		CFrame = frame * CFrame.new(0, 5.4, DepthsLayout.TunnelLength - 0.6),
		Color = color,
		Material = M.Neon,
		Transparency = 0.35,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 24
	light.Brightness = 1
	light.Parent = glow
	return { kind = plan.kind, ore = plan.ore, frame = frame, model = model, seal = seal }
end

function DepthsRooms.setOpen(room: Room, open: boolean)
	for _, door in room.doors do
		door.seal.CanCollide = not open
		door.model:SetAttribute("Open", open) -- le client fait glisser la dalle
	end
end

local function buildRope(room: Room): BasePart
	local spot = room.layout.rope
	local ground = DepthsRooms.ground(room, spot.x, spot.z)
	local height = room.origin.Y + ceiling(room, spot.x, spot.z) - ground.Y + 3 -- le bout disparaît dans la roche
	local rope = part({
		Name = "Rope",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, 0.6, 0.6),
		CFrame = CFrame.new(ground + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(205, 176, 128),
		Material = M.Fabric,
		CanCollide = false,
		Parent = room.model,
	})
	for i = 1, math.floor(height / 2.4) do -- nœuds de la corde
		part({
			Name = "Knot",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.05, 1.05, 1.05),
			Position = ground + Vector3.new(0, i * 2.4 - 1.2, 0),
			Color = Color3.fromRGB(178, 146, 98),
			Material = M.Fabric,
			CanCollide = false,
			CanQuery = false,
			Parent = room.model,
		})
	end
	-- Jour qui tombe de la surface
	part({
		Name = "Daylight",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, 7, 7),
		CFrame = rope.CFrame,
		Color = Color3.fromRGB(190, 225, 255),
		Material = M.Neon,
		Transparency = 0.88,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = room.model,
	})
	local lamp = part({
		Name = "DaylightSource",
		Size = Vector3.new(1, 1, 1),
		Position = ground + Vector3.new(0, 7, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = room.model,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(200, 228, 255)
	light.Range = 22
	light.Brightness = 1
	light.Parent = lamp
	return lamp
end

-- Statue endormie : le même gardien, runes éteintes
local function extinguish(model: Model)
	for _, piece in model:GetDescendants() do
		if piece:IsA("BasePart") and string.match(piece.Name, "^Turquoise") then
			piece.Color = Color3.fromRGB(70, 92, 96)
			piece.Material = M.SmoothPlastic
		elseif piece:IsA("Light") then
			piece:Destroy()
		end
	end
end

local function decorate(room: Room, theme: Theme)
	local layout = room.layout
	local offset = rng:NextInteger(0, #theme.props - 1)
	for i, spot in layout.decor do
		local prop = theme.props[(i + offset) % #theme.props + 1]
		local angle = spot.angle
		if prop.wall then
			-- dos à la paroi : regarde le centre du cercle le plus proche
			local best, closest = nil, math.huge
			for _, circle in layout.circles do
				local d = math.sqrt((circle.x - spot.x) ^ 2 + (circle.z - spot.z) ^ 2) - circle.r
				if d < closest then
					best, closest = circle, d
				end
			end
			if best then
				angle = math.atan2(spot.x - best.x, spot.z - best.z)
			end
		end
		local ground = DepthsRooms.ground(room, spot.x, spot.z) - Vector3.new(0, 0.3, 0)
		local frame = CFrame.new(ground) * CFrame.Angles(0, angle, 0)
		local model = DepthsRooms.place(prop.name, between(prop.scale), frame, prop.solid, room.model)
		if model and prop.name == "GardienCorps" then
			extinguish(model)
		end
	end
	-- Voûte
	for _ = 1, 9 do
		local circle = layout.circles[rng:NextInteger(1, #layout.circles)]
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, circle.r * 0.75)
		local x, z = circle.x + math.cos(a) * r, circle.z + math.sin(a) * r
		local height = ceiling(room, x, z)
		if height > 13 then
			local prop = theme.hanging[rng:NextInteger(1, #theme.hanging)]
			local flip = if prop.name == "Stalactites1" then 0 else math.pi -- les cristaux poussent tête en bas
			DepthsRooms.place(
				prop.name,
				between(prop.scale),
				CFrame.new(room.origin + Vector3.new(x, height + 0.8, z)) * CFrame.Angles(flip, a, 0),
				false,
				room.model
			)
		end
	end
	-- Lumière diffuse : la salle reste lisible sur un petit écran, même quand la lanterne faiblit
	for _, circle in layout.circles do
		local holder = part({
			Name = "Ambient",
			Size = Vector3.new(1, 1, 1),
			Position = room.origin + Vector3.new(circle.x, layout.height * 0.55, circle.z),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = room.model,
		})
		local light = Instance.new("PointLight")
		light.Color = theme.glow
		light.Range = math.min(60, circle.r * 1.9)
		light.Brightness = 0.7 * (theme.dim or 1)
		light.Parent = holder
	end
end

function DepthsRooms.build(
	player: Player?, -- nil : aperçu en mode édition
	origin: Vector3,
	layout: DepthsLayout.Layout,
	themeId: string,
	doors: { DoorPlan }
): Room
	local theme = THEMES[themeId]
	local model = Instance.new("Model")
	model.Name = "DepthsRoom"
	model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	if player then
		model:AddPersistentPlayer(player)
	end
	local min, max, column = carve(layout, origin, theme)
	-- Sol de secours : si le terrain n'est pas encore chargé chez le joueur, il ne tombe pas dans le vide
	local size = max - min
	model.PrimaryPart = part({
		Name = "SafetyFloor",
		Size = Vector3.new(size.X, 2, size.Z),
		Position = Vector3.new((min.X + max.X) / 2, origin.Y - 3.5, (min.Z + max.Z) / 2),
		Transparency = 1,
		CanQuery = false,
		Parent = model,
	})
	local room: Room = {
		model = model,
		layout = layout,
		origin = origin,
		spawn = CFrame.new(origin),
		doors = {},
		rope = nil :: any,
		column = column,
		min = min,
		max = max,
	}
	room.spawn = CFrame.new(DepthsRooms.ground(room, 0, 0) + Vector3.new(0, 3.5, 0))
	for i, plan in doors do
		room.doors[i] = buildDoor(room, layout.doors[i], plan)
	end
	room.rope = buildRope(room)
	decorate(room, theme)
	return room
end

-- Modèle d'un nœud : mêmes roches que dans la vallée et la Mine (MapLayout.Nodes)
function DepthsRooms.node(room: Room, resourceId: string, spot: DepthsLayout.Spot): Model?
	for _, group in MapLayout.Nodes do
		if group.resource == resourceId then
			local name = group.models[rng:NextInteger(1, #group.models)]
			local frame = spotFrame(room, spot) * CFrame.new(0, -0.35, 0)
			local model = DepthsRooms.place(name, between(group.scale), frame, true, room.model)
			if model then
				DepthsRooms.addHitbox(model)
				model.Name = `{resourceId}Node`
				model:SetAttribute("Resource", resourceId)
			end
			return model
		end
	end
	return nil
end

-- Gardien : corps et deux bras (modèles « ArmL » et « ArmR » que le client anime)
function DepthsRooms.guardian(room: Room): Model?
	local base = spotFrame(room, room.layout.centre)
	local body = DepthsRooms.place("GardienCorps", GUARDIAN_SCALE, base, true, room.model)
	if not body then
		return nil
	end
	DepthsRooms.addHitbox(body)
	body.Name = "Guardian"
	for name, side in { ArmL = -1, ArmR = 1 } do
		local shoulder = Vector3.new(SHOULDER.X * side, SHOULDER.Y, SHOULDER.Z) * GUARDIAN_SCALE
		local arm = DepthsRooms.place("GardienBras", GUARDIAN_SCALE, base * CFrame.new(shoulder), false, body)
		if arm then
			arm.Name = name
		end
	end
	body:SetAttribute("Resource", "Stone")
	body:SetAttribute("Guardian", true)
	body:SetAttribute("Base", base)
	body:SetAttribute("Shoulder", SHOULDER * GUARDIAN_SCALE)
	CollectionService:AddTag(body, "DepthsGuardian")
	return body
end

function DepthsRooms.destroy(room: Room)
	room.model:Destroy()
	local size = room.max - room.min
	workspace.Terrain:FillBlock(CFrame.new((room.min + room.max) / 2), size, M.Air)
end

return DepthsRooms
