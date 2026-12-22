--!strict
-- Fenêtre du Marchand (hub) : vendre ses ressources, intermédiaires et objets forgés contre des pièces.
-- Onglets MATERIALS / ITEMS, case choisie à droite avec la quantité (−, +, MAX) et le total, plus un bouton
-- « SELL ALL MATERIALS ». Les prix viennent de la vue du serveur ; la vente est vérifiée par le serveur
-- (remote Sell : distance au marchand, quantités possédées).

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))

local sellRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Sell") :: RemoteFunction

type Tab = "Materials" | "Items"

local MerchantController = {}

local currentTab: Tab = "Materials"
local selectedKey: string? = nil
local quantity = 1
local selling = false

local tabButtons: { [Tab]: Frame } = {}
local tabFaces: { [Tab]: TextButton } = {}
local grid: ScrollingFrame
local detail: Frame
local sellAllFace: TextButton
local sellAllContainer: Frame

local refresh: () -> ()

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function coins(amount: number): string
	return `<font color="#ffc21f">{amount}</font> coins`
end

local function sell(payload: { stacks: { [string]: number }?, items: { string }? })
	if selling then
		return
	end
	selling = true
	local ok, result = pcall(function()
		return sellRemote:InvokeServer(payload)
	end)
	selling = false
	if not ok or typeof(result) ~= "table" then
		UIController.toast("Something went wrong, try again.", Theme.Colors.Red)
		return
	end
	if result.ok then
		SoundController.play("Sell")
		UIController.toast(`Sold for {result.coins} coins!`, Theme.Colors.Yellow)
		selectedKey = nil
	elseif result.message then
		SoundController.play("Error")
		UIController.toast(result.message, Theme.Colors.Red)
	end
end

-- Total payé par le marchand, bonus des pages retrouvées compris (même calcul que ShopService)
local function withBonus(total: number): number
	local state = ClientState.current
	return math.floor(total * (1 + (if state then state.secrets.bonuses.sell else 0)))
end

local function materialsTotal(state: ClientState.State): number
	local total = 0
	for _, stack in state.stacks do
		total += stack.price * stack.qty
	end
	return withBonus(total)
end

local function sellAllMaterials()
	local state = ClientState.current
	if not state or #state.stacks == 0 then
		return
	end
	local stacks = {}
	for _, stack in state.stacks do
		stacks[stack.id] = stack.qty
	end
	sell({ stacks = stacks })
end

-- Fiche de droite : icône, nom, prix, quantité, total, bouton SELL
local function showDetail(
	name: string,
	icon: string?,
	colorKey: string?,
	color: Color3,
	unitPrice: number,
	maxQty: number,
	onSell: (number) -> (),
	lockedReason: string?
)
	local iconArea = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(130, 130),
		Position = UDim2.new(0.5, 0, 0, 20),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = detail,
	})
	C.icon(iconArea, icon, name, colorKey)
	C.title(string.upper(name), 30, color, {
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.fromOffset(10, 156),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = detail,
	})
	C.label({
		Text = if maxQty > 1 then `{coins(unitPrice)} each` else coins(unitPrice),
		RichText = true,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 196),
		Parent = detail,
	})

	if lockedReason then
		C.label({
			Text = lockedReason,
			TextSize = 19,
			TextColor3 = Theme.Colors.Red,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -40, 0, 60),
			Position = UDim2.fromOffset(20, 250),
			Parent = detail,
		})
		return
	end

	quantity = math.clamp(quantity, 1, maxQty)
	if maxQty > 1 then
		local row = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -40, 0, 64),
			Position = UDim2.fromOffset(20, 240),
			Parent = detail,
		})
		local function stepper(text: string, x: UDim2, width: number, onClick: () -> ())
			C.button({
				text = text,
				color = Theme.Colors.Tile,
				size = UDim2.fromOffset(width, 60),
				position = x,
				textSize = 26,
				onClick = onClick,
				parent = row,
			})
		end
		stepper("−", UDim2.fromOffset(0, 0), 60, function()
			quantity = math.max(1, quantity - 1)
			refresh()
		end)
		C.title(tostring(quantity), 34, Theme.Colors.Text, {
			Size = UDim2.new(1, -220, 0, 54),
			Position = UDim2.fromOffset(70, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = row,
		})
		stepper("+", UDim2.new(1, -150, 0, 0), 60, function()
			quantity = math.min(maxQty, quantity + 1)
			refresh()
		end)
		stepper("MAX", UDim2.new(1, -80, 0, 0), 80, function()
			quantity = maxQty
			refresh()
		end)
	end

	C.label({
		Text = `Total: {coins(withBonus(unitPrice * quantity))}{if withBonus(1000) > 1000
			then ` <font color="#ff5ec8">(+{math.floor((withBonus(1000) - 1000) / 10 + 0.5)}% lost pages)</font>`
			else ""}`,
		RichText = true,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 1, -130),
		Parent = detail,
	})
	C.button({
		text = "SELL",
		color = Theme.Colors.Yellow,
		size = UDim2.new(1, -40, 0, 74),
		position = UDim2.new(0, 20, 1, -92),
		textSize = 34,
		depth = 8,
		onClick = function()
			onSell(quantity)
		end,
		parent = detail,
	})
end

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	for tab, container in tabButtons do
		C.setButtonColor(container, if currentTab == tab then Theme.Colors.Yellow else Theme.Colors.Tile)
	end
	tabFaces.Materials.Text = `MATERIALS ({#state.stacks})`
	tabFaces.Items.Text = `ITEMS ({#state.items})`
	local total = materialsTotal(state)
	sellAllFace.Text = if total > 0 then `SELL ALL MATERIALS · {total}` else "NOTHING TO SELL"
	C.setButtonColor(sellAllContainer, if total > 0 then Theme.Colors.Green else Theme.Colors.Tile)

	clear(grid)
	clear(detail)
	local count = 0
	local found = false
	if currentTab == "Materials" then
		local stacks = table.clone(state.stacks)
		table.sort(stacks, function(a, b)
			return a.price * a.qty > b.price * b.qty
		end)
		for i, stack in stacks do
			count += 1
			local selected = selectedKey == stack.id
			found = found or selected
			C.tile({
				size = UDim2.fromOffset(100, 100),
				icon = stack.icon,
				name = stack.name,
				colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
				count = tostring(stack.qty),
				borderColor = if selected then Theme.Colors.Yellow else nil,
				layoutOrder = i,
				onClick = function()
					selectedKey = stack.id
					quantity = stack.qty
					refresh()
				end,
				parent = grid,
			})
			if selected then
				showDetail(
					stack.name,
					stack.icon,
					stack.baseId,
					Theme.Colors.Text,
					stack.price,
					stack.qty,
					function(qty)
						sell({ stacks = { [stack.id] = qty } })
					end
				)
			end
		end
	else
		local items = table.clone(state.items)
		table.sort(items, function(a, b)
			return a.price > b.price
		end)
		for i, item in items do
			count += 1
			local selected = selectedKey == item.uid
			found = found or selected
			C.tile({
				size = UDim2.fromOffset(100, 100),
				icon = item.icon,
				name = item.name,
				colorKey = item.category,
				count = if item.equipped then "IN USE" elseif item.locked then "SAFE" else nil,
				borderColor = if selected then Theme.Colors.Yellow else nil,
				bottomBar = Theme.rarityColor(item.rarity),
				layoutOrder = i,
				onClick = function()
					selectedKey = item.uid
					quantity = 1
					refresh()
				end,
				parent = grid,
			})
			if selected then
				local rarity = Rarities.ById[item.rarity]
				showDetail(
					`{rarity and rarity.name or ""} {item.name}`,
					item.icon,
					item.category,
					Theme.rarityColor(item.rarity),
					item.price,
					1,
					function()
						sell({ items = { item.uid } })
					end,
					if item.equipped
						then "This item is equipped. Equip another one first!"
						elseif item.locked then "This item is protected. Open your bag to unlock it."
						else nil
				)
			end
		end
	end
	for i = count + 1, math.max(21, count + (7 - count % 7) % 7) do
		C.tile({ size = UDim2.fromOffset(100, 100), name = "Empty", empty = true, layoutOrder = i, parent = grid })
	end
	if not found then
		C.label({
			Text = if count > 0 then "Tap something to sell it" else "Nothing to sell. Go mine or forge something!",
			TextSize = 20,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -40, 0, 80),
			Position = UDim2.new(0, 20, 0.5, -40),
			Parent = detail,
		})
	end
end

local function build()
	local window = C.window({
		title = "MERCHANT",
		color = Theme.Colors.Yellow,
		size = Vector2.new(1220, 640),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	local tabs = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(500, 62),
		Position = UDim2.fromOffset(0, 4),
		Parent = body,
	}, { C.list(Enum.FillDirection.Horizontal, 12) })
	for i, tab in { "Materials", "Items" } :: { Tab } do
		local container, face = C.button({
			text = string.upper(tab),
			color = Theme.Colors.Tile,
			size = UDim2.fromOffset(230, 56),
			textSize = 24,
			radius = 14,
			onClick = function()
				currentTab = tab
				selectedKey = nil
				refresh()
			end,
			parent = tabs,
		})
		container.LayoutOrder = i
		tabButtons[tab] = container
		tabFaces[tab] = face
	end
	sellAllContainer, sellAllFace = C.button({
		text = "SELL ALL MATERIALS",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(300, 56),
		position = UDim2.fromOffset(494, 4),
		textSize = 22,
		radius = 14,
		onClick = sellAllMaterials,
		parent = body,
	})

	grid = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 800, 1, -84),
		Position = UDim2.fromOffset(-6, 78),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = body,
	}, {
		C.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(100, 100),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		C.padding(10, 6, 10, 6),
	})

	detail = C.section({ Size = UDim2.new(0, 350, 1, 0), Position = UDim2.new(1, -350, 0, 0), Parent = body })

	UIController.registerWindow("Merchant", window.frame, function()
		refresh()
	end)
end

function MerchantController:Init()
	build()
end

function MerchantController:Start()
	ClientState.onChanged(function()
		if UIController.isOpen("Merchant") then
			refresh()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "MerchantPrompt" then
			UIController.open("Merchant")
		end
	end)
end

return MerchantController
