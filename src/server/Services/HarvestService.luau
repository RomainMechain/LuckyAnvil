--!strict
-- Récolte : tout objet du Workspace avec le tag "HarvestNode" et l'attribut Resource (ex. "Copper")
-- devient un nœud récoltable. Le joueur maintient le ProximityPrompt ; le serveur vérifie, donne la ressource
-- et l'XP de Mineur, puis le nœud disparaît quelques secondes avant de réapparaître.
-- Version minimale : pas encore de nœuds Purs / Anciens.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local Economy = require(Config:WaitForChild("Economy"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local NODE_TAG = "HarvestNode"
local PROMPT_DISTANCE = 10
local DISTANCE_TOLERANCE = 6 -- marge pour la latence : le serveur voit le joueur un peu en retard
local HOLD_TOLERANCE = 0.25 -- secondes

local HarvestService = {}

-- Début du maintien du bouton, par joueur : on refuse une récolte plus rapide que le temps de casse.
local holdStarts: { [Player]: { prompt: ProximityPrompt, time: number } } = {}

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- Temps de casse du joueur : celui de sa meilleure pioche, ou à mains nues.
local function breakTime(profile: DataService.Profile): number
	local best = Economy.Harvest.BreakTime.BareHands
	for _, item in profile.items do
		local t = (Economy.Harvest.BreakTime :: { [string]: number })[item.id]
		if t and t < best then
			best = t
		end
	end
	return best
end

local function setVisible(node: Instance, visible: boolean)
	local parts: { Instance } = node:GetDescendants()
	table.insert(parts, node)
	for _, part in parts do
		if part:IsA("BasePart") then
			-- On mémorise la transparence d'origine pour la restituer à la réapparition.
			local original = part:GetAttribute("OriginalTransparency")
			if original == nil then
				original = part.Transparency
				part:SetAttribute("OriginalTransparency", original)
			end
			part.Transparency = if visible then original :: number else 1
			part.CanCollide = visible
		end
	end
end

local function harvest(
	player: Player,
	node: Instance,
	anchor: BasePart,
	prompt: ProximityPrompt,
	resource: Resources.ResourceDef
)
	local profile = DataService.get(player)
	if not profile or not prompt.Enabled then
		return -- profil absent, ou nœud déjà pris par un autre joueur
	end

	-- 1. Distance
	local position = rootPosition(player)
	local nodePosition = anchor.Position
	if not position or (position - nodePosition).Magnitude > PROMPT_DISTANCE + DISTANCE_TOLERANCE then
		warn(`[Harvest] {player.Name} trop loin du nœud`)
		return
	end

	-- 2. Temps de maintien (empêche de déclencher la récolte sans attendre)
	local hold = holdStarts[player]
	holdStarts[player] = nil
	if not hold or hold.prompt ~= prompt or os.clock() - hold.time < breakTime(profile) - HOLD_TOLERANCE then
		warn(`[Harvest] {player.Name} récolte trop rapide`)
		return
	end

	-- 3. Récolte : le nœud est pris (premier arrivé, premier servi)
	prompt.Enabled = false
	setVisible(node, false)

	DataService.addStack(profile, resource.id, Economy.Harvest.YieldPerNode)
	ProgressionService.addXp(player, profile, "Miner", resource.harvestXp)
	print(
		`[Harvest] {player.Name} +{Economy.Harvest.YieldPerNode} {resource.name} (total {DataService.getStack(
			profile,
			resource.id
		)}), +{resource.harvestXp} XP Mineur`
	)

	task.delay(Economy.Harvest.RespawnSeconds, function()
		if node.Parent then
			setVisible(node, true)
			prompt.Enabled = true
		end
	end)
end

local function setupNode(node: Instance)
	local resourceId = node:GetAttribute("Resource")
	local resource = if typeof(resourceId) == "string" then Resources[resourceId] else nil
	if not resource or resource.harvestXp <= 0 then
		warn(`[Harvest] {node:GetFullName()} : attribut Resource invalide ({resourceId})`)
		return
	end

	-- Le prompt doit être sous une BasePart (pour un Model : sa PrimaryPart).
	local maybeAnchor: BasePart? = if node:IsA("BasePart")
		then node
		elseif node:IsA("Model") then node.PrimaryPart or node:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if not maybeAnchor then
		warn(`[Harvest] {node:GetFullName()} : aucune pièce pour placer le prompt`)
		return
	end
	local anchor: BasePart = maybeAnchor

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Harvest"
	prompt.ObjectText = resource.name
	prompt.HoldDuration = Economy.Harvest.BreakTime.BareHands
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor

	prompt.PromptButtonHoldBegan:Connect(function(player)
		holdStarts[player] = { prompt = prompt, time = os.clock() }
	end)
	prompt.Triggered:Connect(function(player)
		harvest(player, node, anchor, prompt, resource)
	end)
end

function HarvestService:Start()
	CollectionService:GetInstanceAddedSignal(NODE_TAG):Connect(setupNode)
	for _, node in CollectionService:GetTagged(NODE_TAG) do
		setupNode(node)
	end
	Players.PlayerRemoving:Connect(function(player)
		holdStarts[player] = nil
	end)
end

return HarvestService
