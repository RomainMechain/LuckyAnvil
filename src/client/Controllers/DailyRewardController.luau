--!strict
-- Récompense quotidienne : bouton cadeau du HUD et fenêtre des 7 jours. À gauche, le prochain gros lot en grand
-- (le 2e jour : pioche exclusive ; puis le 7e) ; à droite, la semaine. La fenêtre s'ouvre toute seule une fois
-- par session si une récompense attend, mais jamais pendant les premières quêtes.
-- Le serveur décide de tout (remote ClaimDaily) ; le client ne fait qu'afficher et décompter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UiIcons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UiIcons"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local DropController = require(script.Parent:WaitForChild("DropController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local ToolsController = require(script.Parent:WaitForChild("ToolsController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local claimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimDaily") :: RemoteFunction

local WINDOW = "Daily"
local GEAR_DAY = 2
local QUIET_QUESTS = 5 -- pas d'ouverture automatique avant la fin de cette quête
local CARD = Vector2.new(176, 188)
local GAP = 14

local DailyRewardController = {}

local hudButton: Frame
local hudLabel: TextLabel
local hudAlert: Frame
local hero: Frame
local heroRays: { Frame } = {}
local cards: Frame
local claimButton: Frame
local claimFace: TextButton
local footer: TextLabel
local claiming = false
local autoOpened = false

local function rewardText(reward: ClientState.DailyReward): string
	if not reward.name then
		return `{reward.coins or 0} coins`
	end
	local amount = reward.amount or 1
	local text = if amount > 1 then `{amount}× {reward.name}` else reward.name
	return if reward.coins then `{text} + {reward.coins} coins` else text
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function accentOf(reward: ClientState.DailyReward): Color3
	if reward.rarity then
		return Theme.rarityColor(reward.rarity)
	elseif reward.day == 7 then
		return Theme.Colors.Ancient
	end
	return Theme.Colors.Outline
end

-- ===== Gros lot =====

local function refreshHero(state: ClientState.State, day: number, available: boolean)
	clear(hero)
	heroRays = {}
	local gearTaken = day > GEAR_DAY or (day == GEAR_DAY and not available)
	local reward = state.daily.rewards[if gearTaken then #state.daily.rewards else GEAR_DAY]
	local color = accentOf(reward)
	local rays = C.new("Frame", {
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		Parent = hero,
	}, { C.corner(22) })
	for i = 1, 9 do
		table.insert(
			heroRays,
			C.new("Frame", {
				BackgroundColor3 = color,
				BackgroundTransparency = 0.82,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0, 208),
				Size = UDim2.fromOffset(900, 34),
				Rotation = i * 20,
				Parent = rays,
			})
		)
	end
	local when = reward.day - day
	local text = if when == 0
		then (if available then "TODAY!" else "COME BACK TOMORROW")
		elseif when == 1 then "TOMORROW!"
		else `IN {when} DAYS`
	local ribbon = C.chip(text, if when <= 1 then Theme.Colors.Red else Theme.Colors.Tile, 24, hero)
	ribbon.AnchorPoint = Vector2.new(0.5, 0)
	ribbon.Position = UDim2.new(0.5, 0, 0, 20)
	local icon = C.new("Frame", {
		Name = "HeroIcon",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 208),
		Size = UDim2.fromOffset(280, 280),
		Parent = hero,
	})
	C.icon(icon, reward.icon or UiIcons.Coin, reward.name or "Coins", reward.item)
	C.title(string.upper(reward.name or "COINS"), 34, Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.fromOffset(10, 344),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = hero,
	})
	local chip = C.chip(
		if reward.rarity then `GUARANTEED {string.upper(reward.rarity)}` else "THE BIG ONE",
		if reward.rarity then color else Theme.Colors.Gold,
		18,
		hero
	)
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, 390)
	C.label({
		Text = if reward.rarity
			then "Found nowhere else! Breaks rocks fast and attracts Pure veins."
			else rewardText(reward) .. ". Ancient Shards are the key to the best secrets.",
		TextSize = 18,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 72),
		Position = UDim2.fromOffset(20, 434),
		Parent = hero,
	})
end

-- ===== Semaine =====

local function dayCard(reward: ClientState.DailyReward, day: number, available: boolean)
	local claimed = reward.day < day or (reward.day == day and not available)
	local today = reward.day == day and available
	local wide = reward.day == 7
	local index = reward.day - 1
	local special = reward.rarity ~= nil or wide
	local accent = if today then Theme.Colors.Yellow elseif claimed then Theme.Colors.Green else accentOf(reward)
	local frame = C.new("Frame", {
		Name = `Day{reward.day}`,
		BackgroundColor3 = if today
			then Theme.darken(Theme.Colors.Yellow, 0.62)
			elseif special then Theme.darken(accentOf(reward), 0.62)
			else Theme.Colors.Tile,
		Size = UDim2.fromOffset(if wide then CARD.X * 2 + GAP else CARD.X, CARD.Y),
		Position = UDim2.fromOffset((index % 4) * (CARD.X + GAP), index // 4 * (CARD.Y + GAP)),
		Parent = cards,
	}, { C.corner(20), C.stroke(if today then 6 else 4, accent) })
	C.title(if today then "TODAY" else `DAY {reward.day}`, 21, if today then Theme.Colors.Yellow else nil, {
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, 8),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	local icons: { string? } = {}
	if reward.name then
		table.insert(icons, reward.icon)
	end
	if reward.coins then
		table.insert(icons, UiIcons.Coin)
	end
	for i, image in icons do
		local holder = C.new("Frame", {
			Name = "IconHolder",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, (i - (#icons + 1) / 2) * 104, 0, 32),
			Size = UDim2.fromOffset(104, 104),
			Parent = frame,
		})
		C.icon(holder, image, reward.name or "Coins", reward.item)
	end
	C.title(rewardText(reward), 18, Theme.Colors.Text, {
		Size = UDim2.new(1, -12, 0, 44),
		Position = UDim2.new(0, 6, 1, -50),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	if claimed then
		C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Overlay,
			BackgroundTransparency = 0.45,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
			Parent = frame,
		}, { C.corner(20) })
		C.title("✓", 84, Theme.Colors.Green, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 4,
			Parent = frame,
		})
	end
end

local function refreshClaim()
	local _, available, remaining = ClientState.daily()
	C.setButtonColor(claimButton, if available and not claiming then Theme.Colors.Green else Theme.Colors.Tile)
	claimFace.Text = if claiming
		then "..."
		elseif available then "CLAIM!"
		else `NEXT IN {ClientState.formatClock(remaining)}`
	footer.Text = if available
		then "Come back every day: a missed day sends you back to Day 1."
		else "See you tomorrow, apprentice!"
end

local function refreshWindow()
	local state = ClientState.current
	if not state then
		return
	end
	local day, available = ClientState.daily()
	refreshHero(state, day, available)
	clear(cards)
	for _, reward in state.daily.rewards do
		dayCard(reward, day, available)
	end
	refreshClaim()
end

local function refreshHud()
	local _, available, remaining = ClientState.daily()
	C.setButtonColor(hudButton, if available then Theme.Colors.Green else Theme.Colors.Tile)
	hudLabel.Text = if available then "CLAIM!" else ClientState.formatClock(remaining)
	hudAlert.Visible = available
end

-- ===== Réclamer =====

-- La carte saute, et ses icônes jaillissent dans toutes les directions
local function celebrate(day: number)
	local frame = cards:FindFirstChild(`Day{day}`)
	if not frame or not frame:IsA("Frame") then
		return
	end
	local scale: UIScale = C.new("UIScale", { Scale = 1.25, Parent = frame })
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
	local holder = frame:FindFirstChild("IconHolder")
	local icon = holder and holder:FindFirstChild("Icon")
	if not icon or not icon:IsA("ImageLabel") then
		return
	end
	local center = frame.Position + UDim2.fromOffset(frame.Size.X.Offset / 2, 80)
	for i = 1, 14 do
		local copy: ImageLabel = C.new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = icon.Image,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(46, 46),
			Position = center,
			ZIndex = 8,
			Parent = cards,
		})
		local angle = i / 14 * math.pi * 2
		local distance = 110 + math.random(0, 90)
		local tween = TweenService:Create(copy, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {
			Position = center + UDim2.fromOffset(math.cos(angle) * distance, math.sin(angle) * distance),
			ImageTransparency = 1,
			Rotation = math.random(-120, 120),
		})
		tween.Completed:Connect(function()
			copy:Destroy()
		end)
		tween:Play()
	end
end

local function claim()
	local _, available = ClientState.daily()
	if claiming or not available then
		return
	end
	claiming = true
	refreshClaim()
	local ok, result = pcall(function()
		return claimRemote:InvokeServer()
	end)
	if ok and typeof(result) == "table" and result.status == "Claimed" then
		task.wait(0.2) -- le nouvel état du profil arrive juste après la réponse
		claiming = false
		refreshWindow()
		celebrate(result.day)
		SoundController.play("LevelUp")
		local state = ClientState.current :: ClientState.State
		local reward = state.daily.rewards[result.day]
		UIController.toast(`Day {result.day}: {rewardText(reward)}!`, Theme.Colors.Green)
		task.wait(1.3)
		UIController.close()
		if result.gear then
			-- l'objet exclusif a droit au grand écran des objets rares, avec son bouton EQUIP
			for _, item in state.items do
				if item.id == result.gear then
					DropController.show({
						itemId = item.id,
						itemName = item.name,
						icon = item.icon,
						category = item.category,
						rarity = item.rarity,
						traits = item.traits,
						uid = item.uid,
					})
					break
				end
			end
		end
		return
	end
	claiming = false
	if ok and typeof(result) == "table" and result.status == "AlreadyClaimed" then
		UIController.toast("Already claimed today. Come back tomorrow!", Theme.Colors.Yellow)
	else
		UIController.toast("Something went wrong, try again.", Theme.Colors.Red)
	end
	refreshWindow()
end

-- ===== Construction =====

local function buildHudButton()
	hudButton, hudLabel = ToolsController.rowButton(2, UiIcons.Gift, Theme.Colors.Green, function()
		UIController.toggle(WINDOW)
	end)
	-- Pastille rouge « ! » quand une récompense attend
	hudAlert = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Red,
		Size = UDim2.fromOffset(32, 32),
		Position = UDim2.fromOffset(-10, -10),
		ZIndex = 5,
		Visible = false,
		Parent = hudButton,
	}, { C.corner(999), C.stroke(3) })
	C.title("!", 22, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 6,
		Parent = hudAlert,
	})
end

local function buildWindow()
	local window = C.window({
		title = "DAILY GIFTS",
		color = Theme.Colors.Green,
		size = Vector2.new(1180, 640),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body
	hero = C.section({ Size = UDim2.new(0, 348, 1, 0), Parent = body })
	C.stroke(4, Theme.Colors.Purple).Parent = hero
	cards = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CARD.X * 4 + GAP * 3, CARD.Y * 2 + GAP),
		Position = UDim2.fromOffset(368, 6),
		Parent = body,
	})
	claimButton, claimFace = C.button({
		text = "CLAIM!",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(420, 80),
		position = UDim2.new(0, 368 + 373, 1, -32),
		anchor = Vector2.new(0.5, 1),
		textSize = 38,
		depth = 8,
		onClick = claim,
		parent = body,
	})
	footer = C.label({
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -368, 0, 24),
		Position = UDim2.new(0, 368, 1, 0),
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
	ClientState.onChanged(function(state)
		refreshHud()
		if UIController.isOpen(WINDOW) and not claiming then
			refreshWindow()
		end
		local quest = state.quest
		if autoOpened or (quest and quest.index <= QUIET_QUESTS) then
			return
		end
		autoOpened = true
		local _, available = ClientState.daily()
		if available then
			task.delay(1.5, function()
				UIController.waitIdle()
				while Players.LocalPlayer:GetAttribute("DepthsFloor") do
					task.wait(2) -- jamais pendant une expédition : l'huile brûle
				end
				UIController.waitIdle() -- le bilan de l'expédition
				if not UIController.anyOpen() then
					UIController.open(WINDOW)
				end
			end)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		if UIController.isOpen(WINDOW) then
			for _, ray in heroRays do
				ray.Rotation += dt * 14
			end
		end
	end)
	while true do
		task.wait(1)
		refreshHud()
		if UIController.isOpen(WINDOW) and not claiming then
			refreshClaim()
		end
	end
end

return DailyRewardController
