--!strict
-- Boutons de confort à droite du HUD : cloche de rappel (retour au village) et réglages (volumes, caméra, scène
-- de forge). Les réglages s'appliquent tout de suite ici, et le serveur les garde dans le profil.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Rules = require(Config:WaitForChild("Economy")).Recall
local Settings = require(Config:WaitForChild("Settings"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local CameraFeel = require(script.Parent.Parent:WaitForChild("CameraFeel"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local WINDOW = "Settings"
local STEP = 0.25 -- cran de volume
local SAVE_DELAY = 1 -- on envoie une fois que le joueur a fini de régler

local ToolsController = {}

local settings: Settings.Settings = table.clone(Settings.Default) :: any
local loaded = false
local saveToken = 0
local rowsHolder: Frame

local recallButton: Frame
local recallLabel: TextLabel
local recallReadyAt = 0
local casting = false

-- ===== Réglages =====

local function apply()
	SoundController.Sfx.Volume = settings.sfx
	SoundController.Ambience.Volume = settings.ambience
	CameraFeel.enabled = settings.shake
end

local function save()
	apply()
	-- la vue du profil sert aux autres controllers (scène de forge) : mise à jour sans attendre le serveur
	local state = ClientState.current
	if state then
		state.settings = table.clone(settings)
	end
	saveToken += 1
	local token = saveToken
	task.delay(SAVE_DELAY, function()
		if token == saveToken then
			local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SaveSettings") :: RemoteEvent
			remote:FireServer(settings)
		end
	end)
end

local refreshSettings: () -> ()

local function row(order: number, title: string, detail: string): Frame
	local frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.new(1, 0, 0, 78),
		LayoutOrder = order,
		Parent = rowsHolder,
	}, { C.corner(18) })
	C.title(title, 24, Theme.Colors.Text, {
		Size = UDim2.new(1, -280, 0, 30),
		Position = UDim2.fromOffset(20, 12),
		Parent = frame,
	})
	C.label({
		Text = detail,
		TextSize = 17,
		TextColor3 = Theme.Colors.TextDim,
		Size = UDim2.new(1, -280, 0, 22),
		Position = UDim2.fromOffset(20, 44),
		Parent = frame,
	})
	return frame
end

local function volumeRow(order: number, title: string, detail: string, key: string)
	local values = settings :: any
	local frame = row(order, title, detail)
	for i, change in { -STEP, STEP } do
		C.button({
			text = if change < 0 then "-" else "+",
			color = Theme.Colors.Blue,
			size = UDim2.fromOffset(56, 54),
			position = UDim2.new(1, if i == 1 then -244 else -76, 0.5, 0),
			anchor = Vector2.new(0, 0.5),
			textSize = 32,
			onClick = function()
				values[key] = math.clamp(values[key] + change, 0, 1)
				save()
				SoundController.play("Collect")
				refreshSettings()
			end,
			parent = frame,
		})
	end
	C.title(`{math.floor(values[key] * 100 + 0.5)}%`, 26, Theme.Colors.Yellow, {
		Size = UDim2.new(0, 108, 1, 0),
		Position = UDim2.new(1, -186, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
end

local function toggleRow(order: number, title: string, detail: string, key: string)
	local values = settings :: any
	local frame = row(order, title, detail)
	C.button({
		text = if values[key] then "ON" else "OFF",
		color = if values[key] then Theme.Colors.Green else Theme.Colors.Tile,
		size = UDim2.fromOffset(120, 54),
		position = UDim2.new(1, -20, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		onClick = function()
			values[key] = not values[key]
			save()
			refreshSettings()
		end,
		parent = frame,
	})
end

refreshSettings = function()
	for _, child in rowsHolder:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	volumeRow(1, "SOUND EFFECTS", "Hits, forge, rewards", "sfx")
	volumeRow(2, "AMBIENCE", "Wind, birds, river, mine", "ambience")
	toggleRow(3, "CAMERA SHAKE", "Shakes and zooms on impact", "shake")
	toggleRow(4, "FORGE SCENE", "Off: see the result right away", "forgeScene")
end

-- ===== Rappel au village =====

local function recall()
	if casting then
		return
	end
	local left = recallReadyAt - os.clock()
	if left > 0 then
		UIController.toast(`The bell is resting ({math.ceil(left)}s)`, Theme.Colors.Orange)
		return
	end
	casting = true
	UIController.close()
	SoundController.play("Bell")
	local holder = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Section,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.fromOffset(420, 74),
		Parent = UIController.layers().hud,
	}, { C.corner(20), C.stroke(4, Theme.Colors.Yellow) })
	C.title("BACK TO THE VILLAGE...", 22, Theme.Colors.Yellow, {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.fromOffset(0, 8),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = holder,
	})
	local _, fill = C.progress(Theme.Colors.Yellow, {
		Size = UDim2.new(1, -40, 0, 14),
		Position = UDim2.fromOffset(20, 46),
		Parent = holder,
	})
	local started = os.clock()
	local connection = RunService.RenderStepped:Connect(function()
		C.setProgress(fill, (os.clock() - started) / Rules.CastSeconds)
	end)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Recall") :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer()
	end)
	connection:Disconnect()
	holder:Destroy()
	casting = false
	if ok and typeof(result) == "table" then
		if result.cooldown then
			recallReadyAt = os.clock() + result.cooldown
		end
		if not result.ok and result.message then
			UIController.toast(result.message, Theme.Colors.Orange)
		end
	end
end

-- ===== Construction =====

-- Bouton carré de la rangée de droite ; `slot` = 0 pour le plus à droite. Utilisé aussi par DailyRewardController.
-- line : rangée (0 sous l'objectif, 1 en dessous)
function ToolsController.rowButton(
	slot: number,
	icon: string,
	color: Color3,
	onClick: () -> (),
	line: number?
): (Frame, TextLabel)
	local container, face = C.button({
		color = color,
		size = UDim2.fromOffset(102, 84),
		position = UDim2.new(1, -16 - slot * 114, 0, 158 + (line or 0) * 96),
		anchor = Vector2.new(1, 0),
		radius = 18,
		depth = 7,
		onClick = onClick,
		parent = UIController.layers().hud,
	})
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(62, 62),
		Position = UDim2.new(0.5, 0, 0, -4),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = face,
	})
	C.icon(holder, icon, "")
	local label = C.title("", 18, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 1, -25),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
	return container, label
end

function ToolsController:Init()
	recallButton, recallLabel = ToolsController.rowButton(1, UiIcons.Bell, Theme.Colors.Tile, recall)
	recallLabel.Text = "VILLAGE"
	local _, gearLabel = ToolsController.rowButton(0, UiIcons.Gear, Theme.Colors.Tile, function()
		UIController.toggle(WINDOW)
	end)
	gearLabel.Text = "OPTIONS"

	local window = C.window({
		title = "OPTIONS",
		color = Theme.Colors.Blue,
		size = Vector2.new(760, 480),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	rowsHolder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 12),
		Parent = window.body,
	}, { C.list(Enum.FillDirection.Vertical, 12) })
	UIController.registerWindow(WINDOW, window.frame, refreshSettings)
end

function ToolsController:Start()
	ClientState.onChanged(function(state)
		-- le profil fait foi à la connexion ; ensuite c'est le joueur qui règle
		if not loaded then
			loaded = true
			settings = table.clone(state.settings)
			apply()
		end
	end)
	while true do
		task.wait(0.5)
		local left = recallReadyAt - os.clock()
		recallLabel.Text = if left > 0 then `{math.ceil(left)}s` else "VILLAGE"
		C.setButtonColor(recallButton, if left > 0 then Theme.Colors.TileLocked else Theme.Colors.Tile)
	end
end

return ToolsController
