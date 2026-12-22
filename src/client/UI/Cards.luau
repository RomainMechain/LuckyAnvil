--!strict
-- Morceaux d'interface communs au sac, au livre et à l'enclume : fiche d'un objet (illustration, nom, lignes),
-- titres de section, lignes d'ingrédients et de traits. Un seul style, réglé ici.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Traits = require(Config:WaitForChild("Traits"))
local World = require(Config:WaitForChild("World"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local C = require(script.Parent:WaitForChild("Components"))

local Cards = {}

-- Où trouver ce qui ne se forge pas
local SPECIAL_SOURCE: { [string]: string } = {
	Debris = "Failed tries, salvage",
	AncientShard = "Inside Ancient nodes",
}

-- first : un seul lieu, quand la place manque
function Cards.sourceOf(resourceId: string, first: boolean?): string?
	if SPECIAL_SOURCE[resourceId] then
		return SPECIAL_SOURCE[resourceId]
	end
	local names: { string } = {}
	if resourceId == "Stone" or resourceId == "Wood" then
		table.insert(names, "MEADOW") -- partout dans la vallée
	end
	for _, place in World.Places do
		if table.find(place.resources, resourceId) then
			table.insert(names, place.name)
		end
	end
	return if #names == 0 then nil elseif first then names[1] else table.concat(names, ", ")
end

function Cards.clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Dégradé vertical, de `top` vers `bottom`
function Cards.gradient(top: Color3, bottom: Color3): UIGradient
	return C.new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 })
end

-- Liste verticale qui défile, sans barre visible tant qu'elle tient à l'écran
function Cards.scroll(props: C.Props, spacing: number): ScrollingFrame
	local frame = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.Colors.TextDim,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, {
		C.list(Enum.FillDirection.Vertical, spacing),
		C.padding(3, 0, 6, 3), -- place pour les contours, sinon coupés par le bord
	})
	for key, value in props do
		(frame :: any)[key] = value
	end
	return frame
end

-- Titre d'un groupe de cases, avec un filet à droite
function Cards.heading(parent: Instance, order: number, text: string, color: Color3, detail: string?)
	local row = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 28),
		LayoutOrder = order,
		Parent = parent,
	}, {
		C.list(Enum.FillDirection.Horizontal, 10, { VerticalAlignment = Enum.VerticalAlignment.Center }),
	})
	C.title(text, 21, color, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 1,
		Parent = row,
	})
	if detail then
		C.label({
			Text = detail,
			TextSize = 17,
			TextColor3 = Theme.Colors.TextDim,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			Parent = row,
		})
	end
end

-- Grille qui prend la hauteur de son contenu
function Cards.grid(parent: Instance, order: number, cell: Vector2, gap: number): Frame
	return C.new("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		LayoutOrder = order,
		Parent = parent,
	}, {
		C.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(cell.X, cell.Y),
			CellPadding = UDim2.fromOffset(gap, gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		C.padding(4, 0, 8, 4),
	})
end

-- Petite pastille posée dans un coin d'une case. corner : (0,0) en haut à gauche, (1,1) en bas à droite.
function Cards.corner(parent: Instance, text: string, color: Color3, corner: Vector2)
	local chip = C.chip(text, color, 13, parent)
	chip.AnchorPoint = corner
	chip.Position = UDim2.new(corner.X, if corner.X == 0 then -4 else 4, corner.Y, if corner.Y == 0 then -4 else 4)
	chip.ZIndex = 6
end

export type Art = {
	icon: string?,
	name: string,
	colorKey: string?,
	color: Color3, -- rareté, variante ou accent
	nameColor: Color3?,
	tag: string?, -- étiquette en haut à gauche (rareté)
	tagColor: Color3?,
	kind: string?, -- texte en haut à droite (« PICKAXE »)
	height: number?,
}

-- Haut d'une fiche : illustration sur un halo coloré, étiquettes et nom. Renvoie la hauteur occupée.
function Cards.art(parent: Instance, art: Art): number
	local height = art.height or 150
	local panel = C.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 0, height),
		Parent = parent,
	}, {
		C.corner(22),
		Cards.gradient(Theme.darken(art.color, 0.35), Theme.darken(art.color, 0.78)),
	})
	-- rayons doux derrière l'objet
	local rays = C.new("Frame", {
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		Parent = panel,
	})
	for i = 1, 6 do
		C.new("Frame", {
			BackgroundColor3 = art.color:Lerp(Color3.new(1, 1, 1), 0.4),
			BackgroundTransparency = 0.88,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromOffset(300, 18),
			Rotation = i * 30 + 8,
			Parent = rays,
		})
	end
	local icon = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(height - 6, height - 6),
		Parent = panel,
	})
	C.icon(icon, art.icon, art.name, art.colorKey)
	if art.tag then
		local chip = C.chip(art.tag, art.tagColor or art.color, 17, panel)
		chip.Position = UDim2.fromOffset(12, 12)
	end
	if art.kind then
		C.title(art.kind, 16, Theme.Colors.Text, {
			Size = UDim2.fromOffset(160, 30),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, 12),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTransparency = 0.15,
			Parent = panel,
		})
	end
	local name = C.title(string.upper(art.name), 30, art.nameColor or Theme.Colors.Text, {
		Size = UDim2.new(1, -24, 0, 34),
		Position = UDim2.fromOffset(12, height + 8),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Parent = parent,
	})
	C.new("UITextSizeConstraint", { MaxTextSize = 30, Parent = name })
	return height + 46
end

-- Bloc de texte sur fond de tuile (pouvoir unique, énigme)
function Cards.box(parent: Instance, order: number, title: string?, text: string, color: Color3)
	local head = if title then `<font color="#{color:ToHex()}">{title}</font>\n` else ""
	local label = C.label({
		Text = head .. text,
		TextSize = 17,
		TextWrapped = true,
		LineHeight = 1.1,
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.3,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -8, 0, 0),
		LayoutOrder = order,
		Parent = parent,
	})
	C.corner(14).Parent = label
	C.padding(9, 12).Parent = label
end

-- Ligne « libellé ........ valeur »
function Cards.stat(parent: Instance, order: number, name: string, value: string, color: Color3?)
	local row = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.3,
		Size = UDim2.new(1, -8, 0, 40),
		LayoutOrder = order,
		Parent = parent,
	}, { C.corner(12), C.padding(0, 14, 0, 14) })
	C.label({
		Text = name,
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		Size = UDim2.fromScale(0.5, 1),
		Parent = row,
	})
	C.title(value, 21, color or Theme.Colors.Text, {
		Size = UDim2.fromScale(0.7, 1),
		Position = UDim2.fromScale(0.3, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		RichText = true,
		Parent = row,
	})
end

-- tall : description sur deux lignes, pour les colonnes étroites
function Cards.trait(parent: Instance, order: number, traitId: string, tall: boolean?)
	local trait = Traits.ById[traitId]
	local row = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.3,
		Size = if tall then UDim2.new(1, 0, 0, 62) else UDim2.new(1, -8, 0, 50),
		LayoutOrder = order,
		Parent = parent,
	}, { C.corner(14), C.padding(5, if tall then 8 else 12, 5, if tall then 8 else 12) })
	C.title(string.upper(trait and trait.name or traitId), 19, Theme.Colors.Yellow, {
		Size = UDim2.new(1, 0, 0, 21),
		Parent = row,
	})
	C.label({
		Text = trait and trait.description or "",
		TextSize = if tall then 14 else 16,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = tall == true,
		TextYAlignment = if tall then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
		Size = UDim2.new(1, 0, 0, if tall then 31 else 18),
		Position = UDim2.fromOffset(0, 21),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = row,
	})
end

export type NeedOptions = {
	icon: string?,
	name: string,
	colorKey: string,
	have: number,
	need: number,
	source: string?, -- aide affichée quand il en manque (« COPPER CANYON », « Make it at the anvil »)
	onClick: (() -> ())?,
}

-- Ligne d'ingrédient : ce qu'on a sur ce qu'il faut, et où trouver ce qui manque
function Cards.need(parent: Instance, order: number, options: NeedOptions)
	local enough = options.have >= options.need
	local showSource = not enough and options.source ~= nil
	local row: TextButton = C.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Tile,
		BackgroundTransparency = 0.25,
		Size = UDim2.new(1, -8, 0, 52),
		LayoutOrder = order,
		Parent = parent,
	}, { C.corner(14), C.stroke(2, if enough then Theme.Colors.Green else Theme.Colors.Outline) })
	local icon = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(52, 52), Parent = row })
	C.icon(icon, options.icon, options.name, options.colorKey)
	C.title(options.name, 20, Theme.Colors.Text, {
		Size = UDim2.new(1, -140, 0, if showSource then 26 else 52),
		Position = UDim2.fromOffset(58, if showSource then 4 else 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = row,
	})
	if showSource then
		C.label({
			Text = options.source,
			TextSize = 15,
			TextColor3 = if options.onClick then Theme.Colors.Orange else Theme.Colors.TextDim,
			Size = UDim2.new(1, -140, 0, 18),
			Position = UDim2.fromOffset(58, 29),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
	end
	C.title(`{options.have}/{options.need}`, 21, if enough then Theme.Colors.Green else Theme.Colors.Red, {
		Size = UDim2.new(0, 80, 1, 0),
		Position = UDim2.new(1, -92, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
	local onClick = options.onClick
	if onClick then
		row.Activated:Connect(onClick)
	end
end

return Cards
