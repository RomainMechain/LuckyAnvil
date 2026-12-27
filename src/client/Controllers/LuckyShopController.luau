--!strict
-- Fenêtre LUCKY SHOP (maquette « Boutique ») : tout ce qui se vend en Robux, sur une étagère qui défile de côté.
-- Les articles viennent de Config/LuckyShop, les prix et le droit d'acheter de RobuxStore.
--
-- Pas de fausse promotion ni de faux compte à rebours : les démonstrations sont calculées avec les vraies formules
-- (deux barres d'XP, chances Légendaire et Mythique du joueur avec et sans potion).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local Depths = require(Config:WaitForChild("Depths"))
local LuckyShop = require(Config:WaitForChild("LuckyShop"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Rarities = require(Config:WaitForChild("Rarities"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local ServerLuck = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerLuck"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Flair = require(UI:WaitForChild("Flair"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local RobuxStore = require(script.Parent.Parent:WaitForChild("RobuxStore"))
local LuckController = require(script.Parent:WaitForChild("LuckController"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local WINDOW = "LuckyShop"
local HEIGHT = 484
local WIDTH = { wide = 516, small = 330 } -- deux grandes cartes, et la suivante dépasse : on voit qu'il y a une suite
local WHITE = Color3.new(1, 1, 1)
local PRICE_COLOR = Theme.Colors.Yellow

local RACE_SECONDS, RACE_PAUSE = 2.2, 1.1 -- course d'XP : temps pour remplir la barre doublée, puis arrêt
local SWEEP_EVERY = 3.4 -- secondes entre deux reflets sur les boutons de prix

local LuckyShopController = {}

type Card = {
	entry: LuckyShop.Entry,
	scale: UIScale,
	pitch: TextLabel,
	price: TextLabel,
	gradient: UIGradient,
	shadow: Frame,
	refreshProof: (() -> ())?,
}

local cards: { Card } = {}
local shelf: ScrollingFrame
local arrows: { left: Frame, right: Frame }
-- Une fonction par élément animé, appelée à chaque image quand la fenêtre est ouverte (t en secondes)
local animations: { (t: number) -> () } = {}
local running: RBXScriptConnection? = nil

local function animate(step: (t: number) -> ())
	table.insert(animations, step)
end

-- ===== Démonstrations =====

local function proofPanel(card: Instance, header: string): Frame
	local panel = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Overlay,
		BackgroundTransparency = 0.35,
		Size = UDim2.new(1, -36, 0, 130),
		Position = UDim2.fromOffset(18, 250),
		Parent = card,
	}, { C.corner(18) })
	C.label({
		Text = header,
		TextSize = 18,
		TextTransparency = 0.1,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 7),
		Parent = panel,
	})
	return panel
end

-- Deux barres d'XP pour le même travail : la dorée est pleine quand l'autre est à moitié
local function xpRace(card: Instance)
	local panel = proofPanel(card, "SAME WORK, TWICE THE XP")
	local function lane(y: number, name: string, color: Color3): (Frame, TextLabel)
		C.title(name, 24, color, {
			Size = UDim2.fromOffset(116, 36),
			Position = UDim2.fromOffset(16, y),
			Parent = panel,
		})
		local _, fill = C.progress(color, {
			Size = UDim2.new(1, -290, 0, 24),
			Position = UDim2.fromOffset(134, y + 6),
			Parent = panel,
		})
		local result = C.title("", 23, color, {
			Size = UDim2.fromOffset(130, 36),
			Position = UDim2.new(1, -138, 0, y),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = panel,
		})
		return fill, result
	end
	local normalFill, normalResult = lane(36, "NORMAL", Color3.fromHex("#c3cbe6"))
	local doubleFill, doubleResult = lane(82, "2X XP", Theme.Colors.Yellow)
	animate(function(t)
		local progress = math.min(1, (t % (RACE_SECONDS + RACE_PAUSE)) / RACE_SECONDS)
		if Flair.still() then
			progress = 1
		end
		C.setProgress(doubleFill, progress)
		C.setProgress(normalFill, progress / 2)
		doubleResult.Text = if progress >= 1 then "LEVEL UP!" else ""
		normalResult.Text = if progress >= 1 then "HALFWAY" else ""
	end)
end

-- Chances Légendaire et Mythique du joueur, sans puis avec l'article (détail complet : bouton ALL ODDS)
local function oddsProof(card: Instance, entry: LuckyShop.Entry): () -> ()
	local panel = proofPanel(card, "YOUR CHANCES AT THE ANVIL")
	local rows: { { index: number, odds: TextLabel, gain: TextLabel } } = {}
	for i, rarity in { Rarities.ById.Legendary, Rarities.ById.Mythic } do
		local y = 36 + (i - 1) * 46
		C.title(string.upper(rarity.name), 24, rarity.color, {
			Size = UDim2.fromOffset(150, 36),
			Position = UDim2.fromOffset(16, y),
			Parent = panel,
		})
		local odds = C.title("", 24, WHITE, {
			Size = UDim2.new(1, -262, 0, 36),
			Position = UDim2.fromOffset(160, y),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = panel,
		})
		local gain = C.title("", 32, Theme.Colors.Yellow, {
			Size = UDim2.fromOffset(100, 36),
			Position = UDim2.new(1, -104, 0, y),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = panel,
		})
		rows[i] = { index = rarity.index + 1, odds = odds, gain = gain }
	end
	return function()
		local state = ClientState.current
		if not state then
			return
		end
		local level = ClientState.level("Blacksmith")
		local before, after = RobuxStore.luckEffect(entry.key)
		local without = RarityRoll.odds(level, before, state.rerollCommon, ClientState.minRarity())
		local with = RarityRoll.odds(level, after, state.rerollCommon, ClientState.minRarity())
		for _, row in rows do
			local low, high = without[row.index], with[row.index]
			row.odds.Text = string.format("%.2f%% → %.2f%%", low * 100, high * 100)
			row.gain.Text = string.format("×%.1f", high / low)
		end
	end
end

-- ===== Carte =====

local function buildArt(card: Frame, entry: LuckyShop.Entry, center: UDim2, size: number)
	-- CanvasGroup : les rayons et le ruban sont coupés aux coins arrondis de la carte
	local art = C.new("CanvasGroup", {
		Name = "Art",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = card,
	}, { C.corner(26) })
	C.new("Frame", {
		BackgroundColor3 = WHITE,
		Size = UDim2.fromScale(1, 1),
		Parent = art,
	}, { C.new("UIGradient", { Color = ColorSequence.new(entry.light, entry.dark), Rotation = 90 }) })
	local rays = Flair.image("Rays", size * 4.6, center, { ImageTransparency = 0.62, Parent = art })
	Flair.image("Glow", size * 1.9, center, { ImageTransparency = 0.15, Parent = art })
	if entry.ribbon then
		local ribbon = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Red,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(58, 58),
			Rotation = -45,
			Size = UDim2.fromOffset(240, 36),
			ZIndex = 3,
			Parent = art,
		}, { C.stroke(3) })
		C.title(entry.ribbon, 19, WHITE, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = ribbon,
		})
	end
	local phase = #cards * 1.7
	animate(function(t)
		if not Flair.still() then
			rays.Rotation = t * 9 + phase * 20
		end
	end)
end

local function buildIcon(card: Frame, entry: LuckyShop.Entry, center: UDim2, size: number)
	local phase = #cards * 1.7
	local icon = Flair.image(entry.icon, size, center, { ScaleType = Enum.ScaleType.Fit, ZIndex = 3, Parent = card })
	local sparkles: { ImageLabel } = {}
	for i = 1, 6 do
		sparkles[i] = Flair.image("Sparkle", size * (0.14 + 0.06 * (i % 3)), center, {
			ImageColor3 = entry.sparkle,
			ZIndex = if i % 2 == 0 then 2 else 4,
			Parent = card,
		})
	end
	animate(function(t)
		if Flair.still() then
			t = 0
		end
		icon.Position = center + UDim2.fromOffset(0, math.sin(t * 2 + phase) * 6)
		icon.Rotation = math.sin(t * 1.3 + phase) * 4
		for i, sparkle in sparkles do
			local angle = i / #sparkles * math.pi * 2 + t * 0.35
			local pulse = math.sin(t * 2.4 + i * 1.9)
			sparkle.Position = center
				+ UDim2.fromOffset(math.cos(angle) * size * 0.52, math.sin(angle) * size * (0.46 + 0.03 * pulse))
			sparkle.ImageTransparency = 0.3 - 0.3 * pulse
			sparkle.Rotation = pulse * 14
		end
	end)
end

local function press(entry: LuckyShop.Entry)
	local status = RobuxStore.status(entry.kind, entry.key)
	if status == "Owned" then
		UIController.toast("Already yours, forever. Thank you!", Theme.Colors.Gold)
	elseif status == "Buy" then
		RobuxStore.buy(entry.kind, entry.key)
	end
end

local function buildCard(entry: LuckyShop.Entry, order: number)
	local width = if entry.wide then WIDTH.wide else WIDTH.small
	-- Emplacement de taille fixe : l'animation d'ouverture ne bouscule pas les voisins
	local slot = C.new("Frame", {
		Name = entry.key,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, HEIGHT),
		LayoutOrder = order,
		Parent = shelf,
	})
	local card: Frame = C.new("Frame", {
		BackgroundColor3 = entry.dark,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = slot,
	}, { C.corner(26), C.stroke(5) })
	local scale: UIScale = C.new("UIScale", { Parent = card })

	local iconSize = if entry.wide then 226 else 190
	local center = if entry.wide then UDim2.fromOffset(146, 142) else UDim2.new(0.5, 0, 0, 118)
	buildArt(card, entry, center, iconSize)
	buildIcon(card, entry, center, iconSize)

	local centered = Enum.TextXAlignment.Center
	C.title(if entry.wide then entry.title else (entry.title:gsub("\n", " ")), if entry.wide then 56 else 36, WHITE, {
		LineHeight = 0.92,
		Size = if entry.wide then UDim2.new(1, -286, 0, 116) else UDim2.new(1, -20, 0, 44),
		Position = if entry.wide then UDim2.fromOffset(276, 28) else UDim2.fromOffset(10, 222),
		TextXAlignment = if entry.wide then Enum.TextXAlignment.Left else centered,
		ZIndex = 4,
		Parent = card,
	})
	local pitch = C.label({
		Text = entry.pitch,
		TextSize = 22,
		TextWrapped = true,
		TextXAlignment = if entry.wide then Enum.TextXAlignment.Left else centered,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = if entry.wide then UDim2.new(1, -292, 0, 100) else UDim2.new(1, -36, 0, 100),
		Position = if entry.wide then UDim2.fromOffset(278, 152) else UDim2.fromOffset(18, 274),
		ZIndex = 4,
		Parent = card,
	})
	C.textStroke(1.5, entry.dark:Lerp(Color3.new(0, 0, 0), 0.45)).Parent = pitch

	local refreshProof: (() -> ())? = nil
	local hasOdds = entry.wide and entry.proof == "Odds"
	if entry.wide and entry.proof == "XpRace" then
		xpRace(card)
	elseif hasOdds then
		refreshProof = oddsProof(card, entry)
		C.button({
			text = "ALL ODDS",
			color = Theme.Colors.Blue,
			size = UDim2.fromOffset(148, 78),
			position = UDim2.new(1, -18, 1, -14),
			anchor = Vector2.new(1, 1),
			textSize = 24,
			radius = 18,
			onClick = function()
				LuckController.show(entry.key)
			end,
			parent = card,
		})
	end

	-- Bouton de prix, avec un reflet qui passe
	local container, face = C.button({
		color = PRICE_COLOR,
		size = UDim2.new(1, if hasOdds then -196 else -36, 0, 78),
		position = UDim2.new(0, 18, 1, -14),
		anchor = Vector2.new(0, 1),
		radius = 18,
		depth = 8,
		onClick = function()
			press(entry)
		end,
		parent = card,
	})
	local price = C.title("", 40, WHITE, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = centered,
		Parent = face,
	})
	table.insert(cards, {
		entry = entry,
		scale = scale,
		pitch = pitch,
		price = price,
		gradient = Flair.shiny(face, PRICE_COLOR),
		shadow = container:FindFirstChild("Shadow") :: Frame,
		refreshProof = refreshProof,
	})
end

-- ===== Contenu =====

local function pitchOf(card: Card, status: RobuxStore.Status): string
	local entry = card.entry
	local product = (Monetization.Products :: any)[entry.key] :: Monetization.Product?
	if status == "Restricted" then
		return if product and product.serverLuck
			then "Can't be sold to your account, but you get it too when someone shares it!"
			else "Can't be sold to your account, but you can earn it: Daily Gifts, story and daily chest!"
	elseif status == "Maxed" then
		return "Your luck is already at its maximum. You don't need it!"
	end
	local pass = (Monetization.GamePasses :: any)[entry.key] :: Monetization.GamePass?
	local state = ClientState.current
	if pass and pass.bagMult and state and status ~= "Owned" then
		return `{entry.pitch}\nYours: {state.bag.size} → {state.bag.size * pass.bagMult} slots`
	end
	if product and product.serverLuck then
		local _, remaining, by = ServerLuck.current()
		if remaining > 0 then
			local minutes = product.serverLuck.seconds // 60
			return `Active for {ClientState.formatDuration(remaining)}, thanks to {by}! Another one adds {minutes} minutes.`
		end
	end
	-- Honnête avant l'achat : la fiole ne sert à rien tant que les Profondeurs sont fermées
	if entry.key == Depths.Flask.Id and ClientState.level("Miner") < Depths.RequiredMinerLevel then
		return `{entry.pitch} The Depths open at Miner level {Depths.RequiredMinerLevel}.`
	end
	local potion = product and product.consumable and Consumables.ById[product.consumable]
	if potion and potion.durationSeconds then
		local bonus, remaining = ClientState.luckBoost()
		if remaining > 0 and bonus == potion.luckBonus then
			local minutes = potion.durationSeconds // 60
			return `Active for {ClientState.formatDuration(remaining)}! Another one adds {minutes} minutes.`
		end
	end
	return entry.pitch
end

local function refresh()
	for _, card in cards do
		local entry = card.entry
		local status = RobuxStore.status(entry.kind, entry.key)
		local price = RobuxStore.price(entry.kind, entry.key)
		local color = if status == "Buy"
			then PRICE_COLOR
			elseif status == "Owned" then Theme.Colors.Green
			else Theme.Colors.Tile
		Flair.setColor(card.gradient, color)
		card.shadow.BackgroundColor3 = Theme.darken(color, 0.35)
		if status == "Owned" then
			card.price.Text = "YOURS! ✓"
		elseif status == "Restricted" then
			card.price.Text = "NOT AVAILABLE"
		elseif status == "Maxed" then
			card.price.Text = "MAX LUCK"
		elseif status == "Soon" then
			card.price.Text = "COMING SOON"
		elseif not price then
			card.price.Text = "GET IT!" -- prix pas encore reçu : la fenêtre de Roblox l'affichera
		elseif price.base > price.now then
			card.price.Text = `{RobuxStore.Robux} {price.now}  <s><font size="26">{price.base}</font></s>`
		else
			card.price.Text = `{RobuxStore.Robux} {price.now}`
		end
		card.price.TextSize = if status == "Buy" or status == "Owned" then 40 else 28
		card.pitch.Text = pitchOf(card, status)
		if card.refreshProof then
			card.refreshProof()
		end
	end
end

local function maxScroll(): number
	return math.max(0, shelf.AbsoluteCanvasSize.X - shelf.AbsoluteWindowSize.X)
end

local function scrollTo(x: number)
	TweenService:Create(shelf, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
		CanvasPosition = Vector2.new(math.clamp(x, 0, maxScroll()), 0),
	}):Play()
end

local function refreshArrows()
	local x = shelf.CanvasPosition.X
	arrows.left.Visible = x > 40
	arrows.right.Visible = x < maxScroll() - 40
end

local function step(t: number)
	for _, run in animations do
		run(t)
	end
end

local function start()
	if running then
		return
	end
	local began = os.clock()
	local nextSweep, nextRefresh = 0.7, 1
	running = RunService.RenderStepped:Connect(function()
		local t = os.clock() - began
		step(t)
		if t > nextSweep then
			nextSweep = t + SWEEP_EVERY
			for i, card in cards do
				if RobuxStore.status(card.entry.kind, card.entry.key) == "Buy" then
					task.delay((i - 1) * 0.35, Flair.sweep, card.gradient)
				end
			end
		end
		if t > nextRefresh then
			nextRefresh = t + 1 -- décompte de la potion active
			refresh()
		end
	end)
end

local function stop()
	if running then
		running:Disconnect()
		running = nil
	end
end

local function onOpen()
	shelf.CanvasPosition = Vector2.zero
	refresh()
	step(0)
	SoundController.play("Collect")
	for i, card in cards do
		card.scale.Scale = 0.7
		TweenService:Create(
			card.scale,
			TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, (i - 1) * 0.08),
			{ Scale = 1 }
		):Play()
	end
	start()
end

local function build()
	local window = C.window({
		title = "LUCKY SHOP",
		color = Theme.Colors.Yellow,
		size = Vector2.new(1200, 596), -- tient en entier sur un petit téléphone
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	-- Fond plus festif que celui des autres fenêtres
	local panel = window.frame:FindFirstChild("Panel") :: Frame
	panel.BackgroundColor3 = WHITE
	C.new("UIGradient", {
		Color = ColorSequence.new(Color3.fromHex("#7a3fe0"), Color3.fromHex("#2a1656")),
		Rotation = 90,
		Parent = panel,
	})
	C.new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = Flair.image("Rays", 1, UDim2.new()).Image,
		ImageTransparency = 0.88,
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromScale(1, 1),
		Parent = panel,
	}, { C.corner(32) })
	local banner = window.frame:FindFirstChild("TitleBanner") :: Frame
	Flair.image("Shop", 112, UDim2.new(0, -26, 0.5, -4), { Rotation = -8, ZIndex = 6, Parent = banner })

	shelf = C.new("ScrollingFrame", {
		Name = "Shelf",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 20, 0, HEIGHT + 24),
		Position = UDim2.fromOffset(-10, -12),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0, -- flèches et carte qui dépasse suffisent
		ScrollBarImageTransparency = 1,
		Parent = window.body,
	}, {
		C.list(Enum.FillDirection.Horizontal, 24),
		C.padding(8, 20, 8, 20),
	})
	for order, entry in LuckyShop.List do
		buildCard(entry, order)
	end
	local function arrow(text: string, side: number): Frame
		return (
			C.button({
				text = text,
				color = Theme.Colors.Yellow,
				size = UDim2.fromOffset(64, 84),
				position = UDim2.new(side, if side == 0 then -22 else 22, 0, HEIGHT / 2),
				anchor = Vector2.new(side, 0.5),
				textSize = 44,
				radius = 20,
				onClick = function()
					scrollTo(shelf.CanvasPosition.X + (side * 2 - 1) * shelf.AbsoluteWindowSize.X * 0.7)
				end,
				parent = window.body,
			})
		)
	end
	arrows = { left = arrow("<", 0), right = arrow(">", 1) }
	arrows.left.ZIndex, arrows.right.ZIndex = 10, 10
	shelf:GetPropertyChangedSignal("CanvasPosition"):Connect(refreshArrows)
	shelf:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(refreshArrows)
	shelf:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(refreshArrows)
	C.label({
		Text = "You can discover everything for free: the shop saves you time, it never locks content.",
		TextSize = 18,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -13),
		Parent = window.body,
	})
	UIController.registerWindow(WINDOW, window.frame, onOpen)
end

-- Ouvre la boutique et amène un article sous les yeux (ex. le grand sac depuis la fenêtre du sac)
function LuckyShopController.show(key: string)
	UIController.open(WINDOW)
	task.delay(0.3, function() -- la fenêtre a fini de s'ouvrir
		local slot = shelf:FindFirstChild(key)
		if slot and slot:IsA("Frame") then
			local gap = slot.AbsolutePosition.X - shelf.AbsolutePosition.X
			scrollTo(shelf.CanvasPosition.X + gap - (shelf.AbsoluteWindowSize.X - slot.AbsoluteSize.X) / 2)
		end
	end)
end

function LuckyShopController:Init()
	build()
end

function LuckyShopController:Start()
	local function refreshIfOpen()
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end
	UIController.onWindowChanged(function(name)
		if name ~= WINDOW then
			stop()
		end
	end)
	ClientState.onChanged(refreshIfOpen)
	RobuxStore.onChanged(refreshIfOpen)
	for _, entry in LuckyShop.List do
		RobuxStore.price(entry.kind, entry.key) -- demandé d'avance : prêt à la première ouverture
	end
end

return LuckyShopController
