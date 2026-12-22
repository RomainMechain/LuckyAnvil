--!strict
-- Onglet REFORGE de l'enclume : choisir un objet, retirer ses traits au sort, puis garder les anciens ou prendre
-- les nouveaux. CraftController fournit les trois zones ; le serveur fait payer, tire et applique.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TraitRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TraitRoll"))
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Cards = require(UI:WaitForChild("Cards"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Controllers = script.Parent:WaitForChild("Controllers")
local SoundController = require(Controllers:WaitForChild("SoundController"))
local UIController = require(Controllers:WaitForChild("UIController"))

local ReforgePanel = {}

export type Areas = { list: GuiObject, center: GuiObject, odds: GuiObject, refresh: () -> () }

local selected: string? = nil
local offer: { uid: string, traits: { string }, damage: number }? = nil
local busy = false

local function formatPower(damage: number): string
	return if damage == math.floor(damage) then tostring(damage) else string.format("%.1f", damage)
end

local function ask(action: string, uid: string): any
	if busy then
		return nil
	end
	busy = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Reforge") :: RemoteFunction
	local ok, result = pcall(function()
		return remote:InvokeServer(action, uid)
	end)
	busy = false
	if not ok or typeof(result) ~= "table" then
		return nil
	end
	if not result.ok and result.message then
		SoundController.play("Error")
		UIController.toast(result.message, Theme.Colors.Orange)
	end
	return result
end

-- Colonne « NOW » ou « NEW »
local function column(parent: Instance, x: number, title: string, color: Color3, traits: { string }?, power: string?)
	local frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Window,
		Size = UDim2.fromOffset(190, 250),
		Position = UDim2.fromOffset(x, 150),
		Parent = parent,
	}, { C.corner(16), C.stroke(3, if traits then color else nil) })
	C.title(title, 20, color, {
		Size = UDim2.new(1, -20, 0, 28),
		Position = UDim2.fromOffset(12, 6),
		Parent = frame,
	})
	if power then
		C.title(`⚔ {power}`, 18, Theme.Colors.Yellow, {
			Size = UDim2.new(1, -24, 0, 28),
			Position = UDim2.fromOffset(12, 6),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = frame,
		})
	end
	local rows = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 1, -44),
		Position = UDim2.fromOffset(8, 38),
		Parent = frame,
	}, { C.list(Enum.FillDirection.Vertical, 7) })
	if not traits then
		C.title("?", 70, Theme.Colors.Tile, {
			Size = UDim2.fromScale(1, 0.9),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = rows,
		})
		return
	end
	for i, traitId in traits do
		Cards.trait(rows, i, traitId, true)
	end
end

function ReforgePanel.render(state: ClientState.State, areas: Areas)
	-- À gauche : les objets qui ont des traits, les plus rares d'abord
	local items: { ClientState.Item } = {}
	for _, item in state.items do
		if item.reforge then
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		if a.rarity ~= b.rarity then
			return Rarities.ById[a.rarity].index > Rarities.ById[b.rarity].index
		end
		return a.uid < b.uid
	end)
	local current: ClientState.Item? = nil
	for _, item in items do
		if item.uid == selected then
			current = item
		end
	end
	current = current or items[1]
	selected = if current then current.uid else nil
	if offer and offer.uid ~= selected then
		offer = nil
	end
	for i, item in items do
		local color = Theme.rarityColor(item.rarity)
		local tile = C.tile({
			size = UDim2.new(),
			icon = item.icon,
			name = item.name,
			colorKey = item.category,
			count = tostring(#item.traits),
			borderColor = if item.uid == selected then Theme.Colors.Text else color,
			layoutOrder = i,
			onClick = function()
				selected = item.uid
				offer = nil
				SoundController.play("Collect")
				areas.refresh()
			end,
			parent = areas.list,
		})
		tile.BackgroundColor3 = Theme.darken(color, 0.62)
	end

	local cost = current and current.reforge
	if not current or not cost then
		C.title("NO TRAITS TO REFORGE", 28, Theme.Colors.Orange, {
			Size = UDim2.new(1, 0, 0, 40),
			Position = UDim2.fromOffset(0, 170),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = areas.center,
		})
		C.label({
			Text = "Uncommon items and better come with traits. Forge a few, then come back to reroll them!",
			TextSize = 19,
			TextColor3 = Theme.Colors.TextDim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -60, 0, 80),
			Position = UDim2.fromOffset(30, 214),
			Parent = areas.center,
		})
		return
	end

	-- Au centre : l'objet, ses traits, et ceux que l'enclume propose
	local color = Theme.rarityColor(current.rarity)
	local halo = C.new("Frame", {
		Name = "Result",
		BackgroundColor3 = Theme.darken(color, 0.6),
		Size = UDim2.fromOffset(92, 92),
		Position = UDim2.new(0.5, 0, 0, 14),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = areas.center,
	}, { C.corner(22), C.stroke(4, color) })
	C.icon(halo, current.icon, current.name, current.category)
	C.title(string.upper(current.name), 25, color:Lerp(Color3.new(1, 1, 1), 0.25), {
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.fromOffset(10, 112),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = areas.center,
	})
	local hasPower = current.slot ~= nil and current.slot ~= "Trinket"
	column(
		areas.center,
		14,
		"NOW",
		Theme.Colors.TextDim,
		current.traits,
		if hasPower then formatPower(current.damage) else nil
	)
	column(
		areas.center,
		216,
		"NEW",
		Theme.Colors.Green,
		if offer then offer.traits else nil,
		if offer and hasPower then formatPower(offer.damage) else nil
	)

	local debris = ClientState.stack("Debris")
	local ownedDebris = if debris then debris.qty else 0
	local canPay = state.coins >= cost.coins and ownedDebris >= cost.debris
	local red = "#ff4d5e"
	C.title(
		string.format(
			'<font color="%s">%d coins</font>  +  <font color="%s">%d Debris</font> (you have %d)',
			if state.coins >= cost.coins then "#ffc21f" else red,
			cost.coins,
			if ownedDebris >= cost.debris then "#ffffff" else red,
			cost.debris,
			ownedDebris
		),
		18,
		Theme.Colors.TextDim,
		{
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.new(0, 0, 1, -154),
			TextXAlignment = Enum.TextXAlignment.Center,
			RichText = true,
			Parent = areas.center,
		}
	)
	local uid = current.uid
	local function roll()
		local result = ask("roll", uid)
		if result and result.ok then
			offer = { uid = uid, traits = result.traits, damage = result.damage }
			SoundController.play(if table.find(result.traits, "Divine") then "LevelUp" else "Anvil")
		end
		areas.refresh()
	end
	if offer then
		C.button({
			text = "TAKE NEW",
			color = Theme.Colors.Green,
			size = UDim2.fromOffset(190, 52),
			position = UDim2.new(0, 216, 1, -124),
			textSize = 24,
			onClick = function()
				local result = ask("take", uid)
				if result and result.ok then
					offer = nil
					SoundController.play("Buy")
					UIController.toast("New traits forged in!", Theme.Colors.Green)
				end
				areas.refresh()
			end,
			parent = areas.center,
		})
		C.button({
			text = "KEEP OLD",
			color = Theme.Colors.Blue,
			size = UDim2.fromOffset(190, 52),
			position = UDim2.new(0, 14, 1, -124),
			textSize = 24,
			onClick = function()
				offer = nil
				areas.refresh()
			end,
			parent = areas.center,
		})
	end
	C.button({
		text = if busy then "..." elseif offer then "ROLL AGAIN" else "REFORGE",
		color = if canPay then Theme.Colors.Orange else Theme.Colors.Tile,
		size = UDim2.new(1, -28, 0, if offer then 56 else 74),
		position = UDim2.new(0, 14, 1, if offer then -66 else -94),
		textSize = if offer then 26 else 38,
		onClick = roll,
		parent = areas.center,
	})

	-- À droite : chances de chaque trait au premier tirage
	local pool = TraitRoll.candidates(current.category)
	local total = 0
	for _, trait in pool do
		total += trait.weight
	end
	for i, trait in pool do
		local share = trait.weight / total * 100
		Cards.box(
			areas.odds,
			i,
			string.format(
				"%s  %s%%",
				string.upper(trait.name),
				string.format(if share < 1 then "%.1f" else "%.0f", share)
			),
			trait.description,
			if trait.id == "Divine" then Theme.Colors.Gold else Theme.Colors.Yellow
		)
	end
end

-- Fenêtre rouverte ou onglet changé : la proposition en attente est abandonnée
function ReforgePanel.reset()
	offer = nil
end

return ReforgePanel
