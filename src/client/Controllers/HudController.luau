--!strict
-- HUD de jeu (maquette « HUD — écran de jeu ») : niveaux des métiers en haut à gauche, pièces et chance
-- en haut au centre, gros boutons RECIPES / ANVIL / BAG à gauche.
-- Le bouton de récompense quotidienne est géré par DailyRewardController ; boutique et quêtes viendront plus tard.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local Monetization = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Monetization"))

local HudController = {}

type ProfessionRow = { level: TextLabel, fill: Frame }

local rows: { [string]: ProfessionRow } = {}
local coinsLabel: TextLabel
local luckLabel: TextLabel

-- Barre d'équipement (en bas au centre) : un emplacement par objet équipé
type EquipSlot = { icon: Frame, damage: TextLabel, rarity: Frame }
local EQUIP_SLOTS = {
	{ id = "Pickaxe", glyph = "⛏️" },
	{ id = "Axe", glyph = "🪓" },
	{ id = "Weapon", glyph = "⚔️" },
	{ id = "Trinket", glyph = "📿" },
}
local equipSlots: { [string]: EquipSlot } = {}
local potionBadge: Frame
local potionLabel: TextLabel
local passButton: Frame
local passLabel: TextButton

local DOUBLE_XP = Monetization.GamePasses.DoubleXp

-- Attribut posé par le serveur (MonetizationService) : le client ne fait que le lire
local function ownsDoubleXp(): boolean
	return Players.LocalPlayer:GetAttribute(`Pass_{DOUBLE_XP.key}`) == true
end

local function refreshPass()
	local owned = ownsDoubleXp()
	C.setButtonColor(passButton, if owned then Theme.Colors.Gold else Theme.Colors.Purple)
	passLabel.Text = if owned then "2× XP ✓" else "2× XP"
end

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = string.reverse(s):gsub("(%d%d%d)", "%1,")
	formatted = string.reverse(formatted)
	return (formatted:gsub("^,", ""))
end

local function professionRow(parent: Instance, order: number, id: string, label: string, glyph: string, color: Color3)
	local row = C.new("Frame", {
		Name = id,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = order,
		Parent = parent,
	})
	C.label({
		Text = glyph,
		TextSize = 30,
		Size = UDim2.fromOffset(44, 50),
		TextXAlignment = Enum.TextXAlignment.Center,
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
	rows[id] = { level = level, fill = fill }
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

local function sideButton(parent: Instance, order: number, text: string, glyph: string, color: Color3, window: string)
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
	C.label({
		Text = glyph,
		TextSize = 40,
		Size = UDim2.fromScale(1, 0.62),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
	C.title(text, 21, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 0.34),
		Position = UDim2.fromScale(0, 0.6),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = face,
	})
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
	professionRow(card, 1, "Miner", "MINER", "⛏️", Theme.Colors.Green)
	professionRow(card, 2, "Blacksmith", "SMITH", "⚔️", Theme.Colors.Orange)

	-- Gamepass 2× XP, sous la carte des métiers : bouton d'achat, puis badge doré une fois possédé
	local passContainer, passFace = C.button({
		text = "2× XP",
		color = Theme.Colors.Purple,
		size = UDim2.fromOffset(150, 56),
		position = UDim2.fromOffset(16, 152),
		textSize = 24,
		radius = 16,
		onClick = function()
			if ownsDoubleXp() then
				UIController.toast("2× XP is active: all XP you earn is doubled!", Theme.Colors.Gold)
			elseif DOUBLE_XP.id == 0 then
				UIController.toast("Game pass not set up yet.", Theme.Colors.Red)
			else
				MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, DOUBLE_XP.id)
			end
		end,
		parent = hud,
	})
	passButton = passContainer
	passLabel = passFace

	-- Pièces et chance (en haut au centre)
	local coins = pill(hud, UDim2.new(0.5, -115, 0, 12), 220)
	C.new("Frame", {
		Name = "Coin",
		BackgroundColor3 = Theme.Colors.Gold,
		Size = UDim2.fromOffset(38, 38),
		Position = UDim2.new(0, 14, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = coins,
	}, { C.corner(999), C.stroke(4, Theme.darken(Theme.Colors.Gold, 0.4)) })
	coinsLabel = C.title("0", 34, Theme.Colors.Text, {
		Size = UDim2.new(1, -70, 1, 0),
		Position = UDim2.fromOffset(62, 0),
		Parent = coins,
	})

	local luck = pill(hud, UDim2.new(0.5, 150, 0, 12), 270)
	C.label({
		Text = "🍀",
		TextSize = 32,
		Size = UDim2.fromOffset(50, 62),
		Position = UDim2.fromOffset(12, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = luck,
	})
	luckLabel = C.title("LUCK ×1.00", 30, Theme.Colors.Green, {
		Size = UDim2.new(1, -124, 1, 0),
		Position = UDim2.fromOffset(62, 0),
		Parent = luck,
	})
	-- « + » vert (comme celui des pièces sur la maquette) : achat de la potion de chance en Robux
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
			MarketplaceService:PromptProductPurchase(Players.LocalPlayer, Monetization.Products.LuckPotion.id)
		end,
		parent = luck,
	})

	-- Potion de chance active : badge sous la pastille de chance, avec le temps restant
	potionBadge = C.new("Frame", {
		Name = "Potion",
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.fromOffset(200, 38),
		Position = UDim2.new(0.5, 150, 0, 80),
		AnchorPoint = Vector2.new(0.5, 0),
		Visible = false,
		Parent = hud,
	}, { C.corner(19), C.stroke(3, Theme.Colors.Green) })
	potionLabel = C.title("", 20, Theme.Colors.Green, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = potionBadge,
	})

	-- Boutons latéraux
	local column = C.new("Frame", {
		Name = "SideButtons",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(110, 360),
		Position = UDim2.new(0, 16, 0.5, 40),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = hud,
	}, { C.list(Enum.FillDirection.Vertical, 14) })
	sideButton(column, 1, "RECIPES", "📖", Theme.Colors.Purple, "Recipes")
	sideButton(column, 2, "ANVIL", "🔨", Theme.Colors.Orange, "Anvil")
	sideButton(column, 3, "BAG", "🎒", Theme.Colors.Blue, "Bag")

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
				then string.format("🍀+%.2f", state.gearLuck)
				elseif item.damage == math.floor(item.damage) then `⚡{item.damage}`
				else string.format("⚡%.1f", item.damage)
			slot.rarity.BackgroundColor3 = Theme.rarityColor(item.rarity)
			slot.rarity.Visible = true
		else
			C.label({
				Text = def.glyph,
				TextSize = 34,
				TextTransparency = 0.55,
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = slot.icon,
			})
			slot.damage.Text = if def.id == "Pickaxe" then "⚡1" else ""
			slot.rarity.Visible = false
		end
	end
end

-- Chance de base du joueur (niveau de Forgeron + potion active), sans les bonus des ingrédients.
-- Rappelée chaque seconde pour le décompte de la potion.
local function refreshLuck()
	local potionBonus, remaining = ClientState.luckBoost()
	local luck = RarityRoll.luck(ClientState.level("Blacksmith"), potionBonus + ClientState.gearLuck())
	luckLabel.Text = string.format("LUCK ×%.2f", luck)
	potionBadge.Visible = remaining > 0
	if remaining > 0 then
		potionLabel.Text = string.format("🧪 +%.2f · %s", potionBonus, ClientState.formatDuration(remaining))
	end
end

local function refresh(state: ClientState.State)
	for id, row in rows do
		local profession = state.professions[id]
		if profession then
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
	refreshPass()
	Players.LocalPlayer:GetAttributeChangedSignal(`Pass_{DOUBLE_XP.key}`):Connect(refreshPass)
	while true do
		task.wait(1)
		refreshLuck()
	end
end

return HudController
