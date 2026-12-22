--!strict
-- Paroles des habitants dans l'interface :
--   talk   : dialogue plein écran en bas (portrait, machine à écrire), on touche pour continuer. Attend la fin.
--   bubble : petite réplique en haut de l'écran, qui ne bloque rien et disparaît toute seule.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Villagers = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Villagers"))
local UiIcons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UiIcons"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local LETTER_TIME = 0.018

local DialogController = {}

local bubbleToken = 0
local bubbleFrame: Frame? = nil

-- Portrait : la tête de l'habitant, copiée dans une petite vue 3D (son icône de quête s'il n'est pas chargé)
local function portrait(parent: Instance, speaker: string, size: UDim2, position: UDim2)
	local frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Orange,
		Size = size,
		Position = position,
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = parent,
	}, { C.corner(22), C.stroke(4) })
	local folder = workspace:FindFirstChild("Villagers")
	local actor = folder and folder:FindFirstChild(speaker)
	local head = actor and actor:FindFirstChild("Head")
	if not actor or not head then
		C.icon(frame, UiIcons.Quest, speaker)
		return
	end
	local view: ViewportFrame = C.new("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(190, 180, 200),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-0.4, -0.6, -1),
		Parent = frame,
	}, { C.corner(22) })
	local copy = (actor :: Model):Clone()
	for _, item in copy:GetDescendants() do
		if item:IsA("BillboardGui") or item:IsA("AnimationController") then
			item:Destroy()
		end
	end
	copy.Parent = view
	local face = (copy:FindFirstChild("Head") :: BasePart).CFrame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.CFrame = CFrame.lookAt(face * Vector3.new(0.6, 0.2, -5.4), face * Vector3.new(0, -0.35, 0))
	camera.Parent = view
	view.CurrentCamera = camera
end

local function nameOf(speaker: string): string
	local villager = Villagers.ById[speaker]
	return if villager then villager.name else speaker
end

-- Dialogue bloquant : rend la main quand le joueur a lu toutes les répliques
function DialogController.talk(speaker: string, lines: { string })
	if #lines == 0 then
		return
	end
	UIController.close()
	UIController.setBusy("Dialog", true)
	local root: TextButton = C.new("TextButton", {
		Name = "Dialog",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Overlay,
		BackgroundTransparency = 0.6,
		Position = UDim2.fromOffset(0, -100),
		Size = UDim2.new(1, 0, 1, 100),
		Parent = UIController.layers().popups,
	})
	local panel = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Window,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -28),
		Size = UDim2.fromOffset(940, 196),
		Parent = root,
	}, { C.corner(28), C.stroke(5, Theme.Colors.Orange) })
	local scale: UIScale = C.new("UIScale", { Scale = 0.8, Parent = panel })
	TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	portrait(panel, speaker, UDim2.fromOffset(150, 150), UDim2.new(0, 22, 0.5, 0))
	C.title(string.upper(nameOf(speaker)), 28, Theme.Colors.Yellow, {
		Size = UDim2.new(1, -220, 0, 32),
		Position = UDim2.fromOffset(194, 18),
		Parent = panel,
	})
	local text = C.label({
		Text = "",
		TextSize = 26,
		LineHeight = 1.12,
		TextWrapped = true,
		RichText = false,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -224, 1, -90),
		Position = UDim2.fromOffset(194, 56),
		Parent = panel,
	})
	local nextLabel = C.title("TAP TO CONTINUE ▶", 18, Theme.Colors.TextDim, {
		Size = UDim2.new(1, -24, 0, 22),
		Position = UDim2.new(0, 0, 1, -34),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = panel,
	})

	local pressed = false
	root.Activated:Connect(function()
		pressed = true
	end)
	for index, line in lines do
		text.Text = line
		text.MaxVisibleGraphemes = 0
		nextLabel.Visible = false
		pressed = false
		SoundController.play("Collect")
		local started = os.clock()
		while text.MaxVisibleGraphemes < #line and not pressed do
			text.MaxVisibleGraphemes = math.min(#line, math.ceil((os.clock() - started) / LETTER_TIME))
			task.wait()
		end
		text.MaxVisibleGraphemes = -1
		nextLabel.Text = if index == #lines then "TAP TO CLOSE ✓" else "TAP TO CONTINUE ▶"
		nextLabel.Visible = true
		pressed = false
		while not pressed do
			task.wait()
		end
	end
	root:Destroy()
	UIController.setBusy("Dialog", false)
end

-- Une fenêtre qui s'ouvre chasse la réplique en cours
function DialogController:Start()
	UIController.onWindowChanged(function(name: string?)
		if name and bubbleFrame then
			bubbleToken += 1
			bubbleFrame:Destroy()
			bubbleFrame = nil
		end
	end)
end

-- Réplique qui ne bloque pas le jeu ; une nouvelle remplace l'ancienne
function DialogController.bubble(speaker: string, lines: { string })
	bubbleToken += 1
	local token = bubbleToken
	if bubbleFrame then
		bubbleFrame:Destroy()
		bubbleFrame = nil
	end
	task.spawn(function()
		for _, line in lines do
			local frame: Frame = C.new("Frame", {
				Name = "Bubble",
				BackgroundColor3 = Theme.Colors.Section,
				BackgroundTransparency = 0.04,
				AnchorPoint = Vector2.new(0.5, 0),
				-- fenêtre ouverte : tout en haut, pour ne cacher que son titre
				Position = UDim2.new(0.5, 0, 0, if UIController.anyOpen() then -40 else 92),
				Size = UDim2.fromOffset(620, 104),
				Parent = UIController.layers().notifications,
			}, { C.corner(22), C.stroke(4, Theme.Colors.Orange) })
			bubbleFrame = frame
			portrait(frame, speaker, UDim2.fromOffset(80, 80), UDim2.new(0, 12, 0.5, 0))
			C.label({
				Text = line,
				TextSize = 21,
				RichText = false,
				TextWrapped = true,
				Size = UDim2.new(1, -124, 1, -16),
				Position = UDim2.fromOffset(108, 8),
				Parent = frame,
			})
			local scale: UIScale = C.new("UIScale", { Scale = 0.7, Parent = frame })
			TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			task.wait(2.6 + #line * 0.045)
			if bubbleToken ~= token then
				return
			end
			frame:Destroy()
			bubbleFrame = nil
		end
	end)
end

return DialogController
