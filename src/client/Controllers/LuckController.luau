--!strict
-- Fenêtre LUCK : chances exactes maintenant et avec un article, puis achat en Robux. Ouverte sur la Luck Potion par le
-- « + » de la chance, ou sur l'article choisi par le bouton ALL ODDS de la boutique (LuckController.show).
-- Règles Roblox sur les objets payants liés au hasard : l'effet doit être chiffré AVANT l'achat, et l'achat fermé
-- aux joueurs restreints (attribut PaidLuckAllowed, posé par MonetizationService). Pour eux, la potion se gagne en jouant.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local LuckyShop = require(Config:WaitForChild("LuckyShop"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Rarities = require(Config:WaitForChild("Rarities"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local RobuxStore = require(script.Parent.Parent:WaitForChild("RobuxStore"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local WINDOW = "Luck"
local DEFAULT = Monetization.Products.LuckPotion.key

local LuckController = {}

local rows: { { now: TextLabel, with: TextLabel } } = {}
local nowLuck: TextLabel
local withLuck: TextLabel
local buyButton: Frame
local buyFace: TextButton
local note: TextLabel
local iconHolder: Frame
local nameLabel: TextLabel
local effectLabel: TextLabel
local withTitle: TextLabel
local shown = DEFAULT -- clé du produit affiché

local function refresh()
	local state = ClientState.current
	if not state then
		return
	end
	local entry = LuckyShop.ByKey[shown]
	if iconHolder:GetAttribute("Key") ~= shown then
		iconHolder:SetAttribute("Key", shown)
		iconHolder:ClearAllChildren()
		C.icon(iconHolder, (UiIcons :: any)[entry.icon], entry.key)
	end
	nameLabel.Text = (entry.title:gsub("\n", " "))
	effectLabel.Text = entry.pitch
	withTitle.Text = if (Monetization.Products :: any)[shown].serverLuck then "WITH BOOST" else "WITH POTION"

	local level = ClientState.level("Blacksmith")
	local bonusNow = ClientState.steadyLuck() + (ClientState.luckBoost())
	local _, bonusWith = RobuxStore.luckEffect(shown)
	nowLuck.Text = string.format("×%.2f", RarityRoll.luck(level, bonusNow))
	withLuck.Text = string.format("×%.2f", RarityRoll.luck(level, bonusWith))
	local now = RarityRoll.odds(level, bonusNow, state.rerollCommon, ClientState.minRarity())
	local with = RarityRoll.odds(level, bonusWith, state.rerollCommon, ClientState.minRarity())
	for i, row in rows do
		row.now.Text = RarityRoll.formatExact(now[i])
		row.with.Text = RarityRoll.formatExact(with[i])
	end

	local status = RobuxStore.status("Products", shown)
	local price = RobuxStore.price("Products", shown)
	C.setButtonColor(buyButton, if status == "Buy" then Theme.Colors.Yellow else Theme.Colors.Tile)
	buyFace.Text = if status == "Restricted"
		then "NOT AVAILABLE"
		elseif status == "Maxed" then "MAX LUCK"
		elseif status == "Soon" then "COMING SOON"
		elseif price then `{RobuxStore.Robux} {price.now}`
		else "GET IT!"
	local running = math.abs(bonusNow - bonusWith) < 1e-6
	local boost = (Monetization.Products :: any)[shown].serverLuck
	note.Text = if boost
		then (if status == "Restricted"
			then "This item can't be sold to your account, but you get it too when someone shares it!"
			elseif running then `Already running: another one adds {boost.seconds // 60} minutes.`
			else "Every player on this server gets it, you included.")
		elseif
			status == "Restricted"
		then "This item can't be sold to your account. You can still earn potions: Daily Gifts, story and daily chest!"
		elseif running then "A potion is active: another one adds 15 minutes."
		else "You can also earn potions for free: Daily Gifts, story and daily chest!"
end

local function column(parent: Instance, text: string, x: number, y: number, size: number, color: Color3): TextLabel
	return C.title(text, size, color, {
		Size = UDim2.fromOffset(170, 34),
		Position = UDim2.fromOffset(x, y),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = parent,
	})
end

local function build()
	local window = C.window({
		title = "LUCK",
		color = Theme.Colors.Green,
		size = Vector2.new(1040, 600),
		onClose = UIController.close,
		parent = UIController.layers().windows,
	})
	local body = window.body

	-- À gauche : la potion
	local card = C.section({ Size = UDim2.new(0, 340, 1, 0), Parent = body })
	iconHolder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(140, 140),
		Position = UDim2.new(0.5, 0, 0, 14),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = card,
	})
	nameLabel = C.title("", 30, Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.fromOffset(10, 160),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = card,
	})
	effectLabel = C.label({
		Text = "",
		TextSize = 20,
		TextColor3 = Theme.Colors.Green,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 72),
		Position = UDim2.fromOffset(20, 200),
		Parent = card,
	})
	note = C.label({
		Text = "",
		TextSize = 17,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 84),
		Position = UDim2.fromOffset(20, 280),
		Parent = card,
	})
	buyButton, buyFace = C.button({
		text = "GET IT!",
		color = Theme.Colors.Green,
		size = UDim2.new(1, -40, 0, 76),
		position = UDim2.new(0, 20, 1, -96),
		textSize = 30,
		onClick = function()
			RobuxStore.buy("Products", shown)
		end,
		parent = card,
	})

	-- À droite : chances de chaque rareté, maintenant et avec la potion
	local odds = C.section({ Size = UDim2.new(1, -360, 1, 0), Position = UDim2.fromOffset(360, 0), Parent = body })
	C.title("FORGE ODDS", 26, Theme.Colors.Yellow, {
		Size = UDim2.fromOffset(240, 34),
		Position = UDim2.fromOffset(22, 16),
		Parent = odds,
	})
	column(odds, "NOW", 236, 16, 24, Theme.Colors.TextDim)
	withTitle = column(odds, "WITH POTION", 430, 16, 24, Theme.Colors.Green)
	C.title("LUCK", 22, Theme.Colors.Text, {
		Size = UDim2.fromOffset(200, 34),
		Position = UDim2.fromOffset(22, 58),
		Parent = odds,
	})
	nowLuck = column(odds, "", 236, 58, 24, Theme.Colors.Text)
	withLuck = column(odds, "", 430, 58, 24, Theme.Colors.Text)
	for i, rarity in Rarities.List do
		local y = 58 + i * 46
		C.title(string.upper(rarity.name), 22, rarity.color, {
			Size = UDim2.fromOffset(220, 34),
			Position = UDim2.fromOffset(22, y),
			Parent = odds,
		})
		rows[i] = {
			now = column(odds, "", 236, y, 22, Theme.Colors.Text),
			with = column(odds, "", 430, y, 22, Theme.Colors.Text),
		}
	end
	C.label({
		Text = "For your next tool, weapon or trinket, without special ingredients (they add more luck). "
			.. "Materials have no rarity. Percentages are rounded and may not add up to exactly 100%.",
		TextSize = 16,
		TextColor3 = Theme.Colors.TextDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -44, 0, 44),
		Position = UDim2.new(0, 22, 1, -56),
		Parent = odds,
	})
	UIController.registerWindow(WINDOW, window.frame, refresh)
end

-- Ouvre la fenêtre sur un article qui agit sur la chance (clé de Monetization.Products)
function LuckController.show(key: string)
	shown = key
	UIController.open(WINDOW)
end

function LuckController:Init()
	build()
end

function LuckController:Start()
	local function refreshIfOpen()
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end
	UIController.onWindowChanged(function(name)
		if name ~= WINDOW then
			shown = DEFAULT
		end
	end)
	ClientState.onChanged(refreshIfOpen)
	RobuxStore.onChanged(refreshIfOpen)
end

return LuckController
