--!strict
-- Introduction de l'histoire, pour un nouveau joueur seulement (première quête) : trois plans de caméra
-- sous-titrés, qu'on peut passer. Purement visuel : la suite est guidée par les quêtes (QuestService).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local IntroController = {}

type Shot = { from: CFrame, to: CFrame, seconds: number, text: string }

local function centerOf(tag: string): Vector3?
	local instance = CollectionService:GetTagged(tag)[1]
	return if instance and instance:IsA("PVInstance") then instance:GetPivot().Position else nil
end

local function look(eye: Vector3, target: Vector3): CFrame
	return CFrame.lookAt(eye, target)
end

local function shots(): { Shot }
	local anvil = centerOf("GreatAnvil") or Vector3.zero
	local forge = centerOf("Workbench") or anvil + Vector3.new(-50, 4, 0)
	local toCenter = (Vector3.new(anvil.X, forge.Y, anvil.Z) - forge).Unit
	return {
		{
			from = look(anvil + Vector3.new(80, 62, 120), anvil),
			to = look(anvil + Vector3.new(20, 48, 104), anvil),
			seconds = 4.5,
			text = "Anvil Village was famous for one thing: its GREAT ANVIL, and the smith who mastered it.",
		},
		{
			from = look(anvil + Vector3.new(0, 7, 30), anvil + Vector3.new(0, 4, 0)),
			to = look(anvil + Vector3.new(0, 6.5, 15), anvil + Vector3.new(0, 4.4, 0)),
			seconds = 5,
			text = "The day Master Aldric vanished, its flame died. His recipe book was torn into 10 LOST PAGES.",
		},
		{
			from = look(forge + toCenter * 30 + Vector3.new(0, 9, 10), forge + Vector3.new(0, 3, 0)),
			to = look(forge + toCenter * 17 + Vector3.new(0, 5, 3), forge + Vector3.new(0, 3, 0)),
			seconds = 4.5,
			text = "You are the new apprentice. Forge, find the secret recipes... and relight the Great Anvil!",
		},
	}
end

-- Cache le personnage pour ce joueur seulement (il est devant la Grande Enclume)
local function hideCharacter()
	local character = Players.LocalPlayer.Character
	for _, item in if character then character:GetDescendants() else {} do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
		end
	end
end

local function play()
	UIController.setBusy("Intro", true)
	UIController.setHudVisible(false)
	ProximityPromptService.Enabled = false
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable

	local root: Frame = C.new("Frame", {
		Name = "Intro",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Active = true,
		Parent = UIController.layers().popups,
	})
	for i = 0, 1 do -- bandes de cinéma
		C.new("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, i),
			-- déborde en haut sous la barre de Roblox
			Position = UDim2.new(0.5, 0, i, if i == 0 then -160 else 0),
			Size = UDim2.new(2, 0, 0, if i == 0 then 230 else 150),
			Parent = root,
		})
	end
	local caption = C.title("", 30, Theme.Colors.Text, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, -70, 1, -26),
		Size = UDim2.fromOffset(940, 96),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = root,
	})
	local skipped, nextShot = false, false
	C.button({
		text = "SKIP",
		color = Theme.Colors.Tile,
		size = UDim2.fromOffset(130, 62),
		position = UDim2.new(1, -24, 1, -42),
		anchor = Vector2.new(1, 1),
		onClick = function()
			skipped = true
		end,
		parent = root,
	})
	local tap: TextButton = C.new("TextButton", {
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -150),
		Parent = root,
	})
	tap.Activated:Connect(function()
		nextShot = true -- toucher l'image passe au plan suivant
	end)

	for _, shot in shots() do
		if skipped then
			break
		end
		nextShot = false
		caption.Text = shot.text
		caption.TextTransparency = 1
		TweenService:Create(caption, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
		SoundController.play("Anvil", nil, nil, 0.7)
		local started = os.clock()
		while os.clock() - started < shot.seconds and not skipped and not nextShot do
			local t = TweenService:GetValue(
				(os.clock() - started) / shot.seconds,
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut
			)
			camera.CFrame = shot.from:Lerp(shot.to, t)
			hideCharacter()
			RunService.RenderStepped:Wait()
		end
	end

	root:Destroy()
	camera.CameraType = Enum.CameraType.Custom
	ProximityPromptService.Enabled = true
	UIController.setHudVisible(true)
	UIController.setBusy("Intro", false)
end

function IntroController:Start()
	local decided = false
	ClientState.onChanged(function(state)
		if decided then
			return
		end
		decided = true
		if not state.quest or state.quest.index ~= 1 then
			return
		end
		local player = Players.LocalPlayer
		-- le joueur regarde peut-être encore une publicité ou un écran de chargement
		local presence = (player :: any).Presence
		while presence ~= (Enum :: any).PlayerPresence.Connected do
			task.wait(0.5)
			presence = (player :: any).Presence
		end
		if not player.Character then
			player.CharacterAdded:Wait()
		end
		play()
	end)
end

return IntroController
