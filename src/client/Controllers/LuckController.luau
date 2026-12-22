--!strict
-- Fenêtre LUCK (bouton « + » de la chance) : chances exactes maintenant et avec la Luck Potion, puis achat en Robux.
-- Règles Roblox sur les objets payants liés au hasard : l'effet doit être chiffré AVANT l'achat, et l'achat fermé
-- aux joueurs restreints (attribut PaidLuckAllowed, posé par MonetizationService). Pour eux, la potion se gagne en jouant.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Rarities = require(Config:WaitForChild("Rarities"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local RarityRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RarityRoll"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local WINDOW = "Luck"
local PRODUCT = Monetization.Products.LuckPotion
local POTION = Consumables.ById[PRODUCT.consumable or "LuckPotion"]
local POTION_LUCK = POTION.luckBonus or 0

local LuckController = {}

local rows: { { now: TextLabel, with: TextLabel } } = {}
local nowLuck: TextLabel
local withLuck: TextLabel
local buyButton: Frame
local buyFace: TextButton
local note: TextLabel
local asking = false

local function allowed(): boolean
	return Players.LocalPlayer:GetAttribute("PaidLuckAllowed") == true
end

-- La potion n'apporte rien si la chance est déjà au plafond sans elle : on ne la vend pas
local function useful(): boolean
	return RarityRoll.luck(ClientState.level("Blacksmith"), ClientState.steadyLuck()) < Rarities.Luck.Max
end

local function refresh()
	local state = ClientState.current
	if not state then
		return
	end
	local level = ClientState.level("Blacksmith")
	local steady = ClientState.steadyLuck()
	local active = ClientState.luckBoost()
	local bonusNow, bonusWith = steady + active, steady + math.max(active, POTION_LUCK)
	nowLuck.Text = string.format("×%.2f", RarityRoll.luck(level, bonusNow))
	withLuck.Text = string.format("×%.2f", RarityRoll.luck(level, bonusWith))
	local now = RarityRoll.odds(level, bonusNow, state.rerollCommon, ClientState.minRarity())
	local with = RarityRoll.odds(level, bonusWith, state.rerollCommon, ClientState.minRarity())
	for i, row in rows do
		row.now.Text = RarityRoll.formatExact(now[i])
		row.with.Text = RarityRoll.formatExact(with[i])
	end

	local canBuy = allowed() and useful()
	C.setButtonColor(buyButton, if canBuy then Theme.Colors.Green else Theme.Colors.Tile)
	buyFace.Text = if not allowed() then "NOT AVAILABLE" elseif not useful() then "MAX LUCK" else "GET POTION"
	note.Text = if not allowed()
		then "This item can't be sold to your account. You can still earn potions: Daily Gifts, story and daily chest!"
		elseif active == POTION_LUCK then "A potion is active: another one adds 15 minutes."
		else "You can also earn potions for free: Daily Gifts, story and daily chest!"
end

local function buy()
	if asking or not allowed() or not useful() then
		return
	end
	asking = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyRobux") :: RemoteFunction
	local ok, prompted = pcall(function()
		return remote:InvokeServer(PRODUCT.key)
	end)
	asking = false
	if not ok or prompted ~= true then
		UIController.toast("Not available right now, try again later.", Theme.Colors.Orange)
	end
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
	local icon = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(140, 140),
		Position = UDim2.new(0.5, 0, 0, 14),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = card,
	})
	C.icon(icon, UiIcons.Potion, POTION.name, POTION.id)
	C.title(string.upper(POTION.name), 30, Theme.Colors.Text, {
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.fromOffset(10, 160),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = card,
	})
	C.label({
		Text = POTION.description,
		TextSize = 20,
		TextColor3 = Theme.Colors.Green,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 50),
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
		Position = UDim2.fromOffset(20, 256),
		Parent = card,
	})
	buyButton, buyFace = C.button({
		text = "GET POTION",
		color = Theme.Colors.Green,
		size = UDim2.new(1, -40, 0, 76),
		position = UDim2.new(0, 20, 1, -96),
		textSize = 30,
		onClick = buy,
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
	column(odds, "WITH POTION", 430, 16, 24, Theme.Colors.Green)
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

function LuckController:Init()
	build()
end

function LuckController:Start()
	local function refreshIfOpen()
		if UIController.isOpen(WINDOW) then
			refresh()
		end
	end
	ClientState.onChanged(refreshIfOpen)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidLuckAllowed"):Connect(refreshIfOpen)
end

return LuckController
