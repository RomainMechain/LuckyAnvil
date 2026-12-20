--!strict
-- Récolte : tout objet du Workspace avec le tag "HarvestNode" et l'attribut Resource (ex. "Copper")
-- devient un nœud récoltable. Le joueur maintient le ProximityPrompt ; le serveur vérifie, donne la ressource
-- et l'XP de Mineur, puis le nœud disparaît quelques secondes avant de réapparaître.
--
-- À chaque apparition, le nœud tire sa variante (Normal, Pur, Ancien : Config/NodeVariants).
-- La variante est visible (effet + attribut "Variant") : tous les joueurs voient un nœud Ancien,
-- et le premier qui le mine le récupère.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local Economy = require(Config:WaitForChild("Economy"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))
local StackId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StackId"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))

local NODE_TAG = "HarvestNode"
local FX_ATTRIBUTE = "VariantFX"
local PROMPT_DISTANCE = 10
local DISTANCE_TOLERANCE = 6 -- marge pour la latence : le serveur voit le joueur un peu en retard
local HOLD_TOLERANCE = 0.25 -- secondes

type Node = {
	instance: Instance,
	anchor: BasePart,
	prompt: ProximityPrompt,
	resource: Resources.ResourceDef,
	variant: NodeVariants.VariantDef,
	generation: number, -- incrémenté à chaque apparition : une réapparition programmée périmée est ignorée
}

local HarvestService = {}

local nodes: { [Instance]: Node } = {}
-- Début du maintien du bouton, par joueur : on refuse une récolte plus rapide que le temps de casse.
local holdStarts: { [Player]: { prompt: ProximityPrompt, time: number } } = {}
local rng = Random.new()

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

local function rollVariant(): NodeVariants.VariantDef
	local r = rng:NextNumber()
	if r < NodeVariants.Ancient.chance then
		return NodeVariants.Ancient
	elseif r < NodeVariants.Ancient.chance + NodeVariants.Pure.chance then
		return NodeVariants.Pure
	end
	return NodeVariants.Normal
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
			local collides = part:GetAttribute("OriginalCanCollide")
			if collides == nil then
				collides = part.CanCollide
				part:SetAttribute("OriginalCanCollide", collides)
			end
			part.CanCollide = visible and collides :: boolean
		end
	end
end

-- Effets provisoires en attendant les modèles Pur / Ancien : étincelles pour Pur ; lumière, particules
-- et contour turquoise pour Ancien.
local function clearVariantFx(node: Node)
	for _, child in node.anchor:GetChildren() do
		if child:GetAttribute(FX_ATTRIBUTE) then
			child:Destroy()
		end
	end
end

local function addFx(node: Node, effect: Instance)
	effect:SetAttribute(FX_ATTRIBUTE, true)
	effect.Parent = node.anchor
end

-- Effets provisoires en attendant les modèles Pur / Ancien : étincelles pour Pur ; lumière, particules
-- et contour turquoise en plus pour Ancien.
local function applyVariant(node: Node, variant: NodeVariants.VariantDef)
	node.variant = variant
	node.instance:SetAttribute("Variant", variant.id)
	node.prompt.ObjectText = StackId.displayName(StackId.make(node.resource.id, variant.id)) or node.resource.name

	clearVariantFx(node)
	local color = variant.color
	if not color then
		return
	end

	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = color
	addFx(node, sparkles)

	if variant.id == "Ancient" then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 14
		light.Brightness = 3
		addFx(node, light)

		local particles = Instance.new("ParticleEmitter")
		particles.Color = ColorSequence.new(color)
		particles.LightEmission = 1
		particles.Rate = 15
		particles.Lifetime = NumberRange.new(1, 2)
		particles.Speed = NumberRange.new(1, 3)
		particles.Size = NumberSequence.new(0.4, 0)
		addFx(node, particles)

		local highlight = Instance.new("Highlight")
		highlight.Adornee = node.instance
		highlight.FillTransparency = 1
		highlight.OutlineColor = color
		addFx(node, highlight)
	end
end

local function spawnNode(node: Node, variant: NodeVariants.VariantDef?)
	node.generation += 1
	applyVariant(node, variant or rollVariant())
	setVisible(node.instance, true)
	node.prompt.Enabled = true
	if node.variant.id == "Ancient" then
		AnnounceService.announce(
			`An Ancient {node.resource.name} node has appeared!`,
			node.variant.color or Color3.new(1, 1, 1)
		)
	end
end

local function harvest(player: Player, node: Node)
	local profile = DataService.get(player)
	if not profile or not node.prompt.Enabled then
		return -- profil pas encore chargé, ou nœud déjà pris par un autre joueur
	end

	-- 0. Accès à la zone de la ressource (un joueur qui passe à travers un mur ne peut pas miner)
	local zoneId = node.resource.zone
	if zoneId and not ProgressionService.hasZoneAccess(profile, zoneId) then
		warn(`[Harvest] {player.Name} n'a pas accès à la zone {zoneId}`)
		return
	end

	-- 1. Distance
	local position = rootPosition(player)
	if not position or (position - node.anchor.Position).Magnitude > PROMPT_DISTANCE + DISTANCE_TOLERANCE then
		warn(`[Harvest] {player.Name} trop loin du nœud`)
		return
	end

	-- 2. Temps de maintien (empêche de déclencher la récolte sans attendre)
	local hold = holdStarts[player]
	holdStarts[player] = nil
	if not hold or hold.prompt ~= node.prompt or os.clock() - hold.time < breakTime(profile) - HOLD_TOLERANCE then
		warn(`[Harvest] {player.Name} récolte trop rapide`)
		return
	end

	-- 3. Récolte : le nœud est pris (premier arrivé, premier servi)
	node.prompt.Enabled = false
	clearVariantFx(node)
	setVisible(node.instance, false)

	local variant = node.variant
	local stackId = StackId.make(node.resource.id, variant.id)
	local yield = Economy.Harvest.YieldPerNode
	local xp = node.resource.harvestXp * variant.xpMult
	DataService.addStack(profile, stackId, yield)
	if variant.shardDrop > 0 then
		DataService.addStack(profile, "AncientShard", variant.shardDrop)
	end
	xp = ProgressionService.grantXp(player, profile, "Miner", xp)

	local name = StackId.displayName(stackId) or stackId
	print(`[Harvest] {player.Name} +{yield} {name} (total {DataService.getStack(profile, stackId)}), +{xp} XP Mineur`)
	if variant.id == "Ancient" then
		AnnounceService.announce(`{player.DisplayName} found {name}!`, variant.color or Color3.new(1, 1, 1))
	end

	local generation = node.generation
	task.delay(Economy.Harvest.RespawnSeconds, function()
		if node.instance.Parent and nodes[node.instance] == node and node.generation == generation then
			spawnNode(node)
		end
	end)
end

local function setupNode(instance: Instance)
	local resourceId = instance:GetAttribute("Resource")
	local resource = if typeof(resourceId) == "string" then Resources[resourceId] else nil
	if not resource or resource.harvestXp <= 0 then
		warn(`[Harvest] {instance:GetFullName()} : attribut Resource invalide ({resourceId})`)
		return
	end

	-- Le prompt doit être sous une BasePart (pour un Model : sa PrimaryPart).
	local anchor: BasePart? = if instance:IsA("BasePart")
		then instance
		elseif instance:IsA("Model") then instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if not anchor then
		warn(`[Harvest] {instance:GetFullName()} : aucune pièce pour placer le prompt`)
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Harvest"
	prompt.HoldDuration = Economy.Harvest.BreakTime.BareHands
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = anchor

	local node: Node = {
		instance = instance,
		anchor = anchor,
		prompt = prompt,
		resource = resource,
		variant = NodeVariants.Normal,
		generation = 0,
	}
	nodes[instance] = node

	prompt.PromptButtonHoldBegan:Connect(function(player)
		holdStarts[player] = { prompt = prompt, time = os.clock() }
	end)
	prompt.Triggered:Connect(function(player)
		harvest(player, node)
	end)

	spawnNode(node)
end

-- Force la variante du nœud le plus proche d'une position (outils de développement).
function HarvestService.forceVariant(position: Vector3, variantId: string): string?
	local variant = NodeVariants[variantId]
	if not variant then
		return nil
	end
	local closest: Node?, closestDistance = nil, math.huge
	for _, node in nodes do
		local distance = (node.anchor.Position - position).Magnitude
		if distance < closestDistance then
			closest, closestDistance = node, distance
		end
	end
	if not closest then
		return nil
	end
	spawnNode(closest, variant)
	return closest.instance.Name
end

function HarvestService:Start()
	CollectionService:GetInstanceAddedSignal(NODE_TAG):Connect(setupNode)
	for _, instance in CollectionService:GetTagged(NODE_TAG) do
		setupNode(instance)
	end
	CollectionService:GetInstanceRemovedSignal(NODE_TAG):Connect(function(instance)
		nodes[instance] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		holdStarts[player] = nil
	end)
end

return HarvestService
