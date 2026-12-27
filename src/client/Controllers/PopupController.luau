--!strict
-- Grandes cartes du jeu, une à la fois : niveau gagné, quête finie, page retrouvée, zone ouverte, filon ancien,
-- et bilan du filon (classement des dégâts, récompenses). Le serveur envoie Popup (AnnounceService.popup) ; les
-- niveaux et les zones se déduisent de la vue du profil. Les cartes attendent la fin d'une scène ou d'un dialogue.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Professions = require(Config:WaitForChild("Professions"))
local Depths = require(Config:WaitForChild("Depths"))
local LuckyShop = require(Config:WaitForChild("LuckyShop"))
local Zones = require(Config:WaitForChild("Zones"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local AmbienceController = require(script.Parent:WaitForChild("AmbienceController"))
local DialogController = require(script.Parent:WaitForChild("DialogController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

export type Chip = { text: string, color: Color3 }
export type Tile = { icon: string?, name: string, colorKey: string? }
export type Card = {
	title: string,
	subtitle: string?,
	color: Color3,
	icon: string?,
	iconName: string?,
	chips: { Chip }?,
	tiles: { Tile }?,
	sound: string?,
	hold: number?, -- secondes à l'écran
}

local HOLD = 3.2
local HOLD_QUEUED = 1.9 -- plus court quand d'autres attendent
local TOP = 206

local PopupController = {}

local queue: { () -> () } = {}
local running = false

local function run()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			UIController.waitIdle()
			local step = table.remove(queue, 1)
			if step then
				local ok, err = pcall(step)
				if not ok then
					warn(`[Popup] {err}`)
				end
			end
		end
		running = false
	end)
end

local function enqueue(step: () -> ())
	table.insert(queue, step)
	run()
end

-- ===== Carte =====

local function showCard(card: Card)
	local hasExtras = (card.chips and #card.chips > 0) or (card.tiles and #card.tiles > 0)
	local height = 128 + (if hasExtras then 56 else 0)
	local frame: TextButton = C.new("TextButton", {
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Section,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if UIController.anyOpen() then -40 else TOP),
		Size = UDim2.fromOffset(640, height),
		Parent = UIController.layers().notifications,
	}, { C.corner(28), C.stroke(6, card.color) })
	-- dégradé de la couleur de la carte
	C.new("UIGradient", {
		Color = ColorSequence.new(card.color:Lerp(Color3.new(1, 1, 1), 0.15), Color3.new(1, 1, 1)),
		Rotation = 0,
		Transparency = NumberSequence.new(0),
		Parent = frame,
	})
	local scale: UIScale = C.new("UIScale", { Scale = 0.3, Parent = frame })

	-- médaillon, avec des rayons qui tournent
	local medal = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(120, 120),
		Position = UDim2.fromOffset(4, 64),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = frame,
	})
	local rays = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = medal })
	for i = 1, 6 do
		C.new("Frame", {
			BackgroundColor3 = card.color,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(128, 12),
			Rotation = i * 30,
			Parent = rays,
		}, { C.corner(6) })
	end
	local disc = C.new("Frame", {
		BackgroundColor3 = Theme.darken(card.color, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(92, 92),
		Parent = medal,
	}, { C.corner(999), C.stroke(4, card.color) })
	C.icon(disc, card.icon, card.iconName or card.title)

	local title = C.title(card.title, 38, card.color:Lerp(Color3.new(1, 1, 1), 0.25), {
		Size = UDim2.new(1, -156, 0, 44),
		Position = UDim2.fromOffset(134, if card.subtitle then 20 else 42),
		TextScaled = true,
		Parent = frame,
	})
	C.new("UITextSizeConstraint", { MaxTextSize = 38, Parent = title })
	if card.subtitle then
		C.label({
			Text = card.subtitle,
			TextSize = 21,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -156, 0, 50),
			Position = UDim2.fromOffset(134, 68),
			Parent = frame,
		})
	end
	if hasExtras then
		local row = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -40, 0, 46),
			Position = UDim2.new(0, 20, 1, -58),
			Parent = frame,
		}, {
			C.list(Enum.FillDirection.Horizontal, 12, {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
		})
		for i, tile in card.tiles or {} do
			C.tile({
				size = UDim2.fromOffset(46, 46),
				icon = tile.icon,
				name = tile.name,
				colorKey = tile.colorKey,
				layoutOrder = i,
				parent = row,
			})
		end
		for i, chip in card.chips or {} do
			C.chip(chip.text, chip.color, 17, row).LayoutOrder = 100 + i
		end
	end

	if card.sound then
		SoundController.play(card.sound)
	end
	local dismissed = false
	frame.Activated:Connect(function()
		dismissed = true
	end)
	local spin = RunService.RenderStepped:Connect(function(dt)
		rays.Rotation += dt * 40
	end)
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	local started = os.clock()
	while not dismissed do
		local hold = if #queue > 0 then HOLD_QUEUED else (card.hold or HOLD)
		if os.clock() - started > hold then
			break
		end
		task.wait()
	end
	local out = TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
		Scale = 0,
	})
	out:Play()
	out.Completed:Wait()
	spin:Disconnect()
	frame:Destroy()
end

-- Ajoute une carte à la file (utilisable par les autres controllers)
function PopupController.card(card: Card)
	enqueue(function()
		showCard(card)
	end)
end

-- ===== Bilan du filon ancien =====

type RecapRow = {
	userId: number,
	name: string,
	damage: number,
	share: number,
	reward: string,
	bonus: string?,
	xp: number,
}

local PODIUM = { Theme.Colors.Gold, Color3.fromHex("#cfd6e2"), Color3.fromHex("#d98a4a") }

local function recapRow(parent: Instance, rank: number, row: RecapRow, best: number)
	local own = row.userId == Players.LocalPlayer.UserId
	local color = PODIUM[rank] or Theme.Colors.TextDim
	local line = C.new("Frame", {
		BackgroundColor3 = if own then Theme.Colors.Tile else Theme.Colors.Section,
		Size = UDim2.new(1, -12, 0, 74),
		LayoutOrder = rank,
		Parent = parent,
	}, { C.corner(18), C.stroke(if own then 4 else 2, if own then Theme.Colors.Yellow else Theme.Colors.Outline) })
	C.title(`#{rank}`, 32, color, {
		Size = UDim2.new(0, 62, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = line,
	})
	C.new("ImageLabel", {
		BackgroundColor3 = Theme.Colors.TileEmpty,
		Image = `rbxthumb://type=AvatarHeadShot&id={row.userId}&w=150&h=150`,
		Size = UDim2.fromOffset(58, 58),
		Position = UDim2.fromOffset(78, 8),
		Parent = line,
	}, { C.corner(999), C.stroke(3, color) })
	C.title(row.name, 23, if own then Theme.Colors.Yellow else Theme.Colors.Text, {
		Size = UDim2.fromOffset(240, 28),
		Position = UDim2.fromOffset(152, 8),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = line,
	})
	C.label({
		Text = `{row.damage} damage · {math.floor(row.share * 100 + 0.5)}%`,
		TextSize = 17,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(200, 28),
		Position = UDim2.fromOffset(300, 8),
		Parent = line,
	})
	local _, fill = C.progress(color, {
		Size = UDim2.fromOffset(348, 14),
		Position = UDim2.fromOffset(152, 44),
		Parent = line,
	})
	TweenService:Create(fill, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {
		Size = UDim2.fromScale(math.clamp(row.damage / math.max(1, best), 0.02, 1), 1),
	}):Play()
	C.label({
		Text = `{row.reward}\n<font color="#ffc21f">{row.bonus or `+{row.xp} Miner XP`}</font>`,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Right,
		LineHeight = 1.15,
		Size = UDim2.new(1, -530, 1, 0),
		Position = UDim2.fromOffset(514, 0),
		Parent = line,
	})
end

local function showRecap(data: any)
	local rows = data.rows :: { RecapRow }
	if #rows == 0 then
		return
	end
	UIController.close()
	local shown = math.min(5, #rows)
	local mine: number? = nil
	for rank, row in rows do
		if row.userId == Players.LocalPlayer.UserId then
			mine = rank
		end
	end
	if mine and mine > 5 then
		shown = 6
	end
	local panel: Frame = C.new("Frame", {
		Name = "Recap",
		BackgroundColor3 = Theme.Colors.Window,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(860, 214 + shown * 84),
		Parent = UIController.layers().popups,
	}, { C.corner(32), C.stroke(6, Theme.Colors.Ancient) })
	C.title("ANCIENT VEIN DESTROYED!", 42, Theme.Colors.Ancient, {
		Size = UDim2.new(1, 0, 0, 50),
		Position = UDim2.fromOffset(0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = panel,
	})
	local everyone = if #rows > 1 then `{#rows} miners` else "One miner"
	C.label({
		Text = `{everyone} · {ClientState.formatDuration(data.seconds or 0)}`,
		TextSize = 20,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.fromOffset(0, 66),
		Parent = panel,
	})
	local list = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 0, shown * 84),
		Position = UDim2.fromOffset(26, 104),
		Parent = panel,
	}, { C.list(Enum.FillDirection.Vertical, 10) })
	for i = 1, math.min(5, #rows) do
		recapRow(list, i, rows[i], rows[1].damage)
	end
	if mine and mine > 5 then
		recapRow(list, mine, rows[mine], rows[1].damage)
	end
	local closed = false
	C.button({
		text = "GREAT!",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(240, 72),
		position = UDim2.new(0.5, 0, 1, -20),
		anchor = Vector2.new(0.5, 1),
		textSize = 32,
		onClick = function()
			closed = true
		end,
		parent = panel,
	})
	local scale: UIScale = C.new("UIScale", { Scale = 0.5, Parent = panel })
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	SoundController.play("LevelUp")
	local started = os.clock()
	while not closed and os.clock() - started < 14 do
		task.wait()
	end
	panel:Destroy()
end

-- ===== Niveaux et zones, déduits de la vue du profil =====

local function bookIcon(state: ClientState.State, id: string): string?
	for _, entry in state.book.entries do
		if entry.id == id then
			return entry.icon
		end
	end
	return nil
end

local function levelCard(state: ClientState.State, professionId: string, old: number, new: number)
	local profession = Professions.ById[professionId]
	local isSmith = professionId == "Blacksmith"
	local chips: { Chip } = {}
	local tiles: { Tile } = {}
	local subtitle: string
	for level = old + 1, new do
		local milestone = profession.milestones[level]
		if milestone then
			table.insert(chips, { text = `TITLE: {string.upper(milestone.title)}`, color = Theme.Colors.Gold })
		end
	end
	if isSmith then
		for _, entry in state.book.entries do
			if not entry.hidden and entry.minLevel > old and entry.minLevel <= new and #tiles < 6 then
				table.insert(tiles, { icon = entry.icon, name = entry.name, colorKey = entry.category })
			end
		end
		subtitle = if #tiles > 0 then "New recipes unlocked at the anvil!" else "Your luck at the anvil goes up"
		table.insert(chips, { text = string.format("+%.2f LUCK", 0.02 * (new - old)), color = Theme.Colors.Green })
	else
		local mine = Zones.DeepMine
		if old < mine.requiredMinerLevel and new >= mine.requiredMinerLevel then
			subtitle = "You can now enter the Deep Mine with a Copper Pickaxe!"
		elseif old < Depths.RequiredMinerLevel and new >= Depths.RequiredMinerLevel then
			subtitle = "The old well is open: the Depths are waiting!"
		elseif new < mine.requiredMinerLevel then
			subtitle = `The Deep Mine opens at level {mine.requiredMinerLevel}`
		else
			subtitle = "Keep digging, great things sleep below"
		end
	end
	PopupController.card({
		title = `{string.upper(profession.name)} LEVEL {new}!`,
		subtitle = subtitle,
		color = if isSmith then Theme.Colors.Orange else Theme.Colors.Green,
		icon = if isSmith then UiIcons.Anvil else bookIcon(state, "StonePickaxe"),
		iconName = profession.name,
		chips = chips,
		tiles = tiles,
		sound = "LevelUp",
	})
end

local knownLevels: { [string]: number } = {}
local knownZones: { [string]: boolean }? = nil

local function watchState(state: ClientState.State)
	for id, profession in state.professions do
		local old = knownLevels[id]
		if old and profession.level > old then
			levelCard(state, id, old, profession.level)
		end
		knownLevels[id] = profession.level
	end
	if knownZones then
		for zoneId in state.zones do
			local zone = Zones[zoneId]
			if zone and not knownZones[zoneId] then
				PopupController.card({
					title = `{string.upper(zone.name)} UNLOCKED!`,
					subtitle = "Iron, silver and quartz await. They are tough: bring your best pickaxe!",
					color = Theme.Colors.Purple,
					icon = bookIcon(state, "CopperPickaxe"),
					sound = "LevelUp",
				})
			end
		end
	end
	knownZones = table.clone(state.zones)
end

-- ===== Cartes envoyées par le serveur =====

local HANDLERS: { [string]: (any) -> () } = {
	Say = function(data)
		enqueue(function()
			if data.modal then
				DialogController.talk(data.speaker, data.lines)
			else
				DialogController.bubble(data.speaker, data.lines)
			end
		end)
	end,
	Hint = function(data)
		DialogController.bubble("Bram", { data.text })
	end,
	Quest = function(data)
		local chips: { Chip } = {}
		for _, reward in data.rewards do
			table.insert(chips, { text = string.upper(reward), color = Theme.Colors.Tile })
		end
		PopupController.card({
			title = "QUEST COMPLETE!",
			subtitle = data.title,
			color = Theme.Colors.Yellow,
			icon = UiIcons.Quest,
			chips = chips,
			sound = "Quest",
			hold = 2.6,
		})
	end,
	Challenge = function(data)
		local all = data.done >= data.total
		PopupController.card({
			title = `TASK DONE {data.done}/{data.total}`,
			subtitle = if all then "The daily chest is waiting for you!" else data.title,
			color = Theme.Colors.Orange,
			icon = if all then UiIcons.Gift else UiIcons.Quest,
			chips = { { text = `+{data.coins} COINS`, color = Theme.Colors.Gold } },
			sound = "Quest",
			hold = 2.4,
		})
	end,
	Secret = function(data)
		local chips: { Chip } = {
			{ text = "+2% MINING POWER", color = Theme.Colors.Green },
			{ text = "+0.01 LUCK", color = Theme.Colors.Green },
			{ text = "FOREVER", color = Theme.Colors.Pink },
		}
		PopupController.card({
			title = `LOST PAGE {data.count}/{data.total}`,
			subtitle = `{data.name}: {data.power or "a secret of Master Aldric"}`,
			color = Theme.Colors.Pink,
			icon = UiIcons.Book,
			chips = chips,
			sound = "Reveal",
			hold = 5.5,
		})
		if data.milestone then
			PopupController.card({
				title = string.upper(data.milestone.title),
				subtitle = `New title above your head! {data.milestone.reward}`,
				color = Theme.Colors.Gold,
				icon = UiIcons.Anvil,
				sound = "LevelUp",
				hold = 4.5,
			})
		end
	end,
	Purchase = function(data)
		local entry = LuckyShop.ByKey[data.key]
		if entry then
			PopupController.card({
				title = "THANK YOU!",
				subtitle = if data.message then `{data.message} {entry.thanks}` else entry.thanks,
				color = entry.light,
				icon = (UiIcons :: any)[entry.icon],
				sound = "LevelUp",
				hold = 5,
			})
		end
	end,
	-- Un autre joueur offre de la chance à tout le serveur
	ServerLuck = function(data)
		PopupController.card({
			title = "SERVER LUCK!",
			subtitle = string.format(
				"%s gives everyone +%.2f luck at the anvil for %d minutes!",
				data.by,
				data.bonus,
				data.minutes
			),
			color = LuckyShop.ByKey.ServerLuck.light,
			icon = UiIcons.ServerLuck,
			sound = "LevelUp",
			hold = 5,
		})
	end,
	WorldFirst = function(data)
		PopupController.card({
			title = "WORLD FIRST!",
			subtitle = `Nobody had ever forged the {data.name}. Your name is engraved on its pedestal, forever.`,
			color = Theme.Colors.Gold,
			icon = UiIcons.Scroll,
			chips = { { text = "TITLE: PIONEER", color = Theme.Colors.Gold } },
			sound = "LevelUp",
			hold = 6,
		})
	end,
	EventRecap = function(data)
		task.delay(1.6, function() -- le temps de voir le filon exploser
			enqueue(function()
				showRecap(data)
			end)
		end)
	end,
}

function PopupController:Start()
	ClientState.onChanged(watchState)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Popup") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, data: any)
		local handler = HANDLERS[kind]
		if handler then
			handler(data)
		end
	end)
	-- Filon ancien : annoncé par les attributs de workspace (AncientEventService)
	workspace:GetAttributeChangedSignal("AncientEventPosition"):Connect(function()
		local position = workspace:GetAttribute("AncientEventPosition")
		if typeof(position) == "Vector3" then
			local place = AmbienceController.placeAt(position)
			PopupController.card({
				title = "AN ANCIENT VEIN ERUPTED!",
				subtitle = `{if place then place.name else "Somewhere in the valley"}: follow the light and break it together!`,
				color = Theme.Colors.Ancient,
				icon = UiIcons.Bell,
				chips = {
					{ text = "REWARD FOR EVERYONE", color = Theme.Colors.Green },
					{ text = "BONUS FOR THE TOP 3", color = Theme.Colors.Gold },
				},
				sound = "Bell",
				hold = 5,
			})
		end
	end)
end

return PopupController
