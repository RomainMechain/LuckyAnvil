--!strict
-- Livre de recettes (maquette « Livre de recettes ») : onglets ALL / WEAPONS / TOOLS / SECRET, compteur
-- « Discovered x / 30 », grille des recettes et fiche détaillée avec le bouton FORGE (près d'une enclume) ou TRACK.
-- Les recettes cachées non découvertes sont des cases « ??? » : le client n'en connaît que le nombre.

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local CraftController = require(script.Parent:WaitForChild("CraftController"))

type Tab = "All" | "Weapons" | "Tools" | "Secret"

local TABS: { { id: Tab, label: string, color: Color3 } } = {
	{ id = "All", label = "ALL", color = Theme.Colors.Yellow },
	{ id = "Weapons", label = "WEAPONS", color = Theme.Colors.Blue },
	{ id = "Tools", label = "TOOLS", color = Theme.Colors.Orange },
	{ id = "Secret", label = "SECRET", color = Theme.Colors.Pink },
}
local CATEGORY_LABEL: { [string]: string } = {
	Weapon = "WEAPON",
	Tool = "TOOL",
	Trinket = "TRINKET",
	Intermediate = "MATERIAL",
}

local RecipeBookController = {}

local Rarities = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):WaitForChild("Rarities"))

local currentTab: Tab = "All"
local selectedId: string? = nil -- id de recette, ou "???" pour une case cachée

local tabButtons: { [Tab]: { container: Frame, face: TextButton } } = {}
local discoveredLabel: TextLabel
local discoveredFill: Frame
local grid: ScrollingFrame
local detail: Frame

local refresh: () -> ()

local function visibleEntries(state: ClientState.State): ({ ClientState.BookEntry }, number)
	local entries: { ClientState.BookEntry } = {}
	for _, entry in state.book.entries do
		local show = currentTab == "All"
			or (currentTab == "Weapons" and entry.category == "Weapon")
			or (currentTab == "Tools" and (entry.category == "Tool" or entry.category == "Trinket"))
			or (currentTab == "Secret" and entry.hidden)
		if show then
			table.insert(entries, entry)
		end
	end
	local unknown = 0
	if currentTab == "All" or currentTab == "Secret" then
		unknown = state.book.hiddenTotal - state.book.hiddenDiscovered
	end
	return entries, unknown
end

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function recipeTile(entry: ClientState.BookEntry?, order: number, hintIndex: number?)
	local isUnknown = entry == nil
	local id = if entry then entry.id elseif hintIndex then `hint:{hintIndex}` else "???"
	local selected = (entry ~= nil or hintIndex ~= nil) and selectedId == id
	local borderColor = if selected
		then (if entry and entry.hidden then Theme.Colors.Pink else Theme.Colors.Yellow)
		else nil
	local tile: TextButton = C.new("TextButton", {
		Name = id,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = if isUnknown then Theme.Colors.TileLocked else Theme.Colors.Tile,
		LayoutOrder = order,
		Parent = grid,
	}, { C.corner(18), C.stroke(if borderColor then 5 else 3, borderColor) })
	local iconArea = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 86),
		Position = UDim2.fromOffset(0, 6),
		Parent = tile,
	})
	if entry then
		C.icon(iconArea, entry.icon, entry.name, entry.category)
		-- maîtrise : barre à la couleur de la meilleure rareté obtenue
		local best = entry.best and Rarities.List[entry.best + 1]
		if best then
			C.new("Frame", {
				BackgroundColor3 = best.color,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 7),
				Size = UDim2.new(0.55, 0, 0, 6),
				ZIndex = 3,
				Parent = tile,
			}, { C.corner(999) })
		end
		if entry.hidden then
			local chip = C.chip("SECRET", Theme.Colors.Pink, 14, tile)
			chip.Position = UDim2.new(1, 4, 0, -10)
			chip.AnchorPoint = Vector2.new(1, 0)
			chip.ZIndex = 4
		end
	else
		C.title("?", 56, if hintIndex then Theme.Colors.Yellow else Theme.Colors.Tile, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = iconArea,
		})
		if hintIndex then
			local chip = C.chip("HINT", Theme.Colors.Yellow, 14, tile)
			chip.Position = UDim2.new(1, 4, 0, -10)
			chip.AnchorPoint = Vector2.new(1, 0)
			chip.ZIndex = 4
		end
	end
	C.label({
		Text = if entry then entry.name else "???",
		TextSize = 17,
		TextColor3 = if entry then Theme.Colors.Text else Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -8, 0, 40),
		Position = UDim2.new(0, 4, 1, -44),
		Parent = tile,
	})
	tile.Activated:Connect(function()
		selectedId = id
		refresh()
	end)
end

local function refreshDetail(state: ClientState.State)
	clear(detail)
	local entry: ClientState.BookEntry? = nil
	for _, candidate in state.book.entries do
		if candidate.id == selectedId then
			entry = candidate
		end
	end

	local hintIndex = if selectedId and string.sub(selectedId, 1, 5) == "hint:"
		then tonumber(string.sub(selectedId, 6))
		else nil
	local hint = if hintIndex then state.hints[hintIndex] else nil
	if not entry and hint then
		-- Recette cachée dont un parchemin d'indice a révélé des ingrédients
		local chip = C.chip("SECRET RECIPE", Theme.Colors.Pink, 20, detail)
		chip.Position = UDim2.new(0.5, 0, 0, 20)
		chip.AnchorPoint = Vector2.new(0.5, 0)
		C.label({
			Text = `"{hint.riddle}"`,
			TextSize = 21,
			TextColor3 = Theme.Colors.Yellow,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -40, 0, 90),
			Position = UDim2.fromOffset(20, 70),
			Parent = detail,
		})
		local list = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -32, 0, 200),
			Position = UDim2.fromOffset(16, 172),
			Parent = detail,
		}, { C.list(Enum.FillDirection.Vertical, 8) })
		for i = 1, hint.slots do
			local ingredient = hint.revealed[i]
			local row = C.new("Frame", {
				BackgroundColor3 = Theme.Colors.Tile,
				BackgroundTransparency = if ingredient then 0.3 else 0.7,
				Size = UDim2.new(1, 0, 0, 56),
				LayoutOrder = i,
				Parent = list,
			}, { C.corner(14) })
			if ingredient then
				local icon =
					C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(56, 56), Parent = row })
				C.icon(icon, ingredient.icon, ingredient.name, ingredient.id)
				C.title(ingredient.name, 21, Theme.Colors.Text, {
					Size = UDim2.new(1, -130, 1, 0),
					Position = UDim2.fromOffset(64, 0),
					Parent = row,
				})
				C.title(`×{ingredient.qty}`, 24, Theme.Colors.Yellow, {
					Size = UDim2.new(0, 60, 1, 0),
					Position = UDim2.new(1, -72, 0, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
					Parent = row,
				})
			else
				C.title("?", 28, Theme.Colors.TextDim, {
					Size = UDim2.fromScale(1, 1),
					TextXAlignment = Enum.TextXAlignment.Center,
					Parent = row,
				})
			end
		end
		C.label({
			Text = "Use another Hint Scroll to reveal more, or experiment at the anvil!",
			TextSize = 18,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -40, 0, 60),
			Position = UDim2.new(0, 20, 1, -80),
			Parent = detail,
		})
		return
	end

	if not entry then
		-- Recette cachée pas encore trouvée (ou rien de sélectionné)
		local chip = C.chip("SECRET RECIPE", Theme.Colors.Pink, 20, detail)
		chip.Position = UDim2.new(0.5, 0, 0, 20)
		chip.AnchorPoint = Vector2.new(0.5, 0)
		C.title("?", 120, Theme.Colors.Tile, {
			Size = UDim2.new(1, 0, 0, 170),
			Position = UDim2.fromOffset(0, 70),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = detail,
		})
		C.title("???", 40, Theme.Colors.TextDim, {
			Size = UDim2.new(1, 0, 0, 48),
			Position = UDim2.fromOffset(0, 250),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = detail,
		})
		C.label({
			Text = "Nobody told you this one. Experiment at the anvil: when it glows, you are close!",
			TextSize = 19,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -40, 0, 90),
			Position = UDim2.fromOffset(20, 310),
			Parent = detail,
		})
		return
	end

	local recipeId = entry.id
	local accent = if entry.hidden then Theme.Colors.Pink else Theme.Colors.Yellow
	local chip =
		C.chip(if entry.hidden then "SECRET RECIPE" else CATEGORY_LABEL[entry.category] or "", accent, 20, detail)
	chip.Position = UDim2.new(0.5, 0, 0, 20)
	chip.AnchorPoint = Vector2.new(0.5, 0)

	local iconArea = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(118, 118),
		Position = UDim2.new(0.5, 0, 0, 54),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = detail,
	})
	C.icon(iconArea, entry.icon, entry.name, entry.category)
	C.title(string.upper(entry.name), 34, if entry.hidden then Theme.Colors.Pink else Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 0, 34),
		Position = UDim2.fromOffset(10, 172),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = detail,
	})

	C.label({
		Text = entry.power or entry.description,
		TextSize = 17,
		TextColor3 = if entry.power then Theme.Colors.Yellow else Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -32, 0, 40),
		Position = UDim2.fromOffset(16, 208),
		Parent = detail,
	})
	local list = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -32, 0, 160),
		Position = UDim2.fromOffset(16, 254),
		Parent = detail,
	}, { C.list(Enum.FillDirection.Vertical, 6) })
	for i, ingredient in entry.ingredients do
		local row = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Tile,
			BackgroundTransparency = 0.3,
			Size = UDim2.new(1, 0, 0, 48),
			LayoutOrder = i,
			Parent = list,
		}, { C.corner(14) })
		local icon = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(48, 48),
			Parent = row,
		})
		C.icon(icon, ingredient.icon, ingredient.name, ingredient.id)
		C.title(ingredient.name, 21, Theme.Colors.Text, {
			Size = UDim2.new(1, -130, 1, 0),
			Position = UDim2.fromOffset(64, 0),
			Parent = row,
		})
		C.title(`×{ingredient.qty}`, 24, Theme.Colors.Yellow, {
			Size = UDim2.new(0, 60, 1, 0),
			Position = UDim2.new(1, -72, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
	end

	local level = ClientState.level("Blacksmith")
	local levelText = if level >= entry.minLevel
		then `Smith level {entry.minLevel}`
		else `<font color="#ff4d5e">Requires Smith level {entry.minLevel}</font>`
	local best = entry.best and Rarities.List[entry.best + 1]
	local mastery = if best
		then `best: <font color="#{best.color:ToHex()}">{best.name}</font>`
		elseif entry.discovered then "forged before"
		else "never forged"
	C.label({
		Text = `{levelText} · {mastery}`,
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -20, 0, 24),
		Position = UDim2.new(0, 10, 1, -122),
		Parent = detail,
	})
	-- Près d'une enclume : ouvrir la forge. Sinon : suivre la recette (elle devient l'objectif à l'écran)
	local nearAnvil = CraftController.nearAnvil()
	local tracked = ClientState.tracked == entry.id
	C.button({
		text = if nearAnvil then "FORGE" elseif tracked then "STOP TRACKING" else "TRACK",
		color = if nearAnvil then Theme.Colors.Green elseif tracked then Theme.Colors.Tile else Theme.Colors.Yellow,
		size = UDim2.new(1, -40, 0, 74),
		position = UDim2.new(0, 20, 1, -90),
		textSize = 34,
		depth = 8,
		onClick = function()
			if nearAnvil then
				CraftController.openWith(recipeId)
			elseif tracked then
				ClientState.track(nil)
			else
				ClientState.track(recipeId)
				UIController.toast("Tracked! Follow the yellow marker.", Theme.Colors.Yellow)
				UIController.close()
			end
		end,
		parent = detail,
	})
end

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	local book = state.book
	discoveredLabel.Text = `Discovered <font color="#ffc21f">{book.discoveredCount} / {book.total}</font>`
	C.setProgress(discoveredFill, book.discoveredCount / math.max(book.total, 1))

	for id, button in tabButtons do
		local tab = nil
		for _, t in TABS do
			if t.id == id then
				tab = t
			end
		end
		if tab then
			C.setButtonColor(button.container, if currentTab == id then tab.color else Theme.Colors.Tile)
			button.face.Text = if id == "Secret" then `SECRET {book.hiddenDiscovered}/{book.hiddenTotal}` else tab.label
		end
	end

	clear(grid)
	local entries, unknown = visibleEntries(state)
	if selectedId == nil and #entries > 0 then
		selectedId = entries[1].id
	end
	for i, entry in entries do
		recipeTile(entry, i)
	end
	for i = 1, unknown do
		recipeTile(nil, #entries + i, if state.hints[i] then i else nil)
	end
	refreshDetail(state)
end

local function build()
	local window = C.window({
		title = "RECIPE BOOK",
		color = Theme.Colors.Purple,
		size = Vector2.new(1220, 640),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	-- Onglets
	local tabs = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(560, 62),
		Position = UDim2.fromOffset(0, 4),
		Parent = body,
	}, { C.list(Enum.FillDirection.Horizontal, 12) })
	for i, tab in TABS do
		local width = if tab.id == "Secret" then 180 elseif tab.id == "All" then 90 else 140
		local container, face = C.button({
			text = tab.label,
			color = Theme.Colors.Tile,
			size = UDim2.fromOffset(width, 56),
			textSize = 24,
			radius = 14,
			onClick = function()
				currentTab = tab.id
				refresh()
			end,
			parent = tabs,
		})
		container.LayoutOrder = i
		tabButtons[tab.id] = { container = container, face = face }
	end

	discoveredLabel = C.title("", 22, Theme.Colors.Text, {
		Size = UDim2.fromOffset(200, 28),
		Position = UDim2.fromOffset(590, 6),
		RichText = true,
		Parent = body,
	})
	local _, fill = C.progress(Theme.Colors.Yellow, {
		Size = UDim2.fromOffset(200, 16),
		Position = UDim2.fromOffset(590, 40),
		Parent = body,
	})
	discoveredFill = fill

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
			CellSize = UDim2.fromOffset(120, 132),
			CellPadding = UDim2.fromOffset(12, 14),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		C.padding(12, 6, 12, 6),
	})

	detail = C.section({ Size = UDim2.new(0, 350, 1, 0), Position = UDim2.new(1, -350, 0, 0), Parent = body })

	UIController.registerWindow("Recipes", window.frame, function()
		refresh()
	end)
end

function RecipeBookController:Init()
	build()
end

function RecipeBookController:Start()
	ClientState.onChanged(function()
		if UIController.isOpen("Recipes") then
			refresh()
		end
	end)
end

return RecipeBookController
