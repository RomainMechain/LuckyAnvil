--!strict
-- Effets de la récolte (côté client) : tout ce qui se voit et s'entend quand on frappe un nœud.
--   impact  : flash, étincelles ou copeaux, éclats, son, secousse (joué dès l'impact du geste)
--   hit     : le nœud encaisse (bascule puis revient, comme un ressort), se fissure, dégâts affichés
--   broke   : l'arbre tombe, la roche explose, la ressource vole vers le joueur
--   respawn : le nœud repousse du sol
-- HarvestController décide quand les jouer ; ce module ne connaît ni les outils ni les règles.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Resources = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Resources"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local CameraFeel = require(script.Parent:WaitForChild("CameraFeel"))
local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))

local HIT_SOUNDS: { [string]: string } =
	{ Wood = "HitWood", Stone = "HitStone", Ore = "HitOre", Crystal = "HitCrystal" }
local UP = Vector3.new(0, 1, 0)
local FX_DISTANCE = 160 -- au-delà, pas de morceaux ni de chute d'arbre

local player = Players.LocalPlayer
local HarvestEffects = {}

export type HitInfo = { damage: number, lucky: boolean, weak: boolean, gesture: number, combo: number }

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function anchorOf(node: Instance): BasePart?
	return if node:IsA("BasePart") then node elseif node:IsA("Model") then node.PrimaryPart else nil
end

local function isTree(node: Instance): boolean
	local resource = Resources[node:GetAttribute("Resource") :: string]
	return resource ~= nil and resource.hitKind == "Wood"
end

-- ===== Mouvement du nœud : ressort amorti (coup encaissé) et repousse =====

type Motion = {
	base: CFrame,
	ground: Vector3, -- pied du nœud : centre des bascules (le pivot du modèle est au milieu de la hitbox)
	tree: boolean,
	tilt: Vector3, -- direction × angle (rad)
	velocity: Vector3,
	rise: number, -- 0 → 1 pendant la repousse
	height: number,
}

local function groundOf(node: Model): Vector3
	local anchor = node.PrimaryPart
	if anchor then
		return anchor.Position - Vector3.new(0, anchor.Size.Y / 2, 0)
	end
	return node:GetPivot().Position
end

local motions: { [Model]: Motion } = {}

local function motionOf(node: Model): Motion
	local motion = motions[node]
	if not motion then
		motion = {
			base = node:GetPivot(),
			ground = groundOf(node),
			tree = isTree(node),
			tilt = Vector3.zero,
			velocity = Vector3.zero,
			rise = 1,
			height = node:GetExtentsSize().Y,
		}
		motions[node] = motion
	end
	return motion
end

-- Pousse le nœud dans cette direction (à plat, normalisée)
local function push(node: Instance, direction: Vector3, strength: number)
	if node:IsA("Model") and not node:GetAttribute("Guardian") then -- le gardien est animé par DepthsController
		local motion = motionOf(node)
		motion.velocity += direction * strength * (if motion.tree then 1.1 else 2.6)
	end
end

local function settle(node: Model)
	local motion = motions[node]
	if motion then
		node:PivotTo(motion.base)
		motions[node] = nil
	end
end

RunService.RenderStepped:Connect(function(frame)
	local dt = math.min(frame, 1 / 30)
	for node, motion in motions do
		if not node.Parent then
			motions[node] = nil
			continue
		end
		local stiffness, damping = 260, 9
		if not motion.tree then
			stiffness, damping = 900, 24
		end
		motion.velocity += (motion.tilt * -stiffness - motion.velocity * damping) * dt
		motion.tilt += motion.velocity * dt
		motion.rise = math.min(1, motion.rise + frame / 0.45)
		local angle = motion.tilt.Magnitude
		if motion.rise >= 1 and angle < 0.002 and motion.velocity.Magnitude < 0.04 then
			settle(node)
			continue
		end
		local base = motion.base
		local rotation = CFrame.new()
		if angle > 1e-4 then
			rotation = CFrame.fromAxisAngle(UP:Cross(motion.tilt.Unit), angle)
		end
		-- repousse : sort du sol en dépassant un peu (courbe « back »)
		local t = motion.rise - 1
		local eased = 1 + 2.2 * t * t * t + 1.2 * t * t
		local sink = Vector3.new(0, (eased - 1) * motion.height * 0.8, 0)
		local slide = if motion.tree then Vector3.zero else motion.tilt * 2.2
		local ground = CFrame.new(motion.ground)
		node:PivotTo(ground * CFrame.new(slide + sink) * rotation * ground:Inverse() * base)
	end
end)

-- ===== Fissures et entailles : révélées selon les PV =====

local watched: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function refreshCracks(node: Instance)
	local hp = (node:GetAttribute("Hp") :: number?) or 1
	local ratio = hp / ((node:GetAttribute("MaxHp") :: number?) or 1)
	local alive = node:GetAttribute("Alive") == true
	for _, part in node:GetChildren() do
		if part:IsA("BasePart") then
			local kind, level = string.match(part.Name, "^(%a+)_(%d)$")
			if kind == "Fissure" or kind == "Entaille" then
				local shown = alive and ratio < (if level == "1" then 0.8 else 0.45)
				part.Transparency = if shown then 0 else 1
			end
		end
	end
end

-- Étapes : à 75, 50 et 25 % de ses PV, le nœud perd des morceaux. Les nœuds sont longs à casser : on doit
-- sentir qu'il cède peu à peu.
local STAGES = 4
local stages: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Vrai si ce coup vient de faire passer une étape
local function passedStage(node: Instance): boolean
	local hp = (node:GetAttribute("Hp") :: number?) or 0
	local ratio = hp / ((node:GetAttribute("MaxHp") :: number?) or 1)
	local stage = math.ceil(ratio * STAGES)
	local previous = stages[node] or STAGES
	stages[node] = stage
	return stage < previous and stage > 0
end

local stumps: { [Instance]: Instance } = {}

local function watch(node: Instance)
	if watched[node] then
		return
	end
	watched[node] = true
	node:GetAttributeChangedSignal("Hp"):Connect(function()
		refreshCracks(node)
	end)
	node:GetAttributeChangedSignal("Alive"):Connect(function()
		refreshCracks(node)
		if node:GetAttribute("Alive") == true and node:IsA("Model") then
			local stump = stumps[node]
			if stump then
				stumps[node] = nil
				stump:Destroy()
			end
			motionOf(node).rise = 0
		end
	end)
end

-- ===== Particules, morceaux, textes =====

-- Couleurs et matériaux visibles du nœud (pour les éclats).
local function nodeLooks(node: Instance): { BasePart }
	local looks = {}
	for _, part in node:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Hitbox" then
			local transparency = (part:GetAttribute("OriginalTransparency") or part.Transparency) :: number
			if transparency < 1 then
				table.insert(looks, part)
			end
		end
	end
	return looks
end

local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(color)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = Vector3.new(0, -40, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-300, 300)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Parent = attachment
	emitter:Emit(count)
	Debris:AddItem(attachment, 1.5)
end

local function sparkle(position: Vector3, color: Color3)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(6, 14)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Parent = attachment
	emitter:Emit(24)
	Debris:AddItem(attachment, 1.5)
end

-- Morceaux qui volent quand le nœud casse (pièces physiques locales, qui s'estompent).
local function chunks(node: Instance, center: Vector3)
	local looks = nodeLooks(node)
	if #looks == 0 then
		return
	end
	for _ = 1, 14 do
		local look = looks[math.random(1, #looks)]
		local chunk = Instance.new("Part")
		local s = 0.5 + math.random() * 1
		chunk.Size = Vector3.new(s, s * (0.6 + math.random() * 0.6), s)
		chunk.Color = look.Color
		chunk.Material = look.Material
		chunk.CanQuery = false
		chunk.CanTouch = false
		chunk.CFrame = CFrame.new(center + Vector3.new(math.random() - 0.5, math.random(), math.random() - 0.5) * 2)
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		chunk.AssemblyLinearVelocity =
			Vector3.new((math.random() - 0.5) * 30, 18 + math.random() * 14, (math.random() - 0.5) * 30)
		chunk.AssemblyAngularVelocity = Vector3.new(math.random() * 20, math.random() * 20, math.random() * 20)
		chunk.Parent = workspace
		task.delay(1, function()
			TweenService:Create(chunk, TweenInfo.new(0.5), { Transparency = 1, Size = chunk.Size * 0.3 }):Play()
		end)
		Debris:AddItem(chunk, 1.6)
	end
end

-- Texte qui monte et s'efface au-dessus d'un point du monde (dégâts, « +1 Copper »).
local function floatingText(position: Vector3, text: string, color: Color3, size: number, rise: number?)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local billboard: BillboardGui = C.new("BillboardGui", {
		Size = UDim2.fromOffset(260, 70),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Adornee = holder,
		Parent = holder,
	})
	local label = C.title(text, size, color, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = billboard,
	})
	local scale: UIScale = C.new("UIScale", { Scale = 0.4, Parent = label })
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	TweenService:Create(billboard, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new((math.random() - 0.5) * 1.5, rise or 3, 0),
	}):Play()
	task.delay(0.55, function()
		TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		for _, stroke in label:GetChildren() do
			if stroke:IsA("UIStroke") then
				TweenService:Create(stroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
			end
		end
	end)
	Debris:AddItem(holder, 1)
end

-- Flash blanc sur le nœud frappé (Highlight très court)
local function flash(node: Instance)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.45
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = node
	highlight.Parent = node
	TweenService:Create(highlight, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
	}):Play()
	Debris:AddItem(highlight, 0.2)
end

-- Étincelles de métal sur la pierre et les minerais : traits lumineux rapides qui retombent
local function sparks(position: Vector3, toward: Vector3, color: Color3)
	local attachment = Instance.new("Attachment")
	attachment.WorldCFrame = CFrame.lookAt(position, position + toward) * CFrame.Angles(-math.pi / 2, 0, 0)
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(color, Color3.fromRGB(255, 140, 40))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Lifetime = NumberRange.new(0.18, 0.35)
	emitter.Speed = NumberRange.new(18, 34)
	emitter.SpreadAngle = Vector2.new(55, 55)
	emitter.Acceleration = Vector3.new(0, -60, 0)
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Squash = NumberSequence.new(-2.5) -- étirées dans le sens de la vitesse
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Parent = attachment
	emitter:Emit(14)
	Debris:AddItem(attachment, 0.8)
end

-- Éclats physiques qui sautent à chaque coup : lamelles de bois clair ou petits cailloux
local function chips(position: Vector3, toward: Vector3, color: Color3, count: number, wood: boolean)
	for _ = 1, count do
		local chip = Instance.new("Part")
		local s = 0.25 + math.random() * 0.3
		chip.Size = if wood then Vector3.new(s * 1.7, 0.12, s) else Vector3.new(s, s * 0.8, s)
		chip.Color = if wood
			then color:Lerp(Color3.fromRGB(235, 200, 140), 0.45) -- bois clair de l'intérieur
			else color:Lerp(Color3.new(0, 0, 0), math.random() * 0.25)
		chip.Material = if wood then Enum.Material.Wood else Enum.Material.Slate
		chip.CanCollide = false
		chip.CanQuery = false
		chip.CanTouch = false
		chip.CastShadow = false
		chip.CFrame = CFrame.new(position) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local side = Vector3.new(-toward.Z, 0, toward.X) * (math.random() - 0.5) * 18
		chip.AssemblyLinearVelocity = toward * (9 + math.random() * 9)
			+ side
			+ Vector3.new(0, 12 + math.random() * 12, 0)
		chip.AssemblyAngularVelocity = Vector3.new(math.random() * 30, math.random() * 30, math.random() * 30)
		chip.Parent = workspace
		TweenService
			:Create(chip, TweenInfo.new(0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.45), {
				Transparency = 1,
			})
			:Play()
		Debris:AddItem(chip, 0.85)
	end
end

-- Point d'impact : sur le bord du nœud, du côté du joueur qui frappe, à mi-hauteur de la hitbox.
local function impactPoint(node: Instance, hitter: Player?): Vector3?
	local anchor = anchorOf(node)
	if not anchor then
		return nil
	end
	local center = anchor.Position
	local character = hitter and hitter.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local offset = root.Position - center
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > 0.1 then
			local radius = math.max(anchor.Size.X, anchor.Size.Z) / 2
			return center + flat.Unit * radius * 0.7 + Vector3.new(0, math.min(anchor.Size.Y / 2, 2) - 1, 0)
		end
	end
	return center
end

local function mainColor(node: Instance): Color3
	local looks = nodeLooks(node)
	local best, bestVolume = Color3.new(0.6, 0.6, 0.6), 0
	for _, part in looks do
		local volume = part.Size.X * part.Size.Y * part.Size.Z
		if volume > bestVolume then
			best, bestVolume = part.Color, volume
		end
	end
	return best
end

local function flatUnit(v: Vector3): Vector3
	local flat = Vector3.new(v.X, 0, v.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end

local function hitterRoot(hitter: Player): BasePart?
	local character = hitter.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Nuage de poussière au sol
local function dustPuff(position: Vector3, color: Color3, count: number, size: number)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(226, 214, 196), 0.6))
	emitter.Transparency = NumberSequence.new(0.35, 1)
	emitter.Size = NumberSequence.new(size * 0.4, size)
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Speed = NumberRange.new(6, 13)
	emitter.SpreadAngle = Vector2.new(85, 85)
	emitter.Drag = 4
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.Parent = attachment
	emitter:Emit(count)
	Debris:AddItem(attachment, 1.5)
end

-- Ressenti de l'impact. Pour nos propres coups, il est joué dès l'instant d'impact du geste, sans attendre
-- la réponse du serveur (sinon le lag mobile se sent). `at` : point visé (point faible), sinon le bord.
function HarvestEffects.impact(node: Instance, hitter: Player, heavy: boolean, at: Vector3?)
	local point = at or impactPoint(node, hitter)
	if not point then
		return
	end
	local resource = Resources[node:GetAttribute("Resource") :: string]
	local kind = resource and resource.hitKind or "Stone"
	local root = hitterRoot(hitter)
	local toward = if root then flatUnit(root.Position - point) else Vector3.zAxis -- vers celui qui frappe
	local color = mainColor(node)
	flash(node)
	if kind == "Wood" then
		chips(point, toward, color, if heavy then 9 else 5, true)
	else
		sparks(
			point,
			toward + Vector3.new(0, 0.6, 0),
			if kind == "Crystal" then color else Color3.fromRGB(255, 230, 150)
		)
		chips(point, toward, color, if heavy then 6 else 3, false)
	end
	burst(point, color, if heavy then 12 else 6, 22, 0.45)
	push(node, -toward, if heavy then 1.9 else 1)
	SoundController.play(HIT_SOUNDS[kind] or "HitStone", point, 0.08)
	if heavy then
		dustPuff(point - Vector3.new(0, 1, 0), color, 8, 4)
	end
	if hitter == player then
		CameraFeel.shake(if heavy then 0.034 else 0.014)
		CameraFeel.punch(if heavy then 4 else 1.8)
	end
end

-- Réponse du serveur : dégâts, chance, fissures
function HarvestEffects.hit(node: Instance, hitter: Player, info: HitInfo)
	watch(node)
	refreshCracks(node)
	local point = impactPoint(node, hitter)
	if not point then
		return
	end
	if passedStage(node) then
		local root = hitterRoot(hitter)
		local toward = if root then flatUnit(root.Position - point) else Vector3.zAxis
		local color = mainColor(node)
		local wood = isTree(node)
		chips(point, toward, color, 10, wood)
		dustPuff(point, color, 7, 4)
		-- de plus en plus aigu à mesure qu'il cède
		SoundController.play(if wood then "TreeCrack" else "Break", point, 0, 1.45 - 0.12 * (stages[node] or 1))
	end
	if info.lucky then
		sparkle(point, Theme.Colors.Gold)
		SoundController.play("LuckyHit", point)
		floatingText(point + Vector3.new(0, 1.5, 0), `LUCKY HIT! -{info.damage}`, Theme.Colors.Gold, 34, 4)
		if hitter == player then
			CameraFeel.shake(0.03)
			CameraFeel.punch(4)
		end
	elseif info.weak then
		sparkle(point, Theme.Colors.Orange)
		floatingText(point + Vector3.new(0, 1.3, 0), `BULLSEYE! -{info.damage}`, Theme.Colors.Orange, 32, 3.5)
	else
		floatingText(point + Vector3.new(0, 1, 0), `-{info.damage}`, Theme.Colors.Text, 28)
	end
end

-- Onde de choc de la Pioche ancienne sur un nœud voisin
function HarvestEffects.shock(node: Instance, damage: number)
	local anchor = anchorOf(node)
	if not anchor or (anchor.Position - workspace.CurrentCamera.CFrame.Position).Magnitude > FX_DISTANCE then
		return
	end
	watch(node)
	refreshCracks(node)
	flash(node)
	burst(anchor.Position, Theme.Colors.Ancient, 10, 20, 0.5)
	floatingText(anchor.Position + Vector3.new(0, 2, 0), `-{damage}`, Theme.Colors.Ancient, 24)
end

-- Cœur caché : la roche s'ouvre et le nœud se révèle Pur ou Ancien
function HarvestEffects.reveal(node: Instance, hitter: Player, info: { name: string, color: Color3 })
	local anchor = anchorOf(node)
	if not anchor or (anchor.Position - workspace.CurrentCamera.CFrame.Position).Magnitude > FX_DISTANCE then
		return
	end
	flash(node)
	sparkle(anchor.Position, info.color)
	burst(anchor.Position, info.color, 18, 28, 0.6)
	SoundController.play("Reveal", anchor.Position, nil, 1.2)
	floatingText(anchor.Position + Vector3.new(0, 4, 0), `{string.upper(info.name)} CORE!`, info.color, 38, 5)
	if hitter == player then
		CameraFeel.punch(5)
	end
end

export type BreakInfo = {
	name: string,
	qty: number,
	xp: number,
	icon: string?,
	color: Color3?,
	double: boolean?, -- récolte doublée (épée en bimétal)
}

-- La ressource vole du nœud jusqu'au joueur, puis « +1 Copper » s'affiche.
local function collect(from: Vector3, info: BreakInfo)
	local root = rootPart()
	if not root then
		return
	end
	local carrier = Instance.new("Part")
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.Transparency = 1
	carrier.Size = Vector3.one * 0.2
	carrier.Position = from
	carrier.Parent = workspace
	local billboard: BillboardGui = C.new("BillboardGui", {
		Size = UDim2.fromOffset(64, 64),
		AlwaysOnTop = true,
		Adornee = carrier,
		Parent = carrier,
	})
	if info.icon then
		C.new("ImageLabel", {
			Image = info.icon,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = billboard,
		})
	else
		C.new("Frame", {
			BackgroundColor3 = info.color or Theme.Colors.Yellow,
			Size = UDim2.fromScale(0.6, 0.6),
			Position = UDim2.fromScale(0.2, 0.2),
			Parent = billboard,
		}, { C.corner(10), C.stroke(3, Theme.Colors.Outline) })
	end
	-- Petit saut vers le haut, puis aspiration vers le joueur
	local up = from + Vector3.new(0, 3, 0)
	local rise = TweenService:Create(carrier, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = up,
	})
	rise:Play()
	rise.Completed:Wait()
	local start = os.clock()
	local duration = 0.35
	while true do
		local t = math.min((os.clock() - start) / duration, 1)
		local currentRoot = rootPart()
		if not currentRoot then
			break
		end
		carrier.Position = up:Lerp(currentRoot.Position + Vector3.new(0, 1, 0), t * t)
		billboard.Size = UDim2.fromOffset(64 - 28 * t, 64 - 28 * t)
		if t >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	carrier:Destroy()
	SoundController.play("Collect")
	local head = rootPart()
	if head then
		floatingText(
			head.Position + Vector3.new(0, 3, 0),
			if info.double then `DOUBLE! +{info.qty} {info.name}` else `+{info.qty} {info.name}`,
			if info.double then Theme.Colors.Gold else info.color or Theme.Colors.Green,
			if info.double then 36 else 30
		)
		task.delay(0.25, function()
			local again = rootPart()
			if again and info.xp > 0 then
				floatingText(again.Position + Vector3.new(0, 2, 0), `+{info.xp} XP`, Theme.Colors.Purple, 24)
			end
		end)
	end
end

-- L'arbre bascule du côté opposé au joueur, s'écrase et s'efface ; une souche reste jusqu'à la repousse
local function fellTree(node: Model, away: Vector3, color: Color3)
	local anchor = anchorOf(node)
	local motion = motions[node]
	local base = if motion then motion.base else node:GetPivot()
	local ground = if motion then motion.ground else groundOf(node)
	local copy = node:Clone()
	CollectionService:RemoveTag(copy, "HarvestNode")
	local barkWidth = 1.6
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			local original = (item:GetAttribute("OriginalTransparency") or item.Transparency) :: number
			if item.Name == "Trunk" then
				barkWidth = math.min(item.Size.X, item.Size.Y, item.Size.Z)
			end
			if original >= 1 then
				item:Destroy()
			else
				item.Transparency = original
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
			end
		elseif not item:IsA("Model") then
			item:Destroy()
		end
	end
	copy.Name = "FallingTree"
	copy:PivotTo(base)
	local height = copy:GetExtentsSize().Y
	copy.Parent = workspace

	local stump = Instance.new("Part")
	stump.Name = "Stump"
	stump.Shape = Enum.PartType.Cylinder
	stump.Size = Vector3.new(1.5, barkWidth * 0.85, barkWidth * 0.85)
	stump.CFrame = CFrame.new(ground + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	stump.Color = Color3.fromRGB(214, 172, 116)
	stump.Material = Enum.Material.Wood
	stump.Anchored = true
	stump.CanCollide = false
	stump.CanQuery = false
	stump.CanTouch = false
	stump.Parent = workspace
	if stumps[node] then
		stumps[node]:Destroy()
	end
	stumps[node] = stump
	Debris:AddItem(stump, 30)

	SoundController.play("TreeCrack", base.Position, 0.08)
	local axis = UP:Cross(away)
	local pivot = CFrame.new(ground + Vector3.new(0, 0.9, 0))
	local relative = pivot:ToObjectSpace(base)
	local start, duration = os.clock(), 0.95
	while true do
		local t = math.min(1, (os.clock() - start) / duration)
		copy:PivotTo(pivot * CFrame.fromAxisAngle(axis, math.rad(86) * t ^ 2.6) * relative)
		if t >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	local landing = ground + away * height * 0.65
	dustPuff(ground + away * height * 0.35 + Vector3.new(0, 0.5, 0), color, 14, 6)
	dustPuff(landing + Vector3.new(0, 0.5, 0), color, 18, 8)
	burst(landing + Vector3.new(0, 1.5, 0), mainColor(copy), 24, 26, 0.9)
	SoundController.play("TreeFall", landing, 0.06)
	local listener = rootPart()
	if listener and (listener.Position - base.Position).Magnitude < 45 then
		CameraFeel.shake(0.035)
	end
	-- petit rebond, puis disparition
	local settleStart = os.clock()
	while os.clock() - settleStart < 0.3 do
		local t = (os.clock() - settleStart) / 0.3
		copy:PivotTo(pivot * CFrame.fromAxisAngle(axis, math.rad(86 - 5 * math.sin(t * math.pi) * (1 - t))) * relative)
		RunService.RenderStepped:Wait()
	end
	for _, piece in copy:GetDescendants() do
		if piece:IsA("BasePart") then
			TweenService:Create(piece, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		end
	end
	Debris:AddItem(copy, 0.6)
	if anchor and not node.Parent then
		stump:Destroy()
	end
end

-- La roche explose (nœud cassé, gardien vaincu)
function HarvestEffects.shatter(node: Instance)
	local anchor = anchorOf(node)
	if not anchor then
		return
	end
	local center, color = anchor.Position, mainColor(node)
	chunks(node, center)
	burst(center, color, 22, 32, 0.8)
	dustPuff(center - Vector3.new(0, anchor.Size.Y / 2 - 0.5, 0), color, 16, 7)
end

-- Morceaux réutilisés par les effets des Profondeurs
HarvestEffects.dust = dustPuff
HarvestEffects.sparkle = sparkle
HarvestEffects.floatingText = floatingText
HarvestEffects.collect = collect

function HarvestEffects.broke(node: Instance, breaker: Player, info: BreakInfo)
	local anchor = anchorOf(node)
	if not anchor then
		return
	end
	watch(node)
	local center = anchor.Position
	local near = (center - workspace.CurrentCamera.CFrame.Position).Magnitude < FX_DISTANCE
	local color = mainColor(node)
	if near then
		if isTree(node) and node:IsA("Model") then
			local root = hitterRoot(breaker)
			local away = if root then flatUnit(center - root.Position) else Vector3.xAxis
			task.spawn(fellTree, node, away, color)
			burst(center, color, 14, 24, 0.7)
		else
			HarvestEffects.shatter(node)
		end
		if info.color then
			sparkle(center, info.color)
		end
		SoundController.play("Break", center, 0.05)
	end
	if breaker == player then
		CameraFeel.shake(0.04)
		CameraFeel.punch(3)
		task.spawn(collect, center, info)
	end
end

-- ===== Traînée de l'outil =====

-- Traînée lumineuse derrière la tête de l'outil, le temps de la frappe, à la couleur de sa rareté
function HarvestEffects.trail(tool: Tool, delay: number, duration: number)
	local handle = tool:FindFirstChild("Handle")
	local model = tool:FindFirstChildOfClass("Model")
	if not handle or not handle:IsA("BasePart") or not model then
		return
	end
	local trail = handle:FindFirstChild("SwingTrail") :: Trail?
	if not trail then
		local top = 0
		for _, piece in model:GetDescendants() do
			if piece:IsA("BasePart") then
				local y = handle.CFrame:PointToObjectSpace(piece.Position).Y + piece.Size.Magnitude * 0.2
				top = math.max(top, y)
			end
		end
		local low, high = Instance.new("Attachment"), Instance.new("Attachment")
		low.Position = Vector3.new(0, top * 0.62, 0)
		high.Position = Vector3.new(0, top * 1.05, 0)
		low.Parent, high.Parent = handle, handle
		local rarity = tool:GetAttribute("Rarity")
		local color = if typeof(rarity) == "string" and rarity ~= "Common"
			then Theme.rarityColor(rarity)
			else Color3.fromRGB(245, 248, 255)
		local created = Instance.new("Trail")
		created.Name = "SwingTrail"
		created.Attachment0, created.Attachment1 = low, high
		created.Color = ColorSequence.new(color)
		created.LightEmission = 0.7
		created.LightInfluence = 0
		created.Lifetime = 0.16
		created.MinLength = 0.05
		created.Transparency = NumberSequence.new(0.55, 1)
		created.Enabled = false
		created.Parent = handle
		trail = created
	end
	local line = trail :: Trail
	task.delay(delay, function()
		line.Enabled = true
		SoundController.play("Swing", handle.Position, 0.12)
		task.wait(duration)
		line.Enabled = false
	end)
end

return HarvestEffects
