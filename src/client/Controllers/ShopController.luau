--!strict
-- Fenêtre de la Boutique (hub) : ce qui s'achète en pièces (docs/03_economie_v1.md « Dépenses en pièces ») :
-- agrandissement du sac, potion de chance mineure, parchemin d'indice (prix qui monte à chaque achat).
-- Les prix viennent de la vue du serveur ; l'achat est vérifié par le serveur (remote Buy).

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local Consumables = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Consumables"))

local buyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Buy") :: RemoteFunction

local UiIcons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UiIcons"))

type Offer = {
	id: string, -- clé de ClientState.State.shop
	name: string,
	colorKey: string,
	icon: string,
	description: (state: ClientState.State) -> string,
}

local OFFERS: { Offer } = {
	{
		id = "BagUpgrade",
		name = "Bigger Bag",
		colorKey = "Tool",
		icon = UiIcons.Bag,
		description = function(state)
			return `+10 slots. Your bag: {state.bag.used}/{state.bag.size}`
		end,
	},
	{
		id = "MinorLuckPotion",
		name = Consumables.ById.MinorLuckPotion.name,
		colorKey = "MinorLuckPotion",
		icon = UiIcons.Potion,
		description = function()
			return Consumables.ById.MinorLuckPotion.description
		end,
	},
	{
		id = "HintScroll",
		name = Consumables.ById.HintScroll.name,
		colorKey = "HintScroll",
		icon = UiIcons.Scroll,
		description = function()
			return Consumables.ById.HintScroll.description .. " Price goes up each time."
		end,
	},
}

local ShopController = {}

local cards: Frame
local coinsLabel: TextLabel
local buying = false
local refresh: () -> ()

local function buy(offerId: string)
	if buying then
		return
	end
	buying = true
	local ok, result = pcall(function()
		return buyRemote:InvokeServer(offerId)
	end)
	buying = false
	if not ok or typeof(result) ~= "table" then
		UIController.toast("Something went wrong, try again.", Theme.Colors.Red)
		return
	end
	if result.ok then
		SoundController.play("Buy")
		UIController.toast(result.message or "Thanks!", Theme.Colors.Green)
	elseif result.message then
		SoundController.play("Error")
		UIController.toast(result.message, Theme.Colors.Red)
	end
end

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	coinsLabel.Text = `You have <font color="#ffc21f">{state.coins}</font> coins`
	for _, child in cards:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i, offer in OFFERS do
		local price = (state.shop :: any)[offer.id] :: number?
		local card = C.section({
			Size = UDim2.fromOffset(360, 470),
			LayoutOrder = i,
			Parent = cards,
		})
		local iconArea = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(150, 150),
			Position = UDim2.new(0.5, 0, 0, 24),
			AnchorPoint = Vector2.new(0.5, 0),
			Parent = card,
		})
		C.icon(iconArea, offer.icon, offer.name, offer.colorKey)
		C.title(string.upper(offer.name), 30, Theme.Colors.Text, {
			Size = UDim2.new(1, -20, 0, 36),
			Position = UDim2.fromOffset(10, 186),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextScaled = true,
			Parent = card,
		})
		C.label({
			Text = offer.description(state),
			TextSize = 20,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -40, 0, 110),
			Position = UDim2.fromOffset(20, 232),
			Parent = card,
		})
		local affordable = price ~= nil and state.coins >= price
		C.button({
			text = if price then `{price} COINS` else "MAXED",
			color = if not price
				then Theme.Colors.Tile
				elseif affordable then Theme.Colors.Green
				else Theme.Colors.Orange,
			size = UDim2.new(1, -40, 0, 74),
			position = UDim2.new(0, 20, 1, -92),
			textSize = 30,
			depth = 8,
			onClick = if price
				then function()
					buy(offer.id)
				end
				else nil,
			parent = card,
		})
	end
end

local function build()
	local window = C.window({
		title = "GENERAL STORE",
		color = Theme.Colors.Green,
		size = Vector2.new(1220, 640),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body
	coinsLabel = C.title("", 26, Theme.Colors.Text, {
		RichText = true,
		Size = UDim2.new(1, 0, 0, 36),
		Position = UDim2.fromOffset(0, 10),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = body,
	})
	C.button({
		text = "LUCKY SHOP",
		color = Theme.Colors.Yellow,
		size = UDim2.fromOffset(210, 54),
		position = UDim2.fromScale(1, 0),
		anchor = Vector2.new(1, 0),
		textSize = 24,
		onClick = function()
			UIController.open("LuckyShop")
		end,
		parent = body,
	})
	cards = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -64),
		Position = UDim2.fromOffset(0, 60),
		Parent = body,
	}, {
		C.list(Enum.FillDirection.Horizontal, 24, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	UIController.registerWindow("Shop", window.frame, function()
		refresh()
	end)
end

function ShopController:Init()
	build()
end

function ShopController:Start()
	ClientState.onChanged(function()
		if UIController.isOpen("Shop") then
			refresh()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "ShopPrompt" then
			UIController.open("Shop")
		end
	end)
end

return ShopController
