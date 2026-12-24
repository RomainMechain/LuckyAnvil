--!strict
-- Effets des Profondeurs, côté client : étiquettes et dalles des portes, zones de danger au sol, gardien animé,
-- couvercle du coffre, lumière de la lanterne. Aucune règle : le serveur annonce, ce module montre.
-- (DepthsController décide quand ; les pièces animées restent ancrées et pilotées image par image.)

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Depths = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Depths"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local CameraFeel = require(script.Parent:WaitForChild("CameraFeel"))
local HarvestEffects = require(script.Parent:WaitForChild("HarvestEffects"))
local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))

local DUST = Color3.fromRGB(150, 145, 150)
local DANGER = Theme.Colors.Red
local PIXELS = 12 -- par stud, pour les dessins au sol

local player = Players.LocalPlayer
local DepthsFx = {}

-- Zone annoncée par le serveur, en coordonnées du monde
export type Zone = {
	kind: string,
	x: number,
	y: number,
	z: number,
	r: number,
	inner: number?,
	angle: number?,
}

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- ===== Portes =====

local function setupDoor(door: Instance)
	local seal = door:WaitForChild("Seal", 5)
	if not seal or not seal:IsA("BasePart") then
		return
	end
	local closed = seal.CFrame
	-- Point d'accroche de l'étiquette, devant le haut de l'arche : plus haut, le HUD la cacherait de près. Une pièce à
	-- part et non un décalage, car Roblox cache une étiquette selon la profondeur de sa pièce d'accroche.
	local anchor = Instance.new("Part")
	anchor.Name = "LabelAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = closed * CFrame.new(0, 4.6, -3.2)
	anchor.Parent = door
	local color = Depths.DoorColors[door:GetAttribute("Kind") :: any] or Theme.Colors.Text
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "DoorLabel",
		Size = UDim2.fromScale(13, 4.4), -- en studs : l'étiquette grandit quand on s'approche
		LightInfluence = 0,
		MaxDistance = 130,
		Adornee = anchor,
		Parent = anchor,
	})
	local title = C.title(tostring(door:GetAttribute("Title")), 40, color, {
		Size = UDim2.fromScale(1, 0.58),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = gui,
	})
	title.Name = "Title"
	C.title(tostring(door:GetAttribute("Detail")), 20, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 0.34),
		Position = UDim2.fromScale(0, 0.62),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = gui,
	})

	local function apply(animate: boolean)
		local open = door:GetAttribute("Open") == true
		local target = if open then closed * CFrame.new(0, -seal.Size.Y - 1, 0) else closed
		if animate then
			SoundController.play("TreeFall", closed.Position, 0.1, 0.8)
			TweenService:Create(
				seal,
				TweenInfo.new(if open then 0.9 else 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = target }
			):Play()
		else
			seal.CFrame = target
		end
	end
	apply(false)
	door:GetAttributeChangedSignal("Open"):Connect(function()
		apply(true)
	end)
end

-- ===== Zones de danger =====

-- Dessin à plat sur le sol : contour fixe, et remplissage qui grandit jusqu'à l'impact
local function drawZone(zone: Zone, seconds: number)
	local width, length = zone.r * 2, zone.r * 2
	local frame = CFrame.new(zone.x, zone.y + 0.35, zone.z)
	if zone.kind == "Strip" then
		width, length = (zone.inner or 1) * 2, zone.r
		frame = CFrame.new(zone.x, zone.y + 0.35, zone.z)
			* CFrame.Angles(0, zone.angle or 0, 0)
			* CFrame.new(0, 0, -zone.r / 2)
	end
	local board = Instance.new("Part")
	board.Name = "DangerZone"
	board.Anchored = true
	board.CanCollide = false
	board.CanQuery = false
	board.CanTouch = false
	board.Transparency = 1
	board.Size = Vector3.new(width, 0.05, length)
	board.CFrame = frame
	local gui = C.new("SurfaceGui", {
		Face = Enum.NormalId.Top,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = PIXELS,
		LightInfluence = 0,
		Brightness = 1.6,
		Parent = board,
	})
	local round = zone.kind ~= "Strip"
	local ring = zone.kind == "Ring"
	local border = 5
	if ring then
		-- bande entre le rayon intérieur (à l'abri) et le rayon extérieur : un contour très épais
		local band = (zone.r - (zone.inner or 0)) * PIXELS
		local hole = (zone.inner or 0) * 2 * PIXELS
		local circle = C.new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(hole, hole),
			Parent = gui,
		}, { C.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local area = C.stroke(band, DANGER)
		area.Transparency = 0.62
		area.Parent = circle
		local wave = C.new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(hole, hole),
			Parent = gui,
		}, { C.new("UICorner", { CornerRadius = UDim.new(1, 0) }), C.stroke(border * 2, Color3.new(1, 1, 1)) })
		TweenService:Create(wave, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = UDim2.fromScale(1, 1),
		}):Play()
	else
		local outline = C.new("Frame", {
			BackgroundColor3 = DANGER,
			BackgroundTransparency = 0.68,
			Size = UDim2.new(1, -border * 2, 1, -border * 2),
			Position = UDim2.fromOffset(border, border),
			Parent = gui,
		}, { C.stroke(border, DANGER) })
		local fill = C.new("Frame", {
			BackgroundColor3 = DANGER,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			AnchorPoint = if round then Vector2.new(0.5, 0.5) else Vector2.new(0.5, 1),
			Position = if round then UDim2.fromScale(0.5, 0.5) else UDim2.fromScale(0.5, 1),
			Size = if round then UDim2.fromScale(0, 0) else UDim2.fromScale(1, 0),
			Parent = outline,
		})
		if round then
			C.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = outline })
			C.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
		end
		TweenService:Create(fill, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
			:Play()
	end
	board.Parent = workspace
	Debris:AddItem(board, seconds + 0.05)
end

-- Rocher qui tombe de la voûte et arrive pile à l'impact
local function dropRock(zone: Zone, seconds: number)
	local fall = math.min(0.55, seconds)
	task.wait(seconds - fall)
	local rock = Instance.new("Part")
	rock.Anchored = true
	rock.CanCollide = false
	rock.CanQuery = false
	rock.CanTouch = false
	rock.Material = Enum.Material.Slate
	rock.Color = Color3.fromRGB(104, 98, 112)
	rock.Size = Vector3.new(4.4, 3.6, 4) * (0.8 + math.random() * 0.4)
	local ground = Vector3.new(zone.x, zone.y + 1, zone.z)
	local turn = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
	rock.CFrame = CFrame.new(ground + Vector3.new(0, 26, 0)) * turn
	rock.Parent = workspace
	local tween = TweenService:Create(rock, TweenInfo.new(fall, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = CFrame.new(ground) * turn * CFrame.Angles(1.4, 0.8, 0),
	})
	tween:Play()
	tween.Completed:Wait()
	HarvestEffects.dust(ground, DUST, 10, 5)
	TweenService:Create(rock, TweenInfo.new(0.35), { Transparency = 1, Size = rock.Size * 0.5 }):Play()
	Debris:AddItem(rock, 0.4)
end

local function crackGround(zone: Zone)
	local forward = CFrame.Angles(0, zone.angle or 0, 0).LookVector
	for i = 1, 6 do
		HarvestEffects.dust(Vector3.new(zone.x, zone.y + 0.6, zone.z) + forward * (i * zone.r / 6), DUST, 5, 5)
	end
end

function DepthsFx.telegraph(attack: string, zones: { Zone }, seconds: number)
	for _, zone in zones do
		drawZone(zone, seconds)
		if attack == "Rain" then
			task.spawn(dropRock, zone, seconds)
		end
	end
	local first = zones[1]
	if not first then
		return
	end
	SoundController.play("Swing", Vector3.new(first.x, first.y, first.z), 0, 0.5)
	task.delay(seconds, function()
		local center = Vector3.new(first.x, first.y + 1, first.z)
		SoundController.play(if attack == "Rain" then "Break" else "TreeFall", center, 0.05, 0.9)
		CameraFeel.shake(if attack == "Rain" then 0.03 else 0.06)
		if attack == "Cracks" then
			for _, zone in zones do
				crackGround(zone)
			end
		elseif attack ~= "Rain" then
			HarvestEffects.dust(center, DUST, 26, 9)
		end
	end)
end

-- ===== Gardien =====

type Limb = { part: BasePart, rest: CFrame }
type Guardian = {
	model: Model,
	base: CFrame,
	shoulder: Vector3,
	body: { Limb },
	arms: { { side: number, limbs: { Limb } } },
	yaw: number,
	attack: string?,
	startedAt: number,
	impactAt: number,
	jolt: number, -- recul quand il est frappé
}

local guardian: Guardian? = nil

local function limbsOf(parent: Instance, frame: CFrame, deep: boolean): { Limb }
	local limbs = {}
	for _, piece in if deep then parent:GetDescendants() else parent:GetChildren() do
		if piece:IsA("BasePart") then
			table.insert(limbs, { part = piece, rest = frame:ToObjectSpace(piece.CFrame) })
		end
	end
	return limbs
end

local function setupGuardian(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local left, right = model:WaitForChild("ArmL", 5), model:WaitForChild("ArmR", 5)
	local base, shoulder = model:GetAttribute("Base") :: CFrame, model:GetAttribute("Shoulder") :: Vector3
	if not left or not right or not base or not shoulder then
		return
	end
	local function armOf(arm: Instance, side: number)
		local frame = base * CFrame.new(shoulder * Vector3.new(side, 1, 1))
		return { side = side, limbs = limbsOf(arm, frame, true) }
	end
	local state: Guardian = {
		model = model,
		base = base,
		shoulder = shoulder,
		body = limbsOf(model, base, false),
		arms = { armOf(left, -1), armOf(right, 1) },
		yaw = 0,
		attack = nil,
		startedAt = 0,
		impactAt = 0,
		jolt = 0,
	}
	guardian = state
	model:GetAttributeChangedSignal("Hp"):Connect(function()
		state.jolt = 1
	end)
	SoundController.play("TreeCrack", base.Position, 0, 0.6)
	CameraFeel.shake(0.05)
end

-- Le gardien prépare son coup : il tombe sur la zone à la fin de `seconds`
function DepthsFx.guardianAttack(attack: string, seconds: number)
	local state = guardian
	if state then
		state.attack = attack
		state.startedAt = os.clock()
		state.impactAt = state.startedAt + seconds
	end
end

-- Pose : saut, inclinaison du corps, angle de chaque bras (positif = vers l'avant, π = en l'air)
local function poseOf(state: Guardian, now: number): (number, number, number, number, number)
	local breath = math.sin(now * 1.7)
	local hop, tilt, left, right, spread = breath * 0.08, 0, breath * 0.05, -breath * 0.05, 0.06
	local attack = state.attack
	if not attack then
		return hop, tilt, left, right, spread
	end
	local total = math.max(0.1, state.impactAt - state.startedAt)
	local raise = smooth((now - state.startedAt) / (total * 0.6)) -- élan
	local strike = math.clamp((now - state.impactAt + 0.16) / 0.16, 0, 1) -- frappe, en 0,16 s
	local after = smooth((now - state.impactAt - 0.25) / 0.5) -- retour au repos
	if now > state.impactAt + 0.8 then
		state.attack = nil
	end
	local lift = raise * (1 - strike)
	local down = strike * (1 - after)
	if attack == "Slam" then
		right = lift * 2.7 + down * 1.15
		tilt = lift * 0.14 - down * 0.26
	elseif attack == "Cracks" then
		left, right = lift * 2.8 + down * 1.1, lift * 2.8 + down * 1.1
		tilt = lift * 0.18 - down * 0.3
	elseif attack == "Rain" then
		left, right = lift * 3 + down * 2.6, lift * 3 + down * 2.6
		spread = 0.06 + (lift + down) * 0.35
		hop += math.sin(now * 40) * 0.06 * (lift + down)
	else -- Stomp, Wave : il bondit et retombe
		hop += lift * 4.2
		spread = 0.06 + lift * 1.1 + down * 0.5
		tilt = -down * 0.12
	end
	return hop, tilt, left, right, spread
end

local function animateGuardian(dt: number)
	local state = guardian
	if not state then
		return
	end
	if not state.model.Parent or not state.model:GetAttribute("Alive") then
		guardian = nil
		return
	end
	local now = os.clock()
	local root = rootPart()
	-- il se tourne vers le joueur, sauf pendant la frappe
	if root and not (state.attack and now > state.impactAt - 0.35 and now < state.impactAt + 0.4) then
		local toPlayer = state.base:PointToObjectSpace(root.Position)
		local wanted = math.atan2(-toPlayer.X, -toPlayer.Z)
		local gap = (wanted - state.yaw + math.pi) % (2 * math.pi) - math.pi
		state.yaw += gap * math.min(1, dt * 3.5)
	end
	state.jolt *= math.exp(-dt * 12)
	local hop, tilt, left, right, spread = poseOf(state, now)
	local body = state.base
		* CFrame.Angles(0, state.yaw, 0)
		* CFrame.new(0, hop, state.jolt * 0.35)
		* CFrame.Angles(tilt + state.jolt * 0.05, 0, 0)
	local parts, frames = {}, {}
	for _, limb in state.body do
		table.insert(parts, limb.part)
		table.insert(frames, body * limb.rest)
	end
	for _, arm in state.arms do
		local shoulder = body
			* CFrame.new(state.shoulder * Vector3.new(arm.side, 1, 1))
			* CFrame.Angles(if arm.side < 0 then left else right, 0, spread * arm.side)
		for _, limb in arm.limbs do
			table.insert(parts, limb.part)
			table.insert(frames, shoulder * limb.rest)
		end
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function DepthsFx.guardianDown(model: Instance?)
	guardian = nil
	if model and model.Parent then
		HarvestEffects.shatter(model)
		local center = (model :: Model):GetPivot().Position
		HarvestEffects.sparkle(center, Theme.Colors.Ancient)
		HarvestEffects.dust(center, DUST, 30, 11)
		SoundController.play("TreeFall", center, 0, 0.7)
		SoundController.play("Break", center, 0, 0.7)
	end
	CameraFeel.shake(0.09)
	CameraFeel.punch(6)
end

-- ===== Coffre =====

function DepthsFx.openChest(chest: Instance?)
	local lid = chest and chest:FindFirstChild("Lid")
	if not chest or not lid or not lid:IsA("Model") then
		return
	end
	local closed = lid:GetPivot()
	local started = os.clock()
	SoundController.play("TreeCrack", closed.Position, 0, 1.3)
	while lid.Parent and os.clock() - started < 0.45 do
		local t = math.min(1, (os.clock() - started) / 0.4)
		-- la charnière est au dos : le couvercle bascule vers l'arrière
		lid:PivotTo(closed * CFrame.Angles(math.rad(105) * smooth(t), 0, 0))
		RunService.RenderStepped:Wait()
	end
	HarvestEffects.sparkle(closed.Position, Theme.Colors.Gold)
end

-- Chaque ressource vole vers le joueur, l'une après l'autre
function DepthsFx.collectAll(from: Vector3, loot: { any })
	for _, entry in loot do
		task.spawn(HarvestEffects.collect, from, {
			name = entry.name,
			qty = entry.qty,
			xp = 0,
			icon = entry.icon,
			color = entry.color,
		})
		task.wait(0.35)
	end
end

-- ===== Lanterne =====

local light: PointLight? = nil

-- ratio : huile restante, de 0 à 1. La flamme vacille et la lumière se resserre.
local function updateLantern(ratio: number)
	local character = player.Character
	local lantern = character and character:FindFirstChild("DepthsLantern")
	local glass = lantern and lantern:FindFirstChild("Lampe", true)
	if not glass or not glass:IsA("BasePart") then
		light = nil
		return
	end
	local current = light
	if not current or current.Parent ~= glass then
		current = Instance.new("PointLight")
		current.Color = Color3.fromRGB(255, 205, 160)
		current.Shadows = false
		current.Parent = glass
		light = current
	end
	local now = os.clock()
	local flicker = 1 + math.sin(now * 11) * 0.03 + math.noise(now * 5, 0.3) * 0.1
	if ratio < Depths.LowOil then
		flicker += math.noise(now * 14, 7.7) * 0.5
	end
	current.Range = (18 + 24 * math.sqrt(ratio)) * flicker
	current.Brightness = 0.3 + 0.35 * ratio
	glass.Transparency = 0.55 * (1 - ratio)
end

-- ===== Coup reçu =====

function DepthsFx.knockback(from: Vector3)
	local root = rootPart()
	if not root then
		return
	end
	local away = (root.Position - from) * Vector3.new(1, 0, 1)
	local direction = if away.Magnitude > 0.5 then away.Unit else root.CFrame.LookVector * -1
	root.AssemblyLinearVelocity = direction * 46 + Vector3.new(0, 30, 0)
	HarvestEffects.floatingText(root.Position + Vector3.new(0, 3, 0), "OIL SPILLED!", Theme.Colors.Red, 34, 3)
	SoundController.play("Break", root.Position, 0, 1.2)
	CameraFeel.shake(0.1)
end

function DepthsFx.start()
	for tag, setup in { DepthsDoor = setupDoor, DepthsGuardian = setupGuardian } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
			task.spawn(setup, instance)
		end)
		for _, instance in CollectionService:GetTagged(tag) do
			task.spawn(setup, instance)
		end
	end
	RunService.RenderStepped:Connect(function(dt)
		animateGuardian(math.min(dt, 0.1))
		if player:GetAttribute("DepthsFloor") then
			local oil = (player:GetAttribute("DepthsOil") :: number?) or 0
			updateLantern(math.clamp(oil, 0, 1))
		end
	end)
end

return DepthsFx
