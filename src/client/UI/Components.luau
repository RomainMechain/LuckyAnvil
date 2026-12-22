--!strict
-- Petite bibliothèque de composants d'interface, construits en code (pas de dépendance externe).
-- Style des maquettes : contours épais sombres, boutons « 3D » avec une ombre en dessous, coins arrondis,
-- titres en Luckiest Guy avec contour.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent:WaitForChild("Theme"))

local C = {}

export type Props = { [string]: any }

-- Crée une instance, applique ses propriétés, puis ses enfants. Parent est appliqué en dernier.
function C.new(className: string, props: Props?, children: { Instance }?): any
	local instance: any = Instance.new(className)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			instance[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function C.corner(radius: number): UICorner
	return C.new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

-- Contour d'un cadre
function C.stroke(thickness: number, color: Color3?): UIStroke
	return C.new("UIStroke", {
		Thickness = thickness,
		Color = color or Theme.Colors.Outline,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- Contour du texte (titres « gonflés » des maquettes)
function C.textStroke(thickness: number, color: Color3?): UIStroke
	return C.new("UIStroke", {
		Thickness = thickness,
		Color = color or Theme.Colors.Outline,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

function C.padding(top: number, right: number?, bottom: number?, left: number?): UIPadding
	return C.new("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right or top),
		PaddingBottom = UDim.new(0, bottom or top),
		PaddingLeft = UDim.new(0, left or right or top),
	})
end

function C.list(direction: Enum.FillDirection, spacing: number, props: Props?): UIListLayout
	local layout = C.new("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, spacing),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	for key, value in props or {} do
		(layout :: any)[key] = value
	end
	return layout
end

-- Texte courant (Fredoka One)
function C.label(props: Props): TextLabel
	local defaults: Props = {
		BackgroundTransparency = 1,
		FontFace = Theme.Fonts.Body,
		TextColor3 = Theme.Colors.Text,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
	}
	for key, value in props do
		defaults[key] = value
	end
	return C.new("TextLabel", defaults)
end

-- Titre (Luckiest Guy) avec contour
function C.title(text: string, size: number, color: Color3?, props: Props?): TextLabel
	local label = C.label({
		Text = text,
		TextSize = size,
		FontFace = Theme.Fonts.Title,
		TextColor3 = color or Theme.Colors.Text,
	})
	C.textStroke(math.max(2, size / 12)).Parent = label
	for key, value in props or {} do
		(label :: any)[key] = value
	end
	return label
end

export type ButtonOptions = {
	text: string?,
	color: Color3,
	size: UDim2,
	position: UDim2?,
	anchor: Vector2?,
	textSize: number?,
	textColor: Color3?,
	radius: number?,
	depth: number?, -- hauteur de l'ombre « 3D »
	onClick: (() -> ())?,
	parent: Instance?,
}

-- Bouton « 3D » : une face colorée posée sur une ombre plus sombre ; la face s'enfonce quand on appuie.
-- Renvoie le conteneur (à positionner) et la face (TextButton, pour y ajouter une icône ou changer le texte).
function C.button(options: ButtonOptions): (Frame, TextButton)
	local depth = options.depth or 6
	local radius = options.radius or 14
	local container: Frame = C.new("Frame", {
		Name = "Button",
		BackgroundTransparency = 1,
		Size = options.size,
		Position = options.position or UDim2.new(),
		AnchorPoint = options.anchor or Vector2.zero,
		Parent = options.parent,
	})
	C.new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Theme.darken(options.color, 0.35),
		Size = UDim2.new(1, 0, 1, -depth),
		Position = UDim2.fromOffset(0, depth),
		Parent = container,
	}, { C.corner(radius), C.stroke(3) })
	local face: TextButton = C.new("TextButton", {
		Name = "Face",
		AutoButtonColor = false,
		BackgroundColor3 = options.color,
		Size = UDim2.new(1, 0, 1, -depth),
		Text = options.text or "",
		FontFace = Theme.Fonts.Title,
		TextSize = options.textSize or 26,
		TextColor3 = options.textColor or Theme.Colors.Text,
		Parent = container,
	}, { C.corner(radius), C.stroke(3) })
	if options.text and options.text ~= "" then
		C.textStroke(math.max(2, (options.textSize or 26) / 12)).Parent = face
	end

	local up = UDim2.fromOffset(0, 0)
	local down = UDim2.fromOffset(0, depth - 2)
	local tweenInfo = TweenInfo.new(0.06)
	face.MouseButton1Down:Connect(function()
		TweenService:Create(face, tweenInfo, { Position = down }):Play()
	end)
	local function release()
		TweenService:Create(face, tweenInfo, { Position = up }):Play()
	end
	face.MouseButton1Up:Connect(release)
	face.MouseLeave:Connect(release)
	if options.onClick then
		local onClick = options.onClick
		face.Activated:Connect(function()
			onClick()
		end)
	end
	return container, face
end

-- Change la couleur d'un bouton créé par C.button (ex. bouton désactivé en gris)
function C.setButtonColor(container: Frame, color: Color3)
	local face = container:FindFirstChild("Face") :: GuiObject?
	local shadow = container:FindFirstChild("Shadow") :: GuiObject?
	if face then
		face.BackgroundColor3 = color
	end
	if shadow then
		shadow.BackgroundColor3 = Theme.darken(color, 0.35)
	end
end

-- Sous-panneau sombre (colonnes des fenêtres)
function C.section(props: Props): Frame
	local frame = C.new("Frame", { BackgroundColor3 = Theme.Colors.Section, BorderSizePixel = 0 })
	for key, value in props do
		frame[key] = value
	end
	C.corner(22).Parent = frame
	return frame
end

-- Barre de progression : renvoie la piste et le remplissage (taille X en échelle 0..1)
function C.progress(color: Color3, props: Props): (Frame, Frame)
	local track = C.new("Frame", { BackgroundColor3 = Theme.Colors.Track, BorderSizePixel = 0 })
	for key, value in props do
		track[key] = value
	end
	C.corner(999).Parent = track
	local fill = C.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	}, { C.corner(999) })
	return track, fill
end

function C.setProgress(fill: Frame, ratio: number)
	ratio = math.clamp(ratio, 0, 1)
	fill.Size = UDim2.fromScale(ratio, 1)
	fill.Visible = ratio > 0
end

-- Couleurs des tuiles de remplacement, en attendant les vraies icônes (ServerStorage/Icons)
local FALLBACK_COLORS: { [string]: Color3 } = {
	Wood = Color3.fromRGB(150, 100, 55),
	Stone = Color3.fromRGB(135, 135, 145),
	Copper = Color3.fromRGB(215, 125, 60),
	Iron = Color3.fromRGB(120, 140, 170),
	Quartz = Color3.fromRGB(240, 140, 200),
	Silver = Color3.fromRGB(210, 215, 230),
	AncientShard = Color3.fromRGB(89, 237, 225),
	Debris = Color3.fromRGB(95, 90, 105),
	Intermediate = Color3.fromRGB(150, 125, 215),
	Tool = Color3.fromRGB(225, 150, 70),
	Weapon = Color3.fromRGB(150, 170, 205),
	Trinket = Color3.fromRGB(215, 110, 220),
	MinorLuckPotion = Color3.fromRGB(70, 200, 95),
	LuckPotion = Color3.fromRGB(40, 170, 75),
	HintScroll = Color3.fromRGB(215, 180, 120),
}

local function initials(name: string): string
	local letters = ""
	for word in string.gmatch(name, "%a+") do
		if #letters < 2 and string.upper(string.sub(word, 1, 1)) == string.sub(word, 1, 1) then
			letters ..= string.sub(word, 1, 1)
		end
	end
	return if letters == "" then string.upper(string.sub(name, 1, 2)) else letters
end

-- Remplit `parent` avec l'icône d'un objet, ou une pastille avec ses initiales si l'icône n'existe pas encore.
function C.icon(parent: GuiObject, icon: string?, name: string, colorKey: string?)
	if icon then
		C.new("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			Image = icon,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromScale(0.8, 0.8),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = parent,
		})
		return
	end
	local color = (colorKey and FALLBACK_COLORS[colorKey]) or Theme.Colors.Purple
	local badge = C.new("Frame", {
		Name = "Icon",
		BackgroundColor3 = color,
		Size = UDim2.fromScale(0.62, 0.62),
		Position = UDim2.fromScale(0.5, 0.48),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = parent,
	}, {
		C.new("UICorner", { CornerRadius = UDim.new(0.3, 0) }),
		C.stroke(3),
		C.new("UIAspectRatioConstraint", { AspectRatio = 1 }),
	})
	C.title(initials(name), 26, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = badge,
	})
	C.padding(6).Parent = badge
end

export type TileOptions = {
	size: UDim2,
	icon: string?,
	name: string,
	colorKey: string?,
	count: string?, -- texte en bas à droite (« 12 », « ×2 »)
	borderColor: Color3?, -- contour coloré (variante, sélection, rareté)
	bottomBar: Color3?, -- petite barre colorée en bas (rareté, comme la barre d'action des maquettes)
	empty: boolean?,
	onClick: (() -> ())?,
	parent: Instance?,
	layoutOrder: number?,
}

-- Case d'inventaire carrée
function C.tile(options: TileOptions): TextButton
	local tile: TextButton = C.new("TextButton", {
		Name = options.name,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = if options.empty then Theme.Colors.TileEmpty else Theme.Colors.Tile,
		Size = options.size,
		LayoutOrder = options.layoutOrder or 0,
		Parent = options.parent,
	}, { C.corner(16) })
	local stroke = C.stroke(if options.borderColor then 4 else 3, options.borderColor)
	stroke.Parent = tile
	if not options.empty then
		C.icon(tile, options.icon, options.name, options.colorKey)
	end
	if options.count then
		C.title(options.count, 22, Theme.Colors.Text, {
			Name = "Count",
			Size = UDim2.new(1, -10, 0, 24),
			Position = UDim2.new(0, 0, 1, -28),
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 3,
			Parent = tile,
		})
	end
	if options.bottomBar then
		C.new("Frame", {
			Name = "Bar",
			BackgroundColor3 = options.bottomBar,
			Size = UDim2.new(0.7, 0, 0, 6),
			Position = UDim2.new(0.5, 0, 1, -10),
			AnchorPoint = Vector2.new(0.5, 0),
			Parent = tile,
		}, { C.corner(999) })
	end
	if options.onClick then
		local onClick = options.onClick
		tile.Activated:Connect(function()
			onClick()
		end)
	end
	return tile
end

-- Petite étiquette colorée (traits, « SECRET », « 1 IN 400 »)
function C.chip(text: string, color: Color3, textSize: number?, parent: Instance?): Frame
	local size = textSize or 16
	local chip = C.new("Frame", {
		Name = "Chip",
		BackgroundColor3 = color,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size + 14),
		Parent = parent,
	}, { C.corner(10), C.stroke(3), C.padding(0, 10, 0, 10) })
	C.title(text, size, Theme.Colors.Text, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = chip,
	})
	return chip
end

export type WindowOptions = {
	title: string,
	color: Color3, -- couleur du bandeau de titre
	size: Vector2,
	onClose: () -> (),
	parent: Instance,
}

export type Window = {
	frame: Frame,
	body: Frame,
}

-- Fenêtre des maquettes : grand panneau violet nuit, bandeau de titre coloré au-dessus, bouton fermer rouge.
function C.window(options: WindowOptions): Window
	local frame: Frame = C.new("Frame", {
		Name = options.title,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(options.size.X, options.size.Y),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		Parent = options.parent,
	})
	-- Ombre portée puis panneau : deux enfants, car un enfant est toujours dessiné devant son parent
	C.new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Theme.Colors.Overlay,
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 10),
		ZIndex = -1,
		Parent = frame,
	}, { C.corner(32) })
	C.new("Frame", {
		Name = "Panel",
		BackgroundColor3 = Theme.Colors.Window,
		Active = true, -- un appui à côté d'un bouton ne ferme pas la fenêtre
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = frame,
	}, { C.corner(32), C.stroke(5) })

	local banner = C.new("Frame", {
		Name = "TitleBanner",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(math.max(320, #options.title * 26 + 80), 74),
		Position = UDim2.new(0.5, 0, 0, -26),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = 5,
		Parent = frame,
	})
	local _, bannerFace = C.button({
		color = options.color,
		size = UDim2.fromScale(1, 1),
		radius = 20,
		depth = 7,
		parent = banner,
	})
	bannerFace.Active = false
	bannerFace.AutoButtonColor = false
	C.title(options.title, 44, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = bannerFace,
	})

	C.button({
		text = "X",
		color = Theme.Colors.Red,
		size = UDim2.fromOffset(64, 64),
		position = UDim2.new(1, -36, 0, -14),
		textSize = 34,
		radius = 16,
		onClick = options.onClose,
		parent = frame,
	})

	local body: Frame = C.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -56, 1, -96),
		Position = UDim2.fromOffset(28, 66),
		Parent = frame,
	})
	return { frame = frame, body = body }
end

return C
