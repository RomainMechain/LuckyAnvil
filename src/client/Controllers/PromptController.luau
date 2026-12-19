--!strict
-- Dessine les ProximityPrompts au style du jeu (maquette HUD : « [E] Lucky Anvil / Use Anvil »).
-- Les prompts du serveur ont Style = Custom ; Roblox ne les dessine donc pas et nous laisse faire.
-- Clavier : touche affichée ; manette : bouton ; tactile ou souris : on appuie directement sur le prompt.
-- Une barre se remplit pendant le maintien (récolte).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local GAMEPAD_LABELS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
}

local PromptController = {}

local function keyLabel(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD_LABELS[prompt.GamepadKeyCode] or "X"
	end
	local text = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	return if text ~= "" then string.upper(text) else prompt.KeyboardKeyCode.Name
end

local function createPrompt(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): BillboardGui
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local billboard: BillboardGui = C.new("BillboardGui", {
		Name = "Prompt",
		AlwaysOnTop = true,
		Active = true, -- reçoit les appuis (tactile / souris)
		ResetOnSpawn = false,
		Size = UDim2.fromOffset(300, 84),
		StudsOffset = Vector3.new(0, 2.5, 0),
		Adornee = prompt.Parent :: Instance,
		Parent = playerGui,
	})
	local frame: TextButton = C.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Section,
		Size = UDim2.fromScale(1, 1),
		Parent = billboard,
	}, { C.corner(18), C.stroke(4, Theme.Colors.Text) })

	local key = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Text,
		Size = UDim2.fromOffset(62, 62),
		Position = UDim2.new(0, 12, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		ClipsDescendants = true,
		Parent = frame,
	}, { C.corner(14) })
	-- Remplissage pendant le maintien
	local holdFill: Frame = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Green,
		Size = UDim2.fromScale(1, 0),
		Position = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0, 1),
		BorderSizePixel = 0,
		Parent = key,
	})
	local label = keyLabel(prompt, inputType)
	C.label({
		Text = label,
		TextSize = if #label > 1 then 22 else 36,
		FontFace = Theme.Fonts.Title,
		TextColor3 = Theme.Colors.Outline,
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 2,
		Parent = key,
	})

	C.label({
		Text = prompt.ObjectText,
		TextSize = 20,
		TextColor3 = Theme.Colors.TextDim,
		Size = UDim2.new(1, -96, 0, 24),
		Position = UDim2.fromOffset(88, 12),
		Parent = frame,
	})
	C.title(prompt.ActionText, 30, Theme.Colors.Text, {
		Size = UDim2.new(1, -96, 0, 36),
		Position = UDim2.fromOffset(88, 36),
		TextScaled = true,
		Parent = frame,
	})

	-- Maintien : la case de la touche se remplit en vert
	local holdTween: Tween? = nil
	local holdBegan = prompt.PromptButtonHoldBegan:Connect(function()
		if prompt.HoldDuration > 0 then
			holdFill.Size = UDim2.fromScale(1, 0)
			holdTween = TweenService:Create(holdFill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), {
				Size = UDim2.fromScale(1, 1),
			})
			holdTween:Play()
		end
	end)
	local holdEnded = prompt.PromptButtonHoldEnded:Connect(function()
		if holdTween then
			holdTween:Cancel()
		end
		holdFill.Size = UDim2.fromScale(1, 0)
	end)

	-- Tactile et souris : appuyer sur le prompt équivaut à la touche
	frame.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			if input.UserInputState ~= Enum.UserInputState.Change then
				prompt:InputHoldBegin()
			end
		end
	end)
	frame.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			prompt:InputHoldEnd()
		end
	end)

	billboard.Destroying:Connect(function()
		holdBegan:Disconnect()
		holdEnded:Disconnect()
	end)
	return billboard
end

function PromptController:Start()
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style == Enum.ProximityPromptStyle.Default then
			return
		end
		local billboard = createPrompt(prompt, inputType)
		prompt.PromptHidden:Wait()
		billboard:Destroy()
	end)
end

return PromptController
