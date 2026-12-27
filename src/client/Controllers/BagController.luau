--!strict
-- Sac, en trois colonnes qui se lisent de gauche à droite :
--   1. ce que je porte : personnage, 4 emplacements, bouton EQUIP BEST, statistiques, place dans le sac
--   2. ce que je possède : onglets GEAR (filtres et tri), MATERIALS (groupes) et BOOSTS
--   3. la fiche de ce qui est sélectionné, avec les actions possibles
-- Le client affiche et demande ; le serveur vérifie chaque action (Equip, Protect, Salvage, UseConsumable).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Cards = require(UI:WaitForChild("Cards"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local Novelty = require(script.Parent.Parent:WaitForChild("Novelty"))
local RobuxStore = require(script.Parent.Parent:WaitForChild("RobuxStore"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local LuckyShopController = require(script.Parent:WaitForChild("LuckyShopController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local RecipeBookController = require(script.Parent:WaitForChild("RecipeBookController"))
local Config = ReplicatedStorage:WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local Rarities = require(Config:WaitForChild("Rarities"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))

local WINDOW = "Bag"

type Tab = "Gear" | "Materials" | "Boosts"
type Filter = "ALL" | "TOOLS" | "WEAPONS" | "TRINKETS"
type Sort = "RARITY" | "POWER" | "NEWEST"

local TABS: { { id: Tab, label: string, prefix: string } } = {
	{ id = "Gear", label = "GEAR", prefix = "item:" },
	{ id = "Materials", label = "MATERIALS", prefix = "stack:" },
	{ id = "Boosts", label = "BOOSTS", prefix = "boost:" },
}
local FILTERS: { { id: Filter, width: number, category: string? } } = {
	{ id = "ALL", width = 58 },
	{ id = "TOOLS", width = 84, category = "Tool" },
	{ id = "WEAPONS", width = 106, category = "Weapon" },
	{ id = "TRINKETS", width = 108, category = "Trinket" },
}
local NEXT_SORT: { [Sort]: Sort } = { RARITY = "POWER", POWER = "NEWEST", NEWEST = "RARITY" }
-- Emplacements autour du personnage
local SLOTS: { { id: string, label: string, sample: string, side: number, row: number } } = {
	{ id = "Pickaxe", label = "PICKAXE", sample = "StonePickaxe", side = 0, row = 0 },
	{ id = "Axe", label = "AXE", sample = "CopperAxe", side = 0, row = 1 },
	{ id = "Weapon", label = "WEAPON", sample = "WoodenSword", side = 1, row = 0 },
	{ id = "Trinket", label = "TRINKET", sample = "", side = 1, row = 1 },
}
local SLOT_USE: { [string]: string } = {
	Pickaxe = "Ore, stone and crystals",
	Axe = "Wood",
	Weapon = "In hand when idle",
	Trinket = "Always worn",
}
local TILE = Vector2.new(92, 92)

local BagController = {}

local currentTab: Tab = "Gear"
local filter: Filter = "ALL"
local sort: Sort = "RARITY"
local selectedKey: string? = nil -- « item:uid », « stack:id » ou « boost:id »
local confirming: string? = nil -- recyclage : objet dont on attend la confirmation
local waiting = false -- une demande est partie au serveur

local tabButtons: { [Tab]: { container: Frame, face: TextButton, dot: Frame } } = {}
local slotHolder: Frame
local viewport: ViewportFrame
local statHolder: Frame
local spaceLabel: TextLabel
local moreSpace: Frame -- « + » vers le grand sac de la boutique Robux
local spaceFill: Frame
local filterRow: Frame
local list: ScrollingFrame
local detail: Frame

local refresh: () -> ()

local function variantColor(variant: string): Color3?
	if variant == "Pure" then
		return Theme.Colors.Pure
	elseif variant == "Ancient" then
		return Theme.Colors.Ancient
	end
	return nil
end

local function rarityIndex(id: string): number
	local rarity = Rarities.ById[id]
	return if rarity then rarity.index else 0
end

local function formatDamage(damage: number): string
	return if damage == math.floor(damage) then tostring(damage) else string.format("%.1f", damage)
end

local function equippedIn(state: ClientState.State, slot: string?): ClientState.Item?
	local uid = slot and state.equipped[slot]
	for _, item in state.items do
		if uid and item.uid == uid then
			return item
		end
	end
	return nil
end

local function isUpgrade(state: ClientState.State, item: ClientState.Item): boolean
	if item.equipped or not item.slot or item.slot == "Trinket" then
		return false
	end
	local current = equippedIn(state, item.slot)
	return current == nil or item.damage > current.damage + 0.05
end

local function choose(key: string)
	selectedKey = key
	confirming = nil
	Novelty.clear(key)
	SoundController.play("Collect")
	refresh()
end

-- ===== Demandes au serveur =====

local function call(name: string, argument: string): any
	if waiting then
		return nil
	end
	waiting = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(name) :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer(argument)
	end)
	waiting = false
	return if ok and typeof(result) == "table" then result else nil
end

local function report(result: any, sound: string)
	if result and result.ok then
		SoundController.play(sound)
		if result.message then
			UIController.toast(result.message, Theme.Colors.Green)
		end
	elseif result and result.message then
		SoundController.play("Error")
		UIController.toast(result.message, Theme.Colors.Orange)
	end
end

local function salvage(item: ClientState.Item)
	if confirming ~= item.uid then
		confirming = item.uid
		refresh()
		task.delay(3, function()
			if confirming == item.uid then
				confirming = nil
				if UIController.isOpen(WINDOW) then
					refresh()
				end
			end
		end)
		return
	end
	confirming = nil
	report(call("Salvage", item.uid), "Break")
end

local function useBoost(consumable: ClientState.Consumable)
	local result = call("UseConsumable", consumable.id)
	if not result then
		return
	end
	local used = result.status == "Used"
	SoundController.play(if used then "Reveal" else "Error")
	if result.message or used then
		UIController.toast(result.message or "Activated!", if used then Theme.Colors.Green else Theme.Colors.Red)
	end
end

-- ===== Colonne 1 : ce que je porte =====

-- Copie du personnage dans la vitrine (refaite à chaque ouverture : tenue et outil changent)
local function refreshCharacter()
	viewport:ClearAllChildren()
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local previous = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = previous
	for _, child in copy:GetDescendants() do
		if child:IsA("LuaSourceContainer") or child:IsA("Sound") or child:IsA("BillboardGui") then
			child:Destroy()
		end
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = world
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.CFrame = CFrame.lookAt(Vector3.new(-2.2, 1.2, -10.5), Vector3.new(0, 0.1, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function sampleIcon(state: ClientState.State, id: string): string?
	for _, entry in state.book.entries do
		if entry.id == id then
			return entry.icon
		end
	end
	return nil
end

local function refreshWorn(state: ClientState.State)
	Cards.clear(slotHolder)
	for _, def in SLOTS do
		local item = equippedIn(state, def.id)
		local key = if item then `item:{item.uid}` else nil
		local color = if item then Theme.rarityColor(item.rarity) else nil
		local tile = C.tile({
			size = UDim2.fromOffset(74, 74),
			name = def.label,
			icon = item and item.icon,
			colorKey = item and item.category,
			empty = item == nil,
			borderColor = if key and key == selectedKey then Theme.Colors.Text else color,
			onClick = function()
				if key then
					currentTab = "Gear"
					choose(key)
				else
					UIController.toast(`Forge something for your {string.lower(def.label)} slot!`, Theme.Colors.Orange)
				end
			end,
			parent = slotHolder,
		})
		tile.Position = UDim2.new(def.side, if def.side == 0 then 0 else -74, 0, def.row * 102)
		if color then
			tile.BackgroundColor3 = Theme.darken(color, 0.55)
		else
			local image = sampleIcon(state, def.sample)
			if image then
				C.new("ImageLabel", {
					BackgroundTransparency = 1,
					Image = image,
					ImageColor3 = Color3.new(0, 0, 0),
					ImageTransparency = 0.5,
					ScaleType = Enum.ScaleType.Fit,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.7, 0.7),
					Parent = tile,
				})
			end
		end
		C.title(def.label, 14, if item then Theme.Colors.Text else Theme.Colors.TextDim, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 4),
			Size = UDim2.fromOffset(90, 16),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = tile,
		})
	end

	Cards.clear(statHolder)
	local pickaxe, axe = equippedIn(state, "Pickaxe"), equippedIn(state, "Axe")
	local potion = ClientState.luckBoost()
	local luck = RarityRoll.luck(ClientState.level("Blacksmith"), potion + ClientState.steadyLuck())
	Cards.stat(statHolder, 1, "Mining", if pickaxe then formatDamage(pickaxe.damage) else "1", Theme.Colors.Yellow)
	Cards.stat(
		statHolder,
		2,
		"Woodcutting",
		if axe
			then formatDamage(axe.damage)
			elseif pickaxe then formatDamage(math.max(1, math.floor(pickaxe.damage * 5 + 0.5) / 10))
			else "1",
		Theme.Colors.Yellow
	)
	Cards.stat(statHolder, 3, "Luck", string.format("×%.2f", luck), Theme.Colors.Green)

	local share = state.bag.used / math.max(1, state.bag.size)
	spaceLabel.Text = `{state.bag.used} / {state.bag.size}`
	spaceLabel.TextColor3 = if share >= 0.9 then Theme.Colors.Red else Theme.Colors.Text
	spaceFill.BackgroundColor3 = if share >= 0.9
		then Theme.Colors.Red
		elseif share >= 0.7 then Theme.Colors.Orange
		else Theme.Colors.Blue
	C.setProgress(spaceFill, share)
	moreSpace.Visible = RobuxStore.status("GamePasses", "BigBag") == "Buy"
end

-- ===== Colonne 2 : ce que je possède =====

local function message(text: string, order: number)
	C.label({
		Text = text,
		TextSize = 19,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -20, 0, 90),
		LayoutOrder = order,
		Parent = list,
	})
end

local function gearList(state: ClientState.State): { ClientState.Item }
	local wanted: string? = nil
	for _, def in FILTERS do
		if def.id == filter then
			wanted = def.category
		end
	end
	local items: { ClientState.Item } = {}
	local position: { [string]: number } = {}
	for i, item in state.items do
		position[item.uid] = i
		if not wanted or item.category == wanted then
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		if sort == "POWER" and a.damage ~= b.damage then
			return a.damage > b.damage
		elseif sort == "RARITY" and a.rarity ~= b.rarity then
			return rarityIndex(a.rarity) > rarityIndex(b.rarity)
		end
		return position[a.uid] > position[b.uid] -- les plus récents d'abord
	end)
	return items
end

local function gearTile(state: ClientState.State, parent: Instance, order: number, item: ClientState.Item)
	local key = `item:{item.uid}`
	local color = Theme.rarityColor(item.rarity)
	local tile = C.tile({
		size = UDim2.fromOffset(TILE.X, TILE.Y),
		icon = item.icon,
		name = item.name,
		colorKey = item.category,
		count = if item.slot and item.slot ~= "Trinket" then formatDamage(item.damage) else nil,
		borderColor = if key == selectedKey then Theme.Colors.Text else color,
		layoutOrder = order,
		onClick = function()
			choose(key)
		end,
		parent = parent,
	})
	tile.BackgroundColor3 = Theme.darken(color, 0.62)
	if item.equipped then
		Cards.corner(tile, "ON", Theme.Colors.Green, Vector2.new(0, 0))
	elseif isUpgrade(state, item) then
		Cards.corner(tile, "▲", Theme.Colors.Green, Vector2.new(0, 0))
	end
	if Novelty.isNew(key) then
		Cards.corner(tile, "NEW", Theme.Colors.Red, Vector2.new(1, 0))
	elseif item.protected then
		Cards.corner(tile, "★", Theme.Colors.Gold, Vector2.new(1, 0))
	end
end

local function refreshGear(state: ClientState.State): { string }
	Cards.clear(filterRow)
	for i, def in FILTERS do
		local button = C.button({
			text = def.id,
			color = if filter == def.id then Theme.Colors.Purple else Theme.Colors.Tile,
			size = UDim2.fromOffset(def.width, 44),
			textSize = 17,
			radius = 12,
			depth = 4,
			onClick = function()
				filter = def.id
				list.CanvasPosition = Vector2.zero
				refresh()
			end,
			parent = filterRow,
		})
		button.LayoutOrder = i
	end
	C.button({
		text = `SORT: {sort}`,
		color = Theme.Colors.Blue,
		size = UDim2.fromOffset(132, 44),
		textSize = 16,
		radius = 12,
		depth = 4,
		onClick = function()
			sort = NEXT_SORT[sort]
			refresh()
		end,
		parent = filterRow,
	}).LayoutOrder =
		9

	local items = gearList(state)
	local keys: { string } = {}
	if #items == 0 then
		message("Nothing here yet. Forge tools and weapons at the anvil!", 1)
		return keys
	end
	local grid = Cards.grid(list, 1, TILE, 9)
	for i, item in items do
		table.insert(keys, `item:{item.uid}`)
		gearTile(state, grid, i, item)
	end
	-- cases vides : on voit que la place est faite pour en avoir d'autres
	for i = #items + 1, math.max(20, math.ceil(#items / 5) * 5) do
		C.tile({ size = UDim2.new(), name = "Empty", empty = true, layoutOrder = i, parent = grid })
	end
	return keys
end

local function refreshMaterials(state: ClientState.State): { string }
	local groups: { { title: string, detail: string, color: Color3, stacks: { ClientState.Stack } } } = {
		{ title = "LUCKY", detail = "more luck at the anvil", color = Theme.Colors.Pure, stacks = {} },
		{ title = "RAW", detail = "from the valley and the mine", color = Theme.Colors.Yellow, stacks = {} },
		{ title = "FORGED", detail = "ingredients for better gear", color = Theme.Colors.Orange, stacks = {} },
	}
	for _, stack in state.stacks do
		local group = if stack.luckPerUnit > 0 then 1 elseif stack.category == "Resource" then 2 else 3
		table.insert(groups[group].stacks, stack)
	end
	local keys: { string } = {}
	for index, group in groups do
		if #group.stacks == 0 then
			continue
		end
		table.sort(group.stacks, function(a, b)
			return if a.price ~= b.price then a.price > b.price else a.name < b.name
		end)
		Cards.heading(list, index * 2, group.title, group.color, group.detail)
		local grid = Cards.grid(list, index * 2 + 1, TILE, 9)
		for i, stack in group.stacks do
			local key = `stack:{stack.id}`
			table.insert(keys, key)
			local color = variantColor(stack.variant)
			local tile = C.tile({
				size = UDim2.fromOffset(TILE.X, TILE.Y),
				icon = stack.icon,
				name = stack.name,
				colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
				count = tostring(stack.qty),
				borderColor = if key == selectedKey then Theme.Colors.Text else color,
				layoutOrder = i,
				onClick = function()
					choose(key)
				end,
				parent = grid,
			})
			if color then
				tile.BackgroundColor3 = Theme.darken(color, 0.7)
			end
			if Novelty.isNew(key) then
				Cards.corner(tile, "NEW", Theme.Colors.Red, Vector2.new(1, 0))
			end
		end
	end
	if #keys == 0 then
		message("Your bag is empty. Break some trees and rocks!", 1)
	end
	return keys
end

local function refreshBoosts(state: ClientState.State): { string }
	local keys: { string } = {}
	for i, consumable in state.consumables do
		local key = `boost:{consumable.id}`
		table.insert(keys, key)
		-- une ligne par boost : il y en a peu, autant lire tout de suite ce qu'ils font
		local row: TextButton = C.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Colors.Tile,
			Size = UDim2.new(1, -14, 0, 88),
			LayoutOrder = i,
			Parent = list,
		}, {
			C.corner(18),
			C.stroke(if key == selectedKey then 4 else 3, if key == selectedKey then Theme.Colors.Text else nil),
		})
		local icon = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(84, 84),
			Position = UDim2.fromOffset(4, 2),
			Parent = row,
		})
		C.icon(icon, consumable.icon, consumable.name, consumable.id)
		C.title(consumable.name, 23, Theme.Colors.Text, {
			Size = UDim2.new(1, -170, 0, 28),
			Position = UDim2.fromOffset(94, 12),
			Parent = row,
		})
		C.label({
			Text = consumable.description,
			TextSize = 16,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -170, 0, 38),
			Position = UDim2.fromOffset(94, 42),
			Parent = row,
		})
		C.title(`×{consumable.qty}`, 28, Theme.Colors.Yellow, {
			Size = UDim2.new(0, 64, 1, 0),
			Position = UDim2.new(1, -78, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		if Novelty.isNew(key) then
			Cards.corner(row, "NEW", Theme.Colors.Red, Vector2.new(1, 0))
		end
		row.Activated:Connect(function()
			choose(key)
		end)
	end
	if #keys == 0 then
		message("No boosts yet. Potions and scrolls come from gifts, orders and the General Store.", 1)
	end
	return keys
end

-- ===== Colonne 3 : fiche =====

local function detailList(top: number, bottom: number): ScrollingFrame
	return Cards.scroll({
		Size = UDim2.new(1, -20, 1, -(top + bottom)),
		Position = UDim2.fromOffset(14, top),
		ScrollBarThickness = 4,
		Parent = detail,
	}, 7)
end

local function showGear(state: ClientState.State, item: ClientState.Item)
	local rarity = Rarities.ById[item.rarity]
	local color = Theme.rarityColor(item.rarity)
	local top = Cards.art(detail, {
		icon = item.icon,
		name = item.name,
		colorKey = item.category,
		color = color,
		nameColor = color:Lerp(Color3.new(1, 1, 1), 0.25),
		tag = string.upper(rarity and rarity.name or item.rarity),
		kind = if item.slot then string.upper(item.slot) else nil,
	})
	local rows = detailList(top, 152)
	if item.slot and item.slot ~= "Trinket" then
		local text = formatDamage(item.damage)
		local current = equippedIn(state, item.slot)
		if not item.equipped then
			local diff = item.damage - (if current then current.damage else 1)
			if math.abs(diff) >= 0.05 then
				text ..= string.format(
					'  <font color="%s">%s %s</font>',
					if diff > 0 then "#44d354" else "#ff5a5a",
					if diff > 0 then "▲" else "▼",
					formatDamage(math.floor(math.abs(diff) * 10 + 0.5) / 10)
				)
			end
		end
		Cards.stat(rows, 1, "Power", text, Theme.Colors.Yellow)
	end
	if item.power then
		Cards.box(rows, 2, "UNIQUE POWER", item.power, Theme.Colors.Pink)
	end
	for i, traitId in item.traits do
		Cards.trait(rows, 10 + i, traitId)
	end
	if #item.traits == 0 and not item.power then
		Cards.box(rows, 20, nil, "No traits. Higher rarities roll more of them!", Theme.Colors.TextDim)
	end
	if item.slot then
		Cards.stat(rows, 30, "Use", SLOT_USE[item.slot] or "", Theme.Colors.TextDim)
	end
	Cards.stat(rows, 31, "Worth", `{item.price} coins`, Theme.Colors.Gold)

	C.button({
		text = if item.equipped then "EQUIPPED ✓" else "EQUIP",
		color = if item.equipped then Theme.Colors.Tile else Theme.Colors.Green,
		size = UDim2.new(1, -28, 0, 70),
		position = UDim2.new(0, 14, 1, -142),
		textSize = 32,
		onClick = function()
			if not item.equipped then
				report(call("Equip", item.uid), "Buy")
			end
		end,
		parent = detail,
	})
	C.button({
		text = if item.protected then "★ SAFE" else "PROTECT",
		color = if item.protected then Theme.Colors.Gold else Theme.Colors.Tile,
		size = UDim2.new(0.5, -20, 0, 52),
		position = UDim2.new(0, 14, 1, -64),
		textSize = 20,
		onClick = function()
			local result = call("Protect", item.uid)
			if result and result.ok then
				SoundController.play("Collect")
				UIController.toast(
					if result.protected then "Safe: it can't be sold or salvaged" else "No longer protected",
					Theme.Colors.Gold
				)
			end
		end,
		parent = detail,
	})
	local canSalvage = item.salvageable and not item.locked
	C.button({
		text = if confirming == item.uid then "SURE?" else "SALVAGE",
		color = if confirming == item.uid
			then Theme.Colors.Red
			elseif canSalvage then Theme.Colors.Orange
			else Theme.Colors.TileLocked,
		size = UDim2.new(0.5, -20, 0, 52),
		position = UDim2.new(0.5, 6, 1, -64),
		textSize = 20,
		onClick = function()
			if canSalvage then
				salvage(item)
			elseif item.equipped then
				UIController.toast("You are using it! Equip something else first.", Theme.Colors.Orange)
			elseif item.protected then
				UIController.toast("This item is protected.", Theme.Colors.Orange)
			else
				UIController.toast("Too precious to salvage.", Theme.Colors.Orange)
			end
		end,
		parent = detail,
	})
end

local function showMaterial(state: ClientState.State, stack: ClientState.Stack)
	local color = variantColor(stack.variant)
	local top = Cards.art(detail, {
		icon = stack.icon,
		name = stack.name,
		colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
		color = color or (if stack.category == "Resource" then Theme.Colors.Yellow else Theme.Colors.Orange),
		nameColor = color,
		tag = if stack.variant ~= "Normal" then string.upper(stack.variant) else nil,
		kind = if stack.category == "Resource" then "RAW" else "FORGED",
	})
	local recipe: ClientState.BookEntry? = nil
	local uses: { ClientState.BookEntry } = {}
	for _, entry in state.book.entries do
		if entry.id == stack.baseId then
			recipe = entry
		end
		for _, ingredient in entry.ingredients do
			if ingredient.id == stack.baseId then
				table.insert(uses, entry)
			end
		end
	end
	local rows = detailList(top, if recipe then 84 else 14)
	Cards.stat(rows, 1, "You have", tostring(stack.qty), Theme.Colors.Yellow)
	if stack.luckPerUnit > 0 then
		Cards.stat(rows, 2, "Luck at the anvil", string.format("+%.2f each", stack.luckPerUnit), Theme.Colors.Green)
	end
	Cards.stat(rows, 3, "Worth", `{stack.price} each`, Theme.Colors.Gold)
	local source = if stack.category == "Resource" then Cards.sourceOf(stack.baseId) else nil
	if source then
		Cards.box(rows, 4, "FOUND IN", source, Theme.Colors.Green)
	end
	if #uses > 0 then
		Cards.heading(rows, 5, "USED FOR", Theme.Colors.Text, "tap to see the recipe")
		local grid = Cards.grid(rows, 6, Vector2.new(66, 66), 8)
		for i, entry in uses do
			C.tile({
				size = UDim2.new(),
				icon = entry.icon,
				name = entry.name,
				colorKey = entry.category,
				borderColor = if entry.hidden then Theme.Colors.Pink else nil,
				layoutOrder = i,
				onClick = function()
					RecipeBookController.openAt(entry.id)
				end,
				parent = grid,
			})
		end
	end
	if recipe then
		local id = recipe.id
		C.button({
			text = "SEE RECIPE",
			color = Theme.Colors.Purple,
			size = UDim2.new(1, -28, 0, 62),
			position = UDim2.new(0, 14, 1, -74),
			textSize = 26,
			onClick = function()
				RecipeBookController.openAt(id)
			end,
			parent = detail,
		})
	end
end

local function showBoost(consumable: ClientState.Consumable)
	local kind = Consumables.ById[consumable.id].kind
	local top = Cards.art(detail, {
		icon = consumable.icon,
		name = consumable.name,
		colorKey = consumable.id,
		color = if kind == "HintScroll"
			then Theme.Colors.Purple
			elseif kind == "OilFlask" then Theme.Colors.Orange
			else Theme.Colors.Green,
		kind = "BOOST",
	})
	local rows = detailList(top, 100)
	Cards.stat(rows, 1, "You have", tostring(consumable.qty), Theme.Colors.Yellow)
	Cards.box(rows, 2, nil, consumable.description, Theme.Colors.Text)
	local bonus, remaining = ClientState.luckBoost()
	if remaining > 0 and kind == "LuckPotion" then
		Cards.box(
			rows,
			3,
			"ACTIVE POTION",
			string.format("+%.2f luck, %s left", bonus, ClientState.formatDuration(remaining)),
			Theme.Colors.Green
		)
	end
	C.button({
		text = if consumable.usable then "USE" else "FOR THE DEPTHS",
		color = if consumable.usable then Theme.Colors.Green else Theme.Colors.Tile,
		size = UDim2.new(1, -28, 0, 76),
		position = UDim2.new(0, 14, 1, -88),
		textSize = if consumable.usable then 36 else 26,
		onClick = if consumable.usable
			then function()
				useBoost(consumable)
			end
			else nil,
		parent = detail,
	})
end

local function refreshDetail(state: ClientState.State)
	Cards.clear(detail)
	for _, item in state.items do
		if selectedKey == `item:{item.uid}` then
			showGear(state, item)
			return
		end
	end
	for _, stack in state.stacks do
		if selectedKey == `stack:{stack.id}` then
			showMaterial(state, stack)
			return
		end
	end
	for _, consumable in state.consumables do
		if selectedKey == `boost:{consumable.id}` then
			showBoost(consumable)
			return
		end
	end
	C.label({
		Text = "Tap something to see what it does",
		TextSize = 20,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 80),
		Position = UDim2.new(0, 20, 0.5, -40),
		Parent = detail,
	})
end

-- ===== Rafraîchissement =====

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	local counts = { Gear = #state.items, Materials = #state.stacks, Boosts = #state.consumables }
	for _, tab in TABS do
		local button = tabButtons[tab.id]
		C.setButtonColor(button.container, if currentTab == tab.id then Theme.Colors.Blue else Theme.Colors.Tile)
		button.face.Text = `{tab.label} {counts[tab.id]}`
		button.dot.Visible = Novelty.count(tab.prefix) > 0
	end
	local scroll = list.CanvasPosition
	Cards.clear(list)
	local gear = currentTab == "Gear"
	filterRow.Visible = gear
	list.Position = UDim2.fromOffset(0, if gear then 118 else 70)
	list.Size = UDim2.new(1, 0, 1, if gear then -118 else -70)
	local draw = if gear then refreshGear elseif currentTab == "Materials" then refreshMaterials else refreshBoosts
	local keys = draw(state)
	-- toujours une fiche à lire : à défaut, la première case
	if #keys > 0 and (not selectedKey or not table.find(keys, selectedKey)) then
		selectedKey = keys[1]
		Cards.clear(list)
		draw(state)
	elseif #keys == 0 then
		selectedKey = nil
	end
	list.CanvasPosition = scroll
	refreshWorn(state)
	refreshDetail(state)
end

-- ===== Construction =====

local function build()
	local window = C.window({
		title = "YOUR BAG",
		color = Theme.Colors.Blue,
		size = Vector2.new(1220, 664),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	-- 1. Ce que je porte
	local worn = C.section({ Size = UDim2.new(0, 274, 1, 0), Parent = body })
	viewport = C.new("ViewportFrame", {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 180, 220),
		LightColor = Color3.fromRGB(255, 244, 220),
		LightDirection = Vector3.new(0.6, -0.7, 0.8),
		Size = UDim2.fromOffset(150, 214),
		Position = UDim2.new(0.5, 0, 0, 6),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = worn,
	})
	slotHolder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -28, 0, 200),
		Position = UDim2.fromOffset(14, 16),
		Parent = worn,
	})
	C.button({
		text = "EQUIP BEST",
		color = Theme.Colors.Green,
		size = UDim2.new(1, -28, 0, 56),
		position = UDim2.fromOffset(14, 228),
		textSize = 24,
		onClick = function()
			report(call("Equip", "best"), "Buy")
		end,
		parent = worn,
	})
	statHolder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 0, 140),
		Position = UDim2.fromOffset(14, 298),
		Parent = worn,
	}, { C.list(Enum.FillDirection.Vertical, 6) })
	C.title("BAG SPACE", 19, Theme.Colors.TextDim, {
		Size = UDim2.new(1, -28, 0, 24),
		Position = UDim2.new(0, 16, 1, -102),
		Parent = worn,
	})
	spaceLabel = C.title("", 21, Theme.Colors.Text, {
		Size = UDim2.new(1, -90, 0, 24),
		Position = UDim2.new(0, 16, 1, -102),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = worn,
	})
	moreSpace = C.button({
		text = "+",
		color = Theme.Colors.Yellow,
		size = UDim2.fromOffset(50, 50),
		position = UDim2.new(1, -14, 1, -104),
		anchor = Vector2.new(1, 0),
		textSize = 32,
		radius = 14,
		onClick = function()
			LuckyShopController.show("BigBag")
		end,
		parent = worn,
	})
	local _, fill = C.progress(Theme.Colors.Blue, {
		Size = UDim2.new(1, -86, 0, 18),
		Position = UDim2.new(0, 14, 1, -72),
		Parent = worn,
	})
	spaceFill = fill
	C.label({
		Text = "Materials only. Bigger bags at the General Store!",
		TextSize = 15,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -28, 0, 36),
		Position = UDim2.new(0, 14, 1, -46),
		Parent = worn,
	})

	-- 2. Ce que je possède
	local middle = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 526, 1, 0),
		Position = UDim2.fromOffset(292, 0),
		Parent = body,
	})
	local tabs = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 58),
		Parent = middle,
	}, { C.list(Enum.FillDirection.Horizontal, 10) })
	for i, tab in TABS do
		local container, face = C.button({
			text = tab.label,
			color = Theme.Colors.Tile,
			size = UDim2.fromOffset(if tab.id == "Materials" then 192 else 152, 58),
			textSize = 23,
			onClick = function()
				if currentTab ~= tab.id then
					currentTab = tab.id
					selectedKey = nil
					list.CanvasPosition = Vector2.zero
					SoundController.play("Collect")
				end
				refresh()
			end,
			parent = tabs,
		})
		container.LayoutOrder = i
		local dot = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Red,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -6, 0, 6),
			Size = UDim2.fromOffset(18, 18),
			Visible = false,
			ZIndex = 5,
			Parent = container,
		}, { C.corner(999), C.stroke(3) })
		tabButtons[tab.id] = { container = container, face = face, dot = dot }
	end
	filterRow = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 68),
		Parent = middle,
	}, { C.list(Enum.FillDirection.Horizontal, 8) })
	list = Cards.scroll({ Parent = middle }, 8)

	-- 3. Fiche
	detail = C.section({ Size = UDim2.new(0, 330, 1, 0), Position = UDim2.new(1, -330, 0, 0), Parent = body })

	UIController.registerWindow(WINDOW, window.frame, function()
		refreshCharacter()
		refresh()
	end)
end

function BagController:Init()
	build()
end

function BagController:Start()
	local wasOpen = false
	UIController.onWindowChanged(function(name)
		if wasOpen and name ~= WINDOW then
			-- sac refermé : tout ce qu'il contenait a été vu
			for _, tab in TABS do
				Novelty.clearAll(tab.prefix)
			end
		end
		wasOpen = name == WINDOW
	end)
	ClientState.onChanged(function()
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end)
end

return BagController
