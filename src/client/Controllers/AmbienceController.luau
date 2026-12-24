--!strict
-- Ambiance, entièrement côté client : heure du jour et lumières, fumées, moulin, animaux, sons, et le titre
-- du lieu où l'on arrive. L'heure vient de DayCycle : la même pour tous les joueurs, sans rien répliquer.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local World = require(Config:WaitForChild("World"))
local Sounds = require(Config:WaitForChild("Sounds"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local DayCycle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DayCycle"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local UNDERGROUND_Y = -60
local LIGHT_DISTANCE = 150 -- lampadaires allumés autour de la caméra
local ANIMAL_DISTANCE = 170
local rgb = Color3.fromRGB

local AmbienceController = {}

-- ===== Lumière =====

local DAY = { ambient = rgb(44, 38, 58), outdoor = rgb(128, 124, 146), brightness = 2.4, exposure = 0.1 }
local NIGHT = { ambient = rgb(66, 66, 104), outdoor = rgb(104, 114, 172), brightness = 1.5, exposure = 0.45 }
local GOLDEN = rgb(255, 190, 130) -- teinte de l'aube et du crépuscule
-- Exposition basse : les lampes de la caverne se cumulent et brûleraient la roche claire
local CAVE = { ambient = rgb(62, 56, 84), brightness = 0.6, exposure = -0.7 }

local underground = false

-- Ambiance propre à un lieu (Profondeurs) ; nil : celle de la caverne ou de la surface
export type Mood = { ambient: Color3, brightness: number, exposure: number, tint: Color3 }
local mood: Mood? = nil

local glowing: { [BasePart]: { color: Color3, material: Enum.Material, transparency: number } } = {}

local function updateLighting(clock: number, dark: number)
	Lighting.ClockTime = clock
	local grade = Lighting:FindFirstChildWhichIsA("ColorCorrectionEffect")
	if underground then
		local look: any = mood or CAVE
		Lighting.Ambient = look.ambient
		Lighting.OutdoorAmbient = look.ambient
		Lighting.Brightness = look.brightness
		Lighting.ExposureCompensation = look.exposure
		if grade then
			grade.TintColor = look.tint or Color3.new(1, 1, 1)
		end
		return
	end
	Lighting.Ambient = DAY.ambient:Lerp(NIGHT.ambient, dark)
	Lighting.OutdoorAmbient = DAY.outdoor:Lerp(NIGHT.outdoor, dark)
	Lighting.Brightness = DAY.brightness + (NIGHT.brightness - DAY.brightness) * dark
	Lighting.ExposureCompensation = DAY.exposure + (NIGHT.exposure - DAY.exposure) * dark
	if grade then
		local golden = 1 - math.abs(dark - 0.5) * 2 -- maximal au milieu de la transition
		grade.TintColor = Color3.new(1, 1, 1):Lerp(GOLDEN, golden * 0.35)
	end
end

function AmbienceController.setMood(value: Mood?)
	mood = value
end

-- Fenêtres : une maison sur quatre dort déjà
local function setWindows(lit: boolean)
	for _, piece in CollectionService:GetTagged("NightGlow") do
		if not piece:IsA("BasePart") then
			continue
		end
		if lit and not glowing[piece] then
			if (math.floor(piece.Position.X * 7 + piece.Position.Z * 3)) % 4 == 0 then
				continue
			end
			glowing[piece] = { color = piece.Color, material = piece.Material, transparency = piece.Transparency }
			piece.Material = Enum.Material.Neon
			piece.Color = rgb(255, 190, 96)
			piece.Transparency = 0.15
		elseif not lit and glowing[piece] then
			local original = glowing[piece]
			glowing[piece] = nil
			piece.Material = original.material
			piece.Color = original.color
			piece.Transparency = original.transparency
		end
	end
end

local LAMP_FACTOR = 0.4 -- les PointLight de la map sont réglées fort : adoucies la nuit
local lamps: { [PointLight]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function updateLamps(lit: boolean, camera: Vector3)
	for _, light in CollectionService:GetTagged("NightLight") do
		local holder = light.Parent
		if light:IsA("PointLight") and holder and holder:IsA("BasePart") then
			if not lamps[light] then
				lamps[light] = true
				light.Brightness *= LAMP_FACTOR
			end
			light.Enabled = lit and (holder.Position - camera).Magnitude < LIGHT_DISTANCE
		end
	end
end

-- ===== Fumée des cheminées et ailes du moulin =====

local function addSmoke(point: Instance)
	if not point:IsA("BasePart") or point:FindFirstChildWhichIsA("ParticleEmitter") then
		return
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(rgb(226, 222, 230))
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new(1, 5)
	emitter.Lifetime = NumberRange.new(4, 6)
	emitter.Rate = 2.5
	emitter.Speed = NumberRange.new(3, 4.5)
	emitter.SpreadAngle = Vector2.new(8, 8)
	emitter.Acceleration = Vector3.new(0.8, 0, 0.3)
	emitter.RotSpeed = NumberRange.new(-20, 20)
	emitter.Parent = point
end

local mills: { [Instance]: CFrame } = {}

-- ===== Animaux =====

type Animal = {
	kind: string,
	model: Model,
	center: Vector3, -- zone où il se promène
	radius: number,
	position: Vector3,
	target: Vector3,
	yaw: number,
	pauseUntil: number,
	speed: number,
	phase: number,
	wings: { { part: BasePart, offset: CFrame, side: number } }?,
	offsets: { { part: BasePart, offset: CFrame } }?,
}

local animals: { Animal } = {}
local animalFolder: Folder

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

local function groundY(position: Vector3): number
	local hit = workspace:Raycast(position + Vector3.new(0, 30, 0), Vector3.new(0, -70, 0), groundParams)
	return if hit then hit.Position.Y else position.Y
end

local function randomAround(center: Vector3, radius: number): Vector3
	local angle, r = math.random() * math.pi * 2, math.sqrt(math.random()) * radius
	return center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
end

local WING_COLORS =
	{ rgb(255, 160, 80), rgb(120, 170, 255), rgb(255, 226, 110), rgb(245, 150, 215), rgb(250, 250, 245) }

local function addAnimal(source: Model, kind: string, scale: number, center: Vector3, radius: number, speed: number)
	local model = source:Clone()
	model:ScaleTo(scale * model:GetScale())
	local start = randomAround(center, radius)
	local animal: Animal = {
		kind = kind,
		model = model,
		center = center,
		radius = radius,
		position = Vector3.new(start.X, groundY(start), start.Z),
		target = start,
		yaw = math.random() * 6,
		pauseUntil = os.clock() + math.random() * 4,
		speed = speed,
		phase = math.random() * 6,
	}
	if kind == "Papillon" or kind == "Oiseau" then
		local pivot = model:GetPivot()
		local wings, offsets = {}, {}
		local color = WING_COLORS[math.random(1, #WING_COLORS)]
		for _, piece in model:GetDescendants() do
			if piece:IsA("BasePart") then
				piece.CastShadow = false
				local offset = pivot:ToObjectSpace(piece.CFrame)
				if string.sub(piece.Name, 1, 5) == "Aile_" then
					piece.Color = if kind == "Papillon" then color else rgb(76, 116, 206)
					table.insert(wings, { part = piece, offset = offset, side = math.sign(offset.X) })
				else
					table.insert(offsets, { part = piece, offset = offset })
				end
			end
		end
		animal.wings, animal.offsets = wings, offsets
	end
	model.Parent = animalFolder
	table.insert(animals, animal)
end

local function spawnAnimals()
	local models = ReplicatedStorage:WaitForChild("WorldModels", 20)
	if not models then
		return
	end
	animalFolder = Instance.new("Folder")
	animalFolder.Name = "Animals"
	animalFolder.Parent = workspace
	local function add(kind: string, count: number, scale: number, x: number, z: number, radius: number, speed: number)
		local source = models:FindFirstChild(kind)
		if source and source:IsA("Model") then
			for _ = 1, count do
				addAnimal(source, kind, scale * (0.9 + math.random() * 0.2), Vector3.new(x, 4, z), radius, speed)
			end
		end
	end
	add("Poule1", 3, 1.5, -30, 216, 16, 4)
	add("Poule2", 2, 1.5, -40, 206, 12, 4)
	add("Poule1", 2, 1.4, -56, 104, 10, 4)
	add("Poule2", 2, 1.4, 50, 98, 8, 4)
	add("Mouton", 6, 2.2, -84, 168, 14, 2.4)
	add("Chat", 1, 1.6, 68, 40, 0, 0)
	add("Oiseau", 7, 2.2, 0, 0, 1, 1)
	add("Papillon", 12, 1.1, 0, 0, 36, 1)
end

local function updateAnimal(animal: Animal, dt: number, now: number, focus: Vector3, night: boolean)
	local kind = animal.kind
	if kind == "Oiseau" then
		-- vol en cercle au-dessus de la vallée, chacun à son altitude
		local radius = 60 + animal.phase * 16
		local angle = now * (0.1 + animal.phase * 0.006) + animal.phase
		local height = 62 + animal.phase * 7 + math.sin(now * 0.5 + animal.phase) * 5
		animal.position = Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		animal.yaw = -angle -- tangent au cercle
	elseif kind == "Papillon" then
		if night or (animal.position - focus).Magnitude > 60 then
			-- toujours quelques papillons autour du joueur, dans les prés
			local spot = randomAround(focus, 34)
			animal.position = Vector3.new(spot.X, groundY(spot) + 3, spot.Z)
			animal.target = animal.position
		end
		if (animal.target - animal.position).Magnitude < 1 then
			local spot = randomAround(animal.position, 9)
			animal.target = Vector3.new(spot.X, groundY(spot) + 2 + math.random() * 4, spot.Z)
		end
		local direction = animal.target - animal.position
		if direction.Magnitude > 0.05 then
			animal.position += direction.Unit * math.min(direction.Magnitude, 5 * dt)
			animal.yaw = math.atan2(-direction.X, -direction.Z)
		end
	end

	local wings = animal.wings
	if wings then
		local hidden = kind == "Papillon" and night
		local flap = if kind == "Papillon"
			then math.sin(now * 16 + animal.phase) * 1.1
			else math.sin(now * 5 + animal.phase) * 0.55
		local base = CFrame.new(if hidden then Vector3.new(0, -500, 0) else animal.position)
			* CFrame.Angles(0, animal.yaw, 0)
			* CFrame.new(0, math.sin(now * 7 + animal.phase) * 0.2, 0)
		for _, piece in animal.offsets :: any do
			piece.part.CFrame = base * piece.offset
		end
		for _, wing in wings do
			wing.part.CFrame = base * CFrame.Angles(0, 0, flap * wing.side) * wing.offset
		end
		return
	end
	if animal.speed == 0 then
		if animal.phase >= 0 then
			animal.phase = -1 -- immobile : posé une seule fois
			animal.model:PivotTo(CFrame.new(animal.position) * CFrame.Angles(0, animal.yaw, 0))
		end
		return
	end
	if (animal.position - focus).Magnitude > ANIMAL_DISTANCE then
		return
	end
	-- Poules et moutons : petites marches, pauses, tête qui picore
	local walking = now > animal.pauseUntil
	local pitch, hop = 0, 0
	if walking then
		local offset = Vector3.new(animal.target.X - animal.position.X, 0, animal.target.Z - animal.position.Z)
		if offset.Magnitude < 0.6 then
			animal.target = randomAround(animal.center, animal.radius)
			animal.pauseUntil = now + 2 + math.random() * 6
		else
			local moved = animal.position + offset.Unit * animal.speed * dt
			animal.position = Vector3.new(moved.X, groundY(moved), moved.Z)
			local delta = (math.atan2(-offset.X, -offset.Z) - animal.yaw + math.pi) % (2 * math.pi) - math.pi
			animal.yaw += delta * math.min(1, 6 * dt)
			hop = math.abs(math.sin(now * 9 + animal.phase)) * 0.18
		end
	elseif math.sin(now * 0.9 + animal.phase) > 0.2 then
		pitch = if kind == "Mouton" then -0.12 else -0.35 * math.max(0, math.sin(now * 7 + animal.phase))
	end
	animal.model:PivotTo(
		CFrame.new(animal.position + Vector3.new(0, hop, 0))
			* CFrame.Angles(0, animal.yaw, 0)
			* CFrame.Angles(pitch, 0, 0)
	)
end

-- ===== Lucioles (la nuit, autour de la caméra) =====

local fireflies: ParticleEmitter
local fireflyPart: BasePart

local function buildFireflies()
	local holder = Instance.new("Part")
	holder.Name = "Fireflies"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(90, 7, 90)
	holder.Parent = workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(rgb(214, 255, 130))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.1),
		NumberSequenceKeypoint.new(0.8, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(3, 6)
	emitter.Rate = 14
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Parent = holder
	fireflies, fireflyPart = emitter, holder
end

-- ===== Sons d'ambiance =====

local loops: { [string]: Sound } = {}

local function loop(name: string): Sound
	local def = (Sounds :: any)[name]
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = `rbxassetid://{def.id}`
	sound.PlaybackSpeed = def.pitch or 1
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = SoundController.Ambience
	sound.Parent = SoundService
	loops[name] = sound
	return sound
end

local function fade(name: string, share: number)
	local sound = loops[name] or loop(name)
	local target = (Sounds :: any)[name].volume * math.clamp(share, 0, 1)
	if target > 0.001 and not sound.IsPlaying then
		sound:Play()
	end
	TweenService:Create(sound, TweenInfo.new(1), { Volume = target }):Play()
	if target <= 0.001 and sound.IsPlaying and sound.Volume <= 0.001 then
		sound:Stop()
	end
end

-- Rivière : tracé approché (MapLayout reste côté serveur) ; volume selon la distance
local RIVER = {
	Vector3.new(-190, 0, -225),
	Vector3.new(-172, 0, -140),
	Vector3.new(-150, 0, -60),
	Vector3.new(-168, 0, 30),
	Vector3.new(-150, 0, 110),
	Vector3.new(-178, 0, 180),
	Vector3.new(-200, 0, 262),
}
local WATERFALL = Vector3.new(-228, 0, -306)

local function riverDistance(p: Vector3): number
	local best = math.huge
	for i = 1, #RIVER - 1 do
		local a, b = RIVER[i], RIVER[i + 1]
		local ab = b - a
		local t = math.clamp((Vector3.new(p.X, 0, p.Z) - a):Dot(ab) / ab:Dot(ab), 0, 1)
		best = math.min(best, (Vector3.new(p.X, 0, p.Z) - a - ab * t).Magnitude)
	end
	return best
end

local function updateSounds(focus: Vector3, dark: number)
	local surface = if underground then 0 else 1
	fade("AmbientDay", (1 - dark) * surface)
	fade("AmbientNight", dark * surface)
	fade("AmbientCave", 1 - surface)
	fade("River", surface * (1 - (riverDistance(focus) - 12) / 55))
	fade("Waterfall", surface * (1 - (Vector3.new(focus.X, 0, focus.Z) - WATERFALL).Magnitude / 110))
end

-- ===== Lieux : titre à l'arrivée =====

local titleHolder: Frame
local titleLabel: TextLabel
local subtitleLabel: TextLabel
local currentPlace: string? = nil
local lastShown: { [string]: number } = {}

function AmbienceController.placeAt(position: Vector3): World.Place?
	for _, place in World.Places do
		local sameLevel = (place.center.Y < UNDERGROUND_Y) == (position.Y < UNDERGROUND_Y)
		local offset = position - place.center
		if sameLevel and Vector3.new(offset.X, 0, offset.Z).Magnitude < place.radius then
			return place
		end
	end
	return nil
end

local function buildTitle()
	titleHolder = C.new("Frame", {
		Name = "PlaceTitle",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(700, 110),
		Position = UDim2.new(0.5, 0, 0, 150),
		AnchorPoint = Vector2.new(0.5, 0),
		Visible = false,
		Parent = UIController.layers().notifications,
	})
	titleLabel = C.title("", 54, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 64),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = titleHolder,
	})
	subtitleLabel = C.label({
		Text = "",
		TextSize = 24,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 66),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = titleHolder,
	})
	C.textStroke(2.5).Parent = subtitleLabel
end

local showing = 0

local function showTitle(place: World.Place)
	showing += 1
	local token = showing
	titleLabel.Text = place.name
	titleLabel.TextColor3 = place.color
	subtitleLabel.Text = place.subtitle
	titleHolder.Visible = true
	local function setTransparency(value: number, seconds: number)
		for _, label in { titleLabel, subtitleLabel } do
			TweenService:Create(label, TweenInfo.new(seconds), { TextTransparency = value }):Play()
			local stroke = label:FindFirstChildWhichIsA("UIStroke")
			if stroke then
				TweenService:Create(stroke, TweenInfo.new(seconds), { Transparency = value }):Play()
			end
		end
	end
	for _, label in { titleLabel, subtitleLabel } do
		label.TextTransparency = 1
	end
	setTransparency(0, 0.5)
	task.delay(3, function()
		if token == showing then
			setTransparency(1, 0.7)
			task.wait(0.7)
			if token == showing then
				titleHolder.Visible = false
			end
		end
	end)
end

local function updatePlace(position: Vector3)
	if UIController.anyOpen() or UIController.isBusy() then
		titleHolder.Visible = false -- ne pas passer par-dessus la fenêtre ou la scène
		return -- le titre attendra qu'elle soit fermée
	end
	local place = AmbienceController.placeAt(position)
	local id = if place then place.id else nil
	if id == currentPlace then
		return
	end
	currentPlace = id
	if place and os.clock() - (lastShown[place.id] or -math.huge) > 60 then
		lastShown[place.id] = os.clock()
		showTitle(place)
	end
end

-- ===== Démarrage =====

function AmbienceController:Init()
	buildTitle()
end

function AmbienceController:Start()
	buildFireflies()
	CollectionService:GetInstanceAddedSignal("Smoke"):Connect(addSmoke)
	for _, point in CollectionService:GetTagged("Smoke") do
		addSmoke(point)
	end
	spawnAnimals()

	local slow, litBefore = 0, nil :: boolean?
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local clock = DayCycle.now()
		local dark = DayCycle.darkness(clock)
		local camera = workspace.CurrentCamera.CFrame.Position
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local focus = if root and root:IsA("BasePart") then root.Position else camera
		underground = camera.Y < UNDERGROUND_Y

		for _, mill in CollectionService:GetTagged("MillBlades") do
			if mill:IsA("Model") and not underground then
				local base = mills[mill] or mill:GetPivot()
				mills[mill] = base
				mill:PivotTo(base * CFrame.Angles(0, 0, now * 0.55))
			end
		end
		if not underground then
			for _, animal in animals do
				updateAnimal(animal, dt, now, focus, dark > 0.6)
			end
		end

		slow -= dt
		if slow <= 0 then
			slow = 0.5
			updateLighting(clock, dark)
			local lit = dark > 0.25
			updateLamps(lit, camera)
			if lit ~= litBefore then
				litBefore = lit
				setWindows(lit)
			end
			fireflies.Enabled = dark > 0.7 and not underground
			fireflyPart.Position = Vector3.new(focus.X, focus.Y + 2, focus.Z)
			updateSounds(focus, dark)
			updatePlace(focus)
		end
	end)
	-- fenêtres chargées plus tard (streaming)
	CollectionService:GetInstanceAddedSignal("NightGlow"):Connect(function()
		litBefore = nil
	end)
end

return AmbienceController
