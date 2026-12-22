--!strict
-- Récompense quotidienne : bouton vert « DAILY REWARD · Day N » à droite du HUD (maquette « HUD — écran de jeu »)
-- et fenêtre des 7 jours avec le bouton CLAIM. La fenêtre s'ouvre toute seule à la connexion si une récompense
-- attend. Le serveur décide de tout (remote ClaimDaily) ; le client ne fait qu'afficher et décompter.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local claimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimDaily") :: RemoteFunction

local WINDOW = "Daily"
local CARD_SIZE = Vector2.new(138, 220)

local DailyRewardController = {}

local hudButton: Frame
local hudChip: TextLabel
local hudAlert: Frame
local cardsRow: Frame
local claimButton: Frame
local claimFace: TextButton
local footer: TextLabel
local claiming = false
local autoOpened = false

local function rewardText(reward: ClientState.DailyReward): string
	if reward.coins then
		return `+{reward.coins}`
	end
	local amount = reward.amount or 1
	return if amount > 1 then `{amount}× {reward.name or reward.item}` else reward.name or reward.item or "?"
end

local function card(reward: ClientState.DailyReward, currentDay: number, available: boolean, streak: number)
	local claimed = reward.day <= streak and not (available and reward.day == currentDay)
	local isToday = reward.day == currentDay
	local isBig = reward.day == #(ClientState.current :: ClientState.State).daily.rewards
	local accent = if isToday then Theme.Colors.Yellow elseif claimed then Theme.Colors.Green else Theme.Colors.Outline
	local frame = C.new("Frame", {
		Name = `Day{reward.day}`,
		BackgroundColor3 = if isBig then Theme.darken(Theme.Colors.Ancient, 0.55) else Theme.Colors.Tile,
		BackgroundTransparency = if claimed then 0.45 else 0,
		Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y),
		LayoutOrder = reward.day,
		Parent = cardsRow,
	}, { C.corner(20), C.stroke(if isToday then 5 else 3, accent) })
	C.title(`DAY {reward.day}`, 22, if isToday then Theme.Colors.Yellow else Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.fromOffset(0, 8),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	local iconArea = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(96, 96),
		Position = UDim2.new(0.5, 0, 0, 46),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = frame,
	})
	if reward.coins then
		C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Gold,
			Size = UDim2.fromScale(0.62, 0.62),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = iconArea,
		}, { C.corner(999), C.stroke(5, Theme.darken(Theme.Colors.Gold, 0.4)) })
	else
		C.icon(iconArea, reward.icon, reward.name or reward.item or "?", reward.item)
	end
	C.title(rewardText(reward), if reward.coins then 26 else 17, Theme.Colors.Text, {
		Size = UDim2.new(1, -12, 0, 52),
		Position = UDim2.fromOffset(6, 148),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		Parent = frame,
	})
	if claimed then
		C.title("✓", 64, Theme.Colors.Green, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 3,
			Parent = frame,
		})
	end
end

local function refreshWindow()
	local state = ClientState.current
	if not state then
		return
	end
	local day, available, remaining = ClientState.daily()
	-- Série en cours vue par l'interface : si minuit est passé localement, le jour précédent est validé
	local streak = if available then day - 1 else day
	for _, child in cardsRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for _, reward in state.daily.rewards do
		card(reward, day, available, streak)
	end
	C.setButtonColor(claimButton, if available and not claiming then Theme.Colors.Green else Theme.Colors.Tile)
	claimFace.Text = if claiming then "..." elseif available then "CLAIM!" else ClientState.formatClock(remaining)
	footer.Text = if available
		then "Come back every day! Miss one and your streak goes back to Day 1."
		else "Next reward in " .. ClientState.formatClock(remaining)
end

local function refreshHud()
	local day, available, remaining = ClientState.daily()
	C.setButtonColor(hudButton, if available then Theme.Colors.Green else Theme.Colors.Tile)
	hudChip.Text = if available then `Day {day}` else ClientState.formatClock(remaining)
	hudAlert.Visible = available
end

local function claim()
	local _, available = ClientState.daily()
	if claiming or not available then
		return
	end
	claiming = true
	refreshWindow()
	local ok, result = pcall(function()
		return claimRemote:InvokeServer()
	end)
	claiming = false
	if ok and typeof(result) == "table" and result.status == "Claimed" then
		local reward = (ClientState.current :: ClientState.State).daily.rewards[result.day]
		local text = if reward then rewardText(reward) else ""
		if reward and reward.coins then
			text ..= " coins"
		end
		UIController.toast(`Day {result.day} reward: {text}!`, Theme.Colors.Green)
		task.delay(0.8, function()
			if UIController.isOpen(WINDOW) then
				UIController.close()
			end
		end)
	elseif ok and typeof(result) == "table" and result.status == "AlreadyClaimed" then
		UIController.toast("Already claimed today. Come back tomorrow!", Theme.Colors.Yellow)
	else
		UIController.toast("Something went wrong, try again.", Theme.Colors.Red)
	end
	refreshWindow()
end

local function buildHudButton()
	local hud = UIController.layers().hud
	local container, face = C.button({
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(330, 66),
		position = UDim2.new(1, -16, 0, 380),
		anchor = Vector2.new(1, 0),
		radius = 18,
		depth = 7,
		onClick = function()
			UIController.toggle(WINDOW)
		end,
		parent = hud,
	})
	hudButton = container
	C.label({
		Text = "🎁",
		TextSize = 30,
		Size = UDim2.fromOffset(48, 59),
		Position = UDim2.fromOffset(8, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
	C.title("DAILY REWARD", 22, Theme.Colors.Text, {
		Size = UDim2.new(1, -150, 1, 0),
		Position = UDim2.fromOffset(56, 0),
		Parent = face,
	})
	local chip = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Outline,
		Size = UDim2.fromOffset(92, 36),
		Position = UDim2.new(1, -10, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Parent = face,
	}, { C.corner(10) })
	hudChip = C.label({
		Text = "Day 1",
		TextSize = 18,
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = chip,
	})
	-- Pastille rouge « ! » quand une récompense attend
	hudAlert = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Red,
		Size = UDim2.fromOffset(34, 34),
		Position = UDim2.fromOffset(-10, -12),
		ZIndex = 5,
		Visible = false,
		Parent = container,
	}, { C.corner(999), C.stroke(3) })
	C.title("!", 24, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 6,
		Parent = hudAlert,
	})
end

local function buildWindow()
	local window = C.window({
		title = "DAILY REWARD",
		color = Theme.Colors.Green,
		size = Vector2.new(1120, 470),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body
	cardsRow = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, CARD_SIZE.Y + 10),
		Position = UDim2.fromOffset(0, 24),
		Parent = body,
	}, {
		C.list(Enum.FillDirection.Horizontal, 14, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	claimButton, claimFace = C.button({
		text = "CLAIM!",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(300, 74),
		position = UDim2.new(0.5, 0, 1, -40),
		anchor = Vector2.new(0.5, 1),
		textSize = 34,
		onClick = claim,
		parent = body,
	})
	footer = C.label({
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -8),
		AnchorPoint = Vector2.new(0, 1),
		Parent = body,
	})
	UIController.registerWindow(WINDOW, window.frame, refreshWindow)
end

function DailyRewardController:Init()
	buildHudButton()
	buildWindow()
end

function DailyRewardController:Start()
	ClientState.onChanged(function()
		refreshHud()
		if UIController.isOpen(WINDOW) then
			refreshWindow()
		end
		-- Une fois par session : ouvre la fenêtre si une récompense attend à la connexion
		local _, available = ClientState.daily()
		if available and not autoOpened then
			autoOpened = true
			task.delay(1.5, function()
				if not UIController.isOpen(WINDOW) then
					UIController.open(WINDOW)
				end
			end)
		end
		autoOpened = true
	end)
	-- Décompte du bouton et de la fenêtre
	while true do
		task.wait(1)
		refreshHud()
		if UIController.isOpen(WINDOW) and not claiming then
			local _, available = ClientState.daily()
			if not available then
				refreshWindow()
			end
		end
	end
end

return DailyRewardController
