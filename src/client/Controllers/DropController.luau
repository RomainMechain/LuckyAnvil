--!strict
-- Popup de drop (maquette « Drop Mythique ») : rayons tournants dans la couleur de la rareté, grand titre
-- « MYTHIC! », l'objet, sa rareté « 1 IN N », ses traits et l'XP gagnée.
-- Le bouton EQUIP apparaît si l'objet s'équipe et ne l'est pas déjà. Les cartes du jeu attendent sa fermeture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local Config = ReplicatedStorage:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Traits = require(Config:WaitForChild("Traits"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))

local RAY_COUNT = 14

export type DropInfo = {
	itemName: string?,
	itemId: string?,
	category: string?,
	icon: string?,
	rarity: string?,
	traits: { string }?,
	xp: number?,
	luck: number?,
	firstDiscovery: boolean?,
	uid: string?,
	mastery: number?, -- pièces d'une nouvelle meilleure rareté
	rerolled: boolean?, -- Luck Talisman
}

local DropController = {}

local current: Frame? = nil
local rayConnection: RBXScriptConnection? = nil

local TRAIT_COLORS: { [string]: Color3 } = {
	Burning = Color3.fromHex("#ff8a2b"),
	Light = Color3.fromHex("#3aa0ff"),
	Swift = Color3.fromHex("#2fe0c8"),
	Sturdy = Color3.fromHex("#9a8cc0"),
	Prosperous = Color3.fromHex("#ffbf1f"),
	Lucky = Color3.fromHex("#44d354"),
	Divine = Color3.fromHex("#ffe066"),
}

function DropController.hide()
	if rayConnection then
		rayConnection:Disconnect()
		rayConnection = nil
	end
	if current then
		current:Destroy()
		current = nil
	end
	UIController.setBusy("Drop", false)
end

local function infoCard(parent: Instance, position: UDim2, anchor: Vector2, title: string, text: string, color: Color3)
	local card = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Section,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(270, 96),
		Position = position,
		AnchorPoint = anchor,
		Parent = parent,
	}, { C.corner(16), C.stroke(4, color), C.padding(12, 16, 12, 16) })
	C.title(title, 18, color, { Size = UDim2.new(1, 0, 0, 22), Parent = card })
	C.label({
		Text = text,
		TextSize = 18,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 1, -26),
		Position = UDim2.fromOffset(0, 26),
		Parent = card,
	})
end

function DropController.show(info: DropInfo)
	DropController.hide()
	UIController.setBusy("Drop", true)
	local rarity = Rarities.ById[info.rarity or "Common"] or Rarities.List[1]
	local color = rarity.color

	local popup: Frame = C.new("Frame", {
		Name = "Drop",
		BackgroundColor3 = Theme.darken(color, 0.85),
		BackgroundTransparency = 0.08,
		Position = UDim2.fromOffset(0, -100), -- déborde en haut sous la barre de Roblox
		Size = UDim2.new(1, 0, 1, 100),
		Active = true, -- bloque les clics vers le jeu
		ClipsDescendants = true,
		Parent = UIController.layers().popups,
	})
	current = popup

	-- Rayons qui tournent derrière l'objet
	local rays: { Frame } = {}
	for i = 1, RAY_COUNT do
		local ray: Frame = C.new("Frame", {
			BackgroundColor3 = color,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(2400, 70),
			Position = UDim2.fromScale(0.5, 0.45),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = i * (180 / RAY_COUNT),
			Parent = popup,
		})
		table.insert(rays, ray)
	end
	rayConnection = RunService.RenderStepped:Connect(function(dt)
		for _, ray in rays do
			ray.Rotation += dt * 8
		end
	end)

	local content: Frame = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(900, 680),
		Position = UDim2.new(0.5, 0, 0.5, 50),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = popup,
	})
	local pop: UIScale = C.new("UIScale", { Scale = 0.3, Parent = content })

	if info.firstDiscovery then
		local pill = C.chip("NEW SECRET RECIPE!", Theme.Colors.Pink, 22, content)
		pill.Position = UDim2.fromScale(0.5, 0)
		pill.AnchorPoint = Vector2.new(0.5, 0)
	end

	C.title(string.upper(rarity.name) .. "!", 104, color, {
		Size = UDim2.new(1, 0, 0, 110),
		Position = UDim2.fromOffset(0, 44),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = content,
	})

	-- L'objet, avec un halo
	local halo = C.new("Frame", {
		BackgroundColor3 = color,
		BackgroundTransparency = 0.6,
		Size = UDim2.fromOffset(230, 230),
		Position = UDim2.new(0.5, 0, 0, 290),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = content,
	}, { C.corner(999) })
	local iconHolder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = halo,
	})
	C.icon(iconHolder, info.icon, info.itemName or "?", info.category)

	-- Nom + « 1 IN N »
	local nameRow = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 60),
		Position = UDim2.fromOffset(0, 420),
		Parent = content,
	}, {
		C.list(Enum.FillDirection.Horizontal, 14, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	C.title(string.upper(info.itemName or "?"), 48, color:Lerp(Color3.new(1, 1, 1), 0.35), {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 56),
		LayoutOrder = 1,
		Parent = nameRow,
	})
	if info.luck and rarity.index >= 2 then
		local p = RarityRoll.probabilitiesForLuck(info.luck)[rarity.index + 1]
		if p > 0 then
			local chip = C.chip(`1 IN {math.max(1, math.round(1 / p))}`, Theme.Colors.Red, 20, nameRow)
			chip.LayoutOrder = 2
		end
	end

	-- Traits + XP
	local traitRow = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 490),
		Parent = content,
	}, {
		C.list(Enum.FillDirection.Horizontal, 10, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	for i, traitId in info.traits or {} do
		local trait = Traits.ById[traitId]
		local chip = C.chip(
			string.upper(trait and trait.name or traitId),
			TRAIT_COLORS[traitId] or Theme.Colors.Purple,
			18,
			traitRow
		)
		chip.LayoutOrder = i
	end
	if info.xp then
		local xpChip = C.chip(`+{math.floor(info.xp)} SMITH XP`, Theme.Colors.Section, 18, traitRow)
		xpChip.LayoutOrder = 99
	end
	if info.mastery and info.mastery > 0 then
		C.chip(`NEW BEST! +{info.mastery} COINS`, Theme.Colors.Gold, 18, traitRow).LayoutOrder = 100
	end
	if info.rerolled then
		C.chip("TALISMAN REROLL", Theme.Colors.Green, 18, traitRow).LayoutOrder = 101
	end

	-- Boutons
	local buttons = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 84),
		Position = UDim2.fromOffset(0, 570),
		Parent = content,
	}, {
		C.list(Enum.FillDirection.Horizontal, 24, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}),
	})
	local awesome = C.button({
		text = "AWESOME!",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(250, 80),
		textSize = 32,
		onClick = DropController.hide,
		parent = buttons,
	})
	awesome.LayoutOrder = 1
	local item: ClientState.Item? = nil
	local state = ClientState.current
	for _, candidate in if state then state.items else {} do
		if candidate.uid == info.uid then
			item = candidate
		end
	end
	if item and item.slot and not item.equipped then
		C.button({
			text = "EQUIP",
			color = Theme.Colors.Orange,
			size = UDim2.fromOffset(200, 80),
			textSize = 32,
			onClick = function()
				DropController.hide()
				SoundController.play("Buy")
				local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Equip") :: RemoteFunction
				pcall(function()
					remote:InvokeServer(info.uid)
				end)
			end,
			parent = buttons,
		}).LayoutOrder =
			2
	end
	local bag = C.button({
		text = "BAG",
		color = Theme.Colors.Blue,
		size = UDim2.fromOffset(200, 80),
		textSize = 32,
		onClick = function()
			DropController.hide()
			UIController.open("Bag")
		end,
		parent = buttons,
	})
	bag.LayoutOrder = 3

	-- Cartes d'information sur les côtés (maquette)
	if rarity.announce then
		infoCard(
			popup,
			UDim2.new(0, 40, 0.5, 0),
			Vector2.new(0, 0.5),
			"SERVER ANNOUNCEMENT",
			"Everyone on the server saw your drop!",
			Theme.Colors.Red
		)
	end
	if info.firstDiscovery then
		local count = if state then `{state.book.discoveredCount} / {state.book.total}` else ""
		infoCard(
			popup,
			UDim2.new(1, -40, 0.5, 0),
			Vector2.new(1, 0.5),
			"RECIPE BOOK",
			`{count} discovered · added to your book`,
			Theme.Colors.Gold
		)
	end

	TweenService:Create(pop, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

return DropController
