--!strict
-- Fenêtre des commandes du village (tableau près de la forge) : trois demandes, leur récompense, et un bouton
-- pour livrer. Les commandes viennent de la vue du serveur, qui vérifie la livraison (remote Deliver).

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Villagers = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Villagers"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local WINDOW = "Orders"
local deliverRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Deliver") :: RemoteFunction

local OrdersController = {}

local cards: Frame
local delivering = false
local receivedAt = os.clock()
local waitLabels: { { label: TextLabel, order: ClientState.Order } } = {}

local function deliver(order: ClientState.Order)
	if delivering then
		return
	end
	delivering = true
	local ok, result = pcall(function()
		return deliverRemote:InvokeServer(order.index, order.id)
	end)
	delivering = false
	if ok and typeof(result) == "table" and result.ok then
		SoundController.play("Sell")
		UIController.toast(result.message or "Delivered!", Theme.Colors.Green)
	elseif ok and typeof(result) == "table" and result.message then
		SoundController.play("Error")
		UIController.toast(result.message, Theme.Colors.Red)
	end
end

local function orderCard(order: ClientState.Order)
	local card = C.section({
		Size = UDim2.fromOffset(360, 470),
		LayoutOrder = order.index,
		Parent = cards,
	})
	if order.wait > 0 then
		C.title("NEW ORDER SOON", 28, Theme.Colors.TextDim, {
			Size = UDim2.new(1, 0, 0, 40),
			Position = UDim2.fromScale(0, 0.38),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = card,
		})
		local label =
			C.title(ClientState.formatDuration(order.wait - (os.clock() - receivedAt)), 44, Theme.Colors.Yellow, {
				Size = UDim2.new(1, 0, 0, 50),
				Position = UDim2.fromScale(0, 0.48),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = card,
			})
		table.insert(waitLabels, { label = label, order = order })
		return
	end

	local client = Villagers.ById[order.client]
	C.label({
		Text = `{if client then client.name else order.client} needs`,
		TextSize = 22,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, 16),
		Parent = card,
	})
	local iconArea = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(136, 136),
		Position = UDim2.new(0.5, 0, 0, 50),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = card,
	})
	C.icon(iconArea, order.icon, order.name, if order.category == "Resource" then order.id else order.category)
	C.title(string.upper(order.name), 28, Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 0, 34),
		Position = UDim2.fromOffset(10, 194),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = card,
	})
	local ready = order.have >= order.qty
	C.title(
		`{math.min(order.have, order.qty)}/{order.qty}`,
		34,
		if ready then Theme.Colors.Green else Theme.Colors.Text,
		{
			Size = UDim2.new(1, 0, 0, 40),
			Position = UDim2.fromOffset(0, 232),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = card,
		}
	)
	local _, fill = C.progress(if ready then Theme.Colors.Green else Theme.Colors.Orange, {
		Size = UDim2.new(1, -60, 0, 16),
		Position = UDim2.fromOffset(30, 278),
		Parent = card,
	})
	C.setProgress(fill, order.have / order.qty)
	C.label({
		Text = `Reward: <font color="#ffc21f">{order.coins} coins</font> · <font color="#c27aff">{order.xp} XP</font>`,
		RichText = true,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 316),
		Parent = card,
	})
	C.button({
		text = if ready then "DELIVER" else "NOT YET",
		color = if ready then Theme.Colors.Green else Theme.Colors.Tile,
		size = UDim2.new(1, -40, 0, 74),
		position = UDim2.new(0, 20, 1, -92),
		textSize = 32,
		depth = 8,
		onClick = if ready
			then function()
				deliver(order)
			end
			else nil,
		parent = card,
	})
end

local function refresh()
	local state = ClientState.current
	if not state then
		return
	end
	waitLabels = {}
	for _, child in cards:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for _, order in state.orders do
		orderCard(order)
	end
end

function OrdersController:Init()
	local window = C.window({
		title = "VILLAGE ORDERS",
		color = Theme.Colors.Orange,
		size = Vector2.new(1220, 600),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	cards = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window.body,
	}, {
		C.list(Enum.FillDirection.Horizontal, 24, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	UIController.registerWindow(WINDOW, window.frame, refresh)
end

function OrdersController:Start()
	ClientState.onChanged(function()
		receivedAt = os.clock()
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "OrdersPrompt" then
			UIController.open(WINDOW)
		end
	end)
	while true do
		for _, entry in waitLabels do
			entry.label.Text = ClientState.formatDuration(entry.order.wait - (os.clock() - receivedAt))
		end
		task.wait(0.5)
	end
end

return OrdersController
