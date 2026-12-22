--!strict
-- Habitants du village (Config/Villagers), entièrement côté client : corps R15 sans Humanoid, animations
-- Roblox (repos, marche), déplacement par CFrame. Rien n'est répliqué, le serveur ne garde que leur place.
--   fixes       : à la place posée sur la map (tag NpcSpot), se tournent vers le joueur qui approche
--   promeneurs  : suivent leur route en boucle, avec des pauses
--   forgeron    : martèle l'enclume
-- Parler (ProximityPrompt « TalkPrompt ») : le serveur répond une phrase ou une rumeur (remote Talk).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Villagers = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Villagers"))
local DayCycle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DayCycle"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local SwingAnimator = require(script.Parent.Parent:WaitForChild("SwingAnimator"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local IDLE_ANIMATION = "rbxassetid://507766388"
local WALK_ANIMATION = "rbxassetid://913402848"
local WAVE_ANIMATION = "rbxassetid://507770239"
local BASE_SCALE = 1.2 -- un peu plus grands que les joueurs, à l'échelle des bâtiments
local WALK_SPEED = 7
local TURN_SPEED = 6 -- vitesse à laquelle un habitant se tourne
local NOTICE_DISTANCE = 14 -- il remarque le joueur
local ACTIVE_DISTANCE = 230 -- au-delà, ni animation ni déplacement visible
local HAMMER_PERIOD = 1.15
local NAME_DISTANCE = 38

type Actor = {
	def: Villagers.Villager,
	model: Model,
	root: BasePart,
	hip: number, -- hauteur du centre du corps au-dessus du sol
	idle: AnimationTrack,
	walk: AnimationTrack,
	wave: AnimationTrack,
	home: CFrame?, -- habitant fixe
	yaw: number,
	step: number, -- promeneur : étape en cours
	position: Vector3,
	pauseUntil: number,
	nextLine: number,
	nextHammer: number,
	visible: boolean,
	bubble: BillboardGui?,
}

local VillagerController = {}

local actors: { Actor } = {}
local worldModels: Folder
local folder: Folder
local talkRemote: RemoteFunction

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

-- ===== Construction =====

local SHIRT = { UpperTorso = true }
local SLEEVES = { LeftUpperArm = true, RightUpperArm = true }
local PANTS =
	{ LowerTorso = true, LeftUpperLeg = true, RightUpperLeg = true, LeftLowerLeg = true, RightLowerLeg = true }
local SHOES = { LeftFoot = true, RightFoot = true }

local function wear(model: Model, name: string, limb: string, offset: CFrame, length: number?)
	local source = worldModels:FindFirstChild(name)
	local target = model:FindFirstChild(limb)
	if not source or not source:IsA("Model") or not target or not target:IsA("BasePart") then
		return
	end
	local accessory = source:Clone()
	if length then
		local size = accessory:GetExtentsSize()
		accessory:ScaleTo(accessory:GetScale() * length / math.max(size.X, size.Y, size.Z))
	end
	accessory:PivotTo(target.CFrame * offset)
	for _, piece in accessory:GetDescendants() do
		if piece:IsA("BasePart") then
			piece.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = target
			weld.Part1 = piece
			weld.Parent = piece
		elseif piece:IsA("Light") then
			piece:Destroy()
		end
	end
	accessory.Parent = model
end

local function face(head: BasePart, look: Villagers.Look)
	if look.head[1] == "Acc_Capuche" then
		return -- visage caché
	end
	local decal = Instance.new("Decal")
	decal.Name = "Face"
	decal.Texture = "rbxasset://textures/face.png"
	decal.Face = Enum.NormalId.Front
	decal.Parent = head
end

local function build(def: Villagers.Villager): Actor?
	local rig = worldModels:FindFirstChild("VillagerRig")
	if not rig or not rig:IsA("Model") then
		return nil
	end
	local model = rig:Clone()
	model.Name = def.id
	local look = def.look
	for _, limb in model:GetChildren() do
		if limb:IsA("BasePart") then
			limb.Color = if SHIRT[limb.Name]
				then look.shirt
				elseif SLEEVES[limb.Name] then look.sleeves or look.shirt
				elseif PANTS[limb.Name] then look.pants
				elseif SHOES[limb.Name] then look.shoes
				else look.skin
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model.PrimaryPart = root
	local head = model:FindFirstChild("Head") :: BasePart
	face(head, look)
	for _, name in look.head do
		wear(model, name, "Head", CFrame.new())
	end
	for _, name in look.torso or {} do
		wear(model, name, "UpperTorso", CFrame.new())
	end
	if look.hand then
		local basket = look.hand == "Acc_Panier"
		wear(
			model,
			look.hand,
			"RightHand",
			if basket then CFrame.new(0, -0.75, 0) else CFrame.new(0, -0.15, 0) * CFrame.Angles(-math.pi / 2, 0, 0),
			if basket then nil elseif look.hand == "LanceEnFer" then 6 else 3.4
		)
	end
	model:ScaleTo(BASE_SCALE * (look.scale or 1))
	model.Parent = folder

	local animator = (model:FindFirstChildOfClass("AnimationController") :: AnimationController):FindFirstChildOfClass(
		"Animator"
	) :: Animator
	local function track(id: string, looped: boolean, priority: Enum.AnimationPriority): AnimationTrack
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local loaded = animator:LoadAnimation(animation)
		loaded.Looped = looped
		loaded.Priority = priority
		return loaded
	end

	-- Nom au-dessus de la tête
	local plate: BillboardGui = C.new("BillboardGui", {
		Name = "NamePlate",
		Size = UDim2.fromOffset(200, 46),
		StudsOffsetWorldSpace = Vector3.new(0, if look.head[1] == "Acc_Capuche" then 2.4 else 2, 0),
		MaxDistance = NAME_DISTANCE,
		LightInfluence = 0,
		Adornee = head,
		Parent = model,
	})
	C.title(def.name, 20, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = plate,
	})
	C.label({
		Text = def.title,
		TextSize = 15,
		TextColor3 = if def.rumors then Theme.Colors.Purple else Theme.Colors.Yellow,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(0, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = plate,
	})

	return {
		def = def,
		model = model,
		root = root,
		hip = 0,
		idle = track(IDLE_ANIMATION, true, Enum.AnimationPriority.Idle),
		walk = track(WALK_ANIMATION, true, Enum.AnimationPriority.Movement),
		wave = track(WAVE_ANIMATION, false, Enum.AnimationPriority.Action),
		home = nil,
		yaw = 0,
		step = 1,
		position = Vector3.zero,
		pauseUntil = 0,
		nextLine = 0,
		nextHammer = 0,
		visible = true,
		bubble = nil,
	}
end

-- Hauteur du centre du corps : distance entre le bas des pieds et la racine
local function measure(actor: Actor)
	local foot = actor.model:FindFirstChild("LeftFoot") :: BasePart
	actor.hip = actor.root.Position.Y - (foot.Position.Y - foot.Size.Y / 2)
end

-- ===== Bulles de dialogue =====

local function say(actor: Actor, text: string, seconds: number, color: Color3?)
	local old = actor.bubble
	if old then
		old:Destroy()
	end
	local head = actor.model:FindFirstChild("Head") :: BasePart
	local lines = math.ceil(#text / 26)
	local bubble: BillboardGui = C.new("BillboardGui", {
		Name = "Bubble",
		Size = UDim2.fromOffset(300, 34 + lines * 24),
		StudsOffsetWorldSpace = Vector3.new(0, 3.6 + lines * 0.45, 0),
		MaxDistance = 60,
		AlwaysOnTop = true,
		LightInfluence = 0,
		Adornee = head,
		Parent = actor.model,
	})
	local frame = C.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 250, 238),
		Size = UDim2.fromScale(1, 1),
		Parent = bubble,
	}, { C.corner(16), C.stroke(4, color or Theme.Colors.Outline), C.padding(8, 14, 8, 14) })
	local label = C.label({
		Text = text,
		TextSize = 20,
		TextColor3 = Theme.Colors.Outline,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	actor.bubble = bubble
	local scale: UIScale = C.new("UIScale", { Scale = 0.5, Parent = frame })
	TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	-- machine à écrire
	label.MaxVisibleGraphemes = 0
	TweenService:Create(label, TweenInfo.new(math.min(1.6, #text * 0.022), Enum.EasingStyle.Linear), {
		MaxVisibleGraphemes = #text,
	}):Play()
	task.delay(seconds, function()
		bubble:Destroy()
		if actor.bubble == bubble then
			actor.bubble = nil
		end
	end)
end

local function talk(npcId: string)
	local actor: Actor? = nil
	for _, candidate in actors do
		if candidate.def.id == npcId then
			actor = candidate
		end
	end
	if not actor or not actor.visible then
		return
	end
	local result = talkRemote:InvokeServer(npcId)
	if not result then
		return
	end
	actor.nextLine = os.clock() + 20
	actor.wave:Play(0.15)
	SoundController.play("Collect")
	if result.rumor then
		say(actor, `"{result.text}"`, 9, Theme.Colors.Purple)
		if result.new then
			SoundController.play("LuckyHit")
			UIController.toast("New rumor! It's written in your Recipe Book (Secret tab).", Theme.Colors.Purple)
		end
	else
		say(actor, result.text, 6)
	end
end

-- ===== Vie =====

local function groundY(position: Vector3): number
	local hit = workspace:Raycast(position + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), groundParams)
	return if hit then hit.Position.Y else position.Y
end

local function playWalk(actor: Actor, walking: boolean)
	if walking and not actor.walk.IsPlaying then
		actor.walk:Play(0.25, 1, 0.75)
	elseif not walking and actor.walk.IsPlaying then
		actor.walk:Stop(0.25)
	end
end

local function turnToward(actor: Actor, target: number, dt: number)
	local delta = (target - actor.yaw + math.pi) % (2 * math.pi) - math.pi
	actor.yaw += delta * math.min(1, TURN_SPEED * dt)
end

local function yawOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

local function setVisible(actor: Actor, visible: boolean)
	if actor.visible == visible then
		return
	end
	actor.visible = visible
	actor.model.Parent = if visible then folder else nil
	if visible then
		actor.idle:Play(0)
	end
end

local function hammer(actor: Actor, now: number, distance: number)
	if now < actor.nextHammer then
		return
	end
	actor.nextHammer = now + HAMMER_PERIOD * (0.92 + math.random() * 0.16)
	SwingAnimator.play(actor.model, "Pickaxe")
	task.delay(SwingAnimator.impactTime("Pickaxe"), function()
		if distance > 70 then
			return
		end
		local point = (actor.root.CFrame * CFrame.new(0, 0.3, -3)).Position
		SoundController.play("HitOre", point, 0.12)
		local attachment = Instance.new("Attachment")
		attachment.WorldPosition = point
		attachment.Parent = workspace.Terrain
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 220, 130), Color3.fromRGB(255, 120, 40))
		emitter.LightEmission = 1
		emitter.Lifetime = NumberRange.new(0.2, 0.45)
		emitter.Speed = NumberRange.new(8, 16)
		emitter.SpreadAngle = Vector2.new(70, 70)
		emitter.Acceleration = Vector3.new(0, -40, 0)
		emitter.Size = NumberSequence.new(0.22, 0)
		emitter.Parent = attachment
		emitter:Emit(9)
		task.delay(0.8, function()
			attachment:Destroy()
		end)
	end)
end

local function update(actor: Actor, dt: number, now: number, night: boolean, listener: Vector3, camera: Vector3)
	local def = actor.def
	local present = not (def.nightOnly and not night) and not (def.dayOnly and night)
	local distance = (actor.position - camera).Magnitude
	setVisible(actor, present and distance < ACTIVE_DISTANCE)
	if not present then
		return
	end

	local toPlayer = listener - actor.position
	local flat = Vector3.new(toPlayer.X, 0, toPlayer.Z)
	local noticed = toPlayer.Magnitude < NOTICE_DISTANCE and flat.Magnitude > 0.5
	local walking = false
	local route = def.route

	if route then
		if not noticed and now > actor.pauseUntil then
			local target = route[actor.step]
			local offset = Vector3.new(target.X - actor.position.X, 0, target.Z - actor.position.Z)
			if offset.Magnitude < 1.5 then
				actor.step = actor.step % #route + 1
				if math.random() < 0.45 then
					actor.pauseUntil = now + 2 + math.random() * 5
				end
			else
				walking = true
				local move = offset.Unit * math.min(offset.Magnitude, WALK_SPEED * dt)
				actor.position += move
				turnToward(actor, yawOf(offset), dt)
			end
		end
	elseif actor.home and not noticed then
		local _, homeYaw = (actor.home :: CFrame):ToEulerAnglesYXZ()
		turnToward(actor, homeYaw, dt)
	end

	if not actor.visible then
		return
	end
	if noticed and def.activity ~= "Smith" then
		turnToward(actor, yawOf(flat), dt)
	end
	if route then
		actor.position = Vector3.new(actor.position.X, groundY(actor.position), actor.position.Z)
	end
	playWalk(actor, walking)
	if
		walking
		or noticed
		or (actor.root.CFrame.Position - actor.position).Magnitude > actor.hip + 0.2
		or actor.home
	then
		actor.root.CFrame = CFrame.new(actor.position + Vector3.new(0, actor.hip, 0)) * CFrame.Angles(0, actor.yaw, 0)
	end

	if def.activity == "Smith" and not actor.bubble then
		hammer(actor, now, distance)
	end
	-- Petite phrase quand on passe à côté
	if noticed and now > actor.nextLine and not actor.bubble then
		actor.nextLine = now + 35 + math.random() * 30
		if not def.rumors then
			say(actor, def.lines[math.random(1, #def.lines)], 5)
		end
		if def.activity ~= "Smith" then
			actor.wave:Play(0.15)
		end
	end
end

-- ===== Démarrage =====

local function start(def: Villagers.Villager, home: CFrame?)
	for _, actor in actors do
		if actor.def == def then
			return
		end
	end
	local actor = build(def)
	if not actor then
		return
	end
	measure(actor)
	if home then
		actor.home = home
		actor.position = home.Position - Vector3.new(0, 0.5, 0) -- la place est une dalle de 1 stud posée au sol
		local _, yaw = home:ToEulerAnglesYXZ()
		actor.yaw = yaw
	elseif def.route then
		actor.step = math.random(1, #def.route)
		actor.position = def.route[actor.step] + Vector3.new(0, 2, 0)
	end
	actor.root.CFrame = CFrame.new(actor.position + Vector3.new(0, actor.hip, 0)) * CFrame.Angles(0, actor.yaw, 0)
	actor.idle:Play(0)
	actor.idle.TimePosition = math.random() * 2
	table.insert(actors, actor)
end

function VillagerController:Start()
	talkRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Talk") :: RemoteFunction
	local models = ReplicatedStorage:WaitForChild("WorldModels", 20)
	if not models or not models:IsA("Folder") then
		warn("[Villagers] ReplicatedStorage.WorldModels absent (MapBuilder)")
		return
	end
	worldModels = models
	folder = Instance.new("Folder")
	folder.Name = "Villagers"
	folder.Parent = workspace

	local function onSpot(spot: Instance)
		local def = Villagers.ById[tostring(spot:GetAttribute("NpcId"))]
		if def and spot:IsA("BasePart") then
			start(def, spot.CFrame)
		end
	end
	CollectionService:GetInstanceAddedSignal("NpcSpot"):Connect(onSpot)
	for _, spot in CollectionService:GetTagged("NpcSpot") do
		onSpot(spot)
	end
	for _, def in Villagers.List do
		if def.route then
			start(def, nil)
			task.wait()
		end
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "TalkPrompt" and prompt.Parent then
			talk(tostring(prompt.Parent:GetAttribute("NpcId")))
		end
	end)
	-- L'habitant de la nuit n'a pas de prompt le jour
	task.spawn(function()
		while true do
			local night = DayCycle.isNight(DayCycle.now())
			for _, spot in CollectionService:GetTagged("NpcSpot") do
				local def = Villagers.ById[tostring(spot:GetAttribute("NpcId"))]
				local prompt = spot:FindFirstChild("TalkPrompt")
				if def and def.nightOnly and prompt and prompt:IsA("ProximityPrompt") then
					prompt.Enabled = night
				end
			end
			task.wait(2)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local night = DayCycle.isNight(DayCycle.now())
		local camera = workspace.CurrentCamera.CFrame.Position
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local listener = if root and root:IsA("BasePart") then root.Position else camera
		for _, actor in actors do
			update(actor, dt, now, night, listener, camera)
		end
	end)
end

return VillagerController
