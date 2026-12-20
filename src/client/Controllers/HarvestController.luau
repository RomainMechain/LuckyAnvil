--!strict
-- Récolte côté client : viser un nœud, frapper, et jouer les effets.
--
-- Entrée : les Tools des objets équipés (EquipmentService). Tool.Activated marche pareil au clic, au tap et
-- à la gâchette de manette ; garder appuyé enchaîne les coups. L'objet en main change tout seul : hache sur un
-- arbre, pioche sur un minerai (ou mains nues), puis retour à l'arme après quelques secondes sans frapper. Le client choisit la cible (nœud sous le
-- doigt ou la souris, sinon le plus proche) et envoie seulement « je frappe ce nœud » au serveur, qui
-- vérifie tout et calcule les dégâts. Les effets arrivent par HarvestFx, pour tous les joueurs :
--   Hit   : le nœud tremble, des éclats volent, les dégâts s'affichent (« LUCKY HIT! » en or)
--   Break : explosion de morceaux, et pour celui qui a cassé : la ressource vole vers lui (+1, +XP)
--   BagFull : message « sac plein »

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local Resources = require(Config:WaitForChild("Resources"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local SwingAnimator = require(script.Parent.Parent:WaitForChild("SwingAnimator"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local NODE_TAG = "HarvestNode"
local TOOL_ATTRIBUTE = "LuckyTool" -- emplacement : Pickaxe, Axe, Weapon, Hands
local IDLE_RETURN = 2.5 -- secondes sans frapper avant de reprendre l'arme
local EQUIP_DELAY = 0.12 -- le temps que le nouvel objet arrive en main
local SWING = Economy.Harvest.SwingInterval
local RANGE = Economy.Harvest.HitRange
local HIT_SOUNDS: { [string]: string } =
	{ Wood = "HitWood", Stone = "HitStone", Ore = "HitOre", Crystal = "HitCrystal" }

local player = Players.LocalPlayer
local HarvestController = {}

local hitRemote: RemoteEvent
local equipped: Tool? = nil -- un de nos Tools, en main
local tools: { [string]: Tool } = {} -- emplacement -> Tool (sac à dos ou main)
local watched: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local lastHarvest = 0
local lastFire = 0 -- dernier coup envoyé au serveur
local holding = false
local swinging = false
local pointer: Vector2? = nil -- dernière position de la souris ou du doigt (écran)
local hasHitOnce = false -- l'aide « tap to mine » disparaît après le premier coup
local lastBagWarning = 0

-- ===== Nœuds =====

local function anchorOf(node: Instance): BasePart?
	if node:IsA("BasePart") then
		return node
	elseif node:IsA("Model") then
		return node.PrimaryPart
	end
	return nil
end

local function isAlive(node: Instance): boolean
	return node:GetAttribute("Alive") == true
end

-- Distance au bord du nœud, à plat (même calcul que le serveur).
local function edgeDistance(node: Instance, from: Vector3): number
	local anchor = anchorOf(node)
	if not anchor then
		return math.huge
	end
	local offset = from - anchor.Position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude - math.max(anchor.Size.X, anchor.Size.Z) / 2
end

local function nodeFromPart(part: Instance): Instance?
	local current: Instance? = part
	while current and current ~= workspace do
		if CollectionService:HasTag(current, NODE_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Cible : le nœud sous la souris / le doigt s'il est à portée, sinon le plus proche à portée.
local function pickTarget(): Instance?
	local root = rootPart()
	if not root then
		return nil
	end
	if pointer then
		local camera = workspace.CurrentCamera
		local ray = camera:ScreenPointToRay(pointer.X, pointer.Y)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { player.Character :: Instance }
		params.FilterType = Enum.RaycastFilterType.Exclude
		local result = workspace:Raycast(ray.Origin, ray.Direction * 200, params)
		local node = result and nodeFromPart(result.Instance)
		if node and isAlive(node) and edgeDistance(node, root.Position) <= RANGE then
			return node
		end
	end
	local best: Instance?, bestDistance = nil, RANGE
	for _, node in CollectionService:GetTagged(NODE_TAG) do
		if isAlive(node) then
			local distance = edgeDistance(node, root.Position)
			if distance <= bestDistance then
				best, bestDistance = node, distance
			end
		end
	end
	return best
end

-- ===== Effets =====

local basePivots: { [Instance]: CFrame } = {}

-- Le nœud tremble quelques images (côté client seulement, puis il revient exactement à sa place).
local function shake(node: Instance, strength: number)
	if not node:IsA("Model") then
		return
	end
	local base = basePivots[node] or node:GetPivot()
	basePivots[node] = base
	task.spawn(function()
		for i = 4, 1, -1 do
			local amount = strength * i / 4
			node:PivotTo(
				base
					* CFrame.new((math.random() - 0.5) * amount, 0, (math.random() - 0.5) * amount)
					* CFrame.Angles(0, 0, (math.random() - 0.5) * amount * 0.1)
			)
			task.wait(0.03)
		end
		node:PivotTo(base)
	end)
end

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
	for _ = 1, 10 do
		local look = looks[math.random(1, #looks)]
		local chunk = Instance.new("Part")
		local s = 0.5 + math.random() * 0.7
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

-- Copeaux de bois : petites lamelles physiques qui sautent du tronc
local function woodChips(position: Vector3, toward: Vector3, color: Color3)
	for _ = 1, 5 do
		local chip = Instance.new("Part")
		chip.Size = Vector3.new(0.5 + math.random() * 0.3, 0.12, 0.25 + math.random() * 0.2)
		chip.Color = color:Lerp(Color3.fromRGB(235, 200, 140), 0.45) -- bois clair de l'intérieur
		chip.Material = Enum.Material.Wood
		chip.CanCollide = false
		chip.CanQuery = false
		chip.CanTouch = false
		chip.CastShadow = false
		chip.CFrame = CFrame.new(position) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local side = Vector3.new(-toward.Z, 0, toward.X) * (math.random() - 0.5) * 16
		chip.AssemblyLinearVelocity = toward * (10 + math.random() * 8)
			+ side
			+ Vector3.new(0, 12 + math.random() * 8, 0)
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

local baseFov: number? = nil

-- Petit « zoom » de la caméra à l'impact : le champ de vision se resserre puis revient
local function fovPunch(amount: number)
	local camera = workspace.CurrentCamera
	baseFov = baseFov or camera.FieldOfView
	local base = baseFov :: number
	camera.FieldOfView = base - amount
	local tween = TweenService:Create(camera, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FieldOfView = base,
	})
	tween.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			baseFov = nil
		end
	end)
	tween:Play()
end

local function cameraKick(strength: number)
	local camera = workspace.CurrentCamera
	task.spawn(function()
		for i = 3, 1, -1 do
			local amount = strength * i / 3
			camera.CFrame *= CFrame.Angles((math.random() - 0.5) * amount, (math.random() - 0.5) * amount, 0)
			RunService.RenderStepped:Wait()
		end
	end)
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

-- Ressenti de l'impact : flash, étincelles ou copeaux, éclats, son. Pour nos propres coups, il est joué dès
-- l'instant d'impact de l'animation, sans attendre la réponse du serveur (sinon le lag mobile se sent).
local function impactFeel(node: Instance, hitter: Player)
	local point = impactPoint(node, hitter)
	if not point then
		return
	end
	local resource = Resources[node:GetAttribute("Resource") :: string]
	local kind = resource and resource.hitKind or "Stone"
	local character = hitter.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local away = if root and root:IsA("BasePart") then point - root.Position else Vector3.yAxis
	away = Vector3.new(away.X, 0, away.Z)
	away = if away.Magnitude > 0.01 then -away.Unit else Vector3.zAxis -- vers celui qui frappe
	local color = mainColor(node)
	flash(node)
	if kind == "Wood" then
		woodChips(point, away, color)
	else
		sparks(point, away + Vector3.new(0, 0.6, 0), if kind == "Crystal" then color else Color3.fromRGB(255, 230, 150))
	end
	burst(point, color, 6, 22, 0.45)
	SoundController.play(HIT_SOUNDS[kind] or "HitStone", point, 0.08)
	if hitter == player then
		cameraKick(0.014)
		fovPunch(1.6)
	end
end

local function styleOf(tool: Instance?): string
	local slot = tool and tool:GetAttribute(TOOL_ATTRIBUTE)
	return if typeof(slot) == "string" then slot else "Hands"
end

local function onHit(node: Instance, hitter: Player, damage: number, lucky: boolean)
	local point = impactPoint(node, hitter)
	if not point then
		return
	end
	if hitter ~= player then
		-- Coup d'un autre joueur : on joue son geste (à partir de l'impact) et le ressenti
		local character = hitter.Character
		if character then
			local style = styleOf(character:FindFirstChildOfClass("Tool"))
			SwingAnimator.play(character, style, SwingAnimator.impactTime(style))
		end
		impactFeel(node, hitter)
	end
	shake(node, if lucky then 0.6 else 0.3)
	if lucky then
		sparkle(point, Theme.Colors.Gold)
		SoundController.play("LuckyHit", point)
		floatingText(point + Vector3.new(0, 1.5, 0), `LUCKY HIT! -{damage}`, Theme.Colors.Gold, 34, 4)
	else
		floatingText(point + Vector3.new(0, 1, 0), `-{damage}`, Theme.Colors.Text, 30)
	end
	if hitter == player then
		hasHitOnce = true
		if lucky then
			cameraKick(0.025)
			fovPunch(3)
		end
	end
end

type BreakInfo = { name: string, qty: number, xp: number, icon: string?, color: Color3? }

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
			`+{info.qty} {info.name}`,
			info.color or Theme.Colors.Green,
			30
		)
		task.delay(0.25, function()
			local again = rootPart()
			if again and info.xp > 0 then
				floatingText(again.Position + Vector3.new(0, 2, 0), `+{info.xp} XP`, Theme.Colors.Purple, 24)
			end
		end)
	end
end

local function onBreak(node: Instance, breaker: Player, info: BreakInfo)
	local anchor = anchorOf(node)
	if not anchor then
		return
	end
	local center = anchor.Position
	basePivots[node] = nil
	chunks(node, center)
	burst(center, mainColor(node), 20, 30, 0.8)
	if info.color then
		sparkle(center, info.color)
	end
	SoundController.play("Break", center, 0.05)
	if breaker == player then
		cameraKick(0.03)
		task.spawn(collect, center, info)
	end
end

local function onBagFull()
	if os.clock() - lastBagWarning < 2 then
		return
	end
	lastBagWarning = os.clock()
	SoundController.play("Error")
	UIController.toast("Your bag is full! Sell or forge at the hub.", Theme.Colors.Red)
end

-- ===== Coups =====

local function faceTarget(node: Instance)
	local root = rootPart()
	local anchor = anchorOf(node)
	if not root or not anchor then
		return
	end
	local look = Vector3.new(anchor.Position.X, root.Position.Y, anchor.Position.Z)
	if (look - root.Position).Magnitude > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, look)
	end
end

local function humanoidOf(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Emplacement à utiliser sur ce nœud : hache pour le bois, pioche pour le reste (sinon pioche, sinon mains)
local function slotFor(node: Instance): string
	local resource = Resources[node:GetAttribute("Resource") :: string]
	if resource and resource.hitKind == "Wood" and tools.Axe then
		return "Axe"
	end
	return if tools.Pickaxe then "Pickaxe" else "Hands"
end

-- Met l'objet de cet emplacement en main ; renvoie true s'il a fallu changer
local function hold(slot: string): boolean
	local tool = tools[slot]
	local humanoid = humanoidOf()
	if not tool or not humanoid or tool.Parent == player.Character then
		return false
	end
	humanoid:EquipTool(tool)
	return true
end

-- Joue le geste de l'objet en main (SwingAnimator) ; renvoie l'instant de l'impact
local function playSwing(tool: Tool): number
	local style = styleOf(tool)
	local character = player.Character
	if character then
		SwingAnimator.play(character, style)
	end
	return SwingAnimator.impactTime(style)
end

local function swing()
	local node = pickTarget()
	if not node then
		if equipped then
			playSwing(equipped) -- coup dans le vide
		end
		return
	end
	if hold(slotFor(node)) then
		task.wait(EQUIP_DELAY)
	end
	if not equipped then
		return
	end
	local state = ClientState.current
	if state and state.bag.used >= state.bag.size then
		onBagFull()
		return
	end
	faceTarget(node)
	lastHarvest = os.clock()
	-- Le coup part à l'instant où l'outil touche le nœud
	task.wait(playSwing(equipped))
	if not node.Parent or not equipped or equipped.Parent ~= player.Character then
		return
	end
	impactFeel(node, player)
	lastFire = os.clock()
	hitRemote:FireServer(node)
end

local function startSwinging()
	if swinging then
		return
	end
	swinging = true
	while holding and equipped and equipped.Parent == player.Character do
		local start = os.clock()
		swing()
		-- Prochain impact au plus tôt SWING après le dernier coup envoyé (le serveur refuse les coups trop rapprochés)
		local nextStart =
			math.max(start + SWING + 0.02, lastFire + SWING + 0.02 - SwingAnimator.impactTime(styleOf(equipped)))
		task.wait(math.max(0, nextStart - os.clock()))
	end
	swinging = false
end

local function scanTools()
	tools = {}
	equipped = nil
	local character = player.Character
	for _, container in { character, player:FindFirstChildOfClass("Backpack") } :: { Instance? } do
		if container then
			for _, child in container:GetChildren() do
				local slot = child:GetAttribute(TOOL_ATTRIBUTE)
				if child:IsA("Tool") and typeof(slot) == "string" then
					tools[slot] = child
					if container == character then
						equipped = child
					end
				end
			end
		end
	end
end

local function watchTool(tool: Tool)
	if watched[tool] then
		return
	end
	watched[tool] = true
	tool.Activated:Connect(function()
		holding = true
		task.spawn(startSwinging)
	end)
	tool.Deactivated:Connect(function()
		holding = false
	end)
end

local function watchContainer(container: Instance)
	local function check(child: Instance)
		if child:IsA("Tool") and child:GetAttribute(TOOL_ATTRIBUTE) then
			watchTool(child)
		end
		task.defer(scanTools)
	end
	container.ChildAdded:Connect(check)
	container.ChildRemoved:Connect(function()
		task.defer(scanTools)
	end)
	for _, child in container:GetChildren() do
		check(child)
	end
end

local function watchCharacter(character: Model)
	watchContainer(character)
	watchContainer(player:WaitForChild("Backpack"))
end

-- ===== Cible affichée : nom, barre de PV, aide =====

local targetGui: BillboardGui
local targetName: TextLabel
local targetHint: TextLabel
local hpFill: Frame
local highlight: Highlight

local function buildTargetGui()
	targetGui = C.new("BillboardGui", {
		Name = "HarvestTarget",
		Size = UDim2.fromOffset(220, 74),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Enabled = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	targetName = C.title("", 24, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = targetGui,
	})
	local track: Frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Track,
		Size = UDim2.new(1, -40, 0, 16),
		Position = UDim2.fromOffset(20, 32),
		Parent = targetGui,
	}, { C.corner(8), C.stroke(3, Theme.Colors.Outline) })
	hpFill = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Green,
		Size = UDim2.fromScale(1, 1),
		Parent = track,
	}, { C.corner(8) })
	targetHint = C.label({
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.Yellow,
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 52),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = targetGui,
	})
	highlight = Instance.new("Highlight")
	highlight.FillTransparency = 1
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.OutlineTransparency = 0.35
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = player:WaitForChild("PlayerGui")
end

local function hintText(): string
	local state = ClientState.current
	if state and state.bag.used >= state.bag.size then
		return "BAG FULL - sell at the hub"
	end
	if hasHitOnce then
		return ""
	end
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then
		return "Tap to mine"
	elseif input == Enum.PreferredInput.Gamepad then
		return "Press R2 to mine"
	end
	return "Click to mine"
end

local function updateTarget()
	local node = if equipped then pickTarget() else nil
	local anchor = node and anchorOf(node)
	if not node or not anchor then
		targetGui.Enabled = false
		highlight.Enabled = false
		return
	end
	targetGui.Adornee = anchor
	targetGui.StudsOffsetWorldSpace = Vector3.new(0, anchor.Size.Y / 2 + 2.5, 0)
	targetGui.Enabled = true
	highlight.Adornee = node
	highlight.Enabled = true

	local variant = node:GetAttribute("Variant")
	targetName.Text = (node:GetAttribute("DisplayName") :: string?) or node.Name
	targetName.TextColor3 = if variant == "Ancient"
		then Theme.Colors.Ancient
		elseif variant == "Pure" then Theme.Colors.Pure
		else Theme.Colors.Text
	local hp = (node:GetAttribute("Hp") :: number?) or 1
	local maxHp = (node:GetAttribute("MaxHp") :: number?) or 1
	local ratio = math.clamp(hp / maxHp, 0, 1)
	hpFill.Size = UDim2.fromScale(ratio, 1)
	hpFill.BackgroundColor3 = if ratio > 0.5
		then Theme.Colors.Green
		elseif ratio > 0.25 then Theme.Colors.Yellow
		else Theme.Colors.Red
	targetHint.Text = hintText()
end

-- ===== Démarrage =====

function HarvestController:Init()
	hitRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HarvestHit") :: RemoteEvent
end

function HarvestController:Start()
	buildTargetGui()

	local fxRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HarvestFx") :: RemoteEvent
	fxRemote.OnClientEvent:Connect(function(kind: string, node: Instance?, who: Player?, a: any, b: any)
		if kind == "Hit" and node and who then
			onHit(node, who, a, b)
		elseif kind == "Break" and node and who then
			onBreak(node, who, a)
		elseif kind == "BagFull" then
			onBagFull()
		end
	end)

	-- Position du pointeur (souris ou doigt) pour viser un nœud précis
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.KeyCode == Enum.KeyCode.ButtonR2
		then
			holding = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)

	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.1 then
			elapsed = 0
			updateTarget()
			-- Retour à l'arme au repos
			if
				not holding
				and lastHarvest > 0
				and os.clock() - lastHarvest > IDLE_RETURN
				and tools.Weapon
				and equipped ~= tools.Weapon
			then
				hold("Weapon")
			end
		end
	end)
end

return HarvestController
