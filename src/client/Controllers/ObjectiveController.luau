--!strict
-- Guide du joueur : carte de l'objectif en cours (Shared/Objective) à droite du HUD, et repère qui montre où aller,
-- avec la distance. Le repère se colle au bord de l'écran quand la cible est hors champ.
-- Même système pour l'événement « filon ancien » (attributs de workspace, voir AncientEventService).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local World = require(Config:WaitForChild("World"))
local Zones = require(Config:WaitForChild("Zones"))
local Resources = require(Config:WaitForChild("Resources"))
local UiIcons = require(Config:WaitForChild("UiIcons"))
local Objective = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Objective"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local UNDERGROUND_Y = -60
local HIDE_DISTANCE = 16 -- repère masqué quand on est arrivé
local MINE = Zones.DeepMine

local ObjectiveController = {}

type Card = {
	frame: Frame,
	chapter: TextLabel,
	title: TextLabel,
	detail: TextLabel,
	reward: TextLabel,
	fill: Frame,
	track: Frame,
	scale: UIScale,
}
type Marker = { frame: Frame, label: TextLabel, arrow: TextLabel }

local objectiveCard: Card
local eventCard: Card
local objectiveMarker: Marker
local eventMarker: Marker
local current: Objective.Objective? = nil
local targetPosition: Vector3? = nil

-- ===== Interface =====

local function buildCard(name: string, y: number, height: number, color: Color3, icon: string): Card
	local frame = C.new("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Colors.Section,
		BackgroundTransparency = 0.08,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, y),
		Size = UDim2.fromOffset(330, height),
		Visible = false,
		Parent = UIController.layers().hud,
	}, { C.corner(18), C.stroke(4, color) })
	local scale: UIScale = C.new("UIScale", { Scale = 1, Parent = frame })
	local holder = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(62, 62),
		Position = UDim2.fromScale(0, 0.5),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = frame,
	})
	C.icon(holder, icon, name)
	local chapter = C.title("", 15, Theme.Colors.TextDim, {
		Size = UDim2.new(1, -74, 0, 18),
		Position = UDim2.fromOffset(62, 8),
		Parent = frame,
	})
	local shift = if height > 92 then 18 else 0 -- place de la ligne du chapitre
	local title = C.title("", 23, color, {
		Size = UDim2.new(1, -74, 0, 28),
		Position = UDim2.fromOffset(62, 10 + shift),
		TextScaled = true,
		Parent = frame,
	})
	C.new("UITextSizeConstraint", { MaxTextSize = 23, Parent = title })
	local detail = C.label({
		Text = "",
		TextSize = 17,
		TextColor3 = Theme.Colors.TextDim,
		TextScaled = true,
		Size = UDim2.new(1, -74, 0, 20),
		Position = UDim2.fromOffset(62, 40 + shift),
		Parent = frame,
	})
	C.new("UITextSizeConstraint", { MaxTextSize = 17, Parent = detail })
	local reward = C.title("", 16, Theme.Colors.Gold, {
		Size = UDim2.new(1, -74, 0, 20),
		Position = UDim2.fromOffset(62, 82 + shift),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	local track, fill = C.progress(color, {
		Size = UDim2.new(1, -78, 0, 10),
		Position = UDim2.fromOffset(62, 66 + shift),
		Parent = frame,
	})
	return {
		frame = frame,
		chapter = chapter,
		title = title,
		detail = detail,
		reward = reward,
		fill = fill,
		track = track,
		scale = scale,
	}
end

local function buildMarker(name: string, color: Color3): Marker
	local frame = C.new("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Colors.Section,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(74, 34),
		Visible = false,
		ZIndex = 0,
		Parent = UIController.layers().hud,
	}, { C.corner(17), C.stroke(3, color) })
	local label = C.title("", 18, Theme.Colors.Text, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	local arrow = C.title("▼", 24, color, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, 12),
		Size = UDim2.fromOffset(30, 26),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = frame,
	})
	return { frame = frame, label = label, arrow = arrow }
end

-- ===== Cible =====

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function nearestTagged(tag: string, from: Vector3, attribute: string?, value: any): (Vector3?, number)
	local best: Vector3?, bestDistance = nil, math.huge
	for _, instance in CollectionService:GetTagged(tag) do
		if attribute and instance:GetAttribute(attribute) ~= value then
			continue
		end
		if tag == "HarvestNode" and instance:GetAttribute("Alive") ~= true then
			continue
		end
		local position = positionOf(instance)
		if position and (position - from).Magnitude < bestDistance then
			best, bestDistance = position, (position - from).Magnitude
		end
	end
	return best, bestDistance
end

local function locate(target: Objective.Target, from: Vector3): Vector3?
	local below = from.Y < UNDERGROUND_Y
	local result: Vector3? = nil
	if target.kind == "Resource" then
		local node = nearestTagged("HarvestNode", from, "Resource", target.id)
		if node and (node.Y < UNDERGROUND_Y) == below then
			return node
		end
		-- aucun nœud chargé ici (streaming) : on montre le lieu
		for _, place in World.Places do
			if table.find(place.resources, target.id) then
				result = place.center
				break
			end
		end
	elseif target.kind == "Mine" then
		result = nearestTagged("ZoneGate", from, "Zone", "DeepMine")
	elseif target.kind == "Npc" then
		result = nearestTagged("NpcSpot", from, "NpcId", target.id)
	else
		result = nearestTagged(target.id, from)
	end
	-- La cible est à l'autre étage : passer par la porte de la Mine
	if result and (result.Y < UNDERGROUND_Y) ~= below then
		return (nearestTagged("ZoneGate", from, "Zone", if below then "Meadow" else "DeepMine"))
	end
	return result
end

local function updateMarker(marker: Marker, position: Vector3?, from: Vector3?)
	if not position or not from or UIController.anyOpen() then
		marker.frame.Visible = false
		return
	end
	local distance = (position - from).Magnitude
	if distance < HIDE_DISTANCE then
		marker.frame.Visible = false
		return
	end
	local camera = workspace.CurrentCamera
	local hud = UIController.layers().hud
	local screen, _ = camera:WorldToScreenPoint(position + Vector3.new(0, 6, 0))
	local size = hud.AbsoluteSize
	local x, y = screen.X - hud.AbsolutePosition.X, screen.Y - hud.AbsolutePosition.Y
	if screen.Z < 0 then
		-- derrière la caméra : symétrique, collé en bas
		x, y = size.X - x, size.Y
	end
	local marginX, marginY = size.X * 0.17, size.Y * 0.24
	local clampedX = math.clamp(x, marginX, size.X - marginX)
	local clampedY = math.clamp(y, marginY, size.Y - marginY)
	marker.frame.Position = UDim2.fromScale(clampedX / size.X, clampedY / size.Y)
	local outside = math.abs(clampedX - x) > 1 or math.abs(clampedY - y) > 1
	local direction = if outside then Vector2.new(x - clampedX, y - clampedY).Unit else Vector2.new(0, 1)
	marker.arrow.Rotation = math.deg(math.atan2(direction.Y, direction.X)) - 90
	marker.arrow.Position = UDim2.new(0.5, direction.X * 50, 0.5, direction.Y * 30)
	marker.label.Text = `{math.floor(distance)}m`
	marker.frame.Visible = true
end

-- ===== Mise à jour =====

local function buildView(state: ClientState.State): Objective.View
	local recipes: { [string]: Objective.Recipe } = {}
	for _, entry in state.book.entries do
		if not entry.hidden then
			recipes[entry.id] = entry
		end
	end
	local stacks: { [string]: number } = {}
	for _, stack in state.stacks do
		stacks[stack.baseId] = (stacks[stack.baseId] or 0) + stack.qty
	end
	local deep: { [string]: boolean } = {}
	for id, resource in Resources do
		if resource.zone == "DeepMine" then
			deep[id] = true
		end
	end
	return {
		smithLevel = ClientState.level("Blacksmith"),
		minerLevel = ClientState.level("Miner"),
		bagFull = state.bag.used >= state.bag.size,
		mineOpen = state.zones.DeepMine == true,
		mineLevel = MINE.requiredMinerLevel,
		stacks = stacks,
		recipes = recipes,
		secretsFound = state.book.hiddenDiscovered,
		secretsTotal = state.book.hiddenTotal,
		deepResources = deep,
		tracked = ClientState.tracked,
		quest = state.quest,
	}
end

-- « +50 coins, Hint Scroll »
local function rewardText(quest: ClientState.Quest): string
	local parts: { string } = {}
	if quest.rewards.coins > 0 then
		table.insert(parts, `+{quest.rewards.coins} coins`)
	end
	for _, item in quest.rewards.items do
		table.insert(parts, if item.qty > 1 then `{item.qty}× {item.name}` else item.name)
	end
	return table.concat(parts, "  ·  ")
end

local function refresh(state: ClientState.State)
	local objective = Objective.next(buildView(state))
	local previous = current
	current = objective
	objectiveCard.frame.Visible = true
	objectiveCard.title.Text = objective.title
	objectiveCard.detail.Text = objective.detail
	objectiveCard.track.Visible = objective.progress ~= nil
	local quest = state.quest
	local tracking = ClientState.tracked ~= nil
	objectiveCard.chapter.Text = if tracking
		then "TRACKED RECIPE"
		elseif quest then `CH. {quest.chapter} · {string.upper(quest.chapterName)}`
		else "WHAT'S NEXT"
	objectiveCard.reward.Text = if quest and not tracking then rewardText(quest) else ""
	C.setProgress(objectiveCard.fill, objective.progress or 0)
	-- étape franchie : petite impulsion
	if previous and previous.detail ~= objective.detail then
		objectiveCard.scale.Scale = 1.12
		TweenService:Create(objectiveCard.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		SoundController.play("Collect")
	end
end

function ObjectiveController:Init()
	objectiveCard = buildCard("Objective", 12, 134, Theme.Colors.Yellow, UiIcons.Quest)
	eventCard = buildCard("AncientEvent", 256, 72, Theme.Colors.Ancient, UiIcons.Bell)
	eventCard.title.Text = "ANCIENT VEIN!"
	eventCard.track.Visible = false
	objectiveMarker = buildMarker("ObjectiveMarker", Theme.Colors.Yellow)
	eventMarker = buildMarker("EventMarker", Theme.Colors.Ancient)
end

function ObjectiveController:Start()
	ClientState.onChanged(refresh)
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		local from = rootPosition()
		elapsed += dt
		if elapsed > 0.4 then
			elapsed = 0
			local objective = current
			targetPosition = if objective and from then locate(objective.target, from) else nil
			local ends = workspace:GetAttribute("AncientEventEnds")
			eventCard.frame.Visible = typeof(ends) == "number"
			if typeof(ends) == "number" then
				eventCard.detail.Text =
					`Break it together! {ClientState.formatDuration(ends - workspace:GetServerTimeNow())}`
			end
		end
		updateMarker(objectiveMarker, targetPosition, from)
		local event = workspace:GetAttribute("AncientEventPosition")
		updateMarker(eventMarker, if typeof(event) == "Vector3" then event else nil, from)
	end)
end

return ObjectiveController
