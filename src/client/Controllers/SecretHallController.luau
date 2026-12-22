--!strict
-- Rotonde des secrets, au centre du village. Chaque joueur voit SA progression :
--   - les runes de la Grande Enclume (Rune_1 à Rune_10) et son foyer (Coeur_forge) s'allument page après page
--   - chaque socle (tag SecretPedestal, attribut Index) montre l'objet trouvé, ou une silhouette « ??? »
-- Les modèles viennent du dossier PlayerGui.SecretShowcase, rempli par le serveur pour ce joueur seulement.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Secrets = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Secrets"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local RUNE_ON, RUNE_OFF = Color3.fromRGB(255, 150, 50), Color3.fromRGB(70, 62, 92)
local HEART_OFF, HEART_ON = Color3.fromRGB(58, 40, 40), Color3.fromRGB(255, 120, 40)
local ITEM_SIZE = 2.6 -- plus grande dimension d'un objet exposé
local SHOW_DISTANCE = 110 -- au-delà, les objets ne tournent plus
local NEAR = 8.5 -- fiche détaillée du socle le plus proche

local SecretHallController = {}

type Plate = { gui: BillboardGui, title: TextLabel, detail: TextLabel }
type Exhibit = { model: Model, base: CFrame, source: Instance }

local plates: { [number]: Plate } = {}
local exhibits: { [number]: Exhibit } = {}
local anvilLabel: TextLabel? = nil
local shownCount: number? = nil

local function pedestals(): { [number]: BasePart }
	local list: { [number]: BasePart } = {}
	for _, point in CollectionService:GetTagged("SecretPedestal") do
		local index = point:GetAttribute("Index")
		if point:IsA("BasePart") and typeof(index) == "number" then
			list[index] = point
		end
	end
	return list
end

-- ===== Grande Enclume =====

local function lightAnvil(count: number, total: number)
	for _, anvil in CollectionService:GetTagged("GreatAnvil") do
		for _, piece in anvil:GetDescendants() do
			if not piece:IsA("BasePart") then
				continue
			end
			local rune = tonumber(string.match(piece.Name, "^Rune_(%d+)"))
			local isHeart = string.match(piece.Name, "^Coeur_forge") ~= nil
			if not rune and not isHeart then
				continue
			end
			local lit = if rune then rune <= count else count > 0
			local ratio = count / math.max(1, total)
			piece.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			piece.Color = if rune
				then (if lit then RUNE_ON else RUNE_OFF)
				else HEART_OFF:Lerp(HEART_ON, if lit then 0.35 + 0.65 * ratio else 0)
			if isHeart then
				local light = piece:FindFirstChild("AnvilLight") :: PointLight?
				if not light then
					local created = Instance.new("PointLight")
					created.Name = "AnvilLight"
					created.Color = HEART_ON
					created.Parent = piece
					light = created
				end
				local glow = light :: PointLight
				glow.Range = 10 + 22 * ratio
				glow.Brightness = if lit then 0.6 + 1.8 * ratio else 0
				-- braises qui montent, de plus en plus nombreuses
				local embers = piece:FindFirstChild("Embers") :: ParticleEmitter?
				if not embers then
					local created = Instance.new("ParticleEmitter")
					created.Name = "Embers"
					created.Texture = "rbxasset://textures/particles/sparkles_main.dds"
					created.Color = ColorSequence.new(Color3.fromRGB(255, 220, 140), HEART_ON)
					created.LightEmission = 1
					created.Lifetime = NumberRange.new(1.2, 2.4)
					created.Speed = NumberRange.new(2, 5)
					created.SpreadAngle = Vector2.new(20, 20)
					created.Acceleration = Vector3.new(0, 2, 0)
					created.Size = NumberSequence.new(0.35, 0)
					created.Parent = piece
					embers = created
				end
				(embers :: ParticleEmitter).Rate = if lit then 2 + 14 * ratio else 0
			end
		end
		if not anvilLabel and anvil:IsA("Model") then
			local box, size = anvil:GetBoundingBox()
			local anchor = Instance.new("Attachment")
			anchor.WorldPosition = box.Position + Vector3.new(0, size.Y / 2 + 2.4, 0)
			anchor.Parent = workspace.Terrain
			local gui = C.new("BillboardGui", {
				Name = "GreatAnvilLabel",
				Size = UDim2.fromOffset(330, 74),
				LightInfluence = 0,
				MaxDistance = 60,
				Adornee = anchor,
				Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
			})
			C.title("THE GREAT ANVIL", 26, Theme.Colors.Orange, {
				Size = UDim2.new(1, 0, 0, 32),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = gui,
			})
			anvilLabel = C.title("", 19, Theme.Colors.Text, {
				Size = UDim2.new(1, 0, 0, 40),
				Position = UDim2.fromOffset(0, 32),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Top,
				Parent = gui,
			})
		end
	end
	local label = anvilLabel
	if label then
		local milestone = Secrets.nextMilestone(count)
		label.Text = `{count}/{total} LOST PAGES`
			.. (if milestone then `\nAT {milestone.count}: {string.upper(milestone.title)}` else "\nIT BURNS AGAIN!")
	end
end

-- ===== Socles =====

local function plateOf(index: number, point: BasePart): Plate
	local plate = plates[index]
	if plate and plate.gui.Adornee == point then
		return plate
	end
	if plate then
		plate.gui:Destroy()
	end
	local gui: BillboardGui = C.new("BillboardGui", {
		Name = `Page{index}`,
		Size = UDim2.fromOffset(280, 96),
		StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0),
		LightInfluence = 0,
		MaxDistance = 30,
		Adornee = point,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local title = C.title("", 20, Theme.Colors.Text, {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 1, -26),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = gui,
	})
	local detail = C.label({
		Text = "",
		TextSize = 17,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Size = UDim2.new(1, 0, 1, -28),
		Visible = false,
		Parent = gui,
	})
	C.textStroke(2).Parent = detail
	plate = { gui = gui, title = title, detail = detail }
	plates[index] = plate
	return plate
end

local function refresh(state: ClientState.State)
	local secrets = state.secrets
	lightAnvil(secrets.count, secrets.total)
	if shownCount and secrets.count > shownCount then
		SoundController.play("Reveal", nil, nil, 0.8)
	end
	shownCount = secrets.count
	for index, point in pedestals() do
		local page = secrets.pages[index]
		if not page then
			continue
		end
		local plate = plateOf(index, point)
		plate.title.Text = if page.found then page.name or "?" else "???"
		plate.title.TextColor3 = if page.found then Theme.Colors.Yellow else Theme.Colors.TextDim
		local first = if page.first
			then `First found by <font color="#ffc21f">{page.first}</font>`
			else "Nobody in the world has found it yet!"
		plate.detail.Text = if page.found then `{page.power or ""}\n{first}` else first
	end
end

-- Copie sur le socle le modèle envoyé par le serveur
local function exhibit(index: number, point: BasePart, source: Model)
	local current = exhibits[index]
	if current then
		if current.source == source and current.model.Parent then
			return
		end
		current.model:Destroy()
	end
	local model = source:Clone()
	local size = model:GetExtentsSize()
	model:ScaleTo(model:GetScale() * ITEM_SIZE / math.max(size.X, size.Y, size.Z))
	local box = model:GetBoundingBox()
	model.WorldPivot = box
	model.Parent = workspace
	exhibits[index] = {
		model = model,
		source = source,
		base = CFrame.new(point.Position + Vector3.new(0, ITEM_SIZE / 2 + 0.35, 0)),
	}
end

local function updateExhibits()
	local showcase = Players.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("SecretShowcase")
	if not showcase then
		return
	end
	for index, point in pedestals() do
		local source = showcase:FindFirstChild(tostring(index))
		if source and source:IsA("Model") and source:FindFirstChildWhichIsA("BasePart", true) then
			exhibit(index, point, source)
		end
	end
end

function SecretHallController:Start()
	ClientState.onChanged(refresh)
	-- la map arrive en plusieurs fois (streaming)
	for _, tag in { "GreatAnvil", "SecretPedestal" } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function()
			task.delay(1, function()
				local state = ClientState.current
				if state then
					refresh(state)
				end
			end)
		end)
	end
	local slow = 0
	RunService.Heartbeat:Connect(function(dt)
		slow -= dt
		local camera = workspace.CurrentCamera.CFrame.Position
		if slow <= 0 then
			slow = 1
			updateExhibits()
			local character = Players.LocalPlayer.Character
			local from = if character then character:GetPivot().Position else camera
			local nearest, best = nil, NEAR
			for index, point in pedestals() do
				local distance = (point.Position - from).Magnitude
				if distance < best then
					nearest, best = index, distance
				end
			end
			for index, plate in plates do
				plate.detail.Visible = index == nearest
			end
		end
		local now = os.clock()
		for index, item in exhibits do
			if item.model.Parent and (item.base.Position - camera).Magnitude < SHOW_DISTANCE then
				local bob = math.sin(now * 1.6 + index) * 0.12
				item.model:PivotTo(item.base * CFrame.new(0, bob, 0) * CFrame.Angles(0, now * 0.7 + index, 0))
			end
		end
	end)
end

return SecretHallController
