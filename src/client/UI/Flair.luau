--!strict
-- Effets brillants de l'interface : reflet qui balaie un bouton, rayons qui tournent, lueur.
-- Rien ne bouge si le joueur a demandé moins d'animations dans les réglages de Roblox.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiIcons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UiIcons"))
local C = require(script.Parent:WaitForChild("Components"))

local WHITE = Color3.new(1, 1, 1)

local Flair = {}

function Flair.still(): boolean
	return GuiService.ReducedMotionEnabled
end

-- Remplace la couleur d'un cadre par un dégradé avec un reflet, caché hors du cadre jusqu'à Flair.sweep.
-- Le dégradé teinte aussi le texte du cadre : mettre le texte dans un enfant.
function Flair.shiny(face: GuiObject, color: Color3): UIGradient
	face.BackgroundColor3 = WHITE
	local gradient = C.new("UIGradient", { Rotation = 20, Offset = Vector2.new(-1, 0), Parent = face })
	Flair.setColor(gradient, color)
	return gradient
end

function Flair.setColor(gradient: UIGradient, color: Color3)
	local bright = color:Lerp(WHITE, 0.75)
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(0.4, color),
		ColorSequenceKeypoint.new(0.48, bright),
		ColorSequenceKeypoint.new(0.54, bright),
		ColorSequenceKeypoint.new(0.62, color),
		ColorSequenceKeypoint.new(1, color),
	})
end

function Flair.sweep(gradient: UIGradient)
	if Flair.still() then
		return
	end
	gradient.Offset = Vector2.new(-1, 0)
	TweenService:Create(gradient, TweenInfo.new(0.8, Enum.EasingStyle.Sine), { Offset = Vector2.new(1, 0) }):Play()
end

-- Image ronde centrée (Rays, Glow, Sparkle ou une icône), teintée
function Flair.image(icon: string, size: number, position: UDim2, props: C.Props?): ImageLabel
	local image = C.new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = (UiIcons :: any)[icon],
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(size, size),
	})
	for key, value in props or {} do
		image[key] = value
	end
	return image
end

return Flair
