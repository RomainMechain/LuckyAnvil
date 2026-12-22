--!strict
-- Livre de recettes. À gauche les chapitres, au centre les recettes rangées par ce qu'on peut en faire (prêtes,
-- ingrédients manquants, niveau trop bas), à droite la fiche : ce qu'il faut, ce qu'on a, et où trouver le reste.
-- Le chapitre SECRETS réunit les pages retrouvées, les énigmes entendues et le journal des essais ratés.
-- Les recettes cachées non découvertes ne sont que des cases « ??? » : le client n'en connaît que le nombre.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Cards = require(UI:WaitForChild("Cards"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local Novelty = require(script.Parent.Parent:WaitForChild("Novelty"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local CraftController = require(script.Parent:WaitForChild("CraftController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local Config = ReplicatedStorage:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Secrets = require(Config:WaitForChild("Secrets"))
local UiIcons = require(Config:WaitForChild("UiIcons"))

local WINDOW = "Recipes"
local CARD = Vector2.new(172, 138)

type Chapter = "All" | "Tools" | "Weapons" | "Materials" | "Secrets"

local CHAPTERS: { { id: Chapter, label: string, color: Color3, icon: string? } } = {
	{ id = "All", label = "ALL", color = Theme.Colors.Purple, icon = UiIcons.Book },
	{ id = "Tools", label = "TOOLS", color = Theme.Colors.Orange },
	{ id = "Weapons", label = "WEAPONS", color = Theme.Colors.Blue },
	{ id = "Materials", label = "MATERIALS", color = Theme.Colors.Yellow },
	{ id = "Secrets", label = "SECRETS", color = Theme.Colors.Pink, icon = UiIcons.Scroll },
}
-- Recette dont l'icône illustre le chapitre
local CHAPTER_SAMPLE: { [string]: string } =
	{ Tools = "CopperPickaxe", Weapons = "CopperSword", Materials = "CopperIngot" }
local KIND: { [string]: string } = { Weapon = "WEAPON", Tool = "TOOL", Trinket = "TRINKET", Intermediate = "MATERIAL" }

local RecipeBookController = {}

local chapter: Chapter = "All"
local selectedId: string? = nil -- id de recette, « hint:n », « try:n » ou « ??? »

local chapterButtons: { [Chapter]: { container: Frame, count: TextLabel, icon: Frame, dot: Frame } } = {}
local discoveredLabel: TextLabel
local discoveredFill: Frame
local list: ScrollingFrame
local detail: Frame

local refresh: () -> ()

local function choose(id: string)
	selectedId = id
	Novelty.clear(`recipe:{id}`)
	SoundController.play("Collect")
	refresh()
end

local function belongs(entry: ClientState.BookEntry): boolean
	return chapter == "All"
		or (chapter == "Weapons" and entry.category == "Weapon")
		or (chapter == "Tools" and (entry.category == "Tool" or entry.category == "Trinket"))
		or (chapter == "Materials" and entry.category == "Intermediate")
		or (chapter == "Secrets" and entry.hidden)
end

local function entryOf(state: ClientState.State, id: string?): ClientState.BookEntry?
	for _, entry in state.book.entries do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

-- ===== Centre : cartes de recettes =====

local function card(parent: Instance, id: string, order: number, color: Color3?): TextButton
	local selected = selectedId == id
	local button: TextButton = C.new("TextButton", {
		Name = id,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = if selected then Theme.Colors.Tile:Lerp(Theme.Colors.Purple, 0.25) else Theme.Colors.Tile,
		LayoutOrder = order,
		Parent = parent,
	}, {
		C.corner(18),
		C.stroke(if selected then 5 else 3, if selected then Theme.Colors.Yellow else color),
	})
	button.Activated:Connect(function()
		choose(id)
	end)
	return button
end

local function recipeCard(state: ClientState.State, parent: Instance, order: number, entry: ClientState.BookEntry)
	local status = CraftController.statusOf(state, entry)
	local button = card(parent, entry.id, order, if entry.hidden then Theme.Colors.Pink else nil)
	local best = entry.best and Rarities.List[entry.best + 1]
	local icon = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(78, 78),
		Position = UDim2.new(0.5, 0, 0, 2),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = button,
	})
	C.icon(icon, entry.icon, entry.name, entry.category)
	local name = C.title(entry.name, 18, if entry.hidden then Theme.Colors.Pink else Theme.Colors.Text, {
		Size = UDim2.new(1, -12, 0, 22),
		Position = UDim2.fromOffset(6, 78),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = button,
	})
	C.new("UITextSizeConstraint", { MaxTextSize = 18, Parent = name })
	-- pied de carte : les ingrédients d'un coup d'œil (vert : on en a assez), ou le niveau demandé
	if status == "Locked" then
		icon.BackgroundTransparency = 1
		C.title(`SMITH LEVEL {entry.minLevel}`, 16, Theme.Colors.TextDim, {
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.new(0, 0, 1, -36),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = button,
		})
		C.new("Frame", {
			Name = "Shade",
			BackgroundColor3 = Theme.Colors.Section,
			BackgroundTransparency = 0.45,
			Size = UDim2.new(1, 0, 0, 78),
			ZIndex = 3,
			Parent = button,
		}, { C.corner(18) })
	else
		local row = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 32),
			Position = UDim2.new(0, 0, 1, -37),
			Parent = button,
		}, {
			C.list(Enum.FillDirection.Horizontal, 6, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		})
		for i, ingredient in entry.ingredients do
			local enough = CraftController.owned(state, ingredient.id) >= ingredient.qty
			local cell = C.new("Frame", {
				BackgroundColor3 = Theme.Colors.Section,
				Size = UDim2.fromOffset(46, 32),
				LayoutOrder = i,
				Parent = row,
			}, { C.corner(9), C.stroke(2, if enough then Theme.Colors.Green else Theme.Colors.Red) })
			local small = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(32, 32), Parent = cell })
			C.icon(small, ingredient.icon, ingredient.name, ingredient.id)
			C.title(tostring(ingredient.qty), 15, Theme.Colors.Text, {
				Size = UDim2.new(1, -4, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = 3,
				Parent = cell,
			})
		end
	end
	if Novelty.isNew(`recipe:{entry.id}`) then
		Cards.corner(button, "NEW", Theme.Colors.Red, Vector2.new(1, 0))
	elseif best then
		Cards.corner(button, "★", best.color, Vector2.new(1, 0)) -- maîtrise : meilleure rareté obtenue
	end
	if ClientState.tracked == entry.id then
		Cards.corner(button, "TRACKED", Theme.Colors.Orange, Vector2.new(0, 0))
	end
end

local function refreshRecipes(state: ClientState.State)
	local groups: { { status: string, title: string, detail: string, color: Color3 } } = {
		{ status = "Ready", title = "READY TO FORGE", detail = "go to the anvil!", color = Theme.Colors.Green },
		{ status = "Missing", title = "GATHER MORE", detail = "red: not enough yet", color = Theme.Colors.Yellow },
		{ status = "Locked", title = "NEXT LEVELS", detail = "forge to level up", color = Theme.Colors.TextDim },
	}
	local first: string? = nil
	for index, group in groups do
		local entries: { ClientState.BookEntry } = {}
		for _, entry in state.book.entries do
			if belongs(entry) and CraftController.statusOf(state, entry) == group.status then
				table.insert(entries, entry)
			end
		end
		if #entries == 0 then
			continue
		end
		table.sort(entries, function(a, b)
			return if a.minLevel ~= b.minLevel then a.minLevel < b.minLevel else a.name < b.name
		end)
		Cards.heading(list, index * 2, group.title, group.color, group.detail)
		local grid = Cards.grid(list, index * 2 + 1, CARD, 11)
		for i, entry in entries do
			first = first or entry.id
			recipeCard(state, grid, i, entry)
		end
	end
	if not selectedId and first then
		selectedId = first
		Cards.clear(list)
		refreshRecipes(state)
	end
end

-- ===== Centre : chapitre SECRETS =====

local function perks(state: ClientState.State)
	local count = state.secrets.count
	local milestone = Secrets.nextMilestone(count)
	local bonuses = state.secrets.bonuses
	local parts: { string } = {}
	if bonuses.harvest > 0 then
		table.insert(parts, string.format("+%d%% mining", math.floor(bonuses.harvest * 100 + 0.5)))
	end
	if bonuses.luck > 0 then
		table.insert(parts, string.format("+%.2f luck", bonuses.luck))
	end
	if bonuses.bag > 0 then
		table.insert(parts, `+{bonuses.bag} bag`)
	end
	if bonuses.sell > 0 then
		table.insert(parts, string.format("+%d%% sales", math.floor(bonuses.sell * 100 + 0.5)))
	end
	local now = if #parts > 0 then table.concat(parts, " · ") else "Every page found makes you stronger, forever."
	local goal = if milestone
		then `\n<font color="#ffc21f">At {milestone.count} pages: {milestone.reward}</font>`
		else '\n<font color="#ffc21f">The book is complete!</font>'
	Cards.box(
		list,
		1,
		`{bonuses.title or "Aldric's lost book"} · {count}/{state.secrets.total} pages`,
		now .. goal,
		Theme.Colors.Pink
	)
end

local function refreshSecrets(state: ClientState.State)
	perks(state)
	Cards.heading(list, 2, "LOST PAGES", Theme.Colors.Pink, nil)
	local grid = Cards.grid(list, 3, CARD, 11)
	local order = 0
	local first: string? = nil
	for _, entry in state.book.entries do
		if entry.hidden then
			order += 1
			first = first or entry.id
			recipeCard(state, grid, order, entry)
		end
	end
	for i = 1, state.book.hiddenTotal - state.book.hiddenDiscovered do
		order += 1
		local hint = state.hints[i]
		local id = if hint then `hint:{i}` else `???{i}`
		first = first or id
		local button = card(grid, id, order, if hint then Theme.Colors.Yellow else nil)
		if selectedId ~= id then
			button.BackgroundColor3 = Theme.Colors.TileLocked
		end
		C.title("?", 46, if hint then Theme.Colors.Yellow else Theme.Colors.Tile, {
			Size = UDim2.new(1, 0, 0, 54),
			Position = UDim2.fromOffset(0, 4),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = button,
		})
		C.label({
			Text = if hint then `"{hint.riddle}"` else "???",
			TextSize = 14,
			TextColor3 = if hint then Theme.Colors.Text else Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -16, 0, 74),
			Position = UDim2.fromOffset(8, 58),
			Parent = button,
		})
		if hint and Novelty.isNew(`hint:{hint.riddle}`) then
			Cards.corner(button, "NEW", Theme.Colors.Red, Vector2.new(1, 0))
		end
	end

	-- Journal : ce qui a déjà été essayé, pour ne pas tourner en rond
	Cards.heading(list, 4, "YOUR EXPERIMENTS", Theme.Colors.Teal, "glowing ones are close to a secret")
	if #state.journal == 0 then
		Cards.box(
			list,
			5,
			nil,
			"Nothing tried yet. Open EXPERIMENT at the anvil, every failed try is written here.",
			Theme.Colors.TextDim
		)
	end
	for i, try in state.journal do
		local row = C.new("Frame", {
			BackgroundColor3 = if try.close then Theme.darken(Theme.Colors.Teal, 0.72) else Theme.Colors.Section,
			Size = UDim2.new(1, -14, 0, 56),
			LayoutOrder = 5 + i,
			Parent = list,
		}, {
			C.corner(14),
			C.stroke(if try.close then 3 else 2, if try.close then Theme.Colors.Teal else nil),
		})
		local items = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -110, 1, 0),
			Position = UDim2.fromOffset(8, 0),
			Parent = row,
		}, { C.list(Enum.FillDirection.Horizontal, 8) })
		for k, ingredient in try.items do
			local cell = C.new("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(98, 56),
				LayoutOrder = k,
				Parent = items,
			})
			local icon = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(56, 56), Parent = cell })
			C.icon(icon, ingredient.icon, ingredient.name, ingredient.id)
			C.title(`×{ingredient.qty}`, 20, Theme.Colors.Text, {
				Size = UDim2.fromOffset(44, 56),
				Position = UDim2.fromOffset(54, 0),
				Parent = cell,
			})
		end
		C.title(
			if try.close then "CLOSE!" else "NO",
			20,
			if try.close then Theme.Colors.Teal else Theme.Colors.TextDim,
			{
				Size = UDim2.new(0, 90, 1, 0),
				Position = UDim2.new(1, -104, 0, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = row,
			}
		)
	end
	if not selectedId and first then
		selectedId = first
		Cards.clear(list)
		refreshSecrets(state)
	end
end

-- ===== Droite : fiche =====

local function rowsAt(top: number, bottom: number): ScrollingFrame
	return Cards.scroll({
		Size = UDim2.new(1, -20, 1, -(top + bottom)),
		Position = UDim2.fromOffset(14, top),
		ScrollBarThickness = 4,
		Parent = detail,
	}, 7)
end

local function showUnknown(state: ClientState.State)
	local index = if selectedId and string.sub(selectedId, 1, 5) == "hint:"
		then tonumber(string.sub(selectedId, 6))
		else nil
	local hint = if index then state.hints[index] else nil
	local top = Cards.art(detail, {
		name = "???",
		icon = UiIcons.Scroll,
		color = if hint then Theme.Colors.Yellow else Theme.Colors.Purple,
		nameColor = Theme.Colors.Pink,
		tag = "SECRET",
		tagColor = Theme.Colors.Pink,
	})
	local rows = rowsAt(top, 14)
	if not hint then
		Cards.box(
			rows,
			1,
			"HOW TO FIND IT",
			"Ask the villagers for rumors, they know old riddles.",
			Theme.Colors.Yellow
		)
		Cards.box(
			rows,
			2,
			"EXPERIMENT",
			"Mix up to 3 items at the anvil. When it glows, you are close!",
			Theme.Colors.Teal
		)
		Cards.box(rows, 3, "HINT SCROLL", "Reveals one ingredient, with its exact amount.", Theme.Colors.Purple)
		return
	end
	Novelty.clear(`hint:{hint.riddle}`)
	Cards.box(rows, 1, "THE RIDDLE", `"{hint.riddle}"`, Theme.Colors.Yellow)
	if #hint.revealed == 0 then
		Cards.box(
			rows,
			2,
			"STUCK?",
			"A Hint Scroll reveals one ingredient of a secret recipe. The General Store sells them.",
			Theme.Colors.Purple
		)
		return
	end
	for i, ingredient in hint.revealed do
		Cards.need(rows, 1 + i, {
			icon = ingredient.icon,
			name = ingredient.name,
			colorKey = ingredient.id,
			have = CraftController.owned(state, ingredient.id),
			need = ingredient.qty,
			source = Cards.sourceOf(ingredient.id, true),
		})
	end
	for i = #hint.revealed + 1, hint.slots do
		Cards.stat(rows, 1 + i, "One more ingredient", "?", Theme.Colors.Pink)
	end
end

-- Maîtrise : une étoile par rareté, allumée jusqu'à la meilleure obtenue
local function masteryRow(parent: Instance, order: number, entry: ClientState.BookEntry)
	local row = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.3,
		Size = UDim2.new(1, -8, 0, 42),
		LayoutOrder = order,
		Parent = parent,
	}, { C.corner(12) })
	C.label({
		Text = "Best",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		Size = UDim2.new(0, 60, 1, 0),
		Position = UDim2.fromOffset(14, 0),
		Parent = row,
	})
	for i, rarity in Rarities.List do
		local reached = entry.best ~= nil and entry.best >= i - 1
		C.title("★", 25, if reached then rarity.color else Theme.Colors.TileLocked, {
			Size = UDim2.new(0, 34, 1, 0),
			Position = UDim2.new(1, -12 - (#Rarities.List - i + 1) * 36, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = row,
		})
	end
end

local function showRecipe(state: ClientState.State, entry: ClientState.BookEntry)
	local status = CraftController.statusOf(state, entry)
	local accent = if entry.hidden
		then Theme.Colors.Pink
		elseif entry.category == "Weapon" then Theme.Colors.Blue
		elseif entry.category == "Intermediate" then Theme.Colors.Yellow
		else Theme.Colors.Orange
	local top = Cards.art(detail, {
		icon = entry.icon,
		name = entry.name,
		colorKey = entry.category,
		color = accent,
		nameColor = if entry.hidden then Theme.Colors.Pink else nil,
		tag = if entry.hidden then "SECRET" else nil,
		kind = KIND[entry.category],
		height = 130,
	})
	local rows = rowsAt(top, 98)
	for i, ingredient in entry.ingredients do
		local sub = entryOf(state, ingredient.id)
		Cards.need(rows, i, {
			icon = ingredient.icon,
			name = ingredient.name,
			colorKey = ingredient.id,
			have = CraftController.owned(state, ingredient.id),
			need = ingredient.qty,
			source = if sub then "Forge it first ›" else Cards.sourceOf(ingredient.id, true),
			onClick = if sub
				then function()
					choose(sub.id)
				end
				else nil,
		})
	end
	if entry.power then
		Cards.box(rows, 10, "UNIQUE POWER", entry.power, Theme.Colors.Pink)
	else
		Cards.box(rows, 10, nil, entry.description, Theme.Colors.Text)
	end
	if entry.category ~= "Intermediate" then
		masteryRow(rows, 11, entry)
	end

	local recipeId = entry.id
	local nearAnvil = CraftController.nearAnvil()
	local tracked = ClientState.tracked == recipeId
	local text, color
	if status == "Locked" then
		text, color = `SMITH LEVEL {entry.minLevel}`, Theme.Colors.TileLocked
	elseif nearAnvil then
		text, color = "FORGE", Theme.Colors.Green
	elseif tracked then
		text, color = "STOP TRACKING", Theme.Colors.Tile
	else
		text, color = "TRACK", Theme.Colors.Yellow
	end
	C.button({
		text = text,
		color = color,
		size = UDim2.new(1, -28, 0, 76),
		position = UDim2.new(0, 14, 1, -88),
		textSize = if status == "Locked" or tracked then 28 else 36,
		depth = 8,
		onClick = function()
			if status == "Locked" then
				UIController.toast(`Forge other things to reach Smith level {entry.minLevel}`, Theme.Colors.Orange)
			elseif nearAnvil then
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

-- ===== Rafraîchissement =====

refresh = function()
	local state = ClientState.current
	if not state then
		return
	end
	local book = state.book
	discoveredLabel.Text = `{book.discoveredCount}/{book.total}`
	C.setProgress(discoveredFill, book.discoveredCount / math.max(book.total, 1))

	local current = chapter
	for _, def in CHAPTERS do
		chapter = def.id
		local button = chapterButtons[def.id]
		C.setButtonColor(button.container, if current == def.id then def.color else Theme.Colors.Tile)
		local ready, isNew = 0, false
		for _, entry in book.entries do
			if belongs(entry) then
				isNew = isNew or Novelty.isNew(`recipe:{entry.id}`)
				if CraftController.statusOf(state, entry) == "Ready" then
					ready += 1
				end
			end
		end
		if def.id == "Secrets" then
			button.count.Text = `{book.hiddenDiscovered}/{book.hiddenTotal}`
			isNew = isNew or Novelty.count("hint:") > 0
		else
			button.count.Text = if ready > 0 then `<font color="#44d354">{ready} ready</font>` else ""
		end
		button.dot.Visible = isNew
		if not button.icon:FindFirstChild("Icon") then
			local sample = entryOf(state, CHAPTER_SAMPLE[def.id])
			C.icon(button.icon, def.icon or (sample and sample.icon), def.label)
		end
	end
	chapter = current

	local scroll = list.CanvasPosition
	Cards.clear(list)
	if chapter == "Secrets" then
		refreshSecrets(state)
	else
		refreshRecipes(state)
	end
	list.CanvasPosition = scroll

	Cards.clear(detail)
	local entry = entryOf(state, selectedId)
	if entry then
		showRecipe(state, entry)
	else
		showUnknown(state)
	end
end

-- Ouvre le livre sur une recette précise (depuis le sac)
function RecipeBookController.openAt(recipeId: string)
	chapter = "All"
	selectedId = recipeId
	Novelty.clear(`recipe:{recipeId}`)
	list.CanvasPosition = Vector2.zero
	UIController.open(WINDOW)
end

-- ===== Construction =====

local function build()
	local window = C.window({
		title = "RECIPE BOOK",
		color = Theme.Colors.Purple,
		size = Vector2.new(1220, 664),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	-- Chapitres
	local rail = C.section({ Size = UDim2.new(0, 226, 1, 0), Parent = body })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 0, 440),
		Position = UDim2.fromOffset(12, 12),
		Parent = rail,
	}, { C.list(Enum.FillDirection.Vertical, 10) })
	for i, def in CHAPTERS do
		local container, face = C.button({
			color = Theme.Colors.Tile,
			size = UDim2.new(1, 0, 0, 76),
			radius = 16,
			onClick = function()
				if chapter ~= def.id then
					chapter = def.id
					selectedId = nil
					list.CanvasPosition = Vector2.zero
					SoundController.play("Collect")
				end
				refresh()
			end,
			parent = holder,
		})
		container.LayoutOrder = i
		local icon = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(60, 60),
			Position = UDim2.new(0, 4, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Parent = face,
		})
		C.title(def.label, 21, Theme.Colors.Text, {
			Size = UDim2.new(1, -70, 0, 26),
			Position = UDim2.fromOffset(66, 10),
			Parent = face,
		})
		local count = C.title("", 17, Theme.Colors.Text, {
			Size = UDim2.new(1, -70, 0, 22),
			Position = UDim2.fromOffset(66, 37),
			RichText = true,
			Parent = face,
		})
		local dot = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Red,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -8, 0, 8),
			Size = UDim2.fromOffset(18, 18),
			Visible = false,
			ZIndex = 5,
			Parent = container,
		}, { C.corner(999), C.stroke(3) })
		chapterButtons[def.id] = { container = container, count = count, icon = icon, dot = dot }
	end
	C.title("DISCOVERED", 18, Theme.Colors.TextDim, {
		Size = UDim2.new(1, -28, 0, 24),
		Position = UDim2.new(0, 14, 1, -62),
		Parent = rail,
	})
	discoveredLabel = C.title("", 21, Theme.Colors.Yellow, {
		Size = UDim2.new(1, -28, 0, 24),
		Position = UDim2.new(0, 14, 1, -62),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = rail,
	})
	local _, fill = C.progress(Theme.Colors.Yellow, {
		Size = UDim2.new(1, -28, 0, 16),
		Position = UDim2.new(0, 14, 1, -32),
		Parent = rail,
	})
	discoveredFill = fill

	-- Recettes
	list = Cards.scroll({
		Size = UDim2.new(0, 566, 1, 0),
		Position = UDim2.fromOffset(242, 0),
		Parent = body,
	}, 8)

	detail = C.section({ Size = UDim2.new(0, 338, 1, 0), Position = UDim2.new(1, -338, 0, 0), Parent = body })

	UIController.registerWindow(WINDOW, window.frame, function()
		refresh()
	end)
end

function RecipeBookController:Init()
	build()
end

function RecipeBookController:Start()
	local wasOpen = false
	UIController.onWindowChanged(function(name)
		if wasOpen and name ~= WINDOW then
			Novelty.clearAll("recipe:")
			Novelty.clearAll("hint:")
		end
		wasOpen = name == WINDOW
	end)
	ClientState.onChanged(function()
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end)
end

return RecipeBookController
