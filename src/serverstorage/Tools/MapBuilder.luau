--!strict
-- OUTIL DE STUDIO (mode édition) : génère la map UNE FOIS, à partir de ServerStorage/MapLayout.
-- Le résultat (Workspace.Map + terrain) est enregistré dans la place : on le retouche ensuite à la main,
-- le jeu ne le régénère jamais. Rojo ne gère pas le Workspace : il n'écrase pas ces modifications.
--
-- Dans la barre de commande de Studio (View → Command Bar), en mode édition, Rojo connecté :
--   require(game.ServerStorage.Tools.MapBuilder).build()        -- première génération (environ une minute)
--   require(game.ServerStorage.Tools.MapBuilder).build(true)    -- tout effacer et regénérer
--   require(game.ServerStorage.Tools.MapBuilder).prepareTools() -- outils en main (ServerStorage.ToolModels)
--   require(game.ServerStorage.Tools.MapBuilder).prepareModels({ "GardienCorps" }) -- modèles posés en jeu
--   require(game.ServerStorage.Tools.MapBuilder).prepareWorldModels() -- habitants et animaux, s'ils ont disparu
-- Puis File → Save (ou Publish) pour garder la map.
--
-- Les services du jeu ne connaissent pas la map : ils trouvent tout par tags :
--   HarvestNode (attribut Resource), Workbench, GreatAnvil, SecretPedestal (Index), ZoneGate / ZoneSpawn (attribut Zone), Merchant, Shop, Orders,
--   RecordsBoard, HubBuilding (attribut Role), NightLight (lumières allumées la nuit), NightGlow (vitres),
--   NpcSpot (attribut NpcId : place d'un habitant), MillBlades (ailes du moulin), Smoke (cheminées). Un nœud copié-collé à la main garde ses tags : il fonctionne.

local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))
local TerrainShape = require(script.Parent:WaitForChild("TerrainShape"))
local ModelAssets = require(ServerStorage:WaitForChild("ModelAssets"))
local Villagers = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Villagers"))
local PartMaterials = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PartMaterials"))

local MapBuilder = {}

local terrain = workspace.Terrain
local rng = Random.new(MapLayout.Seed)
local mapFolder: Folder
local occupied: { { position: Vector3, radius: number } } = {} -- emplacements déjà pris

local COLORS = {
	portal = Color3.fromRGB(150, 90, 255),
	lamp = Color3.fromRGB(255, 200, 120),
	board = Color3.fromRGB(162, 129, 93),
	sign = Color3.fromRGB(43, 30, 77),
}
local FBX_UNIT = 0.01 -- un modèle importé fait 100 studs par unité Blender
local LIGHT_RANGE = 8
local LIGHT_BRIGHTNESS = 1.5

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
	local existing = mapFolder:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = mapFolder
	return f
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function isFree(position: Vector3, radius: number): boolean
	for _, spot in occupied do
		if math.abs(spot.position.Y - position.Y) < 100 then -- surface et caverne ne se gênent pas
			local dx, dz = spot.position.X - position.X, spot.position.Z - position.Z
			if dx * dx + dz * dz < (spot.radius + radius) ^ 2 then
				return false
			end
		end
	end
	return true
end

local function occupy(position: Vector3, radius: number)
	table.insert(occupied, { position = position, radius = radius })
end

-- Sol sous un point (terrain seulement)
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { terrain }
groundParams.IgnoreWater = true

local function groundAt(position: Vector3): Vector3
	local underground = position.Y < -50
	local from = if underground then position.Y + 10 else 200
	local result = workspace:Raycast(Vector3.new(position.X, from, position.Z), Vector3.new(0, -260, 0), groundParams)
	return if result then result.Position else position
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

-- ===== Modèles =====
-- Chaque modèle est chargé une fois (InsertService:LoadAsset, avec le compte Studio, propriétaire des assets)
-- puis préparé : couleurs et matériaux de Config/PartMaterials d'après le nom de chaque pièce, pivot à
-- l'origine du modèle Blender (au sol), 1 stud par unité. Gardés dans ServerStorage.Models.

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
			local key = materialKey(descendant.Name)
			-- « Rune_3 » : pièces numérotées qui partagent la matière « Rune »
			local def = PartMaterials[key] or PartMaterials[(string.gsub(key, "_%d+$", ""))]
			if not def then
				warn(`[MapBuilder] {model.Name} : pièce « {descendant.Name} » absente de Config/PartMaterials`)
				continue
			end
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
		end
	end
end

-- Charge un modèle envoyé sur Roblox (ModelAssets) et applique les matériaux.
local function loadModel(name: string): Model?
	local assetId = (ModelAssets :: any)[name]
	if not assetId then
		warn(`[MapBuilder] Modèle {name} absent de ModelAssets (outils/upload_models.sh)`)
		return nil
	end
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(InsertService.LoadAsset, InsertService, assetId)
		if ok then
			break
		end
		task.wait(attempt)
	end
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
	model.WorldPivot = CFrame.new()
	model:ScaleTo(FBX_UNIT)
	model.Parent = folderOfModels
	return model
end

-- Ajoute des modèles à ServerStorage.Models sans toucher à la map : ceux que le jeu pose lui-même (Profondeurs).
function MapBuilder.prepareModels(names: { string })
	for _, name in names do
		local model = template(name)
		print(`[MapBuilder] {name} : {if model then "prêt" else "ABSENT"}`)
	end
	print("[MapBuilder] Pense à sauvegarder la place.")
end

-- Charge en parallèle tous les modèles cités par le plan
local function preloadTemplates()
	local names: { [string]: boolean } = {}
	for name in ModelAssets :: any do
		names[name] = true
	end
	local pending = 0
	for name in names do
		while pending >= 12 do
			task.wait()
		end
		pending += 1
		task.spawn(function()
			template(name)
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
end

-- Pose un modèle ; `scale` en studs par unité Blender
local function place(name: string, scale: number, cframe: CFrame, parent: Instance): Model?
	local source = template(name)
	if not source then
		return nil
	end
	local model = source:Clone()
	model:ScaleTo(scale * FBX_UNIT)
	model:PivotTo(cframe)
	for _, light in model:GetDescendants() do
		if light:IsA("PointLight") then
			light.Range = math.max(8, scale * 3)
		end
	end
	model.Parent = parent
	return model
end

local function upright(position: Vector3, yaw: number): CFrame
	return CFrame.new(position) * CFrame.Angles(0, math.rad(yaw), 0)
end

local function footprint(model: Model): number
	local size = model:GetExtentsSize()
	return math.max(size.X, size.Z) / 2
end

-- Collisions : "precise" (on entre ou on marche dedans), "walls" (maison fermée : murs seuls), "hull"
-- (enveloppe simple), "none"
local WALLS = { Enduit = true, Pierre = true }

local function setCollisions(model: Model, mode: string)
	local small = model:GetExtentsSize().Magnitude < 9
	for _, piece in model:GetDescendants() do
		if piece:IsA("MeshPart") then
			local key = materialKey(piece.Name)
			local solid = mode ~= "none" and piece.Transparency < 1
			if mode == "walls" then
				solid = WALLS[key] == true or (model.Name == "Grange" and key == "Tissu")
			end
			piece.CanCollide = solid
			piece.CanTouch = false
			piece.CanQuery = solid
			if solid and mode ~= "hull" then
				piece.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
			end
			if small then
				piece.CastShadow = false
			end
		end
	end
end

-- Lumières : pièces « Lampe » (lampadaires, lanternes). En surface elles s'allument la nuit (AmbienceController,
-- tag NightLight) ; sous terre elles restent allumées. Vitres : tag NightGlow.
local function setLights(model: Model, underground: boolean, scale: number)
	for _, piece in model:GetDescendants() do
		if not piece:IsA("BasePart") then
			continue
		end
		local key = materialKey(piece.Name)
		if key == "Lampe" then
			local light = Instance.new("PointLight")
			light.Color = COLORS.lamp
			light.Range = if underground then 34 else scale * 6
			light.Brightness = if underground then 0.55 else 1.1
			light.Enabled = underground
			light.Parent = piece
			if not underground then
				CollectionService:AddTag(light, "NightLight")
			end
		elseif key == "Vitre" and not underground then
			CollectionService:AddTag(piece, "NightGlow")
		end
	end
end

-- Partie invisible : cible du joueur et pièce de référence du nœud (PrimaryPart)
local function addHitbox(model: Model, size: Vector3?)
	local box, extents = model:GetBoundingBox()
	local cframe, final = box, extents * 0.8
	if size then
		final = size
		cframe = model:GetPivot() * CFrame.new(0, size.Y / 2, 0)
	end
	model.PrimaryPart = part({
		Name = "Hitbox",
		Size = final,
		CFrame = cframe,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
end

-- ===== Bâtiments =====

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

-- Pas d'herbe (décoration du terrain) qui traverse les planchers : terre sous l'emprise du modèle
local function clearGrassUnder(model: Model)
	local cframe, size = model:GetBoundingBox()
	local half = math.min(size.X, size.Z) * 0.42
	local bottom = cframe.Position - Vector3.new(0, size.Y / 2, 0)
	local region = Region3.new(bottom - Vector3.new(half, 8, half), bottom + Vector3.new(half, 4, half)):ExpandToGrid(4)
	terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Ground)
end

-- Fumée de cheminée : point au sommet des pièces « cheminée » (le plus haut point du bâtiment)
local CHIMNEYS: { [string]: Vector3 } = { -- repère Blender (x, y, z)
	Maison1 = Vector3.new(-1.6, 1.0, 5.9),
	Maison2 = Vector3.new(1.7, 0.9, 8.9),
	Maison3 = Vector3.new(-1.4, 1.0, 8.9),
	Maison4 = Vector3.new(-2.1, 0.8, 6.2),
	Taverne = Vector3.new(2.9, 1.1, 9.7),
}

local function addSmoke(model: Model, scale: number)
	local spot = CHIMNEYS[model.Name]
	if not spot then
		return
	end
	-- Blender (x, y, z) → Roblox : façade -Y → -Z, X inversé (même main)
	local point = part({
		Name = "Smoke",
		Size = Vector3.one * 0.5,
		CFrame = model:GetPivot() * CFrame.new(-spot.X * scale, spot.Z * scale, spot.Y * scale),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	CollectionService:AddTag(point, "Smoke")
end

local function placeWorkbench()
	local bench = MapLayout.Hub.workbench
	local hubFolder = folder("Village")
	for _, building in hubFolder:GetChildren() do
		if building:GetAttribute("Role") ~= "Forge" or not building:IsA("Model") then
			continue
		end
		local spot = (facadeFrame(building) * CFrame.new(bench.offset)).Position
		-- hauteur du dallage de la forge
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { building }
		local hit = workspace:Raycast(spot + Vector3.new(0, 7, 0), Vector3.new(0, -12, 0), params)
		local base = Vector3.new(spot.X, if hit then hit.Position.Y else spot.Y + 1.4, spot.Z)
		local model = place("Etabli", bench.scale, CFrame.new(base) * building:GetPivot().Rotation, hubFolder)
		if model then
			setCollisions(model, "precise")
			setLights(model, false, 3)
			addHitbox(model)
			CollectionService:AddTag(model, "Workbench")
		end
	end
end

-- Rotonde des secrets : la Grande Enclume au centre, un socle par page perdue. Le socle 1 est face au joueur qui
-- arrive ; les clients (SecretHallController) allument les runes et posent les objets trouvés.
local function placeSecretHall(village: Instance)
	local hall = MapLayout.Hub.secrets
	local ground = groundAt(hall.position)
	local base = CFrame.new(ground) * HALF_TURN -- façade vers le sud, d'où arrivent les joueurs
	local rotunda = place("RotondeSecrets", hall.rotunda, base, village)
	if not rotunda then
		return
	end
	setCollisions(rotunda, "precise")
	occupy(hall.position, footprint(rotunda))
	local floor = base * CFrame.new(0, 0.25 * hall.rotunda, 0)
	local anvil = place("GrandeEnclume", hall.anvil, floor, village)
	if anvil then
		setCollisions(anvil, "precise")
		CollectionService:AddTag(anvil, "GreatAnvil")
	end
	for index = 1, 10 do
		local angle = math.rad(36 * (index - 1))
		local spot = floor * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -hall.radius)
		local pedestal = place("Piedestal", hall.pedestal, spot, village)
		if pedestal then
			setCollisions(pedestal, "hull")
			local point = part({
				Name = "PedestalTop",
				Size = Vector3.new(1, 0.2, 1),
				CFrame = spot * CFrame.new(0, 0.8 * hall.pedestal, 0),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = pedestal,
			})
			point:SetAttribute("Index", index)
			CollectionService:AddTag(point, "SecretPedestal")
		end
	end
end

local function placeBuildings()
	local hub = MapLayout.Hub
	local village = folder("Village")
	local source = template("Fontaine")
	if source then
		local size = source:GetExtentsSize()
		local scale = hub.fountain.size / math.max(size.X, size.Y, size.Z)
		local fountain = place("Fontaine", scale, CFrame.new(groundAt(hub.fountain.position)), village)
		if fountain then
			setCollisions(fountain, "precise")
			occupy(hub.fountain.position, footprint(fountain))
		end
	end
	placeSecretHall(village)
	for _, building in hub.buildings do
		local scale = building.scale or MapLayout.Scale.Building
		local position = groundAt(building.position)
		local yaw = yawToward(building.position, building.facing or hub.center)
		local model = place(building.model, scale, upright(position, yaw), village)
		if not model then
			continue
		end
		setCollisions(model, if building.walls then "walls" else "precise")
		setLights(model, false, scale)
		addSmoke(model, scale)
		clearGrassUnder(model)
		occupy(building.position, footprint(model) * 0.95)
		CollectionService:AddTag(model, "HubBuilding")
		local cframe = facadeFrame(model)
		if building.role then
			model:SetAttribute("Role", building.role)
			if building.role == "Records" then
				recordsScreen(model)
			elseif building.role ~= "Forge" and building.role ~= "Tavern" then
				interactionPoint(model, cframe * CFrame.new(building.interact or Vector3.new(0, 3, 5)), building.role)
			end
		end
		if building.sign then
			-- le panneau regarde vers la façade (texte des deux côtés)
			sign(cframe * CFrame.new(building.sign.offset), building.sign.title, building.sign.subtitle)
		end
		if building.model == "PorteVille" then
			sign(cframe * CFrame.new(0, 28.5, 2), "LUCKY ANVIL", "Mine · Forge · Discover")
		elseif building.model == "Moulin" then
			local axis = model:GetPivot() * CFrame.new(0, 7.35 * scale, -2.45 * scale)
			local blades = place("MoulinAiles", scale, axis, village)
			if blades then
				setCollisions(blades, "none")
				CollectionService:AddTag(blades, "MillBlades")
			end
		end
	end
	-- Point de départ des joueurs
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0 -- pas de champ de force
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Position = groundAt(hub.spawn) + Vector3.new(0, 0.5, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	local decal = spawn:FindFirstChildWhichIsA("Decal")
	if decal then
		decal:Destroy()
	end
	spawn.Parent = village
	task.wait(3) -- les collisions précises sont calculées en différé (sol de la forge)
	placeWorkbench()
end

-- ===== Décor =====

local function placeProps()
	local props = folder("Props")
	for _, prop in MapLayout.Props do
		local scale = prop.scale or MapLayout.Scale.Prop
		-- hauteur donnée (ponts, barques, fanions) ou posé au sol (Y = 2 dans le plan)
		local position = if prop.position.Y == 2 then groundAt(prop.position) else prop.position
		local model = place(prop.model, scale, upright(position, prop.yaw or 0), props)
		if model then
			setCollisions(model, if prop.ghost then "none" elseif prop.model == "Pont" then "precise" else "hull")
			setLights(model, false, scale)
			if prop.model ~= "Pont" and prop.model ~= "Fanions" then
				occupy(prop.position, math.min(footprint(model), 9))
			end
		end
	end
end

-- Lampadaires en quinconce le long des rues
local function placeLamps()
	local props = folder("Props")
	for _, road in MapLayout.Roads do
		if not road.lamps then
			continue
		end
		local side, travelled = 1, 12
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local direction = (b - a).Unit
			local length = (b - a).Magnitude
			while travelled < length do
				local right = Vector3.new(-direction.Z, 0, direction.X) * side
				local spot = a + direction * travelled + right * (road.width / 2 + 1.5)
				if isFree(spot, 1) then
					-- le bras de la lanterne part vers la rue (axe -X du modèle importé)
					local toRoad = -right
					local cframe = CFrame.fromMatrix(groundAt(spot), -toRoad, Vector3.yAxis)
					local model = place("Lampadaire", 4.2, cframe, props)
					if model then
						setCollisions(model, "hull")
						setLights(model, false, 4.6)
						occupy(spot, 1.5)
					end
				end
				side = -side
				travelled += 17
			end
			travelled -= length
		end
	end
end

local function placeFences()
	local props = folder("Props")
	local length = 3 * MapLayout.Scale.Prop
	for _, line in MapLayout.Fences do
		for i = 1, #line - 1 do
			local a, b = line[i], line[i + 1]
			local count = math.max(1, math.round((b - a).Magnitude / length))
			for k = 0, count - 1 do
				local p1, p2 = groundAt(a:Lerp(b, k / count)), groundAt(a:Lerp(b, (k + 1) / count))
				local middle = (p1 + p2) / 2
				local cframe = CFrame.fromMatrix(middle, (p2 - p1).Unit, Vector3.yAxis)
				local scale = (b - a).Magnitude / count / 3
				local model = place("Cloture", scale, cframe, props)
				if model then
					setCollisions(model, "hull")
					occupy(middle, 4)
				end
			end
		end
	end
end

-- Panneaux fléchés du poteau indicateur
local function placeSignpost()
	local post = MapLayout.Props
	for _, prop in post do
		if prop.model ~= "PoteauIndicateur" then
			continue
		end
		local base = groundAt(prop.position)
		local targets = {
			{ "DEEP MINE", Vector3.new(0, 0, -236) },
			{ "STONE QUARRY", Vector3.new(262, 0, -52) },
			{ "COPPER CANYON", Vector3.new(190, 0, 172) },
			{ "OAK FOREST", Vector3.new(-250, 0, 58) },
			{ "FARM & LAKE", Vector3.new(-24, 0, 226) },
		}
		for i, target in targets do
			local direction = (flat(target[2]) - flat(base)).Unit
			local center = base + Vector3.new(0, 12.2 - i * 1.75, 0) + direction * 4.3
			local board = part({
				Name = "Arrow",
				Size = Vector3.new(8, 1.5, 0.35),
				CFrame = CFrame.fromMatrix(center, direction, Vector3.yAxis),
				Color = COLORS.board,
				Material = Enum.Material.Wood,
				Parent = folder("Props"),
			})
			for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
				local gui = Instance.new("SurfaceGui")
				gui.Face = face
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 40
				gui.LightInfluence = 0.4
				gui.Parent = board
				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Size = UDim2.fromScale(0.94, 0.86)
				label.Position = UDim2.fromScale(0.03, 0.09)
				-- la face avant regarde -Z : la flèche (+X du panneau) est à gauche de cette face
				label.Text = if face == Enum.NormalId.Front then `< {target[1]}` else `{target[1]} >`
				label.TextScaled = true
				label.FontFace = Font.fromEnum(Enum.Font.LuckiestGuy)
				label.TextColor3 = Color3.fromRGB(255, 246, 222)
				label.Parent = gui
				local stroke = Instance.new("UIStroke")
				stroke.Thickness = 2
				stroke.Color = Color3.fromRGB(60, 40, 24)
				stroke.Parent = label
			end
		end
	end
end

local function randomIn(regions: { MapLayout.Circle }): Vector3
	-- régions tirées selon leur surface : densité homogène
	local total = 0
	for _, region in regions do
		total += region.radius ^ 2
	end
	local pick = rng:NextNumber() * total
	local chosen = regions[#regions]
	for _, region in regions do
		pick -= region.radius ^ 2
		if pick <= 0 then
			chosen = region
			break
		end
	end
	local angle, r = rng:NextNumber(0, math.pi * 2), chosen.radius * math.sqrt(rng:NextNumber())
	return chosen.center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
end

local function slopeAt(x: number, z: number): number
	local h = TerrainShape.height
	return math.max(math.abs(h(x + 4, z) - h(x - 4, z)), math.abs(h(x, z + 4) - h(x, z - 4))) / 8
end

local function caveSpotOk(p: Vector3, clearance: number): boolean
	local cave = MapLayout.Cave
	for _, offset in { Vector3.zero, Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local q = p + offset * 5
		if TerrainShape.caveClearance(q.X, q.Z) < clearance then
			return false
		end
	end
	if (flat(p) - Vector3.new(cave.lake.x, 0, cave.lake.z)).Magnitude < cave.lake.radius + 6 then
		return false
	end
	for _, rail in cave.rails do
		if TerrainShape.lineDistance(p.X, p.Z, rail) < 7 then
			return false
		end
	end
	return true
end

-- Emplacement valable pour un objet posé au hasard (hors routes, eau, pentes, bâtiments)
local function validSpot(p: Vector3, radius: number, roadMargin: number, maxSlope: number): boolean
	if not isFree(p, radius) then
		return false
	end
	if p.Y < -50 then
		return caveSpotOk(p, 9)
	end
	local _, road = TerrainShape.road(p.X, p.Z)
	return road > roadMargin
		and TerrainShape.waterDistance(p.X, p.Z) > 5
		and (flat(p) - flat(MapLayout.Hub.center)).Magnitude > MapLayout.Hub.radius + 2
		and slopeAt(p.X, p.Z) < maxSlope
end

local function placeNodes()
	local nodesFolder = folder("Nodes")
	for _, group in MapLayout.Nodes do
		local placed = 0
		for _ = 1, group.count * 80 do
			if placed >= group.count then
				break
			end
			local candidate = randomIn(group.regions)
			if not validSpot(candidate, MapLayout.MinNodeSpacing / 2, 4, 0.55) then
				continue
			end
			local ground = groundAt(candidate)
			if group.resource ~= "Stone" and ground.Y > 14 then
				continue -- pas sur les falaises (la pierre, elle, se récolte sur les gradins)
			end
			local scale = rng:NextNumber(group.scale[1], group.scale[2])
			local name = group.models[rng:NextInteger(1, #group.models)]
			local model =
				place(name, scale, upright(ground - Vector3.new(0, 0.35, 0), rng:NextNumber(0, 360)), nodesFolder)
			if not model then
				continue
			end
			local trunk = group.trunk
			setCollisions(model, if trunk then "none" else "hull")
			if trunk then
				-- seul le tronc bloque ; la cible du joueur est au pied de l'arbre
				part({
					Name = "Trunk",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(10, trunk * 2, trunk * 2),
					CFrame = model:GetPivot() * CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, math.pi / 2),
					Transparency = 1,
					Parent = model,
				})
				addHitbox(model, Vector3.new(trunk * 2.6, 8, trunk * 2.6))
			else
				addHitbox(model)
			end
			model.Name = `{group.resource}Node`
			model:SetAttribute("Resource", group.resource)
			CollectionService:AddTag(model, "HarvestNode")
			occupy(candidate, MapLayout.MinNodeSpacing / 2)
			placed += 1
		end
		if placed < group.count then
			warn(`[Map] {group.resource} : {placed}/{group.count} nœuds placés (zones trop petites ?)`)
		end
		task.wait()
	end
end

local function placeDecor()
	local decor = folder("Decor")
	for _, group in MapLayout.Decor do
		local placed = 0
		for try = 1, group.count * 25 do
			if placed >= group.count then
				break
			end
			if try % 200 == 0 then
				task.wait()
			end
			local p = randomIn(group.regions)
			local spacing = group.spacing or 2
			if group.maxHeight then -- sapins des montagnes
				local h = TerrainShape.height(p.X, p.Z)
				if flat(p).Magnitude < MapLayout.Terrain.edge + 8 or h < 6 or h > group.maxHeight then
					continue
				end
			end
			if not validSpot(p, spacing, 1.5, group.slope or 0.6) then
				continue
			end
			local canyon = (flat(p) - flat(MapLayout.Terrain.canyon.center)).Magnitude < MapLayout.Terrain.canyon.radius
			local quarry = (flat(p) - flat(MapLayout.Terrain.quarry.center)).Magnitude < 130 and p.X > 215
			if (canyon or quarry) and not group.solid then
				continue -- roche nue : pas de fleurs
			end
			local scale = rng:NextNumber(group.scale[1], group.scale[2])
			local sink = if group.solid then scale * 0.75 else 0.2
			local model = place(
				group.models[rng:NextInteger(1, #group.models)],
				scale,
				upright(groundAt(p) - Vector3.new(0, sink, 0), rng:NextNumber(0, 360)),
				decor
			)
			if model then
				setCollisions(model, if group.solid then "hull" else "none")
				occupy(p, if group.solid then footprint(model) * 0.7 else spacing)
				placed += 1
			end
		end
		task.wait()
	end
	-- Bord de l'eau : roseaux sur la rive, nénuphars à la surface
	local reeds, lilies = 0, 0
	for try = 1, 6000 do
		if try % 400 == 0 then
			task.wait()
		end
		local x, z = rng:NextNumber(-270, -120), rng:NextNumber(-290, 320)
		local w = TerrainShape.waterDistance(x, z)
		local p = Vector3.new(x, 0, z)
		if w > 1 and w < 5 and reeds < 60 and isFree(p, 2) and groundAt(p).Y < 3 then
			local model =
				place("Roseaux", rng:NextNumber(2.2, 3.4), upright(groundAt(p), rng:NextNumber(0, 360)), decor)
			if model then
				setCollisions(model, "none")
				occupy(p, 2.5)
				reeds += 1
			end
		elseif w < -7 and z > 120 and lilies < 22 and isFree(p, 5) then
			local at = Vector3.new(x, MapLayout.Terrain.waterLevel - 0.1, z)
			local model = place("Nenuphars", rng:NextNumber(2.4, 3.4), upright(at, rng:NextNumber(0, 360)), decor)
			if model then
				setCollisions(model, "none")
				occupy(p, 6)
				lilies += 1
			end
		end
	end
end

-- Murs invisibles : cercle de panneaux dans les montagnes
local function placeWalls()
	local walls = folder("Walls")
	local radius, sides = MapLayout.Terrain.wall, 28
	for i = 1, sides do
		local angle = i / sides * math.pi * 2
		local position = Vector3.new(math.cos(angle) * radius, 130, math.sin(angle) * radius)
		part({
			Name = "Wall",
			Size = Vector3.new(2 * radius * math.tan(math.pi / sides) + 2, 300, 2),
			CFrame = CFrame.lookAt(position, Vector3.new(0, 130, 0)),
			Transparency = 1,
			CanQuery = false,
			Parent = walls,
		})
	end
end

-- Cascade à la source de la rivière : écume et bruine
local function placeWaterfall()
	local fall = MapLayout.Terrain.waterfall
	local mist = part({
		Name = "Waterfall",
		Size = Vector3.new(fall.width, 1, 6),
		Position = Vector3.new(fall.position.X, 0.5, fall.position.Z + 8),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(235, 246, 255))
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new(5, 11)
	emitter.Lifetime = NumberRange.new(1.5, 2.6)
	emitter.Rate = 22
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(50, 50)
	emitter.Parent = mist
	-- filets d'eau blanche le long de la chute
	local top = part({
		Name = "WaterfallTop",
		Size = Vector3.new(fall.width - 2, 1, 1),
		Position = Vector3.new(fall.position.X, fall.height - 1, fall.position.Z + 6.5),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local streaks = Instance.new("ParticleEmitter")
	streaks.Texture = "rbxasset://textures/particles/smoke_main.dds"
	streaks.EmissionDirection = Enum.NormalId.Bottom
	streaks.Color = ColorSequence.new(Color3.fromRGB(240, 250, 255))
	streaks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 0.85),
	})
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Squash = NumberSequence.new(1.6)
	streaks.Size = NumberSequence.new(3, 5)
	streaks.Acceleration = Vector3.new(0, -30, 0)
	streaks.Speed = NumberRange.new(12, 18)
	streaks.Lifetime = NumberRange.new(1.2, 1.4)
	streaks.Rate = 34
	streaks.Parent = top
end

-- ===== Mine profonde =====

-- Portail : modèle EntreeMine, voile lumineux tagué ZoneGate (ProgressionService) et panneau
local function gate(parent: Instance, base: Vector3, yaw: number, zoneId: string, title: string, subtitle: string)
	local scale = MapLayout.Scale.Building
	local ground = groundAt(base)
	local frame = upright(ground, yaw)
	local model = place("EntreeMine", scale, frame, parent)
	if model then
		setCollisions(model, "precise")
		setLights(model, true, scale)
	end
	local portal = part({
		Name = `{zoneId}Gate`,
		Size = Vector3.new(14.5, 15.5, 1),
		CFrame = frame * CFrame.new(0, 7.5, 1),
		Color = COLORS.portal,
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		CanCollide = false,
		Parent = parent,
	})
	portal:SetAttribute("Zone", zoneId)
	CollectionService:AddTag(portal, "ZoneGate")
	-- la façade regarde -Z : le panneau (texte sur ses deux faces) est posé devant la poutre
	sign(frame * CFrame.new(0, 21, -4.5), title, subtitle)
	occupy(base, 16)
end

local function placeMine()
	local entrance = folder("DeepMineEntrance")
	local mine = MapLayout.MineEntrance
	gate(entrance, mine.gate, 180, "DeepMine", "DEEP MINE", "Miner Lv 10 · Copper Pickaxe")
	zoneSpawn(entrance, groundAt(mine.meadowSpawn), "Meadow")
	occupy(mine.meadowSpawn, 10)

	local cave = MapLayout.Cave
	local caveFolder = folder("DeepMineCave")
	zoneSpawn(caveFolder, groundAt(cave.spawn), "DeepMine")
	occupy(cave.spawn, 12)
	gate(caveFolder, cave.exitGate, 0, "Meadow", "MEADOW", "Back to the surface")

	-- Rails : tronçons de 4 unités
	local railScale = 3
	for _, line in cave.rails do
		local a, b = line[1], line[2]
		local count = math.round((b - a).Magnitude / (4 * railScale))
		for k = 0, count - 1 do
			local p1, p2 = groundAt(a:Lerp(b, k / count)), groundAt(a:Lerp(b, (k + 1) / count))
			local rail = place("Rail", railScale, CFrame.lookAt((p1 + p2) / 2, p2), caveFolder)
			if rail then
				setCollisions(rail, "none")
			end
		end
	end
	for _, cart in { { "WagonnetFer", 60 }, { "WagonnetCuivre", 82 }, { "WagonnetFer", -70 } } do
		local z = cart[2] :: number
		local x = if z > 20 then 6 else 6 + 6 * (20 - z) / 132
		local model = place(
			cart[1] :: string,
			3,
			upright(groundAt(Vector3.new(x, cave.floor, z)) + Vector3.yAxis * 0.5, 0),
			caveFolder
		)
		if model then
			setCollisions(model, "hull")
			occupy(Vector3.new(x, cave.floor, z), 5)
		end
	end
	-- Étais dans les galeries
	for _, tunnel in cave.tunnels do
		local a, b = tunnel[1], tunnel[2]
		local length = (b - a).Magnitude
		local count = math.max(1, math.floor(length / 24))
		for k = 1, count do
			local p = groundAt(a:Lerp(b, (k - 0.5) / count))
			if TerrainShape.caveClearance(p.X, p.Z) < 24 then
				local model = place("Etai", 4.4, CFrame.lookAt(p, p + (b - a).Unit), caveFolder)
				if model then
					setCollisions(model, "precise")
					setLights(model, true, 4)
				end
			end
		end
	end
	-- Ponctuation : lanternes contre les parois des salles, lueurs roses dans la grotte de quartz
	for _, chamber in cave.chambers do
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2 + 0.4
			local p = Vector3.new(
				chamber.x + math.cos(angle) * chamber.rx * 0.72,
				cave.floor,
				chamber.z + math.sin(angle) * chamber.rz * 0.72
			)
			if caveSpotOk(p, 8) and isFree(p, 3) then
				local model = place("LanterneMine", 4.2, upright(groundAt(p), rng:NextNumber(0, 360)), caveFolder)
				if model then
					setCollisions(model, "hull")
					setLights(model, true, 4)
					occupy(p, 3)
				end
			end
		end
	end
	for _, prop in
		{
			{ "TasMinerai", 26, 34 },
			{ "Marchandises", -14, 92 },
			{ "Echafaudage", -44, 20 },
			{ "TasMinerai", 34, -104 },
			{ "Tente", 20, 98 },
			{ "FeuDeCamp", 16, 86 },
		}
	do
		local p = Vector3.new(prop[2] :: number, cave.floor, prop[3] :: number)
		local model = place(prop[1] :: string, 3.6, upright(groundAt(p), rng:NextNumber(0, 360)), caveFolder)
		if model then
			setCollisions(model, "hull")
			setLights(model, true, 3)
			occupy(p, 7)
		end
	end
end

local function placeCaveDecor()
	local caveFolder = folder("DeepMineCave")
	local cave = MapLayout.Cave
	local function anywhere(): Vector3
		local chamber = cave.chambers[rng:NextInteger(1, #cave.chambers)]
		local angle, r = rng:NextNumber(0, math.pi * 2), math.sqrt(rng:NextNumber()) * 0.95
		return Vector3.new(
			chamber.x + math.cos(angle) * chamber.rx * r,
			cave.floor,
			chamber.z + math.sin(angle) * chamber.rz * r
		)
	end
	for _, group in MapLayout.CaveDecor do
		local placed = 0
		for _ = 1, group.count * 30 do
			local p = anywhere()
			if placed < group.count and isFree(p, group.spacing + 1) and caveSpotOk(p, 5) then
				local scale = rng:NextNumber(group.scale[1], group.scale[2])
				local model = place(
					group.models[1],
					scale,
					upright(groundAt(p) - Vector3.new(0, 0.3, 0), rng:NextNumber(0, 360)),
					caveFolder
				)
				if model then
					setCollisions(model, if group.solid then "hull" else "none")
					occupy(p, group.spacing)
					placed += 1
				end
			end
		end
	end
	-- Stalactites au plafond
	for _ = 1, 60 do
		local p = anywhere()
		local up = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, 80, 0), groundParams)
		if up and up.Position.Y - cave.floor > 20 then
			local model = place(
				"Stalactites1",
				rng:NextNumber(2.4, 4.6),
				upright(up.Position + Vector3.new(0, 1.5, 0), rng:NextNumber(0, 360)),
				caveFolder
			)
			if model then
				setCollisions(model, "none")
			end
		end
	end
	-- Ambiances : grotte de quartz rose, galerie d'argent bleutée
	for _, glow in
		{
			{ x = 140, z = -34, color = Color3.fromRGB(255, 130, 215) },
			{ x = 122, z = -58, color = Color3.fromRGB(210, 120, 255) },
			{ x = 160, z = -14, color = Color3.fromRGB(255, 130, 215) },
			{ x = -152, z = -44, color = Color3.fromRGB(110, 190, 255) },
			{ x = -124, z = -8, color = Color3.fromRGB(150, 200, 255) },
		}
	do
		local bulb = part({
			Name = "Glow",
			Size = Vector3.one,
			Position = Vector3.new(glow.x, cave.floor + 15, glow.z),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = caveFolder,
		})
		local light = Instance.new("PointLight")
		light.Color = glow.color
		light.Range = 52
		light.Brightness = 1.4
		light.Parent = bulb
	end
end

-- ===== Habitants =====

-- Place de chaque habitant fixe : petite pièce invisible tagguée NpcSpot, à déplacer ou tourner dans Studio.
local function placeNpcSpots()
	local spots = folder("NpcSpots")
	for _, villager in Villagers.List do
		if not villager.position or not villager.facing then
			continue
		end
		local ground = groundAt(villager.position)
		-- plancher d'un bâtiment (forge, étal...) s'il y en a un
		local hit = workspace:Raycast(ground + Vector3.new(0, 5, 0), Vector3.new(0, -8, 0))
		local base = if hit then hit.Position else ground
		local lift = villager.lift
		if lift then
			part({
				Name = "Estrade",
				Size = Vector3.new(4, lift, 3.4),
				CFrame = CFrame.lookAt(base, Vector3.new(villager.facing.X, base.Y, villager.facing.Z))
					* CFrame.new(0, lift / 2, 0),
				Color = Color3.fromRGB(122, 84, 56),
				Material = Enum.Material.WoodPlanks,
				Parent = spots,
			})
			base += Vector3.new(0, lift, 0)
		end
		local target = Vector3.new(villager.facing.X, base.Y, villager.facing.Z)
		local spot = part({
			Name = villager.id,
			Size = Vector3.new(2, 1, 1),
			CFrame = CFrame.lookAt(base, target) * CFrame.new(0, 0.5, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = spots,
		})
		spot:SetAttribute("NpcId", villager.id)
		CollectionService:AddTag(spot, "NpcSpot")
		occupy(villager.position, 3)
	end
end

-- Modèles animés par les clients (habitants, animaux) : dossier ReplicatedStorage.WorldModels
local FORGE_HAMMER = "MarteauDeForge" -- scène de forge (client)
local ANIMALS = { "Poule1", "Poule2", "Mouton", "Chat", "Papillon", "Oiseau" }

function MapBuilder.prepareWorldModels()
	local previous = ReplicatedStorage:FindFirstChild("WorldModels")
	if previous then
		previous:Destroy()
	end
	local models = Instance.new("Folder")
	models.Name = "WorldModels"
	local function add(name: string)
		if models:FindFirstChild(name) then
			return
		end
		local tools = ServerStorage:FindFirstChild("ToolModels")
		local source = template(name) or (tools and tools:FindFirstChild(name) :: Model?)
		if source then
			local model = source:Clone()
			for _, piece in model:GetDescendants() do
				if piece:IsA("BasePart") then
					piece.CanCollide = false
					piece.CanTouch = false
					piece.CanQuery = false
					piece.Massless = true
				end
			end
			model.Parent = models
		end
	end
	add(FORGE_HAMMER)
	for _, name in ANIMALS do
		add(name)
	end
	for _, villager in Villagers.List do
		for _, name in villager.look.head do
			add(name)
		end
		for _, name in villager.look.torso or {} do
			add(name)
		end
		if villager.look.hand then
			add(villager.look.hand)
		end
	end
	-- Corps commun : avatar R15 neutre, sans Humanoid (AnimationController : bien moins coûteux)
	local rig = game:GetService("Players")
		:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	rig.Name = "VillagerRig"
	for _, child in rig:GetChildren() do
		if child:IsA("Humanoid") or child:IsA("LuaSourceContainer") or child:IsA("BodyColors") then
			child:Destroy()
		elseif child:IsA("BasePart") then
			child.CanCollide = false
			child.CanTouch = false
			child.CanQuery = false
			child.Material = Enum.Material.SmoothPlastic
			child.Anchored = child.Name == "HumanoidRootPart"
			if child:IsA("MeshPart") then
				child.TextureID = ""
			end
		end
	end
	Instance.new("Animator").Parent = (function()
		local controller = Instance.new("AnimationController")
		controller.Parent = rig
		return controller
	end)()
	rig.Parent = models
	models.Parent = ReplicatedStorage
end

-- ===== Lumière =====

local function setupLighting()
	Lighting.ClockTime = 10
	Lighting.Brightness = 2.4
	Lighting.GeographicLatitude = 32
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 124, 146)
	Lighting.Ambient = Color3.fromRGB(44, 38, 58) -- sombre sous terre, éclairé par les lanternes
	Lighting.ExposureCompensation = 0.1
	local atmosphere = Lighting:FindFirstChildWhichIsA("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.26
	atmosphere.Offset = 0.1
	atmosphere.Haze = 1
	atmosphere.Glare = 0.1
	atmosphere.Color = Color3.fromRGB(214, 224, 245)
	atmosphere.Decay = Color3.fromRGB(130, 130, 170)
	atmosphere.Parent = Lighting
	local grade = Lighting:FindFirstChildWhichIsA("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect")
	grade.Saturation = 0.12
	grade.Contrast = 0.06
	grade.Parent = Lighting
	local bloom = Lighting:FindFirstChildWhichIsA("BloomEffect") or Instance.new("BloomEffect")
	bloom.Intensity = 0.35
	bloom.Size = 18
	bloom.Threshold = 1.6
	bloom.Parent = Lighting
	local rays = Lighting:FindFirstChildWhichIsA("SunRaysEffect") or Instance.new("SunRaysEffect")
	rays.Intensity = 0.04
	rays.Parent = Lighting

	-- Teintes plus vives, proches des modèles low-poly
	for material, color in
		{
			[Enum.Material.Grass] = Color3.fromRGB(112, 164, 82),
			[Enum.Material.LeafyGrass] = Color3.fromRGB(112, 156, 84),
			[Enum.Material.Ground] = Color3.fromRGB(150, 114, 82),
			[Enum.Material.Mud] = Color3.fromRGB(122, 90, 64),
			[Enum.Material.Sand] = Color3.fromRGB(214, 180, 134),
			[Enum.Material.Sandstone] = Color3.fromRGB(190, 118, 80),
			[Enum.Material.Rock] = Color3.fromRGB(116, 114, 120),
			[Enum.Material.Limestone] = Color3.fromRGB(150, 148, 146),
			[Enum.Material.Slate] = Color3.fromRGB(112, 112, 122),
			[Enum.Material.Cobblestone] = Color3.fromRGB(162, 154, 148),
			[Enum.Material.Snow] = Color3.fromRGB(240, 246, 255),
			[Enum.Material.Basalt] = Color3.fromRGB(74, 62, 92),
		}
	do
		terrain:SetMaterialColor(material, color)
	end
	terrain.WaterColor = Color3.fromRGB(64, 148, 180)
	terrain.WaterTransparency = 0.55
	terrain.WaterReflectance = 0.25
	terrain.WaterWaveSize = 0.08
	terrain.WaterWaveSpeed = 8
end

-- ===== Étapes =====

-- Refait seulement le décor et les bâtiments, sur le terrain existant.
function MapBuilder.populate()
	if RunService:IsRunning() then
		warn("[MapBuilder] À lancer en mode édition (pas pendant Play).")
		return
	end
	local existing = workspace:FindFirstChild("Map")
	if existing then
		existing:Destroy()
	end
	for _, name in { "Baseplate", "SpawnLocation" } do -- scène de départ du modèle de place
		local leftover = workspace:FindFirstChild(name)
		if leftover then
			leftover:Destroy()
		end
	end
	rng = Random.new(MapLayout.Seed)
	occupied = {}
	mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder.Parent = workspace
	local steps = {
		{ "lumière", setupLighting },
		{ "modèles", preloadTemplates },
		{ "bâtiments", placeBuildings },
		{ "décor", placeProps },
		{ "clôtures", placeFences },
		{ "lampadaires", placeLamps },
		{ "panneaux", placeSignpost },
		{ "mine", placeMine },
		{ "habitants", placeNpcSpots },
		{ "modèles animés", MapBuilder.prepareWorldModels },
		{ "nœuds", placeNodes },
		{ "végétation", placeDecor },
		{ "caverne", placeCaveDecor },
		{ "bordure", placeWalls },
		{ "cascade", placeWaterfall },
	} :: { { any } }
	for _, step in steps do
		local started = os.clock()
		step[2]()
		print(string.format("[MapBuilder] %s : %.1f s", step[1], os.clock() - started))
		task.wait()
	end
	print(
		`[MapBuilder] Terminé : {#CollectionService:GetTagged("HarvestNode")} nœuds, `
			.. `{#CollectionService:GetTagged("Workbench")} établi(s). Pense à sauvegarder la place (File → Save).`
	)
end

-- Génère toute la map. Refuse d'écraser une map existante, sauf avec overwrite = true
-- (efface alors Workspace.Map et TOUT le terrain).
function MapBuilder.build(overwrite: boolean?)
	if RunService:IsRunning() then
		warn("[MapBuilder] À lancer en mode édition (pas pendant Play), depuis la barre de commande.")
		return
	end
	if workspace:FindFirstChild("Map") and not overwrite then
		warn("[MapBuilder] Une map existe déjà. build(true) efface Map et le terrain pour tout regénérer.")
		return
	end
	local started = os.clock()
	terrain:Clear()
	TerrainShape.writeSurface()
	TerrainShape.writeCave()
	print(string.format("[MapBuilder] Terrain construit en %.1f s", os.clock() - started))
	MapBuilder.populate()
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
