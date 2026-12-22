--!strict
-- Sac (inventaire) : onglets MATERIALS (ressources et intermédiaires), ITEMS (objets forgés) et BOOSTS
-- (consommables : potions, parchemins, avec un bouton USE),
-- grille de cases et fiche détaillée (rareté, traits, bonus de chance des ressources Pures / Anciennes).
-- Pas de maquette dédiée : même style que l'établi et le livre.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local Config = ReplicatedStorage:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Traits = require(Config:WaitForChild("Traits"))

local useRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseConsumable") :: RemoteFunction
local equipRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Equip") :: RemoteFunction
local salvageRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Salvage") :: RemoteFunction

local SLOT_LABEL: { [string]: string } = {
	Pickaxe = "PICKAXE · ore, stone, crystals",
	Axe = "AXE · wood",
	Weapon = "WEAPON · in hand when idle",
	Trinket = "TRINKET · always worn",
}

type Tab = "Materials" | "Items" | "Boosts"

local CATEGORY_LABEL: { [string]: string } = {
	Resource = "RESOURCE",
	Intermediate = "MATERIAL",
	Weapon = "WEAPON",
	Tool = "TOOL",
	Trinket = "TRINKET",
	Consumable = "BOOST",
}

local BagController = {}

local currentTab: Tab = "Materials"
local selectedKey: string? = nil -- id de pile ou uid d'objet

local tabButtons: { [Tab]: Frame } = {}
local tabFaces: { [Tab]: TextButton } = {}
local grid: ScrollingFrame
local detail: Frame

local refresh: () -> ()

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function variantColor(variant: string): Color3?
	if variant == "Pure" then
		return Theme.Colors.Pure
	elseif variant == "Ancient" then
		return Theme.Colors.Ancient
	end
	return nil
end

local function sortedItems(state: ClientState.State): { ClientState.Item }
	local items = table.clone(state.items)
	table.sort(items, function(a, b)
		local ra, rb = Rarities.ById[a.rarity], Rarities.ById[b.rarity]
		local ia, ib = if ra then ra.index else 0, if rb then rb.index else 0
		if ia ~= ib then
			return ia > ib -- les plus rares d'abord
		end
		return a.name < b.name
	end)
	return items
end

local function sortedStacks(state: ClientState.State): { ClientState.Stack }
	local stacks = table.clone(state.stacks)
	table.sort(stacks, function(a, b)
		if a.category ~= b.category then
			return a.category == "Resource"
		end
		return a.name < b.name
	end)
	return stacks
end

local function header(name: string, color: Color3, category: string, icon: string?, colorKey: string?)
	local iconArea = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(150, 150),
		Position = UDim2.new(0.5, 0, 0, 24),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = detail,
	})
	C.icon(iconArea, icon, name, colorKey)
	C.title(string.upper(name), 32, color, {
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.fromOffset(10, 184),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = detail,
	})
	C.label({
		Text = CATEGORY_LABEL[category] or category,
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 226),
		Parent = detail,
	})
end

local function formatDamage(damage: number): string
	return if damage == math.floor(damage) then tostring(damage) else string.format("%.1f", damage)
end

local equipping = false

local function equipItem(item: ClientState.Item)
	if equipping then
		return
	end
	equipping = true
	local ok, result = pcall(function()
		return equipRemote:InvokeServer(item.uid)
	end)
	equipping = false
	if ok and typeof(result) == "table" and result.ok then
		SoundController.play("Buy")
		UIController.toast(result.message or "Equipped!", Theme.Colors.Green)
	elseif ok and typeof(result) == "table" and result.message then
		SoundController.play("Error")
		UIController.toast(result.message, Theme.Colors.Red)
	end
end

-- Recyclage : un premier appui demande confirmation, le second détruit l'objet
local confirming: string? = nil

local function salvageItem(item: ClientState.Item)
	if confirming ~= item.uid then
		confirming = item.uid
		refresh()
		task.delay(3, function()
			if confirming == item.uid then
				confirming = nil
				if UIController.isOpen("Bag") then
					refresh()
				end
			end
		end)
		return
	end
	confirming = nil
	local ok, result = pcall(function()
		return salvageRemote:InvokeServer(item.uid)
	end)
	if ok and typeof(result) == "table" and result.message then
		SoundController.play(if result.ok then "Break" else "Error")
		UIController.toast(
			if result.ok then `Salvaged: {result.message}` else result.message,
			if result.ok then Theme.Colors.Green else Theme.Colors.Red
		)
	end
end

-- Dégâts de l'objet, comparés à celui déjà équipé au même emplacement
local function damageLine(item: ClientState.Item): string
	local slot = item.slot :: string
	if slot == "Trinket" then
		return `{SLOT_LABEL[slot]}\nIts effect works while equipped`
	end
	local line = `{SLOT_LABEL[slot] or slot}\nDAMAGE <font color="#ffc21f">{formatDamage(item.damage)}</font>`
	local state = ClientState.current
	local currentUid = state and state.equipped[slot]
	if state and currentUid and currentUid ~= item.uid then
		for _, other in state.items do
			if other.uid == currentUid then
				local diff = item.damage - other.damage
				if math.abs(diff) >= 0.05 then
					line ..= string.format(
						' <font color="%s">(%s%s vs equipped)</font>',
						if diff > 0 then "#44d354" else "#ff5a5a",
						if diff > 0 then "+" else "-",
						formatDamage(math.floor(math.abs(diff) * 10 + 0.5) / 10)
					)
				end
			end
		end
	end
	return line
end

local function showItem(item: ClientState.Item)
	local rarity = Rarities.ById[item.rarity]
	local color = Theme.rarityColor(item.rarity)
	header(item.name, color, item.category, item.icon, item.category)
	local chip = C.chip(string.upper(rarity and rarity.name or item.rarity), color, 20, detail)
	chip.Position = UDim2.new(0.5, 0, 0, 256)
	chip.AnchorPoint = Vector2.new(0.5, 0)

	local top = 306
	local bottom = 14
	if item.slot then
		C.label({
			Text = damageLine(item),
			RichText = true,
			TextSize = 19,
			TextWrapped = true,
			LineHeight = 1.15,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -24, 0, 50),
			Position = UDim2.fromOffset(12, 300),
			Parent = detail,
		})
		top = 356
		bottom = 100
		local canSalvage = item.salvageable and not item.equipped
		if canSalvage then
			local sure = confirming == item.uid
			C.button({
				text = if sure then "SURE?" else "SALVAGE",
				color = if sure then Theme.Colors.Red else Theme.Colors.Tile,
				size = UDim2.fromOffset(130, 70),
				position = UDim2.new(1, -16, 1, -18),
				anchor = Vector2.new(1, 1),
				textSize = 21,
				onClick = function()
					salvageItem(item)
				end,
				parent = detail,
			})
		end
		C.button({
			text = if item.equipped then "EQUIPPED" else "EQUIP",
			color = if item.equipped then Theme.Colors.Tile else Theme.Colors.Green,
			size = if canSalvage then UDim2.new(1, -172, 0, 70) else UDim2.new(1, -32, 0, 70),
			position = UDim2.new(0, 16, 1, -18),
			anchor = Vector2.new(0, 1),
			textSize = 32,
			onClick = if item.equipped
				then nil
				else function()
					equipItem(item)
				end,
			parent = detail,
		})
	end

	-- liste déroulante : un Mythique a jusqu'à 3 traits, la place manque au-dessus du bouton EQUIP
	local list = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -32, 1, -(top + bottom)),
		Position = UDim2.fromOffset(16, top),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = detail,
	}, { C.list(Enum.FillDirection.Vertical, 8) })
	if item.power then
		local power = C.label({
			Text = `<font color="#ff5ec8">UNIQUE POWER</font>\n{item.power}`,
			TextSize = 17,
			TextWrapped = true,
			BackgroundTransparency = 0.3,
			BackgroundColor3 = Theme.Colors.Tile,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = -1,
			Parent = list,
		})
		C.corner(14).Parent = power
		C.padding(8, 12).Parent = power
	end
	if #item.traits == 0 then
		C.label({
			Text = "No traits. Higher rarities roll more traits!",
			TextSize = 18,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 50),
			Parent = list,
		})
	end
	for i, traitId in item.traits do
		local trait = Traits.ById[traitId]
		local row = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Tile,
			BackgroundTransparency = 0.3,
			Size = UDim2.new(1, 0, 0, 52),
			LayoutOrder = i,
			Parent = list,
		}, { C.corner(14), C.padding(6, 12, 6, 12) })
		C.title(string.upper(trait and trait.name or traitId), 20, Theme.Colors.Yellow, {
			Size = UDim2.new(1, 0, 0, 22),
			Parent = row,
		})
		C.label({
			Text = trait and trait.description or "",
			TextSize = 16,
			TextColor3 = Theme.Colors.TextDim,
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.fromOffset(0, 22),
			Parent = row,
		})
	end
end

local function showStack(stack: ClientState.Stack)
	local color = variantColor(stack.variant) or Theme.Colors.Text
	header(
		stack.name,
		color,
		stack.category,
		stack.icon,
		if stack.category == "Resource" then stack.baseId else "Intermediate"
	)
	local lines = { `You have <font color="#ffc21f">{stack.qty}</font>` }
	if stack.luckPerUnit > 0 then
		table.insert(
			lines,
			string.format('Luck at the anvil: <font color="#44d354">+%.2f</font> each', stack.luckPerUnit)
		)
	elseif stack.category == "Resource" or stack.category == "Intermediate" then
		table.insert(lines, "Pure and Ancient versions add luck when forging")
	end
	C.label({
		Text = table.concat(lines, "\n"),
		TextSize = 20,
		TextWrapped = true,
		LineHeight = 1.3,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -40, 0, 120),
		Position = UDim2.fromOffset(20, 262),
		Parent = detail,
	})
end

local using = false

local function useConsumable(consumable: ClientState.Consumable)
	if using then
		return
	end
	using = true
	local ok, result = pcall(function()
		return useRemote:InvokeServer(consumable.id)
	end)
	using = false
	if not ok or typeof(result) ~= "table" then
		UIController.toast("Something went wrong, try again.", Theme.Colors.Red)
		return
	end
	if result.status == "Used" then
		UIController.toast(result.message or "Activated!", Theme.Colors.Green)
	elseif result.message then
		UIController.toast(result.message, Theme.Colors.Red)
	end
end

local function showConsumable(consumable: ClientState.Consumable)
	header(consumable.name, Theme.Colors.Text, "Consumable", consumable.icon, consumable.id)
	local lines = { consumable.description, `You have <font color="#ffc21f">{consumable.qty}</font>` }
	local potionBonus, remaining = ClientState.luckBoost()
	if remaining > 0 then
		table.insert(
			lines,
			string.format(
				'<font color="#44d354">Active potion: +%.2f · %s left</font>',
				potionBonus,
				ClientState.formatDuration(remaining)
			)
		)
	end
	C.label({
		Text = table.concat(lines, "\n"),
		TextSize = 20,
		TextWrapped = true,
		LineHeight = 1.3,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -40, 0, 150),
		Position = UDim2.fromOffset(20, 256),
		Parent = detail,
	})
	C.button({
		text = if consumable.usable then "USE" else "SOON",
		color = if consumable.usable then Theme.Colors.Green else Theme.Colors.Tile,
		size = UDim2.new(1, -60, 0, 70),
		position = UDim2.new(0.5, 0, 1, -24),
		anchor = Vector2.new(0.5, 1),
		textSize = 32,
		onClick = if consumable.usable
			then function()
				useConsumable(consumable)
			end
			else nil,
		parent = detail,
	})
end

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	for tab, container in tabButtons do
		C.setButtonColor(container, if currentTab == tab then Theme.Colors.Blue else Theme.Colors.Tile)
	end
	tabFaces.Materials.Text = `MATERIALS {state.bag.used}/{state.bag.size}`
	tabFaces.Items.Text = `ITEMS ({#state.items})`
	tabFaces.Boosts.Text = `BOOSTS ({#state.consumables})`

	clear(grid)
	clear(detail)
	local count = 0
	local selectedFound = false
	if currentTab == "Boosts" then
		for i, consumable in state.consumables do
			count += 1
			local selected = selectedKey == consumable.id
			selectedFound = selectedFound or selected
			C.tile({
				size = UDim2.fromOffset(100, 100),
				icon = consumable.icon,
				name = consumable.name,
				colorKey = consumable.id,
				count = tostring(consumable.qty),
				borderColor = if selected then Theme.Colors.Yellow else nil,
				layoutOrder = i,
				onClick = function()
					selectedKey = consumable.id
					refresh()
				end,
				parent = grid,
			})
			if selected then
				showConsumable(consumable)
			end
		end
	elseif currentTab == "Items" then
		for i, item in sortedItems(state) do
			count += 1
			local selected = selectedKey == item.uid
			selectedFound = selectedFound or selected
			C.tile({
				size = UDim2.fromOffset(100, 100),
				icon = item.icon,
				name = item.name,
				colorKey = item.category,
				borderColor = if selected then Theme.Colors.Yellow elseif item.equipped then Theme.Colors.Green else nil,
				bottomBar = Theme.rarityColor(item.rarity),
				layoutOrder = i,
				onClick = function()
					selectedKey = item.uid
					refresh()
				end,
				parent = grid,
			})
			if selected then
				showItem(item)
			end
		end
	else
		for i, stack in sortedStacks(state) do
			count += 1
			local selected = selectedKey == stack.id
			selectedFound = selectedFound or selected
			C.tile({
				size = UDim2.fromOffset(100, 100),
				icon = stack.icon,
				name = stack.name,
				colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
				count = tostring(stack.qty),
				borderColor = if selected then Theme.Colors.Yellow else variantColor(stack.variant),
				layoutOrder = i,
				onClick = function()
					selectedKey = stack.id
					refresh()
				end,
				parent = grid,
			})
			if selected then
				showStack(stack)
			end
		end
	end
	for i = count + 1, math.max(21, count + (7 - count % 7) % 7) do
		C.tile({ size = UDim2.fromOffset(100, 100), name = "Empty", empty = true, layoutOrder = i, parent = grid })
	end
	if not selectedFound then
		C.label({
			Text = if count > 0
				then "Tap an item to see its details"
				elseif currentTab == "Boosts" then "No boosts yet. Potions and scrolls show up here!"
				else "Nothing here yet. Go mine some ore!",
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
		title = "YOUR BAG",
		color = Theme.Colors.Blue,
		size = Vector2.new(1220, 640),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	local tabs = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(780, 62),
		Position = UDim2.fromOffset(0, 4),
		Parent = body,
	}, { C.list(Enum.FillDirection.Horizontal, 12) })
	for i, tab in { "Materials", "Items", "Boosts" } :: { Tab } do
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

	UIController.registerWindow("Bag", window.frame, function()
		refresh()
	end)
end

function BagController:Init()
	build()
end

function BagController:Start()
	ClientState.onChanged(function()
		if UIController.isOpen("Bag") then
			refresh()
		end
	end)
end

return BagController
