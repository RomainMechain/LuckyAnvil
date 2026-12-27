--!strict
-- Les Profondeurs, côté joueur : fenêtre du puits (choix de la lanterne), affichage pendant la descente (étage, huile,
-- sacoche), fondus entre les salles et bilan de fin. Le serveur (DepthsService) décide de tout : ce contrôleur lit
-- les attributs DepthsFloor, DepthsOil et DepthsMaxOil du joueur, et les messages du remote DepthsEvent.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Depths = require(Config:WaitForChild("Depths"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local DepthsRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DepthsRules"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Cards = require(UI:WaitForChild("Cards"))
local Flair = require(UI:WaitForChild("Flair"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local DepthsFx = require(script.Parent.Parent:WaitForChild("DepthsFx"))
local CameraFeel = require(script.Parent.Parent:WaitForChild("CameraFeel"))
local RobuxStore = require(script.Parent.Parent:WaitForChild("RobuxStore"))
local AmbienceController = require(script.Parent:WaitForChild("AmbienceController"))
local PopupController = require(script.Parent:WaitForChild("PopupController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local WINDOW = "Depths"
local BUSY = "Depths"
local FADE_OUT, FADE_IN = 0.3, 0.7
local TITLE_SECONDS = 1.6 -- laisse aussi le temps au terrain et aux lumières de se charger
local MAX_BLACK = 10 -- filet de sécurité : l'écran ne reste jamais noir plus longtemps
local SATCHEL_SLOTS = 10

-- Ambiance de chaque thème ; l'exposition baisse encore quand la lanterne faiblit
local MOODS: { [string]: AmbienceController.Mood } = {
	Caves = {
		ambient = Color3.fromRGB(70, 62, 78),
		brightness = 0.5,
		exposure = -0.45,
		tint = Color3.fromRGB(255, 246, 235),
	},
	Crystals = {
		ambient = Color3.fromRGB(62, 58, 104),
		brightness = 0.5,
		exposure = -0.4,
		tint = Color3.fromRGB(240, 238, 255),
	},
	Ruins = {
		ambient = Color3.fromRGB(58, 76, 84),
		brightness = 0.5,
		exposure = -0.55,
		tint = Color3.fromRGB(238, 255, 252),
	},
}

local player = Players.LocalPlayer
local actionRemote: RemoteFunction
local eventRemote: RemoteEvent
local relightRemote: RemoteFunction

local DepthsController = {}

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function toHex(color: Color3): string
	return color:ToHex()
end

-- ===== Fenêtre du puits =====

local lanternRow: Frame
local lanternInfo: TextLabel
local recordLabel: TextLabel
local weaponLabel: TextLabel
local goButton: Frame
local goFace: TextButton
local chosen: string? = nil -- id de pile de la lanterne choisie
local entering = false

local function lanterns(state: ClientState.State): { any }
	local list = {}
	for _, stack in state.stacks do
		if stack.baseId == Depths.LanternId then
			table.insert(list, stack)
		end
	end
	table.sort(list, function(a, b)
		return Depths.LanternOil[a.variant] < Depths.LanternOil[b.variant]
	end)
	return list
end

local function refreshWindow()
	local state = ClientState.current
	if not state then
		return
	end
	recordLabel.Text = if state.depths.best > 0
		then `YOUR RECORD: FLOOR {state.depths.best}`
		else "NO ONE KNOWS WHAT IS DOWN THERE"
	local level = state.professions.Miner.level
	local owned = lanterns(state)
	local found = false
	for _, stack in owned do
		found = found or stack.id == chosen
	end
	if not found then
		chosen = if owned[1] then owned[1].id else nil
	end

	Cards.clear(lanternRow)
	for i, stack in owned do
		local selected = stack.id == chosen
		local tile = C.tile({
			size = UDim2.fromOffset(112, 112),
			icon = stack.icon,
			name = stack.name,
			colorKey = "Intermediate",
			count = tostring(stack.qty),
			borderColor = if selected then Theme.Colors.Yellow else nil,
			layoutOrder = i,
			parent = lanternRow,
			onClick = function()
				chosen = stack.id
				SoundController.play("Collect")
				refreshWindow()
			end,
		})
		if stack.variant ~= "Normal" then
			Cards.corner(
				tile,
				string.upper(stack.variant),
				if stack.variant == "Pure" then Theme.Colors.Blue else Theme.Colors.Teal,
				Vector2.new(0, 0)
			)
		end
	end
	if #owned == 0 then
		C.tile({
			size = UDim2.fromOffset(112, 112),
			icon = UiIcons.Lantern,
			name = "Miner's Lantern",
			parent = lanternRow,
		})
	end

	local current: any = nil
	for _, stack in owned do
		current = if stack.id == chosen then stack else current
	end
	if current then
		local minutes = Depths.OilSeconds * Depths.LanternOil[current.variant] / 60
		lanternInfo.Text =
			`<font color="#ffc21f">{current.name}</font>\nBurns for {string.format("%.1f", minutes)} min at the first floor, faster below.`
	else
		lanternInfo.Text = 'No lantern left! Forge one at the anvil:\n<font color="#ffc21f">2 Copper + 2 Wood</font>'
	end

	local weapon: any = nil
	for _, item in state.items do
		if item.equipped and item.slot == "Weapon" then
			weapon = item
		end
	end
	weaponLabel.Text = if weapon
		then `Weapon: <font color="#{toHex(Theme.rarityColor(weapon.rarity))}">{weapon.name}</font> · {weapon.damage} damage`
		else 'No weapon equipped! <font color="#ff4d5e">Guardians will be very tough.</font>'

	local locked = level < Depths.RequiredMinerLevel
	C.setButtonColor(goButton, if locked or not chosen then Theme.Colors.Tile else Theme.Colors.Green)
	goFace.Text = if locked
		then `MINER LEVEL {Depths.RequiredMinerLevel} NEEDED`
		elseif not chosen then "LANTERN NEEDED"
		else "CLIMB DOWN"
end

local function climbDown()
	if entering then
		return
	end
	if not chosen then
		SoundController.play("Error")
		return
	end
	entering = true
	local ok, result = pcall(function()
		return actionRemote:InvokeServer(chosen)
	end)
	entering = false
	if ok and typeof(result) == "table" and result.ok then
		UIController.close()
	else
		SoundController.play("Error")
		if ok and typeof(result) == "table" and result.message then
			UIController.toast(result.message, Theme.Colors.Red)
		end
	end
end

local function rule(parent: Instance, order: number, icon: string, title: string, text: string, color: Color3)
	local row = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 84),
		LayoutOrder = order,
		Parent = parent,
	})
	local disc = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		Size = UDim2.fromOffset(72, 72),
		Position = UDim2.fromOffset(0, 6),
		Parent = row,
	}, { C.corner(18), C.stroke(3, color) })
	C.icon(disc, icon, title)
	C.title(title, 24, color, { Size = UDim2.new(1, -88, 0, 28), Position = UDim2.fromOffset(88, 6), Parent = row })
	C.label({
		Text = text,
		TextSize = 19,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -88, 0, 46),
		Position = UDim2.fromOffset(88, 34),
		Parent = row,
	})
end

local function buildWindow()
	local window = C.window({
		title = "THE DEPTHS",
		color = Theme.Colors.Teal,
		size = Vector2.new(1100, 560),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local left = C.section({ Size = UDim2.new(0, 540, 1, 0), Parent = window.body })
	recordLabel = C.title("", 28, Theme.Colors.Teal, {
		Size = UDim2.new(1, -40, 0, 34),
		Position = UDim2.fromOffset(20, 14),
		TextScaled = true,
		Parent = left,
	})
	local rules = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 1, -66),
		Position = UDim2.fromOffset(20, 60),
		Parent = left,
	}, { C.list(Enum.FillDirection.Vertical, 12) })
	rule(
		rules,
		1,
		UiIcons.Lantern,
		"WATCH YOUR OIL",
		"Your lantern burns down, faster on every floor.",
		Theme.Colors.Yellow
	)
	rule(
		rules,
		2,
		UiIcons.Chest,
		"CHOOSE A DOOR",
		"Mine 3 veins to open the doors. The deeper, the richer.",
		Theme.Colors.Purple
	)
	rule(
		rules,
		3,
		UiIcons.Guardian,
		"BREAK THE GUARDIANS",
		"They only fear your weapon. Leave the red zones!",
		Theme.Colors.Red
	)
	rule(
		rules,
		4,
		UiIcons.Bag,
		"CLIMB BACK IN TIME",
		"Take the rope: keep it all. Lights out: lose half of this trip's loot, never your bag.",
		Theme.Colors.Green
	)

	local right = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -564, 1, 0),
		Position = UDim2.fromOffset(564, 0),
		Parent = window.body,
	})
	C.title("YOUR LANTERN", 28, Theme.Colors.Yellow, { Size = UDim2.new(1, 0, 0, 34), Parent = right })
	lanternRow = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 120),
		Position = UDim2.fromOffset(4, 46),
		Parent = right,
	}, { C.list(Enum.FillDirection.Horizontal, 16) })
	lanternInfo = C.label({
		Text = "",
		TextSize = 22,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 84),
		Position = UDim2.fromOffset(0, 180),
		Parent = right,
	})
	weaponLabel = C.label({
		Text = "",
		TextSize = 20,
		TextWrapped = true,
		TextColor3 = Theme.Colors.TextDim,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 52),
		Position = UDim2.fromOffset(0, 270),
		Parent = right,
	})
	goButton, goFace = C.button({
		text = "CLIMB DOWN",
		color = Theme.Colors.Green,
		size = UDim2.new(1, 0, 0, 96),
		position = UDim2.new(0, 0, 1, -100),
		textSize = 36,
		depth = 9,
		onClick = climbDown,
		parent = right,
	})
	UIController.registerWindow(WINDOW, window.frame, refreshWindow)
end

-- ===== Pendant la descente =====

local panel: Frame
local floorLabel: TextLabel
local themeLabel: TextLabel
local oilFill: Frame
local oilLabel: TextLabel
local oilScale: UIScale
local goalPill: Frame
local goalLabel: TextLabel
local satchel: Frame
local satchelGrid: Frame
local satchelTitle: TextLabel
local stash: Frame -- éléments du HUD de surface, mis de côté pendant l'expédition

-- Restent visibles sous terre ; tout le reste du HUD (objectif, village, boutons) est rangé dans `stash`
local KEPT: { [string]: boolean } =
	{ Professions = true, Equipment = true, Combo = true, Sprint = true, DepthsPanel = true, DepthsSatchel = true }

local function setSurfaceHud(visible: boolean)
	local hud = UIController.layers().hud
	for _, child in if visible then stash:GetChildren() else hud:GetChildren() do
		if child:IsA("GuiObject") and (visible or not KEPT[child.Name]) then
			child.Parent = if visible then hud else stash
		end
	end
end

local function buildHud()
	local layers = UIController.layers()
	stash = C.new("Frame", {
		Name = "SurfaceHud",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = layers.root,
	})
	panel = C.new("Frame", {
		Name = "DepthsPanel",
		BackgroundColor3 = Theme.Colors.Section,
		BackgroundTransparency = 0.05,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(500, 92),
		Visible = false,
		Parent = layers.hud,
	}, { C.corner(24), C.stroke(4) })
	local medal = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -18, 0.5, 0),
		Size = UDim2.fromOffset(92, 92),
		Parent = panel,
	}, { C.corner(999), C.stroke(4, Theme.Colors.Yellow) })
	oilScale = C.new("UIScale", { Parent = medal })
	C.icon(medal, UiIcons.Lantern, "Lantern")
	floorLabel = C.title("FLOOR 1", 32, Theme.Colors.Text, {
		Size = UDim2.fromOffset(180, 36),
		Position = UDim2.fromOffset(88, 8),
		Parent = panel,
	})
	themeLabel = C.title("", 21, Theme.Colors.Yellow, {
		Size = UDim2.fromOffset(220, 30),
		Position = UDim2.new(1, -236, 0, 12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = panel,
	})
	local track, fill = C.progress(Theme.Colors.Orange, {
		Size = UDim2.new(1, -108, 0, 30),
		Position = UDim2.fromOffset(88, 48),
		Parent = panel,
	})
	oilFill = fill
	oilLabel = C.title("", 22, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = track,
	})

	-- Ce qu'il reste à faire pour ouvrir les portes
	goalPill = C.new("Frame", {
		Name = "Goal",
		BackgroundColor3 = Theme.Colors.Tile,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 24, 1, 8),
		Size = UDim2.fromOffset(450, 38),
		Visible = false,
		Parent = panel,
	}, { C.corner(19), C.stroke(3) })
	goalLabel = C.title("", 21, Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = goalPill,
	})

	satchel = C.new("Frame", {
		Name = "DepthsSatchel",
		BackgroundColor3 = Theme.Colors.Section,
		BackgroundTransparency = 0.05,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 12),
		Size = UDim2.fromOffset(332, 178),
		Visible = false,
		Parent = layers.hud,
	}, { C.corner(22), C.stroke(4) })
	satchelTitle = C.title("SATCHEL", 24, Theme.Colors.Green, {
		Size = UDim2.new(1, -28, 0, 28),
		Position = UDim2.fromOffset(14, 8),
		Parent = satchel,
	})
	satchelGrid = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 0, 126),
		Position = UDim2.fromOffset(12, 42),
		Parent = satchel,
	}, {
		C.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(56, 58),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

local function showSatchel(data: any)
	Cards.clear(satchelGrid)
	local rows = math.min(2, math.ceil(#data.items / 5))
	satchel.Size = UDim2.fromOffset(332, 44 + rows * 64 + (if rows > 0 then 6 else 0))
	local total = 0
	for i, item in data.items do
		total += item.qty
		if i <= SATCHEL_SLOTS then
			C.tile({
				size = UDim2.fromOffset(56, 58),
				icon = item.icon,
				name = item.name,
				count = tostring(item.qty),
				borderColor = item.color,
				layoutOrder = i,
				parent = satchelGrid,
			})
		end
	end
	satchelTitle.Text = if total == 0 and data.coins == 0
		then "SATCHEL · mine to fill it!"
		elseif data.coins > 0 then `SATCHEL · {total} <font color="#ffc21f">+{data.coins} coins</font>`
		else `SATCHEL · {total}`
end

-- ===== Fondu et titre d'étage =====

local curtain: Frame
local curtainTitle: TextLabel
local curtainSub: TextLabel
local curtainId = 0

local function buildCurtain()
	local gui = C.new("ScreenGui", {
		Name = "DepthsCurtain",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 20,
		Parent = player:WaitForChild("PlayerGui"),
	})
	curtain = C.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(6, 4, 12),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gui,
	})
	curtainTitle = C.title("", 76, Theme.Colors.Text, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(0.9, 0, 0, 90),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = curtain,
	})
	curtainSub = C.title("", 34, Theme.Colors.TextDim, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.45, 66),
		Size = UDim2.new(0.9, 0, 0, 44),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = curtain,
	})
end

local function fadeText(label: TextLabel, transparency: number, seconds: number)
	local info = TweenInfo.new(seconds)
	TweenService:Create(label, info, { TextTransparency = transparency }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, info, { Transparency = transparency }):Play()
	end
end

local function openCurtain(delay: number)
	curtainId += 1
	local id = curtainId
	task.delay(delay, function()
		if curtainId ~= id then
			return
		end
		TweenService:Create(curtain, TweenInfo.new(FADE_IN), { BackgroundTransparency = 1 }):Play()
		fadeText(curtainTitle, 1, FADE_IN)
		fadeText(curtainSub, 1, FADE_IN)
		task.wait(FADE_IN)
		if curtainId == id then
			curtain.Visible = false
		end
	end)
end

local function setCurtainText(title: string, color: Color3, subtitle: string, subColor: Color3)
	curtainTitle.Text, curtainTitle.TextColor3 = title, color
	curtainSub.Text, curtainSub.TextColor3 = subtitle, subColor
	fadeText(curtainTitle, 0, 0.15)
	fadeText(curtainSub, 0, 0.15)
end

-- ===== Lanterne éteinte : remonter ou rallumer =====
-- Les deux choix ont la même taille et disent exactement ce qu'on garde. Pas de compte à rebours : tout est en pause.

local offer: Frame? = nil
local refreshOffer: (() -> ())? = nil

local function closeOffer()
	if offer then
		offer:Destroy()
		offer, refreshOffer = nil, nil
		UIController.setBusy(BUSY, false)
		GuiService.TouchControlsEnabled = true
	end
end

local function choicePanel(parent: Instance, x: number, icon: string, title: string, text: string, color: Color3): Frame
	local box: Frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.fromOffset(400, 268),
		Position = UDim2.fromOffset(x, 206),
		Parent = parent,
	}, { C.corner(24), C.stroke(4, color) })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(92, 92),
		Position = UDim2.fromOffset(14, 10),
		Parent = box,
	})
	C.icon(holder, icon, title)
	C.title(title, 30, color, {
		Size = UDim2.new(1, -124, 0, 92),
		Position = UDim2.fromOffset(114, 10),
		TextWrapped = true,
		Parent = box,
	})
	C.label({
		Text = text,
		TextSize = 21,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -36, 0, 54),
		Position = UDim2.fromOffset(18, 106),
		Parent = box,
	})
	return box
end

local function showOffer(data: any)
	closeOffer()
	UIController.close()
	UIController.setBusy(BUSY, true)
	GuiService.TouchControlsEnabled = false -- le bouton de saut passerait devant
	local shade: Frame = C.new("Frame", {
		Name = "DepthsOffer",
		BackgroundColor3 = Theme.Colors.Overlay,
		BackgroundTransparency = 0.3,
		Active = true,
		Position = UDim2.fromOffset(-200, -200), -- déborde : couvre aussi les bords d'un téléphone à encoche
		Size = UDim2.new(1, 400, 1, 400),
		Parent = UIController.layers().popups,
	})
	offer = shade
	local frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Window,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(880, 502),
		Parent = shade,
	}, { C.corner(32), C.stroke(6, Theme.Colors.Orange) })
	local scale: UIScale = C.new("UIScale", { Scale = 0.6, Parent = frame })
	C.title("YOUR LANTERN WENT OUT", 46, Theme.Colors.Orange, {
		Size = UDim2.new(1, -40, 0, 54),
		Position = UDim2.fromOffset(20, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	-- Ce qui est en jeu
	local loot = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 0, 78),
		Position = UDim2.fromOffset(20, 78),
		Parent = frame,
	}, { C.list(Enum.FillDirection.Horizontal, 10, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	for i, item in data.loot do
		if i <= 9 then
			C.tile({
				size = UDim2.fromOffset(74, 74),
				icon = item.icon,
				name = item.name,
				count = tostring(item.qty),
				borderColor = item.color,
				layoutOrder = i,
				parent = loot,
			})
		end
	end
	C.label({
		Text = `Floor {data.floor} · {if data.count > 0
			then `{data.count} items in your satchel`
			else "your satchel is empty"} · the expedition is paused, take your time`,
		TextSize = 20,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 28),
		Position = UDim2.fromOffset(20, 166),
		Parent = frame,
	})

	local asked = false
	local function answer(useFlask: boolean)
		if asked then
			return
		end
		asked = true
		local ok, accepted = pcall(relightRemote.InvokeServer, relightRemote, useFlask)
		asked = false
		if not ok or not accepted then
			SoundController.play("Error")
		end
	end

	local buttonSize, buttonPosition = UDim2.new(1, -36, 0, 86), UDim2.new(0, 18, 1, -100)
	local up = choicePanel(
		frame,
		28,
		UiIcons.Bag,
		"CLIMB BACK UP",
		if data.count > 0
			then `You keep {data.kept} of your {data.count} items. The others stay in the dark.`
			else "Your satchel is empty: you have nothing to lose.",
		Theme.Colors.Green
	)
	C.button({
		text = "GO UP",
		color = Theme.Colors.Green,
		size = buttonSize,
		position = buttonPosition,
		textSize = 36,
		depth = 8,
		onClick = function()
			answer(false)
		end,
		parent = up,
	})

	local seconds = DepthsRules.secondsLeft(Depths.Flask.Oil, data.floor)
	local relit = choicePanel(
		frame,
		452,
		UiIcons.OilFlask,
		"RELIGHT IT HERE",
		`{if data.count > 0 then "Keep everything" else "Keep exploring"}, with {ClientState.formatDuration(seconds)} more of light. Once per trip.`,
		Theme.Colors.Yellow
	)
	local button, face = C.button({
		color = Theme.Colors.Yellow,
		size = buttonSize,
		position = buttonPosition,
		depth = 8,
		onClick = function()
			if data.flasks > 0 then
				answer(true)
			else
				RobuxStore.buy("Products", Depths.Flask.Id)
			end
		end,
		parent = relit,
	})
	local label = C.title("", 36, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
	refreshOffer = function()
		if data.flasks > 0 then
			label.Text = `USE A FLASK ({data.flasks})`
			return
		end
		local price = RobuxStore.price("Products", Depths.Flask.Id)
		local buyable = RobuxStore.status("Products", Depths.Flask.Id) == "Buy"
		C.setButtonColor(button, if buyable then Theme.Colors.Yellow else Theme.Colors.Tile)
		label.Text = if not buyable
			then "NOT AVAILABLE"
			elseif price then `{RobuxStore.Robux} {price.now}`
			else "GET A FLASK"
	end
	if refreshOffer then
		refreshOffer()
	end
	TweenService:Create(
		scale,
		TweenInfo.new(if Flair.still() then 0 else 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
	SoundController.play("Bell", nil, nil, 0.7)
end

local function closeCurtain(dark: boolean)
	closeOffer()
	curtain.Visible = true
	UIController.close()
	setCurtainText("", Theme.Colors.Text, "", Theme.Colors.Text)
	if dark then
		setCurtainText("LIGHTS OUT...", Theme.Colors.Red, "You crawl back up in the dark", Theme.Colors.TextDim)
		SoundController.play("Error")
	end
	TweenService:Create(curtain, TweenInfo.new(FADE_OUT), { BackgroundTransparency = 0 }):Play()
	openCurtain(MAX_BLACK)
end

-- ===== Bilan =====

local function stat(parent: Instance, order: number, name: string, value: string, color: Color3)
	local box = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.fromOffset(218, 92),
		LayoutOrder = order,
		Parent = parent,
	}, { C.corner(20), C.stroke(3) })
	C.label({
		Text = name,
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 10),
		Parent = box,
	})
	C.title(value, 38, color, {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 38),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = box,
	})
end

local function showRecap(data: any)
	local climbed = data.reason == "Climb"
	local color = if climbed then Theme.Colors.Green else Theme.Colors.Red
	local shade: Frame = C.new("Frame", {
		Name = "DepthsRecap",
		BackgroundColor3 = Theme.Colors.Overlay,
		BackgroundTransparency = 0.45,
		Active = true,
		Position = UDim2.fromOffset(-200, -200), -- déborde : couvre aussi les bords d'un téléphone à encoche
		Size = UDim2.new(1, 400, 1, 400),
		Parent = UIController.layers().popups,
	})
	local frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Window,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(780, 520),
		Parent = shade,
	}, { C.corner(32), C.stroke(6, color) })
	local scale: UIScale = C.new("UIScale", { Scale = 0.6, Parent = frame })
	C.title(if climbed then "SAFE AND SOUND!" else "YOUR LANTERN WENT OUT", 46, color, {
		Size = UDim2.new(1, -40, 0, 54),
		Position = UDim2.fromOffset(20, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	local stats = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 96),
		Position = UDim2.fromOffset(0, 84),
		Parent = frame,
	}, {
		C.list(Enum.FillDirection.Horizontal, 20, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	stat(stats, 1, "Floor reached", tostring(data.floor), Theme.Colors.Text)
	stat(stats, 2, "Best floor", tostring(data.best), if data.record then Theme.Colors.Yellow else Theme.Colors.Text)
	stat(stats, 3, "Time", ClientState.formatDuration(data.seconds), Theme.Colors.Text)

	C.title(if climbed then "YOUR LOOT" else "WHAT YOU SAVED", 26, Theme.Colors.Yellow, {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 194),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	local loot = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 0, 92),
		Position = UDim2.fromOffset(20, 232),
		Parent = frame,
	}, {
		C.list(Enum.FillDirection.Horizontal, 10, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	for i, item in data.kept do
		if i <= 8 then
			C.tile({
				size = UDim2.fromOffset(80, 80),
				icon = item.icon,
				name = item.name,
				count = tostring(item.qty),
				borderColor = item.color,
				layoutOrder = i,
				parent = loot,
			})
		end
	end
	if #data.kept == 0 then
		C.label({ Text = "Nothing this time...", TextSize = 22, Size = UDim2.fromOffset(200, 30), Parent = loot })
	end
	local lines = {}
	if data.coins > 0 then
		table.insert(lines, `<font color="#ffc21f">+{data.coins} coins found</font>`)
	end
	if data.recordCoins > 0 then
		table.insert(lines, `<font color="#2fe0c8">NEW RECORD! +{data.recordCoins} coins</font>`)
	end
	if data.flasks > 0 then
		table.insert(lines, `<font color="#ff9f43">+{data.flasks} Oil Flask</font>`)
	end
	if data.lostCount > 0 then
		table.insert(
			lines,
			`<font color="#ff4d5e">{data.lostCount} item{if data.lostCount > 1 then "s" else ""} lost in the dark</font>`
		)
	end
	C.label({
		Text = table.concat(lines, "   ·   "),
		TextSize = 23,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 34),
		Position = UDim2.fromOffset(20, 336),
		Parent = frame,
	})
	local closed = false
	C.button({
		text = if climbed then "NICE!" else "NEXT TIME!",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(300, 88),
		position = UDim2.new(0.5, 0, 1, -112),
		anchor = Vector2.new(0.5, 0),
		textSize = 36,
		depth = 8,
		onClick = function()
			if not closed then
				closed = true
				shade:Destroy()
				UIController.setBusy(BUSY, false)
			end
		end,
		parent = frame,
	})
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	SoundController.play(if data.record then "LevelUp" elseif climbed then "Quest" else "Bell")
end

-- À l'arrivée dans une salle, la caméra regarde vers les portes (-Z)
local function lookAhead()
	local root = rootPart()
	local camera = workspace.CurrentCamera
	if root and camera then
		camera.CFrame = CFrame.lookAlong(root.Position + Vector3.new(0, 5, 13), Vector3.new(0, -0.22, -1))
	end
end

-- ===== Messages du serveur =====

local warned = false

local HANDLERS: { [string]: (data: any) -> () } = {
	Fade = function(data)
		closeCurtain(data.dark == true)
	end,
	Floor = function(data)
		local theme = DepthsRules.theme(data.floor)
		if data.floor == 1 or not panel.Visible then
			setSurfaceHud(false)
			warned = false
		end
		panel.Visible = true
		satchel.Visible = true
		floorLabel.Text = `FLOOR {data.floor}`
		themeLabel.Text, themeLabel.TextColor3 = theme.name, theme.color
		local kind = if data.kind == "Vein"
			then `{data.ore} vein`
			elseif data.kind == "Guardian" then "Guardian"
			else "Mystery room"
		setCurtainText(`FLOOR {data.floor}`, Theme.Colors.Text, `{theme.name} · {kind}`, theme.color)
		SoundController.play("Bell", nil, nil, 0.7)
		openCurtain(TITLE_SECONDS)
		lookAhead()
		task.delay(0.3, lookAhead) -- la téléportation peut arriver juste après ce message
		if data.kind == "Guardian" then
			task.delay(
				TITLE_SECONDS + 0.4,
				UIController.toast,
				"Hit it with your weapon! Leave the red zones.",
				Theme.Colors.Red
			)
		end
	end,
	Satchel = showSatchel,
	Goal = function(data)
		goalPill.Visible = true
		goalLabel.Text = data.text
		goalLabel.TextColor3 = if data.done then Theme.Colors.Green else Theme.Colors.Text
		if data.done then
			SoundController.play("Quest")
		end
	end,
	Telegraph = function(data)
		DepthsFx.guardianAttack(data.attack, data.seconds)
		DepthsFx.telegraph(data.attack, data.shapes, data.seconds)
	end,
	Struck = function(data)
		local root = rootPart()
		DepthsFx.knockback(Vector3.new(data.x, if root then root.Position.Y else 0, data.z))
	end,
	LightsOut = showOffer,
	Relit = function()
		closeOffer()
		warned = false
		SoundController.play("Reveal")
		UIController.toast("Your lantern burns again! Find the rope in time.", Theme.Colors.Yellow)
	end,
	GuardianDown = function(data)
		local model = data.guardian
		local root = rootPart()
		local from = if model then model:GetPivot().Position elseif root then root.Position else Vector3.zero
		DepthsFx.guardianDown(model)
		SoundController.play("LevelUp")
		UIController.toast(`Guardian broken! Lantern refilled · +{data.xp} XP`, Theme.Colors.Green)
		task.spawn(DepthsFx.collectAll, from, data.loot)
	end,
	Trap = function(data)
		task.spawn(DepthsFx.openChest, data.chest)
		SoundController.play("Error")
		CameraFeel.shake(0.08)
		UIController.toast("It's a trap! Dodge the rocks!", Theme.Colors.Red)
	end,
	Chest = function(data)
		if not data.trap then
			task.spawn(DepthsFx.openChest, data.chest)
			SoundController.play("Reveal")
		end
		UIController.toast(
			if data.trap then `You survived! +{data.coins} coins` else `Treasure! +{data.coins} coins and some oil`,
			Theme.Colors.Gold
		)
		local chest = data.chest
		local root = rootPart()
		if chest or root then
			local from = if chest then chest:GetPivot().Position else (root :: BasePart).Position
			task.spawn(DepthsFx.collectAll, from, data.loot)
		end
	end,
	Mural = function(data)
		SoundController.play("Reveal", nil, nil, 0.8)
		PopupController.card({
			title = "ANCIENT MURAL",
			subtitle = data.riddle or "The carving has faded away.",
			color = Theme.Colors.Teal,
			icon = UiIcons.Scroll,
			chips = {
				if data.revealed
					then { text = "AN INGREDIENT IS REVEALED IN YOUR BOOK!", color = Theme.Colors.Purple }
					elseif data.coins > 0 then {
						text = `ALREADY KNOWN · +{data.coins} COINS`,
						color = Theme.Colors.Tile,
					}
					else { text = "NEW HINT IN YOUR BOOK!", color = Theme.Colors.Purple },
			},
			hold = 6,
		})
	end,
	End = function(data)
		UIController.setBusy(BUSY, true) -- rendu à la fermeture du bilan
		setSurfaceHud(true)
		panel.Visible = false
		satchel.Visible = false
		AmbienceController.setMood(nil)
		openCurtain(0.2)
		task.delay(0.6, showRecap, data)
	end,
}

-- ===== Image par image =====

local function updateRun()
	local floor = player:GetAttribute("DepthsFloor") :: number?
	if not floor then
		return
	end
	local oil = (player:GetAttribute("DepthsOil") :: number?) or 0
	local max = (player:GetAttribute("DepthsMaxOil") :: number?) or 1
	local low = oil < Depths.LowOil
	C.setProgress(oilFill, oil / max)
	oilFill.BackgroundColor3 = if low then Theme.Colors.Red else Theme.Colors.Orange
	oilLabel.Text = ClientState.formatDuration(DepthsRules.secondsLeft(oil, floor))
	oilScale.Scale = if low then 1 + math.abs(math.sin(os.clock() * 5)) * 0.14 else 1
	if low and oil > 0 and not warned and not offer then
		warned = true
		SoundController.play("Bell")
		UIController.toast("Your lantern is dying! Find the rope.", Theme.Colors.Red)
	elseif not low then
		warned = false
	end
	local base = MOODS[DepthsRules.theme(floor).id]
	local dim = 1 - math.clamp(oil / Depths.LowOil, 0, 1) -- 0 tant que la lanterne tient, 1 quand elle s'éteint
	AmbienceController.setMood({
		ambient = base.ambient:Lerp(Color3.fromRGB(24, 16, 30), dim * 0.8),
		brightness = base.brightness,
		exposure = base.exposure - dim * 0.7,
		tint = base.tint:Lerp(Color3.fromRGB(255, 190, 180), dim * 0.5),
	})
end

-- ===== Entrée =====

local function setupEntrance(entrance: Instance)
	if not entrance:IsA("BasePart") then
		return
	end
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = "EntranceLabel",
		Size = UDim2.fromScale(16, 4),
		StudsOffsetWorldSpace = Vector3.new(0, 14, 0),
		LightInfluence = 0,
		MaxDistance = 140,
		Adornee = entrance,
		Parent = entrance,
	})
	C.title("THE DEPTHS", 40, Theme.Colors.Teal, {
		Size = UDim2.fromScale(1, 0.62),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = gui,
	})
	C.title("How deep can you go?", 20, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 0.34),
		Position = UDim2.fromScale(0, 0.64),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = gui,
	})
	local glow = Instance.new("PointLight")
	glow.Color = Theme.Colors.Ancient
	glow.Range = 16
	glow.Brightness = 1.6
	glow.Parent = entrance
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(Theme.Colors.Ancient)
	motes.LightEmission = 1
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Rate = 9
	motes.Lifetime = NumberRange.new(2, 3.5)
	motes.Speed = NumberRange.new(2, 4)
	motes.SpreadAngle = Vector2.new(14, 14)
	motes.Size = NumberSequence.new(0.35, 0)
	motes.Parent = entrance
end

function DepthsController:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	actionRemote = remotes:WaitForChild("DepthsAction") :: RemoteFunction
	eventRemote = remotes:WaitForChild("DepthsEvent") :: RemoteEvent
	relightRemote = remotes:WaitForChild("DepthsRelight") :: RemoteFunction
	buildWindow()
	buildHud()
	buildCurtain()
end

function DepthsController:Start()
	DepthsFx.start()
	eventRemote.OnClientEvent:Connect(function(kind: string, data: any)
		local handler = HANDLERS[kind]
		if handler then
			handler(data)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "DepthsPrompt" then
			UIController.open(WINDOW)
		end
	end)
	ClientState.onChanged(function()
		if UIController.isOpen(WINDOW) then
			refreshWindow()
		end
	end)
	RobuxStore.onChanged(function()
		if refreshOffer then
			refreshOffer()
		end
	end)
	CollectionService:GetInstanceAddedSignal("DepthsEntrance"):Connect(setupEntrance)
	for _, entrance in CollectionService:GetTagged("DepthsEntrance") do
		setupEntrance(entrance)
	end
	RunService.Heartbeat:Connect(updateRun)
end

return DepthsController
