--!strict
-- Récolte côté client : viser un nœud, frapper, et jouer les effets.
--
-- Entrée : les Tools des objets équipés (EquipmentService). Tool.Activated marche pareil au clic, au tap et
-- à la gâchette de manette ; garder appuyé enchaîne les coups (combo : Shared/Combo). Viser la marque lumineuse (point faible) fait plus de dégâts. L'objet en main change tout seul : hache sur un
-- arbre, pioche sur un minerai (ou mains nues), puis retour à l'arme après quelques secondes sans frapper. Le client choisit la cible (nœud sous le
-- doigt ou la souris, sinon le plus proche) et envoie seulement « je frappe ce nœud » au serveur, qui
-- vérifie tout et calcule les dégâts. Les effets arrivent par HarvestFx, pour tous les joueurs :
--   Hit   : le nœud tremble, des éclats volent, les dégâts s'affichent (« LUCKY HIT! » en or)
--   Break : explosion de morceaux, et pour celui qui a cassé : la ressource vole vers lui (+1, +XP)
--   Shock : onde de choc d'une pioche ancienne sur un nœud voisin
--   BagFull : message « sac plein »

local CollectionService = game:GetService("CollectionService")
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
local HarvestEffects = require(script.Parent.Parent:WaitForChild("HarvestEffects"))
local Combo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combo"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local NODE_TAG = "HarvestNode"
local EMPTY_HANDS_DELAY = 0.5 -- secondes sans rien en main avant de reprendre un outil
local TOOL_ATTRIBUTE = "LuckyTool" -- emplacement : Pickaxe, Axe, Weapon, Hands
local IDLE_RETURN = 2.5 -- secondes sans frapper avant de reprendre l'arme
local EQUIP_DELAY = 0.12 -- le temps que le nouvel objet arrive en main
local SWING = Economy.Harvest.SwingInterval
local RANGE = Economy.Harvest.HitRange

-- Un objet caché peut accélérer les coups (même calcul que HarvestService)
local function swingInterval(): number
	local state = ClientState.current
	return SWING / (1 + (if state then state.effects.swingSpeed else 0))
end
local WEAK_RADIUS = { Mouse = 40, Touch = 62, Gamepad = 95 } -- tolérance de visée du point faible (pixels)
local WEAK_DELAY = 0.16 -- le point faible suivant apparaît un instant après

local player = Players.LocalPlayer
local HarvestController = {}

local hitRemote: RemoteEvent
local equipped: Tool? = nil -- un de nos Tools, en main
local tools: { [string]: Tool } = {} -- emplacement -> Tool (sac à dos ou main)
local watched: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local lastHarvest = 0
local combo = Combo.new() -- même calcul que le serveur
local queued = false -- appui reçu pendant un coup : enchaîne sur le suivant (taps rapides sur mobile)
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
	if math.abs(offset.Y) > Economy.Harvest.HitHeight then
		return math.huge -- nœud à un autre étage (arbre au-dessus de la Mine)
	end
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

local function styleOf(tool: Instance?): string
	local slot = tool and tool:GetAttribute(TOOL_ATTRIBUTE)
	return if typeof(slot) == "string" then slot else "Hands"
end

-- Coup annoncé par le serveur
local function onHit(node: Instance, hitter: Player, info: HarvestEffects.HitInfo)
	if hitter ~= player then
		-- Coup d'un autre joueur : on joue son geste (à partir de l'impact) et le ressenti
		local character = hitter.Character
		if character then
			local style = styleOf(character:FindFirstChildOfClass("Tool"))
			SwingAnimator.play(character, style, info.gesture, 1, SwingAnimator.impactTime(style, info.gesture))
		end
		HarvestEffects.impact(node, hitter, Combo.isHeavy(info.gesture))
	else
		hasHitOnce = true
	end
	HarvestEffects.hit(node, hitter, info)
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

-- ===== Point faible =====

type WeakSpot = { node: Instance, position: Vector3, readyAt: number }

local weakSpot: WeakSpot? = nil
local weakGui: BillboardGui
local weakHolder: Attachment
local weakScale: UIScale

-- Place un point faible sur la face du nœud tournée vers le joueur
local function placeWeakSpot(node: Instance)
	local root = rootPart()
	local anchor = anchorOf(node)
	if not root or not anchor then
		return
	end
	local offset = root.Position - anchor.Position
	local side = math.atan2(offset.X, offset.Z) + math.rad(math.random(-50, 50))
	local direction = Vector3.new(math.sin(side), 0, math.cos(side))
	local bottom = anchor.Position.Y - anchor.Size.Y / 2
	local height = bottom + math.min(anchor.Size.Y, 5.5) * (0.35 + math.random() * 0.45)
	local center = Vector3.new(anchor.Position.X, height, anchor.Position.Z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { node }
	local hit = workspace:Raycast(center + direction * 14, direction * -14, params)
	weakSpot = {
		node = node,
		position = if hit then hit.Position + direction * 0.15 else center + direction * anchor.Size.X * 0.4,
		readyAt = os.clock() + WEAK_DELAY,
	}
end

local function buildWeakSpot()
	weakHolder = Instance.new("Attachment")
	weakHolder.Name = "WeakSpot"
	weakHolder.Parent = workspace.Terrain
	weakGui = C.new("BillboardGui", {
		Name = "WeakSpot",
		Size = UDim2.fromOffset(64, 64),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Active = false,
		Enabled = false,
		Adornee = weakHolder,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local ring = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		Parent = weakGui,
	}, { C.corner(999), C.stroke(5, Theme.Colors.Orange) })
	weakScale = C.new("UIScale", { Scale = 1, Parent = ring })
	C.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		Parent = weakGui,
	}, { C.corner(999), C.stroke(4, Theme.Colors.Orange) })
end

-- Le joueur vise-t-il le point faible ? (souris ou doigt ; à la manette, le centre de l'écran)
local function aimsWeakSpot(node: Instance): boolean
	local spot = weakSpot
	if not spot or spot.node ~= node or os.clock() < spot.readyAt then
		return false
	end
	local camera = workspace.CurrentCamera
	local screen, visible = camera:WorldToScreenPoint(spot.position)
	if not visible then
		return false
	end
	local input = UserInputService.PreferredInput
	local aim, radius = pointer, WEAK_RADIUS.Mouse
	if input == Enum.PreferredInput.Gamepad then
		aim, radius = camera.ViewportSize / 2, WEAK_RADIUS.Gamepad
	elseif input == Enum.PreferredInput.Touch then
		radius = WEAK_RADIUS.Touch
	end
	return aim ~= nil and (aim - Vector2.new(screen.X, screen.Y)).Magnitude <= radius
end

-- ===== Affichage du combo =====

local comboHolder: Frame
local comboLabel: TextLabel
local comboBar: Frame
local comboScale: UIScale

local function buildCombo()
	comboHolder = C.new("Frame", {
		Name = "Combo",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, 170, 0.42, 0),
		Size = UDim2.fromOffset(220, 90),
		Rotation = -5,
		Visible = false,
		Parent = UIController.layers().hud,
	})
	comboScale = C.new("UIScale", { Scale = 1, Parent = comboHolder })
	comboLabel = C.title("", 46, Theme.Colors.Yellow, {
		Size = UDim2.new(1, 0, 0, 52),
		Parent = comboHolder,
	})
	local _, fill = C.progress(Theme.Colors.Orange, {
		Size = UDim2.fromOffset(150, 12),
		Position = UDim2.fromOffset(2, 58),
		Parent = comboHolder,
	})
	comboBar = fill
end

local function showCombo()
	if combo.count < 2 then
		return
	end
	local rules = Economy.Harvest.Combo
	comboLabel.Text = if combo.count >= rules.Max then "MAX COMBO!" else `COMBO x{combo.count}`
	comboLabel.TextColor3 = Theme.Colors.Yellow:Lerp(Theme.Colors.Red, combo.count / rules.Max)
	comboHolder.Visible = true
	comboScale.Scale = 1.35
	TweenService:Create(comboScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
end

-- ===== Coup =====

-- Joue le geste de l'objet en main (SwingAnimator) ; renvoie l'instant de l'impact
local function playSwing(tool: Tool, gesture: number, speed: number): number
	local style = styleOf(tool)
	local character = player.Character
	if character then
		SwingAnimator.play(character, style, gesture, speed)
	end
	local windup, impact =
		SwingAnimator.windupTime(style, gesture, speed), SwingAnimator.impactTime(style, gesture, speed)
	HarvestEffects.trail(tool, windup, impact - windup + 0.05)
	return impact
end

-- Un coup complet ; se termine à l'instant de l'impact
local function swing()
	local now = os.clock()
	local node = pickTarget()
	if node and hold(slotFor(node)) then
		task.wait(EQUIP_DELAY)
	end
	local tool = equipped
	if not tool then
		return
	end
	local interval = Combo.interval(combo, now, swingInterval())
	local gesture = Combo.nextGesture(combo, now)
	local speed = SWING / interval
	if not node then
		playSwing(tool, math.random(1, 2), 1) -- coup dans le vide
		task.wait(SWING)
		return
	end
	local state = ClientState.current
	if state and state.bag.used >= state.bag.size then
		onBagFull()
		task.wait(SWING)
		return
	end
	faceTarget(node)
	lastHarvest = os.clock()
	-- Prochain impact au plus tôt `interval` après le précédent (le serveur refuse les coups trop rapprochés)
	local impactIn = SwingAnimator.impactTime(styleOf(tool), gesture, speed)
	local early = combo.last + interval + 0.02 - (os.clock() + impactIn)
	if early > 0 then
		task.wait(early)
	end
	task.wait(playSwing(tool, gesture, speed))
	if not node.Parent or not isAlive(node) or equipped ~= tool or tool.Parent ~= player.Character then
		return
	end
	local spot = weakSpot
	local weak = aimsWeakSpot(node)
	HarvestEffects.impact(node, player, Combo.isHeavy(gesture), if weak and spot then spot.position else nil)
	combo = Combo.hit(combo, os.clock(), weak)
	showCombo()
	hitRemote:FireServer(node, weak)
	if weak then
		SoundController.play("Collect")
		placeWeakSpot(node)
	end
end

local function startSwinging()
	if swinging then
		queued = true
		return
	end
	swinging = true
	repeat
		queued = false
		swing()
		task.wait()
	until not (holding or queued) or not equipped or equipped.Parent ~= player.Character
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
		return "Tap the glowing mark!"
	elseif input == Enum.PreferredInput.Gamepad then
		return "Hold R2 to mine"
	end
	return "Hold click, aim at the mark!"
end

local function updateTarget()
	local node = if equipped then pickTarget() else nil
	local anchor = node and anchorOf(node)
	if not node or not anchor then
		targetGui.Enabled = false
		highlight.Enabled = false
		weakSpot = nil
		return
	end
	-- Point faible : replacé si on change de nœud ou si on tourne autour
	local spot = weakSpot
	local root = rootPart()
	if not spot or spot.node ~= node then
		placeWeakSpot(node)
	elseif root then
		local a, b = spot.position - anchor.Position, root.Position - anchor.Position
		local facing = Vector3.new(a.X, 0, a.Z).Unit:Dot(Vector3.new(b.X, 0, b.Z).Unit)
		if facing < 0.15 then
			placeWeakSpot(node)
		end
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
	buildWeakSpot()
	buildCombo()

	local fxRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HarvestFx") :: RemoteEvent
	fxRemote.OnClientEvent:Connect(function(kind: string, node: Instance?, who: Player?, info: any)
		if kind == "Hit" and node and who then
			onHit(node, who, info)
		elseif kind == "Break" and node and who then
			HarvestEffects.broke(node, who, info)
		elseif kind == "Shock" and node then
			HarvestEffects.shock(node, info.damage)
		elseif kind == "Reveal" and node and who then
			HarvestEffects.reveal(node, who, info)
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

	local elapsed, emptySince = 0, os.clock()
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local spot = weakSpot
		weakGui.Enabled = spot ~= nil and now >= spot.readyAt
		if spot then
			weakHolder.WorldPosition = spot.position
			weakScale.Scale = 1 + math.sin(now * 9) * 0.14
		end
		if comboHolder.Visible then
			local left = 1 - (now - combo.last) / Economy.Harvest.Combo.Window
			C.setProgress(comboBar, math.clamp(left, 0, 1))
			if left <= 0 then
				comboHolder.Visible = false
			end
		end
		elapsed += dt
		if elapsed >= 0.1 then
			elapsed = 0
			updateTarget()
			-- Mains vides (mise en main par le serveur perdue au chargement) : la barre d'outils Roblox est masquée,
			-- le joueur ne pourrait plus rien récolter. On reprend l'objet au repos.
			local humanoid = humanoidOf()
			if equipped or not humanoid or humanoid.Health <= 0 then
				emptySince = now
			elseif now - emptySince > EMPTY_HANDS_DELAY then
				emptySince = now
				hold(if tools.Weapon then "Weapon" elseif tools.Pickaxe then "Pickaxe" else "Hands")
			end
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
