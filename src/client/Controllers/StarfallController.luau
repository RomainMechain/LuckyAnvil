--!strict
-- Nuits d'étoiles filantes : carte d'annonce, badge avec le temps restant, et étoiles qui traversent le ciel.
-- Purement visuel : les dates viennent de DayCycle (les mêmes pour tous), les chances sont tirées par le serveur.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local UiIcons = require(Config:WaitForChild("UiIcons"))
local World = require(Config:WaitForChild("World"))
local DayCycle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DayCycle"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local PopupController = require(script.Parent:WaitForChild("PopupController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local UNDERGROUND_Y = -60
local GAP = { 0.35, 1.1 } -- secondes entre deux étoiles

local StarfallController = {}

local badge: Frame
local label: TextLabel

-- Une étoile : un point lumineux qui file dans le ciel devant la caméra, avec sa traînée
local function shootStar()
	local camera = workspace.CurrentCamera.CFrame
	if camera.Position.Y < UNDERGROUND_Y then
		return
	end
	local flat = Vector3.new(camera.LookVector.X, 0, camera.LookVector.Z)
	local forward = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
	local side = Vector3.new(-forward.Z, 0, forward.X)
	local from = camera.Position
		+ forward * math.random(320, 560)
		+ side * math.random(-380, 380)
		+ Vector3.new(0, math.random(170, 300), 0)
	local star = Instance.new("Part")
	star.Shape = Enum.PartType.Ball
	star.Size = Vector3.one * 2.4
	star.Material = Enum.Material.Neon
	star.Color = Color3.fromRGB(255, 244, 210)
	star.Anchored = true
	star.CanCollide = false
	star.CanQuery = false
	star.CanTouch = false
	star.CastShadow = false
	star.Position = from
	local top: Attachment = C.new("Attachment", { Position = Vector3.new(0, 1.1, 0), Parent = star })
	local bottom: Attachment = C.new("Attachment", { Position = Vector3.new(0, -1.1, 0), Parent = star })
	C.new("Trail", {
		Attachment0 = top,
		Attachment1 = bottom,
		Color = ColorSequence.new(Color3.fromRGB(255, 250, 230), Theme.Colors.Pure),
		Transparency = NumberSequence.new(0.1, 1),
		WidthScale = NumberSequence.new(1, 0),
		LightEmission = 1,
		LightInfluence = 0,
		FaceCamera = true,
		Lifetime = 0.55,
		Parent = star,
	})
	star.Parent = workspace
	local direction = if math.random() < 0.5 then side else -side
	local duration = 0.8 + math.random() * 0.6
	TweenService:Create(star, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Position = from + direction * 230 - Vector3.new(0, 110, 0),
		Size = Vector3.one * 0.6,
	}):Play()
	Debris:AddItem(star, duration + 0.6)
end

function StarfallController:Init()
	badge = C.new("Frame", {
		Name = "Starfall",
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.fromOffset(220, 38),
		Position = UDim2.new(0.5, -115, 0, 80),
		AnchorPoint = Vector2.new(0.5, 0),
		Visible = false,
		Parent = UIController.layers().hud,
	}, { C.corner(19), C.stroke(3, Theme.Colors.Pure) })
	label = C.title("", 19, Theme.Colors.Pure, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = badge,
	})
end

function StarfallController:Start()
	local announced = false
	task.spawn(function()
		while true do
			local left = DayCycle.starfall(DayCycle.time())
			badge.Visible = left > 0
			if left > 0 then
				label.Text = `STARFALL · {ClientState.formatDuration(left)}`
				-- pas de carte quand la nuit se termine déjà
				if not announced and ClientState.current and left > 30 then
					announced = true
					PopupController.card({
						title = "STARFALL NIGHT!",
						subtitle = `Falling stars wake the rocks: Pure veins are ×{World.StarfallPureMult} until dawn!`,
						color = Theme.Colors.Pure,
						icon = UiIcons.Clover,
						chips = { { text = `PURE VEINS ×{World.StarfallPureMult}`, color = Theme.Colors.Pure } },
						sound = "Reveal",
					})
				end
			else
				announced = false
			end
			task.wait(1)
		end
	end)
	while true do
		if badge.Visible then
			shootStar()
		end
		task.wait(GAP[1] + math.random() * (GAP[2] - GAP[1]))
	end
end

return StarfallController
