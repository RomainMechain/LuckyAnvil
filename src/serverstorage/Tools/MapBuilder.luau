--!strict
-- OUTIL DE STUDIO (mode édition) : génère la map V1 UNE FOIS, à partir de ServerStorage/MapLayout.
-- Le résultat (Workspace.Map + terrain) est enregistré dans la place : on le retouche ensuite à la main,
-- le jeu ne le régénère jamais. Rojo ne gère pas le Workspace : il n'écrase pas ces modifications.
--
-- Dans la barre de commande de Studio (View → Command Bar), en mode édition, Rojo connecté :
--   require(game.ServerStorage.Tools.MapBuilder).build()        -- première génération
--   require(game.ServerStorage.Tools.MapBuilder).build(true)    -- tout effacer et regénérer
--   require(game.ServerStorage.Tools.MapBuilder).prepareModels() -- les 43 modèles dans ServerStorage.Models
--   require(game.ServerStorage.Tools.MapBuilder).rebuildWorkbench() -- remplace seulement l'établi
--   require(game.ServerStorage.Tools.MapBuilder).prepareTools()  -- pioches en main (ServerStorage.ToolModels)
-- Puis File → Save (ou Publish) pour garder la map.
--
-- Les services du jeu ne connaissent pas la map : ils trouvent nœuds, établi et portes par leurs tags
-- (HarvestNode + attribut Resource, Workbench, ZoneGate / ZoneSpawn + attribut Zone). Un nœud copié-collé
-- à la main garde ses tags et attributs : il fonctionne directement.

local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))
local ModelAssets = require(ServerStorage:WaitForChild("ModelAssets"))
local PartMaterials = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PartMaterials"))

local MapBuilder = {}

local terrain = workspace.Terrain
local rng = Random.new(MapLayout.Seed)
local mapFolder: Folder
local occupied: { { position: Vector3, radius: number } } = {} -- emplacements déjà pris (nœuds, piliers...)

local COLORS = {
	wood = Color3.fromRGB(118, 89, 63),
	woodLight = Color3.fromRGB(162, 129, 93),
	lamp = Color3.fromRGB(255, 200, 110),
	portal = Color3.fromRGB(150, 90, 255),
	sign = Color3.fromRGB(43, 30, 77),
}

-- ===== Outils =====

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = p.Parent or mapFolder
	return p
end

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = mapFolder
	return f
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Distance horizontale d'un point à un segment
local function distanceToSegment(point: Vector3, a: Vector3, b: Vector3): number
	local p, s, e = flat(point), flat(a), flat(b)
	local ab = e - s
	local t = math.clamp((p - s):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (p - (s + ab * t)).Magnitude
end

local function isFree(position: Vector3, radius: number): boolean
	for _, spot in occupied do
		if (flat(spot.position) - flat(position)).Magnitude < spot.radius + radius then
			if math.abs(spot.position.Y - position.Y) < 60 then -- surface et caverne ne se gênent pas
				return false
			end
		end
	end
	return true
end

local function occupy(position: Vector3, radius: number)
	table.insert(occupied, { position = position, radius = radius })
end

-- Hauteur du terrain sous un point (lancer de rayon vers le bas, sur le terrain seulement)
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { terrain }

local function groundAt(position: Vector3, from: number): Vector3?
	local result = workspace:Raycast(Vector3.new(position.X, from, position.Z), Vector3.new(0, -80, 0), groundParams)
	return if result then result.Position else nil
end

-- Panneau en bois avec un texte (SurfaceGui), face vers +Z par défaut
local function sign(cframe: CFrame, title: string, subtitle: string?)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(14, 4.5, 0.6),
		CFrame = cframe,
		Color = COLORS.sign,
		Material = Enum.Material.SmoothPlastic,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, if subtitle then 0.62 else 1)
	label.Text = title
	label.TextScaled = true
	label.FontFace = Font.fromEnum(Enum.Font.LuckiestGuy)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	if subtitle then
		local sub = label:Clone()
		sub.Size = UDim2.fromScale(1, 0.34)
		sub.Position = UDim2.fromScale(0, 0.62)
		sub.Text = subtitle
		sub.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
		sub.TextColor3 = Color3.fromHex("#ffc21f")
		sub.Parent = gui
	end
	-- Même texte au dos
	local back = gui:Clone()
	back.Face = Enum.NormalId.Back
	back.Parent = board
end

local function lamp(parent: Instance, base: Vector3, height: number)
	part({
		Name = "Post",
		Size = Vector3.new(1, height, 1),
		Position = base + Vector3.new(0, height / 2, 0),
		Color = COLORS.wood,
		Material = Enum.Material.Wood,
		Parent = parent,
	})
	local bulb = part({
		Name = "Lamp",
		Size = Vector3.new(2, 2, 2),
		Position = base + Vector3.new(0, height + 1, 0),
		Color = COLORS.lamp,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Color = COLORS.lamp
	light.Range = 24
	light.Brightness = 1.4
	light.Shadows = true
	light.Parent = bulb
end

-- Porte de zone : cadre en bois, panneau, et « portail » lumineux tagué ZoneGate (ProgressionService)
local function gate(parent: Instance, base: Vector3, yaw: number, zoneId: string, title: string, subtitle: string?)
	local rotation = CFrame.new(base) * CFrame.Angles(0, math.rad(yaw), 0)
	local portal = part({
		Name = `{zoneId}Gate`,
		Size = Vector3.new(12, 14, 1),
		CFrame = rotation * CFrame.new(0, 7, 0),
		Color = COLORS.portal,
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
		Parent = parent,
	})
	portal:SetAttribute("Zone", zoneId)
	CollectionService:AddTag(portal, "ZoneGate")
	for _, x in { -7, 7 } do
		part({
			Name = "Frame",
			Size = Vector3.new(2, 16, 2),
			CFrame = rotation * CFrame.new(x, 8, 0),
			Color = COLORS.wood,
			Material = Enum.Material.Wood,
			Parent = parent,
		})
	end
	part({
		Name = "Frame",
		Size = Vector3.new(17, 2, 2.4),
		CFrame = rotation * CFrame.new(0, 16.5, 0),
		Color = COLORS.woodLight,
		Material = Enum.Material.Wood,
		Parent = parent,
	})
	sign(rotation * CFrame.new(0, 19.6, 0.4), title, subtitle)
	lamp(parent, (rotation * CFrame.new(-10, 0, 2)).Position, 8)
	lamp(parent, (rotation * CFrame.new(10, 0, 2)).Position, 8)
end

local function zoneSpawn(parent: Instance, position: Vector3, zoneId: string)
	local spawn = part({
		Name = `{zoneId}Spawn`,
		Size = Vector3.new(4, 1, 4),
		Position = position + Vector3.new(0, 0.5, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	spawn:SetAttribute("Zone", zoneId)
	CollectionService:AddTag(spawn, "ZoneSpawn")
end

-- Partie invisible au centre d'un modèle : porte le prompt et sert de PrimaryPart
local function addHitbox(model: Model)
	local box, size = model:GetBoundingBox()
	local hitbox = part({
		Name = "Hitbox",
		Size = size * 0.8,
		CFrame = box,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	model.PrimaryPart = hitbox
end

-- ===== Terrain =====

local function buildSurface()
	local s = MapLayout.Surface
	local hub = MapLayout.Hub
	local mine = MapLayout.MineEntrance
	local full = s.halfSize * 2 + 60

	terrain:FillBlock(CFrame.new(0, -10, 0), Vector3.new(full, 20, full), Enum.Material.Grass)

	-- Collines douces, loin du hub, des chemins et de la montagne de la mine
	for _ = 1, 10 do
		local radius = rng:NextNumber(22, 38)
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(hub.townRadius + radius, s.mountainRadius - radius - 20)
		local center =
			Vector3.new(math.cos(angle) * distance, -radius + rng:NextNumber(4, 7), math.sin(angle) * distance)
		local nearPath = false
		for _, path in MapLayout.Paths do
			nearPath = nearPath or distanceToSegment(center, path.from, path.to) < radius + 6
		end
		if not nearPath and (flat(center) - flat(mine.mountain)).Magnitude > mine.mountainRadius + radius then
			terrain:FillBall(center, radius, Enum.Material.Grass)
		end
	end

	-- Montagnes qui ferment la vallée
	for i = 1, s.mountainCount do
		local angle = (i / s.mountainCount) * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local distance = s.mountainRadius + rng:NextNumber(-5, 25)
		local radius = rng:NextNumber(38, 62)
		local center = Vector3.new(math.cos(angle) * distance, rng:NextNumber(-8, 14), math.sin(angle) * distance)
		terrain:FillBall(center, radius, Enum.Material.Rock)
		-- Sommet enneigé sur les plus hautes
		if radius + center.Y > 62 then
			terrain:FillBall(center + Vector3.new(0, radius * 0.55, 0), radius * 0.5, Enum.Material.Snow)
		end
	end

	-- Murs invisibles en bordure (on ne sort pas de la vallée en escaladant)
	local walls = folder("Walls")
	local height = 400
	for _, offset in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
		part({
			Name = "Wall",
			Size = if offset.X ~= 0
				then Vector3.new(2, height, s.halfSize * 2)
				else Vector3.new(s.halfSize * 2, height, 2),
			Position = offset * s.halfSize + Vector3.new(0, height / 2 - 20, 0),
			Transparency = 1,
			Parent = walls,
		})
	end
end

local function pathWidth(path: MapLayout.Path): number
	return path.width or MapLayout.PathWidth
end

local function buildPaths()
	for _, path in MapLayout.Paths do
		local half = pathWidth(path) / 2
		local material = if path.paved then Enum.Material.Cobblestone else Enum.Material.Ground
		local length = (flat(path.to) - flat(path.from)).Magnitude
		local steps = math.ceil(length / 3)
		for i = 0, steps do
			local point = path.from:Lerp(path.to, i / steps)
			local region = Region3.new(point - Vector3.new(half, 12, half), point + Vector3.new(half, 12, half))
				:ExpandToGrid(4)
			terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, material)
		end
	end
end

local function buildHub()
	local hub = MapLayout.Hub
	local hubFolder = folder("Hub")
	terrain:FillCylinder(CFrame.new(hub.center - Vector3.new(0, 1.5, 0)), 3, hub.radius, Enum.Material.Cobblestone)
	occupy(hub.center, hub.radius)

	for i = 1, hub.lampCount do
		local angle = (i / hub.lampCount) * math.pi * 2 + math.pi / hub.lampCount
		local position = hub.center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (hub.radius - 4)
		lamp(hubFolder, position, 10)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0 -- pas de champ de force
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Position = hub.spawn + Vector3.new(0, 0.5, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	local decal = spawn:FindFirstChildWhichIsA("Decal")
	if decal then
		decal:Destroy()
	end
	spawn.Parent = hubFolder

	-- Arche d'entrée au-dessus de la rue sud
	for _, x in { -9, 9 } do
		part({
			Name = "ArchPillar",
			Size = Vector3.new(3, 15, 3),
			Position = hub.arch + Vector3.new(x, 7.5, 0),
			Color = Color3.fromRGB(166, 166, 170),
			Material = Enum.Material.Cobblestone,
			Parent = hubFolder,
		})
		part({
			Name = "ArchCap",
			Size = Vector3.new(4, 1, 4),
			Position = hub.arch + Vector3.new(x, 15.5, 0),
			Color = Color3.fromRGB(93, 93, 101),
			Material = Enum.Material.Slate,
			Parent = hubFolder,
		})
		lamp(hubFolder, hub.arch + Vector3.new(x * 1.45, 0, 3), 8)
	end
	sign(CFrame.new(hub.arch + Vector3.new(0, 17.5, 0)), "LUCKY ANVIL", "Mine · Forge · Discover")
end

local function buildMineEntrance()
	local mine = MapLayout.MineEntrance
	local entrance = folder("DeepMineEntrance")
	terrain:FillBall(mine.mountain, mine.mountainRadius, Enum.Material.Rock)
	terrain:FillBall(
		mine.mountain + Vector3.new(0, mine.mountainRadius * 0.6, 0),
		mine.mountainRadius * 0.45,
		Enum.Material.Snow
	)
	occupy(mine.mountain, mine.mountainRadius)
	-- Ouverture creusée dans la face sud, avec la porte au fond
	terrain:FillBlock(CFrame.new(mine.gate + Vector3.new(0, 13, 4)), Vector3.new(24, 26, 18), Enum.Material.Air)
	terrain:FillBlock(CFrame.new(mine.gate + Vector3.new(0, -2, 4)), Vector3.new(24, 4, 18), Enum.Material.Ground)
	gate(entrance, mine.gate, 0, "DeepMine", "DEEP MINE", "Miner Lv 10 · Copper Pickaxe")
	zoneSpawn(entrance, mine.meadowSpawn, "Meadow")
	occupy(mine.meadowSpawn, 10)
end

local function buildCave()
	local cave = MapLayout.Cave
	local caveFolder = folder("DeepMineCave")
	local middle = cave.center + Vector3.new(0, cave.size.Y / 2, 0)
	local halfX, halfZ = cave.size.X / 2, cave.size.Z / 2

	terrain:FillBlock(CFrame.new(middle), cave.size + Vector3.new(50, 50, 50), Enum.Material.Rock)
	terrain:FillBlock(CFrame.new(middle), cave.size, Enum.Material.Air)
	terrain:FillBlock(
		CFrame.new(cave.center - Vector3.new(0, 2, 0)),
		Vector3.new(cave.size.X, 4, cave.size.Z),
		Enum.Material.Slate
	)

	-- Parois irrégulières : boules de roche le long des murs
	for _ = 1, 48 do
		local side = rng:NextInteger(1, 4)
		local along = rng:NextNumber(-1, 1)
		local x = if side == 1 then -halfX elseif side == 2 then halfX else along * halfX
		local z = if side == 3 then -halfZ elseif side == 4 then halfZ else along * halfZ
		local y = cave.floor + rng:NextNumber(0, cave.size.Y)
		terrain:FillBall(Vector3.new(x, y, z), rng:NextNumber(8, 16), Enum.Material.Rock)
	end
	-- Stalactites
	for _ = 1, 30 do
		local position =
			Vector3.new(rng:NextNumber(-halfX, halfX), cave.floor + cave.size.Y, rng:NextNumber(-halfZ, halfZ))
		terrain:FillBall(position, rng:NextNumber(3, 7), Enum.Material.Rock)
	end
	-- Zone de l'arrivée gardée libre
	occupy(cave.spawn, 18)
	occupy(cave.exitGate, 14)
	-- Piliers
	local placed = 0
	for _ = 1, 200 do
		if placed >= cave.pillarCount then
			break
		end
		local radius = rng:NextNumber(4, 7)
		local position =
			Vector3.new(rng:NextNumber(-halfX + 15, halfX - 15), cave.floor, rng:NextNumber(-halfZ + 15, halfZ - 15))
		if isFree(position, radius + 10) then
			terrain:FillCylinder(
				CFrame.new(position + Vector3.new(0, cave.size.Y / 2, 0)),
				cave.size.Y,
				radius,
				Enum.Material.Rock
			)
			occupy(position, radius + 2)
			placed += 1
		end
	end
	-- Lanternes
	local lit = 0
	for _ = 1, 200 do
		if lit >= cave.lanternCount then
			break
		end
		local position =
			Vector3.new(rng:NextNumber(-halfX + 10, halfX - 10), cave.floor, rng:NextNumber(-halfZ + 10, halfZ - 10))
		if isFree(position, 6) then
			lamp(caveFolder, position, 7)
			occupy(position, 3)
			lit += 1
		end
	end

	zoneSpawn(caveFolder, cave.spawn, "DeepMine")
	gate(caveFolder, cave.exitGate, 180, "Meadow", "MEADOW", "Back to the surface")
end

local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.2
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 130, 160)
	Lighting.Ambient = Color3.fromRGB(40, 34, 55) -- reste sombre sous terre, éclairé par les lanternes
	if not Lighting:FindFirstChildWhichIsA("Atmosphere") then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.28
		atmosphere.Haze = 1.2
		atmosphere.Color = Color3.fromRGB(220, 200, 255)
		atmosphere.Decay = Color3.fromRGB(120, 90, 160)
		atmosphere.Parent = Lighting
	end
end

-- ===== Modèles =====
-- Chaque modèle est chargé une fois (InsertService:LoadAsset, avec le compte Studio, propriétaire des assets)
-- puis préparé : couleurs et matériaux de Config/PartMaterials d'après le nom de chaque pièce, pièces lumineuses
-- en Neon + PointLight, pivot en bas au centre. Les modèles prêts sont gardés dans ServerStorage.Models
-- (réutilisés aux générations suivantes, et à glisser à la main dans la map).

local MAX_SURFACE_HEIGHT = 8 -- hauteur max d'un nœud en surface (les collines font ~7 studs)
local LIGHT_RANGE = 8
local LIGHT_BRIGHTNESS = 1.5

local function templatesFolder(): Folder
	local existing = ServerStorage:FindFirstChild("Models")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "Models"
	created.Parent = ServerStorage
	return created
end

-- « Pierre.001 » → « Pierre » (Blender ajoute un suffixe aux noms en double)
local function materialKey(name: string): string
	return (string.match(name, "^([^%.]+)") or name)
end

local function applyMaterials(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			local def = PartMaterials[materialKey(descendant.Name)]
			if def then
				descendant.Color = def.color
				descendant.Material = def.material
				descendant.Transparency = def.transparency or 0
				if descendant:IsA("MeshPart") then
					descendant.TextureID = "" -- la couleur vient du matériau Roblox, pas d'une texture FBX
				end
				if def.light then
					local light = Instance.new("PointLight")
					light.Color = def.color
					light.Range = LIGHT_RANGE
					light.Brightness = LIGHT_BRIGHTNESS
					light.Parent = descendant
				end
			else
				warn(`[MapBuilder] {model.Name} : pièce « {descendant.Name} » absente de Config/PartMaterials`)
			end
		end
	end
end

-- Modèle prêt à cloner (chargé si besoin), ou nil si le chargement échoue
-- Charge un modèle envoyé sur Roblox (ModelAssets) et applique les matériaux. Pivot laissé à l'origine du FBX.
local function loadModel(name: string): Model?
	local assetId = (ModelAssets :: any)[name]
	if not assetId then
		warn(`[MapBuilder] Modèle {name} absent de ModelAssets (outils/upload_models.sh)`)
		return nil
	end
	print(`[MapBuilder] Chargement du modèle {name}...`)
	local ok, result = pcall(InsertService.LoadAsset, InsertService, assetId)
	if not ok then
		warn(`[MapBuilder] Chargement de {name} ({assetId}) impossible : {result}`)
		return nil
	end
	local container = result :: Model
	local children = container:GetChildren()
	local model: Model
	if #children == 1 and children[1]:IsA("Model") then
		model = children[1] :: Model
	else
		model = Instance.new("Model")
		for _, child in children do
			child.Parent = model
		end
	end
	model.Name = name
	model.Parent = nil -- le sortir du conteneur avant de le détruire (sinon il est détruit avec lui)
	container:Destroy()
	applyMaterials(model)
	return model
end

-- Modèle de décor (pivot au centre de la base), gardé dans ServerStorage.Models.
local function template(name: string): Model?
	local folderOfModels = templatesFolder()
	local existing = folderOfModels:FindFirstChild(name)
	if existing and existing:IsA("Model") then
		return existing
	end
	local model = loadModel(name)
	if not model then
		return nil
	end
	local box, size = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(box.Position - Vector3.new(0, size.Y / 2, 0))
	model.Parent = folderOfModels
	return model
end

local function placeModel(name: string, size: number, position: Vector3, yaw: number, parent: Instance): Model?
	local source = template(name)
	if not source then
		return nil
	end
	local model = source:Clone()
	local extents = model:GetExtentsSize()
	local largest = math.max(extents.X, extents.Y, extents.Z)
	if largest > 0 then
		model:ScaleTo(model:GetScale() * size / largest) -- l'échelle des FBX n'est pas garantie
	end
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0))
	model.Parent = parent
	return model
end

-- Les modèles FBX ont leur façade vers -Z une fois importés. Le plan (MapLayout) raisonne dans un
-- « repère de façade » où +Z sort par la façade : c'est le pivot du modèle tourné d'un demi-tour.
local HALF_TURN = CFrame.Angles(0, math.pi, 0)

local function facadeFrame(model: Model): CFrame
	return model:GetPivot() * HALF_TURN
end

-- Orientation (degrés) à donner au modèle pour que sa façade regarde `target`
local function yawToward(from: Vector3, target: Vector3): number
	local direction = flat(target) - flat(from)
	return math.deg(math.atan2(direction.X, direction.Z)) + 180
end

-- Hauteur du sol d'un bâtiment (dallage de la forge...) sous un point, en partant de `fromY`
local function floorOf(model: Model, position: Vector3, fromY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { model }
	local result = workspace:Raycast(Vector3.new(position.X, fromY, position.Z), Vector3.new(0, -40, 0), params)
	return if result then result.Position.Y else position.Y
end

local function findForge(): Model?
	for _, building in CollectionService:GetTagged("HubBuilding") do
		if building:IsA("Model") and building:GetAttribute("Role") == "Forge" then
			return building
		end
	end
	return nil
end

local function placeWorkbench()
	local bench = MapLayout.Hub.workbench
	local hubFolder = mapFolder:FindFirstChild("Hub") or mapFolder
	local forge = findForge()
	local benchCFrame = if forge
		then facadeFrame(forge) * CFrame.new(bench.offset)
		else CFrame.new(MapLayout.Hub.center + Vector3.new(0, 0, 10))
	local position = benchCFrame.Position
	local yawRad = 0
	if forge then
		position = Vector3.new(position.X, floorOf(forge, position, position.Y + 8), position.Z)
		local _, forgeYaw = forge:GetPivot():ToEulerAnglesYXZ()
		yawRad = forgeYaw -- même orientation que la forge : façade vers la place
	end
	local model = placeModel("Etabli", bench.size, position, math.deg(yawRad), hubFolder)
	local target: Instance
	if model then
		addHitbox(model)
		target = model
	else
		warn("[Map] Modèle Etabli indisponible : bloc de remplacement")
		target = part({
			Name = "Workbench",
			Size = Vector3.new(8, 3, 4),
			Position = position + Vector3.new(0, 1.5, 0),
			Color = COLORS.woodLight,
			Material = Enum.Material.Wood,
			Parent = hubFolder,
		})
	end
	CollectionService:AddTag(target, "Workbench")
end

-- Partie invisible tagguée : point d'interaction d'un bâtiment (le prompt y est posé par le service)
local function interactionPoint(parent: Instance, cframe: CFrame, tag: string)
	local point = part({
		Name = `{tag}Point`,
		Size = Vector3.new(4, 6, 4),
		CFrame = cframe,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	CollectionService:AddTag(point, tag)
end

-- Écran du tableau des records : partie plate devant le panneau sombre (« Ecran ») du modèle,
-- tagguée RecordsBoard (LeaderboardService y dessine un SurfaceGui sur sa face avant)
local function recordsScreen(model: Model)
	local panel = model:FindFirstChild("Ecran", true)
	if not panel or not panel:IsA("BasePart") then
		warn("[MapBuilder] TableauRecords : pièce Ecran introuvable")
		return
	end
	local pivot = model:GetPivot()
	local forward = pivot.LookVector -- façade du modèle importé = -Z
	local center = panel.Position + forward * 0.2
	-- étendue du panneau le long d'un axe du bâtiment (la MeshPart importée peut être tournée)
	local function extent(axis: Vector3): number
		local c = panel.CFrame
		return math.abs(axis:Dot(c.RightVector)) * panel.Size.X
			+ math.abs(axis:Dot(c.UpVector)) * panel.Size.Y
			+ math.abs(axis:Dot(c.LookVector)) * panel.Size.Z
	end
	local screen = part({
		Name = "Screen",
		Size = Vector3.new(extent(pivot.RightVector), extent(pivot.UpVector), 0.2),
		CFrame = CFrame.lookAt(center, center + forward),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	CollectionService:AddTag(screen, "RecordsBoard")
end

-- Bâtiments : une MeshPart par couleur regroupe des morceaux éloignés (dallage, murs et cheminée en pierre...).
-- L'enveloppe de collision par défaut boucherait l'intérieur : on passe en décomposition précise.
local function preciseCollisions(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			descendant.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
		end
	end
end

-- Pas d'herbe (décoration du terrain) qui traverse les planchers : terre sous l'emprise du modèle
local function clearGrassUnder(model: Model)
	local cframe, size = model:GetBoundingBox()
	local half = math.max(size.X, size.Z) / 2 + 2
	local bottom = cframe.Position - Vector3.new(0, size.Y / 2, 0)
	local region = Region3.new(bottom - Vector3.new(half, 8, half), bottom + Vector3.new(half, 4, half)):ExpandToGrid(4)
	terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Ground)
end

local function placeTown()
	local hub = MapLayout.Hub
	local hubFolder = mapFolder:FindFirstChild("Hub") or mapFolder
	-- posé sur le terrain (sa surface n'est pas exactement à Y = 0 : voxels de 4 studs)
	local function onGround(position: Vector3): Vector3
		local ground = groundAt(position, position.Y + 40)
		return if ground then Vector3.new(position.X, ground.Y, position.Z) else position
	end
	local fountain = placeModel("Fontaine", hub.fountain.size, onGround(hub.fountain.position), 0, hubFolder)
	if fountain then
		preciseCollisions(fountain)
	end
	occupy(hub.fountain.position, hub.fountain.size / 2)
	for _, building in hub.buildings do
		local yaw = yawToward(building.position, building.facing or hub.center)
		local model = placeModel(building.model, building.size, onGround(building.position), yaw, hubFolder)
		if not model then
			continue
		end
		occupy(building.position, building.size * 0.6)
		preciseCollisions(model)
		clearGrassUnder(model)
		CollectionService:AddTag(model, "HubBuilding")
		local cframe = facadeFrame(model)
		if building.role then
			model:SetAttribute("Role", building.role)
			if building.role == "Merchant" or building.role == "Shop" then
				interactionPoint(model, cframe * CFrame.new(building.interact or Vector3.new(0, 3, 10)), building.role)
			elseif building.role == "Records" then
				recordsScreen(model)
			end
		end
		if building.sign then
			-- le panneau regarde vers la façade (texte des deux côtés)
			sign(cframe * CFrame.new(building.sign.offset), building.sign.title, building.sign.subtitle)
		end
	end
end

local function validSpot(position: Vector3, underground: boolean): boolean
	if not isFree(position, MapLayout.MinNodeSpacing / 2) then
		return false
	end
	if underground then
		return true
	end
	if flat(position).Magnitude > MapLayout.Surface.mountainRadius - 45 then
		return false
	end
	if (flat(position) - flat(MapLayout.Hub.center)).Magnitude < MapLayout.Hub.townRadius then
		return false
	end
	for _, path in MapLayout.Paths do
		if distanceToSegment(position, path.from, path.to) < pathWidth(path) / 2 + 5 then
			return false
		end
	end
	return true
end

local function placeNodes()
	local nodesFolder = folder("Nodes")
	for _, group in MapLayout.Nodes do
		local placed = 0
		for _ = 1, group.count * 60 do
			if placed >= group.count then
				break
			end
			local zone = group.regions[rng:NextInteger(1, #group.regions)]
			local candidate = zone.center
				+ Vector3.new(
					rng:NextNumber(-zone.size.X / 2, zone.size.X / 2),
					0,
					rng:NextNumber(-zone.size.Y / 2, zone.size.Y / 2)
				)
			local underground = zone.center.Y < -50
			if validSpot(candidate, underground) then
				local ground = groundAt(candidate, candidate.Y + if underground then 20 else 60)
				-- En surface : pas sur les pentes des montagnes (le rayon touche alors un point bien plus haut que la vallée)
				if ground and (underground or ground.Y < MAX_SURFACE_HEIGHT) then
					local model = placeModel(group.model, group.size, ground, rng:NextNumber(0, 360), nodesFolder)
					local node: Instance
					if model then
						addHitbox(model)
						node = model
					else
						node = part({
							Size = Vector3.new(4, 4, 4),
							Position = ground + Vector3.new(0, 2, 0),
							Parent = nodesFolder,
						})
					end
					node.Name = `{group.resource}Node`
					node:SetAttribute("Resource", group.resource)
					CollectionService:AddTag(node, "HarvestNode")
					occupy(ground, MapLayout.MinNodeSpacing / 2)
					placed += 1
				end
			end
		end
		if placed < group.count then
			warn(`[Map] {group.resource} : {placed}/{group.count} nœuds placés (zones trop petites ?)`)
		end
	end
end

-- Génère toute la map. Refuse d'écraser une map existante, sauf avec overwrite = true
-- (efface alors Workspace.Map et TOUT le terrain).
function MapBuilder.build(overwrite: boolean?)
	if RunService:IsRunning() then
		warn("[MapBuilder] À lancer en mode édition (pas pendant Play), depuis la barre de commande.")
		return
	end
	local existing = workspace:FindFirstChild("Map")
	if existing and not overwrite then
		warn("[MapBuilder] Une map existe déjà. build(true) efface Map et le terrain pour tout regénérer.")
		return
	end
	if existing then
		existing:Destroy()
	end
	-- scène de départ du modèle de place (le spawn d'origine tomberait sous la fontaine)
	for _, name in { "Baseplate", "SpawnLocation" } do
		local leftover = workspace:FindFirstChild(name)
		if leftover then
			leftover:Destroy()
		end
	end
	terrain:Clear()
	rng = Random.new(MapLayout.Seed)
	occupied = {}

	mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder.Parent = workspace

	local started = os.clock()
	setupLighting()
	buildSurface()
	buildPaths()
	buildHub()
	buildMineEntrance()
	buildCave()
	print(string.format("[MapBuilder] Terrain construit en %.1f s", os.clock() - started))
	placeTown()
	task.wait(2) -- la collision précise des bâtiments est calculée en différé (le sol de la forge pour l'établi)
	placeWorkbench()
	placeNodes()
	print(
		`[MapBuilder] Terminé : {#CollectionService:GetTagged("HarvestNode")} nœuds, `
			.. `{#CollectionService:GetTagged("Workbench")} établi(s). Pense à sauvegarder la place (File → Save).`
	)
end

-- Remplace seulement l'établi (taille / orientation de MapLayout.Hub.workbench), sans toucher au reste.
function MapBuilder.rebuildWorkbench()
	local map = workspace:FindFirstChild("Map")
	if not map or not map:IsA("Folder") then
		warn("[MapBuilder] Pas de map : lance d'abord build().")
		return
	end
	mapFolder = map
	for _, bench in CollectionService:GetTagged("Workbench") do
		bench:Destroy()
	end
	placeWorkbench()
	print("[MapBuilder] Établi remplacé. Pense à sauvegarder la place.")
end
-- Charge et prépare les 43 modèles dans ServerStorage.Models (pour les placer à la main).
function MapBuilder.prepareModels()
	local count = 0
	for name in ModelAssets :: any do
		if template(name) then
			count += 1
		end
	end
	print(`[MapBuilder] {count} modèles prêts dans ServerStorage.Models`)
end

-- Modèles des objets tenus en main (EquipmentService) : tous les outils et armes de ServerStorage/Equipment,
-- pivot à la poignée (origine du FBX), pièces non ancrées au moment de la construction du Tool.
-- Relancer après un nouvel envoi de modèles.
local function toolModelNames(): { string }
	local Recipes = require(ServerStorage:WaitForChild("Recipes")) :: any
	local Equipment = require(ServerStorage:WaitForChild("Equipment")) :: any
	local names, seen = {}, {}
	for itemId in Equipment.ById do
		local recipe = Recipes.ById[itemId]
		if recipe and recipe.model and not seen[recipe.model] then
			seen[recipe.model] = true
			table.insert(names, recipe.model)
		end
	end
	table.sort(names)
	return names
end

function MapBuilder.prepareTools()
	local existing = ServerStorage:FindFirstChild("ToolModels")
	if existing then
		existing:Destroy()
	end
	local toolModels = Instance.new("Folder")
	toolModels.Name = "ToolModels"
	for _, name in toolModelNames() do
		local model = loadModel(name)
		if model then
			model.WorldPivot = CFrame.new()
			for _, light in model:GetDescendants() do
				if light:IsA("Light") then
					light.Range = 4 -- lumière plus discrète en main
				end
			end
			model.Parent = toolModels
		end
	end
	toolModels.Parent = ServerStorage
	print(`[MapBuilder] {#toolModels:GetChildren()} modèles d'outils prêts. Pense à sauvegarder la place.`)
end

return MapBuilder
