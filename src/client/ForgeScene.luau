--!strict
-- Scène de forge : la caméra se place au-dessus de l'enclume, le marteau frappe un lingot brûlant, et la couleur
-- monte de rareté en rareté jusqu'au résultat (déjà décidé par le serveur). Plus c'est rare, plus il y a de coups.
-- Toucher l'écran passe la scène. Purement visuel : aucune action ici ne change le résultat.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Controllers = script.Parent:WaitForChild("Controllers")
local SoundController = require(Controllers:WaitForChild("SoundController"))
local UIController = require(Controllers:WaitForChild("UIController"))

local HEAT = Color3.fromRGB(255, 132, 40)
local HAMMER_LENGTH = 4.4
local RAISED = math.rad(-72)

local ForgeScene = {}

export type Result = { rarity: string?, icon: string?, itemName: string?, category: string? }

local function nearestBench(from: Vector3): Instance?
	local best: Instance?, bestDistance = nil, math.huge
	for _, bench in CollectionService:GetTagged("Workbench") do
		if bench:IsA("PVInstance") then
			local distance = (bench:GetPivot().Position - from).Magnitude
			if distance < bestDistance then
				best, bestDistance = bench, distance
			end
		end
	end
	return best
end

-- Dessus de l'enclume : la plaque « Fer_clair » du modèle Etabli (sinon le dessus de l'établi)
local function anvilTop(bench: Instance): Vector3
	for _, piece in bench:GetDescendants() do
		if piece:IsA("BasePart") and string.match(piece.Name, "^Fer_clair") then
			return piece.Position + Vector3.new(0, piece.Size.Y / 2, 0)
		end
	end
	local box, size = (bench :: Model):GetBoundingBox()
	return box.Position + Vector3.new(0, size.Y / 2, 0)
end

local function emitter(parent: Instance, color: Color3, size: number, speed: number): ParticleEmitter
	local particles = Instance.new("ParticleEmitter")
	particles.Enabled = false
	particles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	particles.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	particles.LightEmission = 1
	particles.LightInfluence = 0
	particles.Lifetime = NumberRange.new(0.25, 0.7)
	particles.Speed = NumberRange.new(speed * 0.5, speed)
	particles.SpreadAngle = Vector2.new(75, 75)
	particles.Acceleration = Vector3.new(0, -34, 0)
	particles.Size = NumberSequence.new(size, 0)
	particles.Parent = parent
	return particles
end

-- Joue la scène et rend la main à la fin
function ForgeScene.play(result: Result)
	local player = Players.LocalPlayer
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local models = ReplicatedStorage:FindFirstChild("WorldModels")
	local template = models and models:FindFirstChild("MarteauDeForge")
	if not character or not root or not root:IsA("BasePart") then
		return
	end
	local bench = nearestBench(root.Position)
	if not bench or not template or not template:IsA("Model") then
		return
	end
	local rarity = Rarities.ById[result.rarity or "Common"] or Rarities.List[1]
	local top = anvilTop(bench)

	UIController.setBusy("Forge", true)
	UIController.setHudVisible(false)
	ProximityPromptService.Enabled = false
	local camera = workspace.CurrentCamera
	local oldType, oldFov = camera.CameraType, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	local wasAnchored = root.Anchored
	root.Anchored = true

	local scene = Instance.new("Folder")
	scene.Name = "ForgeScene"
	scene.Parent = workspace

	-- Caméra devant la façade de la forge, au-dessus de l'enclume
	local front = (bench :: PVInstance):GetPivot().LookVector
	local toPlayer = Vector3.new(front.X, 0, front.Z).Unit
	local eye = top + toPlayer * 7.2 + Vector3.new(0, 3.6, 0)
	local view = CFrame.lookAt(eye, top + Vector3.new(0, 1.2, 0))
	local side = view.RightVector

	-- Lingot brûlant
	local ingot = Instance.new("Part")
	ingot.Size = Vector3.new(1.7, 0.42, 0.72)
	ingot.CFrame = CFrame.lookAt(top + Vector3.new(0, 0.21, 0), top + Vector3.new(0, 0.21, 0) + toPlayer)
	ingot.Material = Enum.Material.Neon
	ingot.Color = HEAT
	ingot.Anchored = true
	ingot.CanCollide = false
	ingot.CanQuery = false
	ingot.Parent = scene
	local light = Instance.new("PointLight")
	light.Color = HEAT
	light.Range = 9
	light.Brightness = 0.5
	light.Parent = ingot
	local sparks = emitter(ingot, HEAT, 0.28, 24)
	local glow = emitter(ingot, HEAT, 0.5, 9)
	glow.Acceleration = Vector3.new(0, 6, 0)

	-- Marteau : le manche vient de la droite, la tête tombe sur le lingot
	local hammer = template:Clone()
	hammer:ScaleTo(hammer:GetScale() * HAMMER_LENGTH / hammer:GetExtentsSize().Magnitude)
	for _, piece in hammer:GetDescendants() do
		if piece:IsA("BasePart") then
			piece.Anchored = true
		end
	end
	hammer.Parent = scene
	-- distance du pivot (poignée) au centre de la tête
	local reach = 0
	for _, piece in hammer:GetDescendants() do
		if piece:IsA("BasePart") then
			reach = math.max(reach, hammer:GetPivot():PointToObjectSpace(piece.Position).Y)
		end
	end
	local grip = top + side * reach + Vector3.new(0, 0.95, 0)
	local base = CFrame.fromMatrix(grip, Vector3.yAxis, -side)

	-- Rayons à l'écran au moment de la révélation, et bouton invisible pour passer
	local skipped = false
	local cover: TextButton = C.new("TextButton", {
		Name = "ForgeSkip",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		-- déborde en haut sous la barre de Roblox
		Position = UDim2.fromOffset(0, -100),
		Size = UDim2.new(1, 0, 1, 100),
		Parent = UIController.layers().popups,
	})
	C.title("TAP TO SKIP", 18, Theme.Colors.TextDim, {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -44),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = cover,
	})
	local label = C.title("", 64, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 80),
		Position = UDim2.new(0, 0, 0.1, 100),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = cover,
	})
	local labelScale: UIScale = C.new("UIScale", { Parent = label })
	cover.Activated:Connect(function()
		skipped = true
	end)

	local shake = 0
	local angle = RAISED
	local zoom = 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		shake *= math.exp(-12 * dt)
		camera.CFrame = view
			* CFrame.new(0, 0, -zoom)
			* CFrame.Angles((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
		hammer:PivotTo(base * CFrame.Angles(0, 0, angle))
	end)
	camera.FieldOfView = 55

	local function wait(seconds: number)
		local stop = os.clock() + seconds
		while os.clock() < stop and not skipped do
			task.wait()
		end
	end
	local function swingTo(target: number, seconds: number, power: number)
		local from, started = angle, os.clock()
		while not skipped do
			local t = math.min(1, (os.clock() - started) / seconds)
			angle = from + (target - from) * t ^ power
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
	end
	local function strike(color: Color3, strength: number, pitch: number)
		swingTo(RAISED - 0.12, 0.13, 0.6)
		swingTo(0, 0.09, 2)
		if skipped then
			return
		end
		SoundController.play("Anvil", nil, nil, pitch)
		shake = 0.02 + 0.03 * strength
		zoom += 0.28
		ingot.Color = color
		light.Color = color
		light.Brightness = 0.5 + 1.5 * strength
		sparks.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
		sparks:Emit(16 + math.floor(26 * strength))
		task.spawn(swingTo, RAISED, 0.2, 0.7)
	end

	wait(0.3)
	strike(HEAT, 0.1, 0.92)
	wait(0.3)
	strike(HEAT:Lerp(Color3.new(1, 1, 1), 0.25), 0.15, 0.97)
	wait(0.34)
	-- Une frappe par rareté atteinte ; l'attente grandit : « va-t-elle encore monter ? »
	for index = 0, rarity.index do
		if skipped then
			break
		end
		local step = Rarities.List[index + 1]
		strike(step.color, 0.2 + index * 0.16, 1 + index * 0.09)
		if not skipped then
			label.Text = string.upper(step.name)
			label.TextColor3 = step.color
			labelScale.Scale = 1.35 + index * 0.08
			TweenService:Create(labelScale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
		wait(0.36 + index * 0.1)
	end

	-- Révélation : éclair blanc, puis l'objet (DropController) prend la suite
	if not skipped then
		SoundController.play("Reveal", nil, nil, 0.9 + rarity.index * 0.06)
		glow.Color = ColorSequence.new(rarity.color)
		glow:Emit(40)
		local flash = TweenService:Create(cover, TweenInfo.new(0.16), { BackgroundTransparency = 0 })
		flash:Play()
		flash.Completed:Wait()
	end

	connection:Disconnect()
	scene:Destroy()
	camera.CameraType = oldType
	camera.FieldOfView = oldFov
	root.Anchored = wasAnchored
	ProximityPromptService.Enabled = true
	UIController.setHudVisible(true)
	task.spawn(function()
		local fade = TweenService:Create(cover, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
		cover.Active = false
		label:Destroy()
		fade:Play()
		fade.Completed:Wait()
		cover:Destroy()
	end)
	UIController.setBusy("Forge", false)
end

return ForgeScene
