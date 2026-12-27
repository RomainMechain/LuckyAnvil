--!strict
-- HUD de jeu (maquette « HUD — écran de jeu ») : niveaux des métiers en haut à gauche, pièces et chance
-- en haut au centre, gros boutons RECIPES / BAG à gauche (la forge ne s'ouvre qu'à une enclume).
-- À droite : objectif (ObjectiveController), cadeau quotidien, cloche de rappel et réglages (ToolsController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Flair = require(UI:WaitForChild("Flair"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local ServerLuck = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerLuck"))
local LuckyShop = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("LuckyShop"))
local Monetization = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Monetization"))

local UiIcons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UiIcons"))

local Novelty = require(script.Parent.Parent:WaitForChild("Novelty"))

local HudController = {}

-- Pastilles rouges des boutons BAG et RECIPES (nouveautés pas encore regardées)
local badges: { [string]: { frame: Frame, label: TextLabel } } = {}

type ProfessionRow = { level: TextLabel, fill: Frame, icon: Frame }

local rows: { [string]: ProfessionRow } = {}
local coinsLabel: TextLabel
local luckLabel: TextLabel

-- Barre d'équipement (en bas au centre) : un emplacement par objet équipé
type EquipSlot = { icon: Frame, damage: TextLabel, rarity: Frame }
local EQUIP_SLOTS = {
	-- icône d'un objet du livre, en transparence tant que l'emplacement est vide
	{ id = "Pickaxe", sample = "StonePickaxe" },
	{ id = "Axe", sample = "CopperAxe" },
	{ id = "Weapon", sample = "CopperSword" },
	{ id = "Trinket", sample = "CutQuartz" },
}
local equipSlots: { [string]: EquipSlot } = {}
local potionBadge: Frame
local potionLabel: TextLabel
local serverBadge: Frame
local serverLabel: TextLabel
local passChip: Frame
local shopShine: UIGradient

local DOUBLE_XP = Monetization.GamePasses.DoubleXp

-- Attribut posé par le serveur (MonetizationService) : le client ne fait que le lire
local function refreshPass()
	passChip.Visible = Players.LocalPlayer:GetAttribute(`Pass_{DOUBLE_XP.key}`) == true
end

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = string.reverse(s):gsub("(%d%d%d)", "%1,")
	formatted = string.reverse(formatted)
	return (formatted:gsub("^,", ""))
end

local function professionRow(parent: Instance, order: number, id: string, label: string, color: Color3)
	local row = C.new("Frame", {
		Name = id,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = order,
		Parent = parent,
	})
	local icon = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.fromOffset(-4, 0),
		Parent = row,
	})
	C.title(label, 24, Theme.Colors.Text, {
		Size = UDim2.new(0.6, -52, 0, 26),
		Position = UDim2.fromOffset(52, 0),
		Parent = row,
	})
	local level = C.title("LV 1", 24, color, {
		Size = UDim2.new(0.4, 0, 0, 26),
		Position = UDim2.fromScale(0.6, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
	local _, fill = C.progress(color, {
		Size = UDim2.new(1, -52, 0, 16),
		Position = UDim2.fromOffset(52, 30),
		Parent = row,
	})
	rows[id] = { level = level, fill = fill, icon = icon }
end

local function pill(parent: Instance, position: UDim2, width: number): Frame
	return C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.fromOffset(width, 62),
		Position = position,
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = parent,
	}, { C.corner(31), C.stroke(4) })
end

local function sideButton(parent: Instance, order: number, text: string, icon: string, color: Color3, window: string)
	local container, face = C.button({
		color = color,
		size = UDim2.fromOffset(104, 104),
		radius = 20,
		depth = 8,
		onClick = function()
			UIController.toggle(window)
		end,
		parent = parent,
	})
	container.LayoutOrder = order
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(80, 80),
		Position = UDim2.new(0.5, 0, 0, -6),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = face,
	})
	C.icon(holder, icon, text)
	C.title(text, 21, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 0.34),
		Position = UDim2.fromScale(0, 0.64),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
	local badge = C.new("Frame", {
		Name = "Badge",
		BackgroundColor3 = Theme.Colors.Red,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(34, 34),
		Visible = false,
		ZIndex = 5,
		Parent = container,
	}, { C.corner(999), C.stroke(3) })
	badges[window] = {
		frame = badge,
		label = C.title("", 20, Theme.Colors.Text, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 6,
			Parent = badge,
		}),
	}
end

local function refreshBadges()
	local counts = {
		Bag = Novelty.count("item:") + Novelty.count("boost:"),
		Recipes = Novelty.count("recipe:") + Novelty.count("hint:"),
	}
	for window, badge in badges do
		local count = counts[window] or 0
		badge.frame.Visible = count > 0
		badge.label.Text = if count > 9 then "9+" else tostring(count)
	end
end

local function build()
	local hud = UIController.layers().hud

	-- Métiers (en haut à gauche)
	local card = C.new("Frame", {
		Name = "Professions",
		BackgroundColor3 = Theme.Colors.Section,
		BackgroundTransparency = 0.05,
		Size = UDim2.fromOffset(330, 128),
		Position = UDim2.fromOffset(16, 12),
		Parent = hud,
	}, {
		C.corner(22),
		C.stroke(4),
		C.padding(10, 18, 10, 12),
		C.list(Enum.FillDirection.Vertical, 6),
	})
	professionRow(card, 1, "Miner", "MINER", Theme.Colors.Green)
	professionRow(card, 2, "Blacksmith", "SMITH", Theme.Colors.Orange)

	-- Pass 2× XP possédé : pastille dorée à cheval sur le bord de la carte
	passChip = C.chip("2× XP", Theme.Colors.Gold, 17, hud)
	passChip.AnchorPoint = Vector2.new(1, 0.5)
	passChip.Position = UDim2.fromOffset(338, 140)
	passChip.ZIndex = 2

	-- Boutique Robux (LuckyShopController), sous la carte des métiers
	local _, shopFace = C.button({
		color = Theme.Colors.Yellow,
		size = UDim2.fromOffset(150, 56),
		position = UDim2.fromOffset(16, 152),
		radius = 16,
		onClick = function()
			UIController.toggle("LuckyShop")
		end,
		parent = hud,
	})
	shopShine = Flair.shiny(shopFace, Theme.Colors.Yellow)
	Flair.image("Shop", 58, UDim2.new(0, 32, 0.5, -3), { Parent = shopFace })
	C.title("SHOP", 26, Theme.Colors.Text, {
		Size = UDim2.new(1, -62, 1, 0),
		Position = UDim2.fromOffset(60, 0),
		Parent = shopFace,
	})

	-- Pièces et chance (en haut au centre)
	local coins = pill(hud, UDim2.new(0.5, -115, 0, 12), 220)
	local coin = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(62, 62),
		Position = UDim2.fromOffset(4, 0),
		Parent = coins,
	})
	C.icon(coin, UiIcons.Coin, "Coins")
	coinsLabel = C.title("0", 34, Theme.Colors.Text, {
		Size = UDim2.new(1, -70, 1, 0),
		Position = UDim2.fromOffset(62, 0),
		Parent = coins,
	})

	local luck = pill(hud, UDim2.new(0.5, 150, 0, 12), 270)
	local clover = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(62, 62),
		Position = UDim2.fromOffset(4, 0),
		Parent = luck,
	})
	C.icon(clover, UiIcons.Clover, "Luck")
	luckLabel = C.title("LUCK ×1.00", 30, Theme.Colors.Green, {
		Size = UDim2.new(1, -124, 1, 0),
		Position = UDim2.fromOffset(62, 0),
		Parent = luck,
	})
	-- « + » vert (comme celui des pièces sur la maquette) : chances exactes et Luck Potion (LuckController)
	C.button({
		text = "+",
		color = Theme.Colors.Green,
		size = UDim2.fromOffset(50, 50),
		position = UDim2.new(1, -8, 0.5, 2),
		anchor = Vector2.new(1, 0.5),
		textSize = 34,
		radius = 14,
		depth = 5,
		onClick = function()
			UIController.toggle("Luck")
		end,
		parent = luck,
	})

	-- Potion de chance active : badge sous la pastille de chance, avec le temps restant
	-- (et sous elle la chance offerte à tout le serveur)
	local boosts = C.new("Frame", {
		Name = "LuckBoosts",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(200, 84),
		Position = UDim2.new(0.5, 150, 0, 80),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = hud,
	}, { C.list(Enum.FillDirection.Vertical, 8) })
	local function boostBadge(icon: string, color: Color3, order: number): (Frame, TextLabel)
		local badge: Frame = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Section,
			Size = UDim2.new(1, 0, 0, 38),
			LayoutOrder = order,
			Visible = false,
			Parent = boosts,
		}, { C.corner(19), C.stroke(3, color) })
		local label = C.title("", 20, color, {
			Size = UDim2.new(1, -34, 1, 0),
			Position = UDim2.fromOffset(34, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = badge,
		})
		local holder = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(44, 44),
			Position = UDim2.fromOffset(0, -3),
			Parent = badge,
		})
		C.icon(holder, icon, "Luck")
		return badge, label
	end
	potionBadge, potionLabel = boostBadge(UiIcons.Potion, Theme.Colors.Green, 1)
	serverBadge, serverLabel = boostBadge(UiIcons.ServerLuck, LuckyShop.ByKey.ServerLuck.light, 2)

	-- Boutons latéraux
	local column = C.new("Frame", {
		Name = "SideButtons",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(110, 222),
		Position = UDim2.new(0, 16, 0.5, 40),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = hud,
	}, { C.list(Enum.FillDirection.Vertical, 14) })
	sideButton(column, 1, "RECIPES", UiIcons.Book, Theme.Colors.Purple, "Recipes")
	sideButton(column, 2, "BAG", UiIcons.Bag, Theme.Colors.Blue, "Bag")

	-- Équipement (en bas au centre) : icône, dégâts, rareté ; un tap ouvre le sac
	local bar = C.new("Frame", {
		Name = "Equipment",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(#EQUIP_SLOTS * 92 + (#EQUIP_SLOTS - 1) * 12, 112),
		Position = UDim2.new(0.5, 0, 1, -12),
		AnchorPoint = Vector2.new(0.5, 1),
		Parent = hud,
	}, { C.list(Enum.FillDirection.Horizontal, 12) })
	for i, def in EQUIP_SLOTS do
		local container, face = C.button({
			color = Theme.Colors.Section,
			size = UDim2.fromOffset(92, 92),
			radius = 18,
			depth = 6,
			onClick = function()
				UIController.open("Bag")
			end,
			parent = bar,
		})
		container.LayoutOrder = i
		local icon = C.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -16, 1, -30),
			Position = UDim2.fromOffset(8, 4),
			Parent = face,
		})
		local damage = C.title("", 20, Theme.Colors.Yellow, {
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.new(0, 0, 1, -26),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 4,
			Parent = face,
		})
		local rarity = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.Tile,
			Size = UDim2.new(0.6, 0, 0, 5),
			Position = UDim2.new(0.5, 0, 0, 4),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 4,
			Parent = face,
		}, { C.corner(999) })
		equipSlots[def.id] = { icon = icon, damage = damage, rarity = rarity }
	end
end

local function sampleIcon(state: ClientState.State, id: string): string?
	for _, entry in state.book.entries do
		if entry.id == id then
			return entry.icon
		end
	end
	return nil
end

local function refreshEquipment(state: ClientState.State)
	for _, def in EQUIP_SLOTS do
		local slot = equipSlots[def.id]
		for _, child in slot.icon:GetChildren() do
			child:Destroy()
		end
		local uid = state.equipped[def.id]
		local item: ClientState.Item? = nil
		for _, candidate in state.items do
			if candidate.uid == uid then
				item = candidate
			end
		end
		if item then
			C.icon(slot.icon, item.icon, item.name, item.category)
			slot.damage.Text = if def.id == "Trinket"
				then (if state.gearLuck > 0 then string.format("+%.2f", state.gearLuck) else "")
				elseif item.damage == math.floor(item.damage) then tostring(item.damage)
				else string.format("%.1f", item.damage)
			slot.rarity.BackgroundColor3 = Theme.rarityColor(item.rarity)
			slot.rarity.Visible = true
		else
			local image = sampleIcon(state, def.sample)
			if image then
				C.new("ImageLabel", {
					BackgroundTransparency = 1,
					Image = image,
					ImageColor3 = Color3.new(0, 0, 0),
					ImageTransparency = 0.55,
					ScaleType = Enum.ScaleType.Fit,
					Size = UDim2.fromScale(1, 1),
					Parent = slot.icon,
				})
			end
			slot.damage.Text = if def.id == "Pickaxe" then "1" else ""
			slot.rarity.Visible = false
		end
	end
end

-- Chance de base du joueur (niveau de Forgeron, potion, équipement, pages, chaleur), sans les bonus des ingrédients.
-- Rappelée chaque seconde pour le décompte de la potion.
local function refreshLuck()
	local potionBonus, remaining = ClientState.luckBoost()
	local luck = RarityRoll.luck(ClientState.level("Blacksmith"), potionBonus + ClientState.steadyLuck())
	luckLabel.Text = string.format("LUCK ×%.2f", luck)
	potionBadge.Visible = remaining > 0
	if remaining > 0 then
		potionLabel.Text = string.format("+%.2f · %s", potionBonus, ClientState.formatDuration(remaining))
	end
	local serverBonus, serverRemaining = ServerLuck.current()
	serverBadge.Visible = serverRemaining > 0
	if serverRemaining > 0 then
		serverLabel.Text = string.format("+%.2f · %s", serverBonus, ClientState.formatDuration(serverRemaining))
	end
end

local function refresh(state: ClientState.State)
	for id, row in rows do
		local profession = state.professions[id]
		if profession then
			if not row.icon:FindFirstChild("Icon") then
				C.icon(row.icon, if id == "Miner" then sampleIcon(state, "IronPickaxe") else UiIcons.Anvil, id)
			end
			row.level.Text = `LV {profession.level}`
			C.setProgress(row.fill, profession.xp / math.max(profession.xpToNext, 1))
		end
	end
	coinsLabel.Text = formatNumber(state.coins)
	refreshEquipment(state)
	refreshLuck()
end

function HudController:Init()
	build()
end

function HudController:Start()
	ClientState.onChanged(refresh)
	Novelty.onChanged(refreshBadges)
	refreshPass()
	Players.LocalPlayer:GetAttributeChangedSignal(`Pass_{DOUBLE_XP.key}`):Connect(refreshPass)
	local seconds = 0
	while true do
		task.wait(1)
		refreshLuck()
		seconds += 1
		if seconds % 6 == 0 then
			Flair.sweep(shopShine)
		end
	end
end

return HudController
