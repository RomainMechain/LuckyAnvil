--!strict
-- Fenêtre de la forge, ouverte seulement depuis une enclume (prompt « Use Anvil »). Trois onglets :
--   FORGE      : on choisit une recette connue, les ingrédients se posent tout seuls, on frappe.
--   REFORGE    : retirer au sort les traits d'un objet (client/ReforgePanel).
--   EXPERIMENT : trois emplacements libres pour deviner les recettes cachées, avec les énigmes déjà entendues.
-- À droite, toujours : les chances de chaque rareté et le détail de la chance.
--
-- Le client ne connaît que les recettes de son livre ; le serveur décide de tout au moment de forger.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local Rarities = require(Config:WaitForChild("Rarities"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local ServerLuck = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerLuck"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local ReforgePanel = require(script.Parent.Parent:WaitForChild("ReforgePanel"))
local ForgeScene = require(script.Parent.Parent:WaitForChild("ForgeScene"))
local DropController = require(script.Parent:WaitForChild("DropController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local WINDOW = "Anvil"
local MAX_SLOTS = 3
local BENCH_DISTANCE = 13
local VARIANT_ORDER: { [string]: number } = { Normal = 1, Pure = 2, Ancient = 3 }

type Tab = "Forge" | "Experiment" | "Reforge"
type Slot = { id: string, qty: number }
type Payload = { [string]: number }
type Status = "Ready" | "Missing" | "Locked"

local TAB_COLORS: { [Tab]: Color3 } =
	{ Forge = Theme.Colors.Orange, Experiment = Theme.Colors.Pink, Reforge = Theme.Colors.Purple }

local CraftController = {}

local tab: Tab = "Forge"
local selectedId: string? = nil
local batch = 1
local useSpecial = false -- poser les ressources Pures / Anciennes en premier
local slots: { Slot } = {}
local closeHint = false
local forging = false
local lastQuest: string? = nil -- quête affichée : quand elle change, on présente sa recette

-- Éléments de la fenêtre
local tabButtons: { [Tab]: Frame } = {}
local leftTitle: TextLabel
local leftList: ScrollingFrame
local leftLayout: UIListLayout
local leftGrid: UIGridLayout
local center: Frame
local oddsTitle: TextLabel
local oddsBox: Frame
local oddsRows: { { percent: TextLabel, fill: Frame } } = {}
local breakdownLabel: TextLabel
local totalLabel: TextLabel
local riddleBox: ScrollingFrame
local scrollButton: Frame
local scrollFace: TextButton

local refresh: () -> ()

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function variantColor(variant: string?): Color3?
	if variant == "Pure" then
		return Theme.Colors.Pure
	elseif variant == "Ancient" then
		return Theme.Colors.Ancient
	end
	return nil
end

-- ===== Recettes =====

local function entryOf(state: ClientState.State, id: string?): ClientState.BookEntry?
	for _, entry in state.book.entries do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

-- Piles possédées d'un type de base ; les Pures et Anciennes d'abord si le joueur le demande
local function stacksOf(state: ClientState.State, baseId: string): { ClientState.Stack }
	local list = {}
	for _, stack in state.stacks do
		if stack.baseId == baseId then
			table.insert(list, stack)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = VARIANT_ORDER[a.variant] or 0, VARIANT_ORDER[b.variant] or 0
		return if useSpecial then ra > rb else ra < rb
	end)
	return list
end

local function owned(state: ClientState.State, baseId: string): number
	local total = 0
	for _, stack in stacksOf(state, baseId) do
		total += stack.qty
	end
	return total
end

-- Ce qui sera posé pour UN exemplaire (nil s'il manque quelque chose), et combien on peut en forger ainsi
local function allocate(state: ClientState.State, entry: ClientState.BookEntry): (Payload?, number)
	local payload: Payload = {}
	local most = Economy.Craft.MaxBatch
	for _, ingredient in entry.ingredients do
		local needed = ingredient.qty
		for _, stack in stacksOf(state, ingredient.id) do
			local take = math.min(needed, stack.qty)
			if take > 0 then
				payload[stack.id] = take
				needed -= take
				most = math.min(most, stack.qty // take)
			end
		end
		if needed > 0 then
			return nil, 0
		end
	end
	return payload, if entry.category == "Intermediate" then math.max(1, most) else 1
end

local function statusOf(state: ClientState.State, entry: ClientState.BookEntry): Status
	if ClientState.level("Blacksmith") < entry.minLevel then
		return "Locked"
	end
	return if allocate(state, entry) then "Ready" else "Missing"
end

-- Utilisés aussi par le livre de recettes : une seule définition de « prêt », « manquant », « verrouillé »
CraftController.statusOf = statusOf
CraftController.owned = owned

local STATUS_ORDER: { [Status]: number } = { Ready = 1, Missing = 2, Locked = 3 }

-- ===== Chances =====

local function luckOf(payload: Payload): number
	local bonus = 0
	for id, qty in payload do
		local stack = ClientState.stack(id)
		if stack then
			bonus += qty * stack.luckPerUnit
		end
	end
	return bonus
end

local function refreshOdds(state: ClientState.State, ingredientBonus: number, noRarity: boolean)
	local minRarity: string? = nil
	for _, entry in state.book.entries do
		if entry.id == selectedId then
			minRarity = entry.minRarity
		end
	end
	local level = ClientState.level("Blacksmith")
	local potionBonus, potionRemaining = ClientState.luckBoost()
	local serverBonus, serverRemaining = ServerLuck.current()
	local bonus = ingredientBonus + potionBonus + ClientState.steadyLuck()
	local probabilities = RarityRoll.odds(level, bonus, state.rerollCommon, ClientState.minRarity(minRarity))
	for i, row in oddsRows do
		local p = probabilities[i]
		row.percent.Text = if noRarity
			then "-"
			elseif
				potionBonus > 0 or serverBonus > 0
			then RarityRoll.formatExact(p) -- chance peut-être achetée : chances exactes
			elseif p < 0.01 then string.format("%.2f%%", p * 100)
			else string.format("%.1f%%", p * 100)
		C.setProgress(row.fill, if noRarity then 0 else p)
	end
	local lines: { string } = {}
	local function line(name: string, value: number)
		if value > 0.0001 then
			table.insert(lines, string.format('%s<font color="#ffffff">  +%.2f</font>', name, value))
		end
	end
	if state.firstItem then
		local rarity = Rarities.ById[Economy.Craft.FirstItemRarity]
		table.insert(
			lines,
			`<font color="#{rarity.color:ToHex()}">FIRST ITEM: {string.upper(rarity.name)} OR BETTER!</font>`
		)
	end
	line(`Smith level {level}`, RarityRoll.luck(level, 0) - 1)
	line("Ingredients", ingredientBonus)
	line("Lost pages", state.secretLuck)
	line("🔥 Anvil heat", state.heat)
	line("Talisman", state.gearLuck)
	line(`Potion ({ClientState.formatDuration(potionRemaining)})`, potionBonus)
	line(`Server luck ({ClientState.formatDuration(serverRemaining)})`, serverBonus)
	breakdownLabel.Text = if noRarity then "Materials have no rarity" else table.concat(lines, "\n")
	local luck = RarityRoll.luck(level, bonus)
	totalLabel.Text = string.format("TOTAL LUCK ×%.2f%s", luck, if luck >= Rarities.Luck.Max then " (MAX)" else "")
	totalLabel.Visible = not noRarity
end

-- ===== Onglet FORGE =====

local forge: (payload: Payload, count: number) -> ()

local function recipeRow(state: ClientState.State, entry: ClientState.BookEntry, order: number)
	local status = statusOf(state, entry)
	local selected = selectedId == entry.id
	local row: TextButton = C.new("TextButton", {
		Name = entry.id,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if selected then Theme.Colors.Tile else Theme.Colors.TileEmpty,
		BackgroundTransparency = if status == "Locked" and not selected then 0.5 else 0,
		Size = UDim2.new(1, -8, 0, 66),
		LayoutOrder = order,
		Parent = leftList,
	}, {
		C.corner(16),
		C.stroke(if selected then 4 else 2, if selected then Theme.Colors.Yellow else Theme.Colors.Outline),
	})
	local icon = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(62, 62),
		Position = UDim2.fromOffset(4, 2),
		Parent = row,
	})
	C.icon(icon, entry.icon, entry.name, entry.category)
	C.title(entry.name, 20, if entry.hidden then Theme.Colors.Pink else Theme.Colors.Text, {
		Size = UDim2.new(1, -166, 1, 0),
		Position = UDim2.fromOffset(70, 0),
		TextWrapped = true,
		Parent = row,
	})
	local text, color = "READY", Theme.Colors.Green
	if status == "Locked" then
		text, color = `LV {entry.minLevel}`, Theme.Colors.TileLocked
	elseif status == "Missing" then
		local have, total = 0, 0
		for _, ingredient in entry.ingredients do
			total += ingredient.qty
			have += math.min(ingredient.qty, owned(state, ingredient.id))
		end
		text, color = `{have}/{total}`, Theme.Colors.Tile
	end
	local chip = C.chip(text, color, 16, row)
	chip.AnchorPoint = Vector2.new(1, 0.5)
	chip.Position = UDim2.new(1, -10, 0.5, 0)
	row.Activated:Connect(function()
		selectedId = entry.id
		batch = 1
		SoundController.play("Collect")
		refresh()
	end)
end

local function refreshRecipeList(state: ClientState.State)
	local entries = table.clone(state.book.entries)
	local positions: { [string]: number } = {}
	for i, entry in entries do
		positions[entry.id] = i
	end
	local ranks: { [string]: number } = {}
	for _, entry in entries do
		ranks[entry.id] = STATUS_ORDER[statusOf(state, entry)]
	end
	table.sort(entries, function(a, b)
		if ranks[a.id] ~= ranks[b.id] then
			return ranks[a.id] < ranks[b.id]
		end
		return positions[a.id] < positions[b.id]
	end)
	for i, entry in entries do
		recipeRow(state, entry, i)
	end
end

local function ingredientRow(state: ClientState.State, parent: Instance, order: number, need: ClientState.Ingredient)
	local have = owned(state, need.id)
	local wanted = need.qty * batch
	local enough = have >= wanted
	local sub = entryOf(state, need.id)
	local row: TextButton = C.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.25,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = order,
		Parent = parent,
	}, { C.corner(14), C.stroke(2, if enough then Theme.Colors.Green else Theme.Colors.Outline) })
	local icon = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(50, 50), Parent = row })
	C.icon(icon, need.icon, need.name, need.id)
	C.title(need.name, 20, Theme.Colors.Text, {
		Size = UDim2.new(1, -230, 1, 0),
		Position = UDim2.fromOffset(56, 0),
		Parent = row,
	})
	C.title(`{have}/{wanted}`, 22, if enough then Theme.Colors.Green else Theme.Colors.Red, {
		Size = UDim2.fromOffset(80, 50),
		Position = UDim2.new(1, -92, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
	-- il manque un intermédiaire : un tap ouvre sa recette
	if sub and not enough then
		local chip = C.chip("MAKE IT ›", Theme.Colors.Orange, 15, row)
		chip.AnchorPoint = Vector2.new(1, 0.5)
		chip.Position = UDim2.new(1, -98, 0.5, 0)
		row.Activated:Connect(function()
			selectedId = sub.id
			batch = 1
			refresh()
		end)
	end
end

local function refreshForge(state: ClientState.State): (number, boolean)
	refreshRecipeList(state)
	local entry = entryOf(state, selectedId)
	if not entry then
		return 0, false
	end
	local payload, most = allocate(state, entry)
	batch = math.clamp(batch, 1, math.max(1, most))
	local status = statusOf(state, entry)
	local isMaterial = entry.category == "Intermediate"

	-- L'objet, sur son halo
	local halo = C.new("Frame", {
		Name = "Result",
		BackgroundColor3 = Theme.darken(if entry.hidden then Theme.Colors.Pink else Theme.Colors.Orange, 0.6),
		Size = UDim2.fromOffset(136, 136),
		Position = UDim2.new(0.5, 0, 0, 16),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = center,
	}, { C.corner(28), C.stroke(5, if entry.hidden then Theme.Colors.Pink else Theme.Colors.Orange) })
	C.icon(halo, entry.icon, entry.name, entry.category)
	C.title(string.upper(entry.name), 30, if entry.hidden then Theme.Colors.Pink else Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 0, 34),
		Position = UDim2.fromOffset(10, 160),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = center,
	})
	C.label({
		Text = entry.power or entry.description,
		TextSize = 17,
		TextColor3 = if entry.power then Theme.Colors.Yellow else Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 38),
		Position = UDim2.fromOffset(20, 194),
		Parent = center,
	})
	local list = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -32, 0, 170),
		Position = UDim2.fromOffset(16, 238),
		Parent = center,
	}, { C.list(Enum.FillDirection.Vertical, 7) })
	local hasSpecial = false
	for i, ingredient in entry.ingredients do
		ingredientRow(state, list, i, ingredient)
		for _, stack in stacksOf(state, ingredient.id) do
			hasSpecial = hasSpecial or stack.variant ~= "Normal"
		end
	end

	-- Réglages au-dessus du bouton : quantité (intermédiaires), ressources spéciales
	local options = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -32, 0, 44),
		Position = UDim2.new(0, 16, 1, -132),
		Parent = center,
	}, {
		C.list(Enum.FillDirection.Horizontal, 8, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	local function small(text: string, width: number, order: number, color: Color3, onClick: () -> ())
		local button = C.button({
			text = text,
			color = color,
			size = UDim2.fromOffset(width, 44),
			textSize = 20,
			radius = 12,
			depth = 4,
			onClick = onClick,
			parent = options,
		})
		button.LayoutOrder = order
	end
	if isMaterial and most > 1 then
		small("-", 44, 1, Theme.Colors.Tile, function()
			batch = math.max(1, batch - 1)
			refresh()
		end)
		C.title(`×{batch}`, 26, Theme.Colors.Yellow, {
			Size = UDim2.fromOffset(56, 44),
			TextXAlignment = Enum.TextXAlignment.Center,
			LayoutOrder = 2,
			Parent = options,
		})
		small("+", 44, 3, Theme.Colors.Tile, function()
			batch = math.min(most, batch + 1)
			refresh()
		end)
		small("MAX", 70, 4, Theme.Colors.Blue, function()
			batch = most
			refresh()
		end)
	end
	if hasSpecial then
		small(
			if useSpecial then "PURE FIRST ✓" else "PURE FIRST",
			150,
			5,
			if useSpecial then Theme.Colors.Green else Theme.Colors.Tile,
			function()
				useSpecial = not useSpecial
				batch = 1
				refresh()
			end
		)
	end

	local text = if forging
		then "..."
		elseif status == "Locked" then `SMITH LEVEL {entry.minLevel}`
		elseif status == "Missing" then "MISSING ITEMS"
		else "FORGE!"
	C.button({
		text = text,
		color = if status == "Ready" and not forging then Theme.Colors.Green else Theme.Colors.Tile,
		size = UDim2.new(1, -48, 0, 74),
		position = UDim2.new(0, 24, 1, -84),
		textSize = if status == "Ready" then 44 else 28,
		depth = 8,
		onClick = function()
			if status == "Ready" and payload then
				forge(payload, batch)
			elseif status == "Locked" then
				UIController.toast(`Forge other things to reach Smith level {entry.minLevel}`, Theme.Colors.Orange)
			else
				UIController.toast("Gather what is missing, then come back!", Theme.Colors.Orange)
			end
		end,
		parent = center,
	})
	return if payload then luckOf(payload) else 0, isMaterial
end

-- ===== Onglet EXPERIMENT =====

local function placed(id: string): number
	for _, slot in slots do
		if slot.id == id then
			return slot.qty
		end
	end
	return 0
end

-- Retire des emplacements ce que le joueur ne possède plus
local function clampSlots()
	for i = #slots, 1, -1 do
		local stack = ClientState.stack(slots[i].id)
		local available = if stack then stack.qty else 0
		if available <= 0 then
			table.remove(slots, i)
		elseif slots[i].qty > available then
			slots[i].qty = available
		end
	end
end

local function addToSlots(stack: ClientState.Stack, amount: number)
	local free = stack.qty - placed(stack.id)
	if free <= 0 then
		return
	end
	closeHint = false
	for _, slot in slots do
		if slot.id == stack.id then
			slot.qty += math.min(amount, free)
			refresh()
			return
		end
	end
	if #slots >= MAX_SLOTS then
		UIController.toast("Only 3 ingredients fit on the anvil!", Theme.Colors.Orange)
		return
	end
	table.insert(slots, { id = stack.id, qty = 1 })
	refresh()
end

-- La combinaison posée est-elle une recette du livre ?
local function matchRecipe(state: ClientState.State): ClientState.BookEntry?
	local base: { [string]: number } = {}
	local count = 0
	for _, slot in slots do
		local stack = ClientState.stack(slot.id)
		local id = if stack then stack.baseId else slot.id
		if not base[id] then
			count += 1
		end
		base[id] = (base[id] or 0) + slot.qty
	end
	for _, entry in state.book.entries do
		if #entry.ingredients == count then
			local ok = true
			for _, ingredient in entry.ingredients do
				ok = ok and base[ingredient.id] == ingredient.qty
			end
			if ok then
				return entry
			end
		end
	end
	return nil
end

-- La combinaison posée a-t-elle déjà échoué ? (journal des essais, tenu par le serveur)
local function triedBefore(state: ClientState.State): ClientState.Try?
	local base: { [string]: number } = {}
	local count = 0
	for _, slot in slots do
		local stack = ClientState.stack(slot.id)
		local id = if stack then stack.baseId else slot.id
		if not base[id] then
			count += 1
		end
		base[id] = (base[id] or 0) + slot.qty
	end
	for _, try in state.journal do
		local same = count > 0 and #try.items == count
		for _, ingredient in try.items do
			same = same and base[ingredient.id] == ingredient.qty
		end
		if same then
			return try
		end
	end
	return nil
end

local function refreshExperiment(state: ClientState.State): (number, boolean)
	clampSlots()
	local stacks = table.clone(state.stacks)
	table.sort(stacks, function(a, b)
		if a.category ~= b.category then
			return a.category == "Resource"
		end
		if a.baseId ~= b.baseId then
			return a.baseId < b.baseId
		end
		return (VARIANT_ORDER[a.variant] or 0) < (VARIANT_ORDER[b.variant] or 0)
	end)
	for i, stack in stacks do
		local remaining = stack.qty - placed(stack.id)
		local tile = C.tile({
			size = UDim2.fromOffset(74, 74),
			icon = stack.icon,
			name = stack.name,
			colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
			count = tostring(remaining),
			borderColor = if placed(stack.id) > 0 then Theme.Colors.Yellow else variantColor(stack.variant),
			layoutOrder = i,
			onClick = function()
				addToSlots(stack, 1)
			end,
			parent = leftList,
		})
		if remaining <= 0 then
			tile.BackgroundTransparency = 0.6
		end
	end
	if #stacks == 0 then
		C.label({
			Text = "Your bag is empty",
			TextSize = 18,
			TextColor3 = Theme.Colors.TextDim,
			Size = UDim2.new(1, 0, 0, 40),
			Parent = leftList,
		})
	end

	C.title("GUESS A SECRET RECIPE", 28, Theme.Colors.Pink, {
		Size = UDim2.new(1, 0, 0, 36),
		Position = UDim2.fromOffset(0, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = center,
	})
	C.label({
		Text = "Up to 3 items. The type AND the amount both matter.",
		TextSize = 17,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 52),
		Parent = center,
	})
	local row = C.new("Frame", {
		Name = "Slots",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 176),
		Position = UDim2.fromOffset(0, 88),
		Parent = center,
	}, { C.list(Enum.FillDirection.Horizontal, 16, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	for i = 1, MAX_SLOTS do
		local slot = slots[i]
		local column = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(116, 176),
			LayoutOrder = i,
			Parent = row,
		})
		local stack = if slot then ClientState.stack(slot.id) else nil
		if slot and stack then
			C.tile({
				size = UDim2.fromOffset(116, 116),
				icon = stack.icon,
				name = stack.name,
				colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
				count = `×{slot.qty}`,
				borderColor = if closeHint
					then Theme.Colors.Teal
					else (variantColor(stack.variant) or Theme.Colors.Pink),
				onClick = function()
					table.remove(slots, i)
					closeHint = false
					refresh()
				end,
				parent = column,
			})
			for k, change in { -1, 1 } do
				C.button({
					text = if change < 0 then "-" else "+",
					color = Theme.Colors.Tile,
					size = UDim2.fromOffset(54, 46),
					position = UDim2.fromOffset((k - 1) * 62, 126),
					textSize = 28,
					radius = 12,
					depth = 4,
					onClick = function()
						closeHint = false
						slot.qty = math.clamp(slot.qty + change, 0, stack.qty)
						if slot.qty == 0 then
							table.remove(slots, i)
						end
						refresh()
					end,
					parent = column,
				})
			end
		else
			C.tile({ size = UDim2.fromOffset(116, 116), name = "Empty", empty = true, parent = column })
			C.title("?", 54, Theme.Colors.Tile, {
				Size = UDim2.fromOffset(116, 116),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = column,
			})
		end
	end

	local known = if #slots > 0 then matchRecipe(state) else nil
	local tried = if known then nil else triedBefore(state)
	local message, color
	if closeHint then
		message, color = "The anvil glows... you are CLOSE to a secret recipe!", Theme.Colors.Teal
	elseif known then
		message, color = `You already know this one: {known.name}`, Theme.Colors.Text
	elseif tried then
		message = if tried.close
			then "Already tried: it GLOWED. Change just one thing!"
			else "Already tried: nothing happened."
		color = if tried.close then Theme.Colors.Teal else Theme.Colors.Orange
	elseif #slots == 0 then
		message, color = "Tap items in your bag to put them on the anvil", Theme.Colors.TextDim
	else
		message, color = "Never tried before... what could it be?", Theme.Colors.Yellow
	end
	C.title(message, 23, color, {
		Size = UDim2.new(1, -50, 0, 64),
		Position = UDim2.fromOffset(25, 278),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = center,
	})
	C.label({
		Text = "If it fails, you get half of it back, plus some Debris. When you are close, the anvil glows.",
		TextSize = 16,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -60, 0, 44),
		Position = UDim2.fromOffset(30, 352),
		Parent = center,
	})
	local payload: Payload = {}
	for _, slot in slots do
		payload[slot.id] = slot.qty
	end
	C.button({
		text = if forging then "..." else "TRY IT!",
		color = if #slots > 0 and not forging then Theme.Colors.Pink else Theme.Colors.Tile,
		size = UDim2.new(1, -48, 0, 74),
		position = UDim2.new(0, 24, 1, -84),
		textSize = 44,
		depth = 8,
		onClick = function()
			if #slots > 0 then
				forge(payload, 1)
			end
		end,
		parent = center,
	})

	-- Énigmes connues : quête en cours, rumeurs et parchemins
	clear(riddleBox)
	local function riddle(text: string, revealed: { ClientState.Ingredient }, total: number, order: number)
		local parts: { string } = {}
		for _, ingredient in revealed do
			table.insert(parts, `{ingredient.qty}× {ingredient.name}`)
		end
		for _ = #revealed + 1, if #revealed > 0 then total else 0 do
			table.insert(parts, "?")
		end
		local label = C.label({
			Text = `"{text}"{if #parts > 0 then `\n<font color="#ffc21f">{table.concat(parts, "  +  ")}</font>` else ""}`,
			TextSize = 18,
			TextWrapped = true,
			LineHeight = 1.1,
			BackgroundColor3 = Theme.Colors.Tile,
			BackgroundTransparency = 0.3,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, -10, 0, 0),
			LayoutOrder = order,
			Parent = riddleBox,
		})
		C.corner(12).Parent = label
		C.padding(10, 12).Parent = label
	end
	local quest = state.quest
	if quest and quest.id == "FirstSecret" then
		riddle((string.gsub(quest.detail, '"', "")), {}, 0, 0)
	end
	for i, hint in state.hints do
		riddle(hint.riddle, hint.revealed, hint.slots, i)
	end
	if #state.hints == 0 and not (quest and quest.id == "FirstSecret") then
		C.label({
			Text = "No riddles yet. Ask Olga at the tavern for rumors, or use a Hint Scroll.",
			TextSize = 18,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, -10, 0, 0),
			Parent = riddleBox,
		})
	end
	local scrolls = 0
	for _, consumable in state.consumables do
		if consumable.id == "HintScroll" then
			scrolls = consumable.qty
		end
	end
	scrollFace.Text = `USE HINT SCROLL ({scrolls})`
	C.setButtonColor(scrollButton, if scrolls > 0 then Theme.Colors.Purple else Theme.Colors.Tile)
	return luckOf(payload), false
end

-- ===== Rafraîchissement =====

refresh = function()
	local state = ClientState.current
	if not state or not leftList then
		return
	end
	local scroll = leftList.CanvasPosition
	clear(leftList)
	clear(center)
	local experiment, reforge = tab == "Experiment", tab == "Reforge"
	for id, color in TAB_COLORS do
		C.setButtonColor(tabButtons[id], if tab == id then color else Theme.Colors.Tile)
	end
	leftTitle.Text = if experiment then "YOUR BAG" elseif reforge then "GEAR WITH TRAITS" else "RECIPES"
	-- la même liste sert aux recettes (lignes) et au sac (grille)
	local gridded = experiment or reforge
	leftLayout.Parent = if gridded then nil else leftList
	leftGrid.Parent = if gridded then leftList else nil
	oddsBox.Visible = not gridded
	oddsTitle.Text = if experiment then "RIDDLES" elseif reforge then "TRAIT ODDS" else "YOUR ODDS"
	riddleBox.Visible = gridded
	riddleBox.Size = UDim2.new(1, -32, 1, if reforge then -72 else -150)
	scrollButton.Visible = experiment
	if reforge then
		clear(riddleBox)
		ReforgePanel.render(state, { list = leftList, center = center, odds = riddleBox, refresh = refresh })
		leftList.CanvasPosition = scroll
		return
	end
	local bonus, noRarity
	if experiment then
		bonus, noRarity = refreshExperiment(state)
	else
		bonus, noRarity = refreshForge(state)
	end
	refreshOdds(state, bonus, noRarity)
	leftList.CanvasPosition = scroll
end

-- ===== Forger =====

-- Petit coup de marteau dans la fenêtre : intermédiaires et essais ratés
local function quickStrike(good: boolean)
	SoundController.play(if good then "Anvil" else "Break", nil, nil, if good then 1.1 else 0.8)
	local target = center:FindFirstChild("Result") or center:FindFirstChild("Slots")
	if target and target:IsA("GuiObject") then
		local scale: UIScale = C.new("UIScale", { Scale = if good then 1.25 else 0.85, Parent = target })
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

forge = function(payload: Payload, count: number)
	if forging then
		return
	end
	forging = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Craft") :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer(payload, count)
	end)
	forging = false
	if not ok or typeof(result) ~= "table" then
		UIController.toast("The anvil is busy, try again", Theme.Colors.Red)
		refresh()
		return
	end

	local status = result.status
	if status == "Crafted" then
		if ClientState.tracked and ClientState.tracked == result.itemId then
			ClientState.track(nil)
		end
		if result.saved then
			UIController.toast("Smith's Hammer: ingredients saved!", Theme.Colors.Gold)
		end
		if result.category == "Intermediate" then
			slots = {}
			refresh()
			quickStrike(true)
			UIController.toast(`+{result.qty or 1} {result.itemName}`, Theme.Colors.Green)
		else
			slots = {}
			closeHint = false
			UIController.close()
			local state = ClientState.current
			if not state or state.settings.forgeScene then
				ForgeScene.play(result)
			end
			DropController.show(result)
		end
		return
	elseif status == "Failed" then
		closeHint = result.close == true
		refresh()
		quickStrike(false)
		if closeHint then
			SoundController.play("Reveal", nil, nil, 0.7)
		end
		UIController.toast(
			if result.fullRefund
				then "Not this one... but nothing is lost, try again!"
				else `Unknown combination... +{result.debris or 0} Debris, half returned`,
			Theme.Colors.Orange
		)
		return
	elseif status == "LevelTooLow" then
		UIController.toast(`Something stirs... but it requires Smith level {result.requiredLevel}`, Theme.Colors.Red)
	elseif status == "TooFar" then
		UIController.toast("Get closer to the anvil!", Theme.Colors.Red)
	elseif status == "MissingIngredients" then
		UIController.toast("You don't have these ingredients anymore", Theme.Colors.Red)
	elseif status ~= "TooFast" then
		UIController.toast("Invalid combination", Theme.Colors.Red)
	end
	refresh()
end

-- ===== Ouverture =====

function CraftController.nearAnvil(): boolean
	local character = Players.LocalPlayer.Character
	local position = character and character:GetPivot().Position
	if position then
		for _, bench in CollectionService:GetTagged("Workbench") do
			if bench:IsA("PVInstance") and (bench:GetPivot().Position - position).Magnitude <= BENCH_DISTANCE then
				return true
			end
		end
	end
	return false
end

-- Recette à montrer à l'ouverture : celle de la quête ou suivie (ou l'intermédiaire prêt qu'il lui faut), sinon
-- la première que le joueur peut forger
local function defaultSelection(state: ClientState.State): string?
	local quest = state.quest
	local wanted = ClientState.tracked or (if quest and quest.goal.kind == "Forge" then quest.goal.id else nil)
	local entry = entryOf(state, wanted)
	if entry then
		if statusOf(state, entry) ~= "Ready" then
			for _, ingredient in entry.ingredients do
				local sub = entryOf(state, ingredient.id)
				if sub and owned(state, ingredient.id) < ingredient.qty and statusOf(state, sub) == "Ready" then
					return sub.id
				end
			end
		end
		return entry.id
	end
	for _, candidate in state.book.entries do
		if statusOf(state, candidate) == "Ready" then
			return candidate.id
		end
	end
	return if state.book.entries[1] then state.book.entries[1].id else nil
end

-- Quantité proposée : ce qu'il reste à forger pour la quête
local function defaultBatch(state: ClientState.State): number
	local quest = state.quest
	return if quest and quest.goal.kind == "Forge" and quest.goal.id == selectedId then quest.wanted - quest.have else 1
end

-- Ouvre la forge sur une recette précise (bouton FORGE du livre)
function CraftController.openWith(recipeId: string)
	tab = "Forge"
	selectedId = recipeId
	batch = 1
	UIController.open(WINDOW)
end

local function openFromAnvil()
	local state = ClientState.current
	if not state then
		return
	end
	local quest = state.quest
	tab = if quest and quest.id == "FirstSecret" then "Experiment" else "Forge"
	selectedId = defaultSelection(state)
	batch = defaultBatch(state)
	lastQuest = if quest then quest.id else nil
	leftList.CanvasPosition = Vector2.zero
	UIController.open(WINDOW)
end

-- ===== Construction de la fenêtre =====

local function useScroll()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseConsumable") :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer("HintScroll")
	end)
	if ok and typeof(result) == "table" then
		if result.status == "Used" then
			SoundController.play("Reveal")
			UIController.toast("A secret ingredient is revealed!", Theme.Colors.Purple)
		elseif result.status == "NotOwned" then
			UIController.toast("Hint Scrolls are sold at the General Store", Theme.Colors.Orange)
		elseif result.message then
			UIController.toast(result.message, Theme.Colors.Orange)
		end
	end
end

local function build()
	local window = C.window({
		title = "THE LUCKY ANVIL",
		color = Theme.Colors.Orange,
		size = Vector2.new(1220, 660),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	-- Colonne gauche : onglets, puis recettes ou sac
	local widths, x = { 106, 150, 108 }, 0
	for i, id in { "Forge", "Experiment", "Reforge" } :: { Tab } do
		tabButtons[id] = C.button({
			text = string.upper(id),
			color = Theme.Colors.Tile,
			size = UDim2.fromOffset(widths[i], 58),
			position = UDim2.fromOffset(x, -6),
			textSize = 20,
			onClick = function()
				tab = id
				ReforgePanel.reset()
				SoundController.play("Collect")
				leftList.CanvasPosition = Vector2.zero
				refresh()
			end,
			parent = body,
		})
		x += widths[i] + 5
	end
	local left = C.section({ Size = UDim2.new(0, 374, 1, -62), Position = UDim2.fromOffset(0, 62), Parent = body })
	leftTitle = C.title("", 24, Theme.Colors.Yellow, {
		Size = UDim2.new(1, -32, 0, 30),
		Position = UDim2.fromOffset(18, 10),
		Parent = left,
	})
	leftList = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -20, 1, -54),
		Position = UDim2.fromOffset(12, 46),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = left,
	}, { C.padding(4, 6, 4, 4) })
	leftLayout = C.list(Enum.FillDirection.Vertical, 8)
	leftGrid = C.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(74, 74),
		CellPadding = UDim2.fromOffset(9, 9),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	center = C.section({ Size = UDim2.new(0, 420, 1, 0), Position = UDim2.fromOffset(392, 0), Parent = body })

	-- Colonne droite : chances (FORGE) ou énigmes (EXPERIMENT)
	local right = C.section({ Size = UDim2.new(0, 334, 1, 0), Position = UDim2.fromOffset(830, 0), Parent = body })
	oddsTitle = C.title("YOUR ODDS", 28, Theme.Colors.Green, {
		Size = UDim2.new(1, -32, 0, 36),
		Position = UDim2.fromOffset(18, 14),
		Parent = right,
	})
	oddsBox = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -54),
		Position = UDim2.fromOffset(0, 54),
		Parent = right,
	})
	for i, rarity in Rarities.List do
		local row = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -40, 0, 42),
			Position = UDim2.fromOffset(20, (i - 1) * 46),
			Parent = oddsBox,
		})
		C.title(string.upper(rarity.name), 19, rarity.color, { Size = UDim2.new(0.6, 0, 0, 22), Parent = row })
		local percent = C.title("", 19, Theme.Colors.Text, {
			Size = UDim2.new(0.4, 0, 0, 22),
			Position = UDim2.fromScale(0.6, 0),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		local _, fill = C.progress(
			rarity.color,
			{ Size = UDim2.new(1, 0, 0, 11), Position = UDim2.fromOffset(0, 26), Parent = row }
		)
		table.insert(oddsRows, { percent = percent, fill = fill })
	end
	local breakdown = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.4,
		Size = UDim2.new(1, -32, 0, 206),
		Position = UDim2.new(0, 16, 1, -222),
		Parent = oddsBox,
	}, { C.corner(16), C.padding(12, 16, 12, 16) })
	breakdownLabel = C.label({
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextYAlignment = Enum.TextYAlignment.Top,
		LineHeight = 1.18,
		Size = UDim2.new(1, 0, 1, -36),
		Parent = breakdown,
	})
	totalLabel = C.title("", 23, Theme.Colors.Green, {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 1, -30),
		Parent = breakdown,
	})
	riddleBox = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -32, 1, -150),
		Position = UDim2.fromOffset(18, 58),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = right,
	}, { C.list(Enum.FillDirection.Vertical, 12) })
	scrollButton, scrollFace = C.button({
		text = "USE HINT SCROLL",
		color = Theme.Colors.Purple,
		size = UDim2.new(1, -36, 0, 62),
		position = UDim2.new(0, 18, 1, -76),
		textSize = 22,
		onClick = useScroll,
		parent = right,
	})
	scrollButton.Visible = false

	UIController.registerWindow(WINDOW, window.frame, function()
		refresh()
	end)
end

function CraftController:Init()
	build()
end

function CraftController:Start()
	ClientState.onChanged(function(state)
		if UIController.isOpen(WINDOW) and not forging then
			local questId = if state.quest then state.quest.id else nil
			if questId ~= lastQuest then
				lastQuest = questId
				selectedId = defaultSelection(state)
				batch = defaultBatch(state)
			end
			refresh()
		end
	end)
	-- Prompt « Use Anvil » posé par le serveur sur chaque établi : la seule entrée de la forge
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "AnvilPrompt" then
			openFromAnvil()
		end
	end)
end

return CraftController
