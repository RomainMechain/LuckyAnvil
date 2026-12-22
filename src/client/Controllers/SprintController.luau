--!strict
-- Sprint illimité : Maj maintenue (clavier), clic du stick gauche (manette) ou bouton à l'écran (tactile).
-- Au clavier on maintient ; à la manette et au doigt, un appui allume, un second éteint.
-- La vitesse est réglée par le client (Humanoid.WalkSpeed) : elle ne donne rien de valeur, et le serveur
-- vérifie de toute façon la distance à chaque action (récolte, établi, vente, discussion).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Movement = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Movement"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local CameraFeel = require(script.Parent.Parent:WaitForChild("CameraFeel"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local player = Players.LocalPlayer
local SprintController = {}

local held = false -- Maj maintenue
local toggled = false -- manette ou bouton tactile
local button: Frame
local face: TextButton
local dust: ParticleEmitter? = nil

local function wantsSprint(): boolean
	return held or toggled
end

function SprintController.isSprinting(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return wantsSprint() and humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
end

local function refreshButton()
	button.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	C.setButtonColor(button, if toggled then Theme.Colors.Green else Theme.Colors.Blue)
end

-- Poussière aux pieds pendant la course
local function addDust(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, -2.7, 0.4)
	attachment.Parent = root
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(214, 200, 178))
	emitter.Transparency = NumberSequence.new(0.55, 1)
	emitter.Size = NumberSequence.new(0.5, 1.8)
	emitter.Lifetime = NumberRange.new(0.35, 0.6)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Rate = 16
	emitter.Parent = attachment
	dust = emitter
end

local function setupInput()
	local context = Instance.new("InputContext")
	context.Name = "Movement"
	local hold = Instance.new("InputAction")
	hold.Name = "SprintHold"
	hold.Type = Enum.InputActionType.Bool
	hold.Parent = context
	local shift = Instance.new("InputBinding")
	shift.KeyCode = Enum.KeyCode.LeftShift
	shift.Parent = hold

	local toggle = Instance.new("InputAction")
	toggle.Name = "SprintToggle"
	toggle.Type = Enum.InputActionType.Bool
	toggle.Parent = context
	local stick = Instance.new("InputBinding")
	stick.KeyCode = Enum.KeyCode.ButtonL3
	stick.Parent = toggle
	local touch = Instance.new("InputBinding")
	touch.UIButton = face
	touch.Parent = toggle
	context.Parent = player:WaitForChild("PlayerGui")

	hold.StateChanged:Connect(function(state: any)
		held = state == true
	end)
	toggle.Pressed:Connect(function()
		toggled = not toggled
		refreshButton()
	end)
end

function SprintController:Init()
	button, face = C.button({
		color = Theme.Colors.Blue,
		size = UDim2.fromOffset(96, 96),
		position = UDim2.new(1, -250, 1, -40), -- à gauche du bouton de saut de Roblox
		anchor = Vector2.new(0.5, 1),
		radius = 48,
		depth = 7,
		parent = UIController.layers().hud,
	})
	button.Name = "Sprint"
	C.label({
		Text = "👟",
		TextSize = 38,
		Size = UDim2.fromScale(1, 0.64),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
	C.title("SPRINT", 18, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 0.3),
		Position = UDim2.fromScale(0, 0.6),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
end

function SprintController:Start()
	setupInput()
	refreshButton()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshButton)
	player.CharacterAdded:Connect(addDust)
	if player.Character then
		task.spawn(addDust, player.Character)
	end

	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local speed = if wantsSprint() then Movement.SprintSpeed else Movement.WalkSpeed
		if humanoid.WalkSpeed ~= speed then
			humanoid.WalkSpeed = speed
		end
		local running = SprintController.isSprinting()
		CameraFeel.setSprint(if running then Movement.SprintFov else 0)
		local emitter = dust
		if emitter then
			emitter.Enabled = running and humanoid.FloorMaterial ~= Enum.Material.Air
		end
	end)
end

return SprintController
