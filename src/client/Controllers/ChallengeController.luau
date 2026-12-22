--!strict
-- Défis du jour : bouton TASKS du HUD (avancement, pastille quand le coffre attend) et fenêtre des trois tâches.
-- Le serveur compte et paie (ChallengeService) ; ici on affiche et on demande l'ouverture du coffre.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Challenges = require(Config:WaitForChild("Challenges"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Cards = require(UI:WaitForChild("Cards"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local PopupController = require(script.Parent:WaitForChild("PopupController"))
local ToolsController = require(script.Parent:WaitForChild("ToolsController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local WINDOW = "Tasks"
local GROUPS: { [string]: { icon: string, color: Color3, help: string } } = {
	Harvest = { icon = UiIcons.Bag, color = Theme.Colors.Green, help = "Out in the valley and the mine" },
	Forge = { icon = UiIcons.Anvil, color = Theme.Colors.Orange, help = "At the anvil" },
	Village = { icon = UiIcons.Coin, color = Theme.Colors.Yellow, help = "In the village" },
}

local ChallengeController = {}

local hudButton: Frame
local hudLabel: TextLabel
local hudAlert: Frame
local rows: Frame
local chest: Frame
local footer: TextLabel
local claiming = false
local resetAt = 0

local refresh: () -> ()

local function doneCount(view: ClientState.ChallengesView): number
	local done = 0
	for _, task in view.tasks do
		if task.have >= task.wanted then
			done += 1
		end
	end
	return done
end

local function claim()
	if claiming then
		return
	end
	claiming = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimChest") :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer()
	end)
	claiming = false
	if ok and typeof(result) == "table" and result.ok then
		UIController.close()
		local chips = {}
		for _, reward in result.rewards do
			table.insert(chips, { text = string.upper(reward), color = Theme.Colors.Tile })
		end
		PopupController.card({
			title = "DAILY CHEST!",
			subtitle = "All tasks done. New ones arrive tomorrow!",
			color = Theme.Colors.Gold,
			icon = UiIcons.Gift,
			chips = chips,
			sound = "LevelUp",
			hold = 4,
		})
	end
end

local function taskRow(order: number, task: ClientState.Challenge, coins: number)
	local style = GROUPS[task.group] or GROUPS.Harvest
	local done = task.have >= task.wanted
	local row = C.new("Frame", {
		BackgroundColor3 = if done then Theme.darken(Theme.Colors.Green, 0.7) else Theme.Colors.Section,
		Size = UDim2.new(1, 0, 0, 92),
		LayoutOrder = order,
		Parent = rows,
	}, { C.corner(20), C.stroke(3, if done then Theme.Colors.Green else nil) })
	local disc = C.new("Frame", {
		BackgroundColor3 = Theme.darken(style.color, 0.45),
		Size = UDim2.fromOffset(68, 68),
		Position = UDim2.fromOffset(14, 12),
		Parent = row,
	}, { C.corner(999), C.stroke(3, style.color) })
	C.icon(disc, style.icon, task.group)
	C.title(task.title, 24, Theme.Colors.Text, {
		Size = UDim2.new(1, -270, 0, 30),
		Position = UDim2.fromOffset(98, 10),
		Parent = row,
	})
	C.label({
		Text = style.help,
		TextSize = 16,
		TextColor3 = Theme.Colors.TextDim,
		Size = UDim2.new(1, -270, 0, 18),
		Position = UDim2.fromOffset(98, 38),
		Parent = row,
	})
	local _, fill = C.progress(if done then Theme.Colors.Green else style.color, {
		Size = UDim2.new(1, -270, 0, 14),
		Position = UDim2.fromOffset(98, 64),
		Parent = row,
	})
	C.setProgress(fill, task.have / task.wanted)
	C.title(
		if done then "DONE ✓" else `{task.have}/{task.wanted}`,
		26,
		if done then Theme.Colors.Green else Theme.Colors.Text,
		{
			Size = UDim2.fromOffset(150, 34),
			Position = UDim2.new(1, -168, 0, 14),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		}
	)
	C.title(`+{coins} coins`, 18, Theme.Colors.Gold, {
		Size = UDim2.fromOffset(150, 24),
		Position = UDim2.new(1, -168, 0, 52),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
end

local function refreshChest(view: ClientState.ChallengesView)
	Cards.clear(chest)
	local done = doneCount(view)
	local ready = done == #view.tasks and not view.claimed
	local icon = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(110, 110),
		Position = UDim2.fromOffset(12, 4),
		Parent = chest,
	})
	C.icon(icon, UiIcons.Gift, "Chest")
	C.title("DAILY CHEST", 28, Theme.Colors.Gold, {
		Size = UDim2.fromOffset(300, 32),
		Position = UDim2.fromOffset(130, 14),
		Parent = chest,
	})
	C.label({
		Text = `{view.chestCoins} coins, a Minor Luck Potion, {Challenges.ChestDebris} Debris...\nand sometimes a Hint Scroll!`,
		TextSize = 17,
		TextColor3 = Theme.Colors.TextDim,
		TextYAlignment = Enum.TextYAlignment.Top,
		LineHeight = 1.1,
		Size = UDim2.new(1, -380, 0, 50),
		Position = UDim2.fromOffset(130, 50),
		Parent = chest,
	})
	local button = C.button({
		text = if view.claimed then "OPENED ✓" elseif ready then "OPEN!" else `{done}/{#view.tasks}`,
		color = if ready then Theme.Colors.Green else Theme.Colors.Tile,
		size = UDim2.fromOffset(200, 76),
		position = UDim2.new(1, -18, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		textSize = if view.claimed then 26 else 34,
		onClick = function()
			if ready then
				claim()
			elseif not view.claimed then
				UIController.toast("Finish the three tasks to open the chest!", Theme.Colors.Orange)
			end
		end,
		parent = chest,
	})
	if ready then
		local scale: UIScale = C.new("UIScale", { Parent = button })
		TweenService:Create(
			scale,
			TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.06 }
		):Play()
	end
end

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	local view = state.challenges
	Cards.clear(rows)
	for i, task in view.tasks do
		taskRow(i, task, view.taskCoins)
	end
	refreshChest(view)
end

local function refreshHud(state: ClientState.State)
	local view = state.challenges
	local done = doneCount(view)
	hudLabel.Text = if view.claimed then "TASKS ✓" else `TASKS {done}/{#view.tasks}`
	hudAlert.Visible = done == #view.tasks and not view.claimed
	C.setButtonColor(hudButton, if hudAlert.Visible then Theme.Colors.Green else Theme.Colors.Tile)
end

function ChallengeController:Init()
	-- deuxième rangée, sous OPTIONS
	hudButton, hudLabel = ToolsController.rowButton(0, UiIcons.Quest, Theme.Colors.Tile, function()
		UIController.toggle(WINDOW)
	end, 1)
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

	local window = C.window({
		title = "DAILY TASKS",
		color = Theme.Colors.Orange,
		size = Vector2.new(860, 590),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	rows = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 310),
		Position = UDim2.fromOffset(0, 6),
		Parent = window.body,
	}, { C.list(Enum.FillDirection.Vertical, 12) })
	chest = C.section({
		Size = UDim2.new(1, 0, 0, 122),
		Position = UDim2.fromOffset(0, 324),
		Parent = window.body,
	})
	C.stroke(4, Theme.Colors.Gold).Parent = chest
	footer = C.label({
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -32),
		Parent = window.body,
	})
	UIController.registerWindow(WINDOW, window.frame, refresh)
end

function ChallengeController:Start()
	ClientState.onChanged(function(state)
		resetAt = os.clock() + state.challenges.secondsToReset
		refreshHud(state)
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end)
	while true do
		footer.Text = `New tasks in {ClientState.formatClock(resetAt - os.clock())}`
		task.wait(1)
	end
end

return ChallengeController
