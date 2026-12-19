--!strict
-- Charte graphique de l'interface (CLAUDE.md « Interface » et maquettes docs/maquettes_ui/).
-- Toutes les dimensions sont en pixels de la résolution de référence (1280 × 720) : UIController
-- applique un UIScale pour adapter à l'écran (téléphone, tablette, ordinateur).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))

local Theme = {}

Theme.ReferenceSize = Vector2.new(1280, 720)

Theme.Fonts = {
	-- Luckiest Guy : titres et boutons (police intégrée à Roblox)
	Title = Font.fromEnum(Enum.Font.LuckiestGuy),
	-- Lilita One n'est pas intégrée à Roblox : Fredoka One, proche (ronde et grasse), la remplace.
	Body = Font.fromEnum(Enum.Font.FredokaOne),
}

Theme.Colors = {
	Outline = Color3.fromHex("#1a0f2e"), -- contour épais des boutons et panneaux
	Window = Color3.fromHex("#2b1e4d"), -- panneaux violet nuit
	Section = Color3.fromHex("#22173f"), -- sous-panneaux (colonnes des fenêtres)
	Tile = Color3.fromHex("#3a2c66"),
	TileEmpty = Color3.fromHex("#30245a"),
	TileLocked = Color3.fromHex("#1f1638"),
	Track = Color3.fromHex("#140c26"), -- fond des barres de progression
	Overlay = Color3.fromHex("#0d0818"),

	Text = Color3.new(1, 1, 1),
	TextDim = Color3.fromHex("#b7aade"),

	Green = Color3.fromHex("#44d354"),
	Yellow = Color3.fromHex("#ffc21f"),
	Orange = Color3.fromHex("#ff9420"),
	Purple = Color3.fromHex("#a865ff"),
	Blue = Color3.fromHex("#3aa0ff"),
	Red = Color3.fromHex("#ff4d5e"),
	Pink = Color3.fromHex("#ff5ec8"),
	Teal = Color3.fromHex("#2fe0c8"),
	Gold = Color3.fromHex("#ffbf1f"),

	-- Variantes de ressources (Config/NodeVariants)
	Pure = Color3.fromRGB(179, 225, 255),
	Ancient = Color3.fromRGB(89, 237, 225),
}

-- Couleur de rareté par id (Config/Rarities)
function Theme.rarityColor(rarityId: string?): Color3
	local rarity = rarityId and Rarities.ById[rarityId]
	return if rarity then rarity.color else Theme.Colors.TextDim
end

-- Version plus sombre d'une couleur (ombre des boutons « 3D »)
function Theme.darken(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(0, 0, 0), amount)
end

return Theme
