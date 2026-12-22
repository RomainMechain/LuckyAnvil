--!strict
-- Fenêtre de l'établi (maquette « Établi ») :
--   gauche : le sac (ressources et intermédiaires), on touche une case pour l'ajouter ;
--   centre : 3 emplacements (toucher un emplacement retire une unité), le résultat attendu et FORGE! ;
--   droite : les chances de chaque rareté avec la chance actuelle (niveau + ingrédients Purs / Anciens).
--
-- Le client ne connaît que les recettes de son livre (connues + cachées découvertes) : une combinaison
-- inconnue affiche « ? ». Le serveur décide de tout au moment de forger.

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local DropController = require(script.Parent:WaitForChild("DropController"))
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))

local MAX_SLOTS = 3
local VARIANT_ORDER: { [string]: number } = { Normal = 1, Pure = 2, Ancient = 3 }
local CATEGORY_ORDER: { [string]: number } = { Resource = 1, Intermediate = 2 }

type Slot = { id: string, qty: number }

local CraftController = {}

local slots: { Slot } = {}
local closeHint = false
local forging = false
local lastTapped: ClientState.Stack? = nil

-- Éléments de la fenêtre
local bagGrid: ScrollingFrame
local bagInfo: TextLabel
local slotFrames: { Frame } = {}
local hintLabel: TextLabel
local resultBox: Frame
local resultName: TextLabel
local forgeButton: Frame
local forgeFace: TextButton
local footerLabel: TextLabel
local oddsRows: { { percent: TextLabel, fill: Frame } } = {}
local breakdownLabel: TextLabel
local totalLabel: TextLabel

local function variantColor(variant: string): Color3?
	if variant == "Pure" then
		return Theme.Colors.Pure
	elseif variant == "Ancient" then
		return Theme.Colors.Ancient
	end
	return nil
end

local function placed(id: string): number
	for _, slot in slots do
		if slot.id == id then
			return slot.qty
		end
	end
	return 0
end

-- Ingrédients posés, ramenés à leur type de base (« Copper_Pure » compte comme « Copper »)
local function baseIngredients(): { [string]: number }
	local base: { [string]: number } = {}
	for _, slot in slots do
		local stack = ClientState.stack(slot.id)
		local baseId = if stack then stack.baseId else slot.id
		base[baseId] = (base[baseId] or 0) + slot.qty
	end
	return base
end

-- Recette du livre qui correspond exactement aux ingrédients posés (types et quantités)
local function matchRecipe(): ClientState.BookEntry?
	local state = ClientState.current
	if not state or #slots == 0 then
		return nil
	end
	local base = baseIngredients()
	local count = 0
	for _ in base do
		count += 1
	end
	for _, entry in state.book.entries do
		if #entry.ingredients == count then
			local ok = true
			for _, ingredient in entry.ingredients do
				if base[ingredient.id] ~= ingredient.qty then
					ok = false
					break
				end
			end
			if ok then
				return entry
			end
		end
	end
	return nil
end

local function luckBonus(): number
	local bonus = 0
	for _, slot in slots do
		local stack = ClientState.stack(slot.id)
		if stack then
			bonus += slot.qty * stack.luckPerUnit
		end
	end
	return bonus
end

-- ===== Rafraîchissement =====

local refresh: () -> ()

local function addToSlots(stack: ClientState.Stack)
	lastTapped = stack
	if stack.qty - placed(stack.id) <= 0 then
		return
	end
	for _, slot in slots do
		if slot.id == stack.id then
			slot.qty += 1
			closeHint = false
			refresh()
			return
		end
	end
	if #slots >= MAX_SLOTS then
		UIController.toast("Only 3 ingredients fit on the anvil!", Theme.Colors.Orange)
		return
	end
	table.insert(slots, { id = stack.id, qty = 1 })
	closeHint = false
	refresh()
end

local function removeFromSlot(index: number)
	local slot = slots[index]
	if not slot then
		return
	end
	slot.qty -= 1
	if slot.qty <= 0 then
		table.remove(slots, index)
	end
	closeHint = false
	refresh()
end

local function refreshBag(state: ClientState.State)
	for _, child in bagGrid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local stacks = table.clone(state.stacks)
	table.sort(stacks, function(a, b)
		local ca, cb = CATEGORY_ORDER[a.category] or 9, CATEGORY_ORDER[b.category] or 9
		if ca ~= cb then
			return ca < cb
		end
		if a.baseId ~= b.baseId then
			return a.name < b.name
		end
		return (VARIANT_ORDER[a.variant] or 0) < (VARIANT_ORDER[b.variant] or 0)
	end)
	for i, stack in stacks do
		local remaining = stack.qty - placed(stack.id)
		local tile = C.tile({
			size = UDim2.fromOffset(72, 72),
			icon = stack.icon,
			name = stack.name,
			colorKey = if stack.category == "Resource" then stack.baseId else "Intermediate",
			count = tostring(remaining),
			borderColor = if placed(stack.id) > 0 then Theme.Colors.Teal else variantColor(stack.variant),
			layoutOrder = i,
			onClick = function()
				addToSlots(stack)
			end,
			parent = bagGrid,
		})
		if remaining <= 0 then
			tile.BackgroundTransparency = 0.5
		end
	end
	-- Cases vides pour compléter la grille (comme la maquette)
	for i = #stacks + 1, math.max(12, #stacks + (4 - #stacks % 4) % 4) do
		C.tile({ size = UDim2.fromOffset(72, 72), name = "Empty", empty = true, layoutOrder = i, parent = bagGrid })
	end

	if lastTapped then
		local bonus = if lastTapped.luckPerUnit > 0
			then string.format(" · +%.2f luck each", lastTapped.luckPerUnit)
			else ""
		bagInfo.Text = `{lastTapped.name}{bonus}`
	else
		bagInfo.Text = "Tap an item to put it on the anvil"
	end
end

local function refreshSlots()
	for i, frame in slotFrames do
		for _, child in frame:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local slot = slots[i]
		local stroke = frame:FindFirstChildOfClass("UIStroke")
		local glow = slot ~= nil and closeHint
		if stroke then
			stroke.Color = if glow then Theme.Colors.Teal elseif slot then Theme.Colors.Outline else Theme.Colors.Outline
			stroke.Thickness = if glow then 6 else 4
		end
		frame.BackgroundColor3 = if slot then Theme.Colors.Tile else Theme.Colors.TileEmpty
		if slot then
			local stack = ClientState.stack(slot.id)
			local tile = C.tile({
				size = UDim2.fromScale(1, 1),
				icon = stack and stack.icon,
				name = if stack then stack.name else slot.id,
				colorKey = if stack and stack.category == "Resource" then stack.baseId else "Intermediate",
				count = `×{slot.qty}`,
				borderColor = stack and variantColor(stack.variant),
				onClick = function()
					removeFromSlot(i)
				end,
				parent = frame,
			})
			tile.BackgroundTransparency = 1
			local tileStroke = tile:FindFirstChildOfClass("UIStroke")
			if tileStroke and not (stack and variantColor(stack.variant)) then
				tileStroke.Enabled = false
			end
		end
	end
	if closeHint then
		hintLabel.Text = "The anvil glows... you are close to a secret recipe!"
		hintLabel.TextColor3 = Theme.Colors.Teal
	elseif #slots == 0 then
		hintLabel.Text = "Tap items in your bag to add them"
		hintLabel.TextColor3 = Theme.Colors.TextDim
	else
		hintLabel.Text = "Tap a slot to take one back"
		hintLabel.TextColor3 = Theme.Colors.TextDim
	end
end

local function refreshResult(entry: ClientState.BookEntry?)
	for _, child in resultBox:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local smithLevel = ClientState.level("Blacksmith")
	if entry then
		local holder = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = resultBox })
		C.icon(holder, entry.icon, entry.name, entry.category)
		resultName.Text = entry.name
		resultName.TextColor3 = if entry.hidden then Theme.Colors.Pink else Theme.Colors.Text
		if smithLevel < entry.minLevel then
			footerLabel.Text = `<font color="#ff4d5e">Requires Smith level {entry.minLevel}</font>`
		elseif entry.category == "Intermediate" then
			footerLabel.Text = `Smith level {smithLevel} · materials have no rarity`
		else
			footerLabel.Text = `Smith level {smithLevel} · known recipe`
		end
	else
		C.title("?", 96, Theme.Colors.Pink, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = resultBox,
		})
		resultName.Text = if #slots > 0 then "Unknown combination" else ""
		resultName.TextColor3 = Theme.Colors.TextDim
		footerLabel.Text = `Smith level {smithLevel} · unknown recipe: you keep half if it fails`
	end
	local canForge = #slots > 0 and not forging
	C.setButtonColor(forgeButton, if canForge then Theme.Colors.Green else Theme.Colors.Tile)
	forgeFace.Text = if forging then "..." else "FORGE!"
end

local function refreshOdds(entry: ClientState.BookEntry?)
	local level = ClientState.level("Blacksmith")
	local ingredientBonus = luckBonus()
	local potionBonus, potionRemaining = ClientState.luckBoost()
	local gearBonus = ClientState.gearLuck()
	local bonus = ingredientBonus + potionBonus + gearBonus
	local probabilities = RarityRoll.probabilities(level, bonus)
	local noRarity = entry ~= nil and entry.category == "Intermediate"
	for i, row in oddsRows do
		local p = probabilities[i]
		row.percent.Text = if p < 0.01 then string.format("%.2f%%", p * 100) else string.format("%.1f%%", p * 100)
		C.setProgress(row.fill, if noRarity then 0 else p)
	end
	local levelBonus = RarityRoll.luck(level, 0) - 1
	local lines = { string.format('Smith level %d<font color="#ffffff">  +%.2f</font>', level, levelBonus) }
	if ingredientBonus > 0 then
		table.insert(lines, string.format('Pure / Ancient<font color="#ffffff">  +%.2f</font>', ingredientBonus))
	end
	if gearBonus > 0 then
		table.insert(lines, string.format('Talisman<font color="#ffffff">  +%.2f</font>', gearBonus))
	end
	if potionBonus > 0 then
		table.insert(
			lines,
			string.format(
				'Potion (%s)<font color="#ffffff">  +%.2f</font>',
				ClientState.formatDuration(potionRemaining),
				potionBonus
			)
		)
	end
	if noRarity then
		table.insert(lines, "Materials have no rarity")
	end
	breakdownLabel.Text = table.concat(lines, "\n")
	local luck = RarityRoll.luck(level, bonus)
	local capped = luck >= Rarities.Luck.Max
	totalLabel.Text = string.format("TOTAL LUCK ×%.2f%s", luck, if capped then " (MAX)" else "")
end

-- Retire des emplacements ce que le joueur ne possède plus (après un craft ou une mise à jour)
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

refresh = function()
	local state = ClientState.current
	if not state or not bagGrid then
		return
	end
	clampSlots()
	local entry = matchRecipe()
	refreshBag(state)
	refreshSlots()
	refreshResult(entry)
	refreshOdds(entry)
end

-- ===== Forger =====

local function forge()
	if forging or #slots == 0 then
		return
	end
	local payload: { [string]: number } = {}
	for _, slot in slots do
		payload[slot.id] = slot.qty
	end
	forging = true
	refresh()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Craft") :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer(payload)
	end)
	forging = false
	if not ok or typeof(result) ~= "table" then
		UIController.toast("The anvil is busy, try again", Theme.Colors.Red)
		refresh()
		return
	end

	local status = result.status
	if status == "Crafted" then
		if result.category == "Intermediate" then
			UIController.toast(`+1 {result.itemName}`, Theme.Colors.Green)
		else
			slots = {}
			UIController.close()
			DropController.show(result)
		end
	elseif status == "Failed" then
		closeHint = result.close == true
		UIController.toast(`Unknown combination... +{result.debris or 0} Debris, half returned`, Theme.Colors.Orange)
	elseif status == "LevelTooLow" then
		UIController.toast(`Requires Smith level {result.requiredLevel}`, Theme.Colors.Red)
	elseif status == "TooFar" then
		UIController.toast("Get closer to the anvil!", Theme.Colors.Red)
	elseif status == "MissingIngredients" then
		UIController.toast("You don't have these ingredients anymore", Theme.Colors.Red)
	elseif status ~= "TooFast" then
		UIController.toast("Invalid combination", Theme.Colors.Red)
	end
	refresh()
end

-- Ouvre l'établi avec les ingrédients d'une recette (bouton « FORGE AGAIN » du livre).
-- Utilise d'abord les piles normales, pour garder les Pures / Anciennes si possible.
function CraftController.openWith(ingredients: { ClientState.Ingredient })
	local state = ClientState.current
	slots = {}
	closeHint = false
	local missing = false
	if state then
		for _, ingredient in ingredients do
			local needed = ingredient.qty
			local candidates: { ClientState.Stack } = {}
			for _, stack in state.stacks do
				if stack.baseId == ingredient.id then
					table.insert(candidates, stack)
				end
			end
			table.sort(candidates, function(a, b)
				return (VARIANT_ORDER[a.variant] or 0) < (VARIANT_ORDER[b.variant] or 0)
			end)
			for _, stack in candidates do
				if needed > 0 and #slots < MAX_SLOTS then
					local take = math.min(needed, stack.qty)
					table.insert(slots, { id = stack.id, qty = take })
					needed -= take
				end
			end
			if needed > 0 then
				missing = true
			end
		end
	end
	UIController.open("Anvil")
	if missing then
		UIController.toast("You are missing some ingredients", Theme.Colors.Orange)
	end
end

-- ===== Construction de la fenêtre =====

local function sectionTitle(parent: Instance, text: string, color: Color3, alignment: Enum.TextXAlignment?)
	C.title(text, 32, color, {
		Size = UDim2.new(1, -32, 0, 40),
		Position = UDim2.fromOffset(16, 14),
		TextXAlignment = alignment or Enum.TextXAlignment.Left,
		Parent = parent,
	})
end

local function build()
	local window = C.window({
		title = "THE LUCKY ANVIL",
		color = Theme.Colors.Orange,
		size = Vector2.new(1220, 640),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	-- Colonne gauche : le sac
	local left = C.section({ Size = UDim2.new(0, 360, 1, 0), Parent = body })
	sectionTitle(left, "YOUR BAG", Theme.Colors.Blue)
	C.label({
		Text = "tap to add",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, -32, 0, 40),
		Position = UDim2.fromOffset(16, 16),
		Parent = left,
	})
	bagGrid = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -24, 1, -170),
		Position = UDim2.fromOffset(16, 64),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = left,
	}, {
		C.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(72, 72),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		C.padding(4),
	})
	local infoBox = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.4,
		Size = UDim2.new(1, -32, 0, 80),
		Position = UDim2.new(0, 16, 1, -96),
		Parent = left,
	}, { C.corner(16), C.padding(10, 14, 10, 14) })
	bagInfo = C.label({
		Text = "",
		TextSize = 18,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 1),
		Parent = infoBox,
	})

	-- Colonne centrale : emplacements, résultat, FORGE!
	local center = C.section({ Size = UDim2.new(0, 420, 1, 0), Position = UDim2.fromOffset(382, 0), Parent = body })
	sectionTitle(center, "COMBINE UP TO 3 ITEMS", Theme.Colors.Yellow, Enum.TextXAlignment.Center)
	local slotRow = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 112),
		Position = UDim2.fromOffset(0, 66),
		Parent = center,
	}, {
		C.list(Enum.FillDirection.Horizontal, 18, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	for i = 1, MAX_SLOTS do
		local frame = C.new("Frame", {
			Name = `Slot{i}`,
			BackgroundColor3 = Theme.Colors.TileEmpty,
			Size = UDim2.fromOffset(112, 112),
			LayoutOrder = i,
			Parent = slotRow,
		}, { C.corner(18), C.stroke(4) })
		table.insert(slotFrames, frame)
	end
	hintLabel = C.label({
		Text = "",
		TextSize = 19,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 44),
		Position = UDim2.fromOffset(20, 184),
		Parent = center,
	})
	C.title("▼", 30, Theme.Colors.Yellow, {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 226),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = center,
	})
	resultBox = C.new("Frame", {
		BackgroundColor3 = Theme.darken(Theme.Colors.Pink, 0.8),
		Size = UDim2.fromOffset(126, 126),
		Position = UDim2.new(0.5, 0, 0, 260),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = center,
	}, { C.corner(24), C.stroke(5, Theme.Colors.Pink) })
	resultName = C.title("", 22, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.fromOffset(0, 392),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = center,
	})
	forgeButton, forgeFace = C.button({
		text = "FORGE!",
		color = Theme.Colors.Green,
		size = UDim2.new(1, -60, 0, 78),
		position = UDim2.fromOffset(30, 424),
		textSize = 46,
		depth = 8,
		onClick = forge,
		parent = center,
	})
	footerLabel = C.label({
		Text = "",
		TextSize = 16,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.new(0, 10, 1, -36),
		Parent = center,
	})

	-- Colonne droite : les chances
	local right = C.section({ Size = UDim2.new(0, 340, 1, 0), Position = UDim2.fromOffset(824, 0), Parent = body })
	sectionTitle(right, "YOUR ODDS", Theme.Colors.Green)
	for i, rarity in Rarities.List do
		local row = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -40, 0, 46),
			Position = UDim2.fromOffset(20, 60 + (i - 1) * 49),
			Parent = right,
		})
		C.title(string.upper(rarity.name), 20, rarity.color, { Size = UDim2.new(0.6, 0, 0, 24), Parent = row })
		local percent = C.title("", 20, Theme.Colors.Text, {
			Size = UDim2.new(0.4, 0, 0, 24),
			Position = UDim2.fromScale(0.6, 0),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		local _, fill = C.progress(
			rarity.color,
			{ Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 28), Parent = row }
		)
		table.insert(oddsRows, { percent = percent, fill = fill })
	end
	local breakdown = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.4,
		Size = UDim2.new(1, -32, 0, 156),
		Position = UDim2.new(0, 16, 1, -172),
		Parent = right,
	}, { C.corner(16), C.padding(12, 16, 12, 16) })
	breakdownLabel = C.label({
		Text = "",
		TextSize = 19,
		TextColor3 = Theme.Colors.TextDim,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 1, -40),
		LineHeight = 1.2,
		Parent = breakdown,
	})
	totalLabel = C.title("TOTAL LUCK ×1.00", 24, Theme.Colors.Green, {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 1, -30),
		Parent = breakdown,
	})

	UIController.registerWindow("Anvil", window.frame, function()
		refresh()
	end)
end

function CraftController:Init()
	build()
end

function CraftController:Start()
	ClientState.onChanged(function()
		if UIController.isOpen("Anvil") then
			refresh()
		end
	end)
	-- Prompt « Use Anvil » posé par le serveur sur chaque établi
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "AnvilPrompt" then
			UIController.open("Anvil")
		end
	end)
end

return CraftController
