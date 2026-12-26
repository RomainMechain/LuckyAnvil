--!strict
-- Racine de l'interface : ScreenGui, mise à l'échelle, couches, fenêtres et notifications.
--
-- Mise à l'échelle : tout est dessiné pour 1280 × 720 puis agrandi ou réduit par un UIScale selon la zone
-- utilisable de l'écran. La ScreenGui respecte les zones sûres (encoche des téléphones, barre de menu Roblox).
--
-- Fenêtres : une seule ouverte à la fois (établi, livre, sac), avec un fond assombri qui la ferme au clic.
-- Notifications : bandeau en haut pour les annonces du serveur, petits messages en bas pour le joueur.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local MIN_SCALE, MAX_SCALE = 0.5, 2

local UIController = {}

type Layers = {
	gui: ScreenGui,
	root: Frame,
	hud: Frame,
	overlay: TextButton,
	windows: Frame,
	popups: Frame,
	notifications: Frame,
}

local layers: Layers? = nil
local windows: { [string]: { frame: Frame, onOpen: (() -> ())? } } = {}
local openWindow: string? = nil
local windowListeners: { (string?) -> () } = {}

local function layer(name: string, zIndex: number, parent: Instance): Frame
	return C.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex,
		Parent = parent,
	})
end

-- Crée la racine à la première demande (les autres controllers peuvent l'appeler dans leur Init).
function UIController.layers(): Layers
	if layers then
		return layers
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui: ScreenGui = C.new("ScreenGui", {
		Name = "LuckyAnvilUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = playerGui,
	})
	local root: Frame = C.new("Frame", { Name = "Root", BackgroundTransparency = 1, Parent = gui })
	local scale: UIScale = C.new("UIScale", { Parent = root })

	-- Taille de la racine = écran / échelle : les positions en pourcentage restent justes après le UIScale.
	local function rescale()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local s =
			math.clamp(math.min(size.X / Theme.ReferenceSize.X, size.Y / Theme.ReferenceSize.Y), MIN_SCALE, MAX_SCALE)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()

	local hud = layer("HUD", 1, root)
	local overlay: TextButton = C.new("TextButton", {
		Name = "Overlay",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Overlay,
		BackgroundTransparency = 0.45,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 2,
		Parent = root,
	})
	overlay.Activated:Connect(function()
		UIController.close()
	end)
	local windowLayer = layer("Windows", 3, root)
	local popups = layer("Popups", 4, root)
	local notifications = layer("Notifications", 5, root)

	layers = {
		gui = gui,
		root = root,
		hud = hud,
		overlay = overlay,
		windows = windowLayer,
		popups = popups,
		notifications = notifications,
	}
	return layers :: Layers
end

-- ===== Scènes =====
-- Une scène (forge, objet obtenu, dialogue, introduction) réserve l'écran : cartes et annonces attendent sa fin.

local busy: { [string]: boolean } = {}

function UIController.setBusy(key: string, value: boolean)
	busy[key] = if value then true else nil
end

function UIController.isBusy(): boolean
	return next(busy) ~= nil
end

function UIController.waitIdle()
	while UIController.isBusy() do
		task.wait(0.1)
	end
end

-- Cache tout le HUD pendant une scène filmée
function UIController.setHudVisible(visible: boolean)
	UIController.layers().hud.Visible = visible
end

-- ===== Fenêtres =====

function UIController.registerWindow(name: string, frame: Frame, onOpen: (() -> ())?)
	windows[name] = { frame = frame, onOpen = onOpen }
	frame.Visible = false
	if not frame:FindFirstChildOfClass("UIScale") then
		C.new("UIScale", { Name = "OpenScale", Parent = frame })
	end
end

function UIController.onWindowChanged(listener: (string?) -> ())
	table.insert(windowListeners, listener)
end

function UIController.isOpen(name: string): boolean
	return openWindow == name
end

function UIController.anyOpen(): boolean
	return openWindow ~= nil
end

function UIController.close()
	if openWindow then
		windows[openWindow].frame.Visible = false
	end
	openWindow = nil
	UIController.layers().overlay.Visible = false
	GuiService.TouchControlsEnabled = true
	for _, listener in windowListeners do
		task.spawn(listener, nil)
	end
end

function UIController.open(name: string)
	local window = windows[name]
	if not window then
		return
	end
	if openWindow and openWindow ~= name then
		windows[openWindow].frame.Visible = false
	end
	openWindow = name
	UIController.layers().overlay.Visible = true
	-- Sur téléphone, le bouton de saut de Roblox passe devant les fenêtres et prendrait les appuis à leur place
	GuiService.TouchControlsEnabled = false
	if window.onOpen then
		window.onOpen()
	end
	window.frame.Visible = true
	-- Petite animation d'ouverture
	local scale = window.frame:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 0.9
		TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end
	for _, listener in windowListeners do
		task.spawn(listener, name)
	end
end

function UIController.toggle(name: string)
	if openWindow == name then
		UIController.close()
	else
		UIController.open(name)
	end
end

-- ===== Notifications =====

local toastHolder: Frame? = nil
local toastCounter = 0

local function nextToastOrder(): number
	toastCounter += 1
	return toastCounter
end

local function getToastHolder(): Frame
	if toastHolder then
		return toastHolder
	end
	local holder: Frame = C.new("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(700, 300),
		Position = UDim2.new(0.5, 0, 1, -150),
		AnchorPoint = Vector2.new(0.5, 1),
		Parent = UIController.layers().notifications,
	}, {
		C.list(Enum.FillDirection.Vertical, 8, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
		}),
	})
	toastHolder = holder
	return holder
end

-- Petit message pour le joueur (niveau gagné, objet obtenu, erreur...), disparaît tout seul.
function UIController.toast(text: string, color: Color3?)
	local accent = color or Theme.Colors.Text
	local toast: Frame = C.new("Frame", {
		Name = "Toast",
		BackgroundColor3 = Theme.Colors.Section,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 46),
		LayoutOrder = nextToastOrder(),
		Parent = getToastHolder(),
	}, { C.corner(14), C.stroke(4, accent), C.padding(0, 18, 0, 18) })
	C.label({
		Text = text,
		TextSize = 22,
		TextColor3 = accent,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Parent = toast,
	})
	task.delay(3, function()
		local info = TweenInfo.new(0.3)
		TweenService:Create(toast, info, { BackgroundTransparency = 1 }):Play()
		for _, child in toast:GetDescendants() do
			if child:IsA("TextLabel") then
				TweenService:Create(child, info, { TextTransparency = 1 }):Play()
			elseif child:IsA("UIStroke") then
				TweenService:Create(child, info, { Transparency = 1 }):Play()
			end
		end
		task.wait(0.3)
		toast:Destroy()
	end)
end

local bannerQueue: { { text: string, color: Color3 } } = {}
local bannerBusy = false

local function showNextBanner()
	local nextBanner = table.remove(bannerQueue, 1)
	if not nextBanner then
		bannerBusy = false
		return
	end
	bannerBusy = true
	UIController.waitIdle() -- ne pas annoncer un Mythique avant que la scène de forge l'ait révélé
	local banner: Frame = C.new("Frame", {
		Name = "Banner",
		BackgroundColor3 = Theme.Colors.Section,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 64),
		Position = UDim2.new(0.5, 0, 0, 96),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = UIController.layers().notifications,
	}, { C.corner(18), C.stroke(5, nextBanner.color), C.padding(0, 28, 0, 28) })
	C.label({
		Text = nextBanner.text,
		TextSize = 26,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Parent = banner,
	})
	local scale: UIScale = C.new("UIScale", { Scale = 0.6, Parent = banner })
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	task.delay(4, function()
		TweenService:Create(scale, TweenInfo.new(0.2), { Scale = 0 }):Play()
		task.wait(0.2)
		banner:Destroy()
		showNextBanner()
	end)
end

-- Annonce du serveur en haut de l'écran (« Alex forged a LEGENDARY Iron Sword! »)
function UIController.banner(text: string, color: Color3)
	table.insert(bannerQueue, { text = text, color = color })
	if not bannerBusy then
		showNextBanner()
	end
end

local function displayInChat(text: string, hexColor: string)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if general and general:IsA("TextChannel") then
		-- Texte construit par le serveur (les DisplayName Roblox ne peuvent pas contenir < ou >).
		general:DisplaySystemMessage(`<font color="#{hexColor}"><b>{text}</b></font>`)
	end
end

function UIController:Init()
	UIController.layers()
	-- Pas d'outils Roblox dans ce jeu : on masque la barre d'outils par défaut.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
end

function UIController:Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text: string, hexColor: string, kind: string?)
		local color = Color3.fromHex(hexColor)
		if kind == "chat" then
			displayInChat(text, hexColor)
		elseif kind == "private" then
			UIController.toast(text, color)
		else
			UIController.waitIdle()
			displayInChat(text, hexColor)
			UIController.banner(text, color)
		end
	end)
end

return UIController
