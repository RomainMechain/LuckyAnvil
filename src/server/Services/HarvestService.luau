--!strict
-- Récolte par coups : tout objet du Workspace avec le tag "HarvestNode" et l'attribut Resource (ex. "Copper")
-- devient un nœud récoltable, avec des PV (Config/Resources). Le joueur frappe avec son outil équipé (EquipmentService) :
-- le client envoie seulement « je frappe ce nœud », et s'il vise le point faible (remote HarvestHit) ; le serveur vérifie la cadence,
-- la distance, l'outil en main, l'accès à la zone et la place dans le sac, puis calcule les dégâts
-- (et le « LUCKY HIT »). Quand les PV tombent à 0, le joueur qui a donné le dernier coup récupère la ressource, ainsi que tous ceux
-- qui ont fait une bonne part des dégâts (Economy.Harvest.ShareThreshold) : personne ne se fait voler un nœud.
-- Les effets (éclats, chiffres, sons) sont joués par les clients à partir du remote HarvestFx.
--
-- À chaque apparition, le nœud tire sa variante (Normal, Pur, Ancien : Config/NodeVariants).
-- La variante est visible (effet + attribut "Variant") : tous les joueurs voient un nœud Ancien,
-- et le premier qui le casse le récupère.
--
-- Attributs posés sur le nœud (lus par le client) : Hp, MaxHp, Alive, Variant.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local Economy = require(Config:WaitForChild("Economy"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))
local World = require(Config:WaitForChild("World"))
local Combo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combo"))
local DayCycle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DayCycle"))
local StackId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StackId"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local TrackingService = require(script.Parent:WaitForChild("TrackingService"))

local NODE_TAG = "HarvestNode"
local FX_ATTRIBUTE = "VariantFX"
local DISTANCE_TOLERANCE = 6 -- marge pour la latence : le serveur voit le joueur un peu en retard
local SWING_TOLERANCE = 0.8 -- on accepte un coup après 80 % de l'intervalle (gigue du réseau)

-- Nœud spécial, posé par un autre service : filon de l'événement (partagé), nœuds et gardien des Profondeurs (privés).
-- Il ne réapparaît pas ; son propriétaire le détruit.
export type Rules = {
	hp: number?, -- PV propres (sinon ceux de la ressource)
	variant: string?, -- variante imposée (sinon tirage)
	owner: Player?, -- nœud privé : lui seul le frappe et en voit les effets, sans condition de zone ni de sac
	frozen: (() -> boolean)?, -- nœud privé : vrai tant que les coups ne comptent pas (expédition en pause)
	weapon: boolean?, -- se frappe avec l'arme (gardien)
	extraYield: number?, -- unités en plus
	store: ((id: string, qty: number) -> ())?, -- où va la récolte (sac du joueur par défaut)
	onBroken: ((breaker: Player, contributions: { [Player]: number }) -> ())?, -- remplace la récompense normale
	onHarvested: (() -> ())?, -- nœud privé cassé, récompense déjà donnée
}

type Node = {
	instance: Instance,
	anchor: BasePart,
	radius: number, -- demi-largeur au sol de la hitbox
	resource: Resources.ResourceDef,
	variant: NodeVariants.VariantDef,
	maxHp: number,
	hp: number,
	lastHit: number,
	alive: boolean,
	rules: Rules?, -- nœud spécial
	contributions: { [Player]: number }, -- dégâts infligés par joueur depuis la dernière apparition
	generation: number, -- incrémenté à chaque apparition : une réapparition programmée périmée est ignorée
}

local HarvestService = {}

local nodes: { [Instance]: Node } = {}
local combos: { [Player]: Combo.State } = {}
local lastWeakSpot: { [Player]: number } = {}
local rng = Random.new()
local SHOCKWAVE_RADIUS = 26 -- Pioche ancienne : portée de l'onde de choc
local fxRemote: RemoteEvent

-- Effet envoyé à tous, ou au seul propriétaire d'un nœud privé
local function sendFx(node: Node, kind: string, ...: any)
	local owner = node.rules and node.rules.owner
	if owner then
		fxRemote:FireClient(owner, kind, node.instance, ...)
	else
		fxRemote:FireAllClients(kind, node.instance, ...)
	end
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- Tirage d'une variante : l'équipement du joueur et les étoiles filantes multiplient les chances
local function drawVariant(
	pureChance: number,
	ancientChance: number,
	luck: EquipmentService.GearEffects?
): NodeVariants.VariantDef
	local ancient = ancientChance * (if luck then luck.ancientNodeChanceMult else 1)
	local pure = pureChance * (if luck then luck.pureNodeChanceMult else 1)
	if DayCycle.starfall(DayCycle.time()) > 0 then
		pure *= World.StarfallPureMult
	end
	local r = rng:NextNumber()
	if r < ancient then
		return NodeVariants.Ancient
	elseif r < ancient + pure then
		return NodeVariants.Pure
	end
	return NodeVariants.Normal
end

-- `luck` : effets de l'équipement du joueur qui a cassé le nœud (nil à la première apparition). Un nœud est partagé
-- par tous : la chance de l'outil joue donc sur la repousse des nœuds que son porteur vient de casser.
local function rollVariant(luck: EquipmentService.GearEffects?): NodeVariants.VariantDef
	return drawVariant(NodeVariants.Pure.chance, NodeVariants.Ancient.chance, luck)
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
		if part:IsA("Light") or part:IsA("ParticleEmitter") then
			part.Enabled = visible
		end
	end
end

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

-- Minerai du nœud recoloré selon la variante (docs/04) : plus clair et brillant pour Pur, veines turquoise
-- lumineuses pour Ancien. Les couleurs d'origine sont gardées pour la repousse suivante.
local ORE_PIECES: { [string]: boolean } = {
	Cuivre = true,
	Cuivre_clair = true,
	Fer_clair = true,
	Fer_lame = true,
	Argent = true,
	Argent_clair = true,
	Quartz = true,
	Coeur = true,
	Mousse = true,
	Pierre_claire = true,
}
local originals: { [BasePart]: { color: Color3, material: Enum.Material, reflectance: number } } = setmetatable(
	{},
	{ __mode = "k" }
) :: any

local function recolor(instance: Instance, variant: NodeVariants.VariantDef)
	for _, piece in instance:GetChildren() do
		if not piece:IsA("BasePart") or not ORE_PIECES[piece.Name] then
			continue
		end
		local original = originals[piece]
		if not original then
			original = { color = piece.Color, material = piece.Material, reflectance = piece.Reflectance }
			originals[piece] = original
		end
		piece.Color = original.color
		piece.Material = original.material
		piece.Reflectance = original.reflectance
		if variant.id == "Pure" and variant.color then
			piece.Color = original.color:Lerp(variant.color, 0.45)
			piece.Reflectance = 0.25
		elseif variant.id == "Ancient" and variant.color then
			piece.Color = variant.color
			piece.Material = Enum.Material.Neon
		end
	end
end

-- Variante visible : minerai recoloré, étincelles pour Pur ; lumière, particules et contour turquoise en plus
-- pour Ancien.
local function applyVariant(node: Node, variant: NodeVariants.VariantDef)
	node.variant = variant
	node.instance:SetAttribute("Variant", variant.id)
	node.instance:SetAttribute(
		"DisplayName",
		StackId.displayName(StackId.make(node.resource.id, variant.id)) or node.resource.name
	)

	clearVariantFx(node)
	recolor(node.instance, variant)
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
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded -- pas à travers les murs
		addFx(node, highlight)
	end
end

local function setHp(node: Node, hp: number)
	node.hp = hp
	node.instance:SetAttribute("Hp", hp)
end

local function spawnNode(node: Node, variant: NodeVariants.VariantDef?, luck: EquipmentService.GearEffects?)
	node.generation += 1
	node.alive = true
	node.contributions = {}
	setHp(node, node.maxHp)
	applyVariant(node, variant or rollVariant(luck))
	setVisible(node.instance, true)
	node.instance:SetAttribute("Alive", true)
	if node.variant.id == "Ancient" and not node.rules then
		AnnounceService.announce(
			`An Ancient {node.resource.name} node has appeared!`,
			node.variant.color or Color3.new(1, 1, 1)
		)
	end
end

local function yieldOf(node: Node): number
	return (node.resource.yield or Economy.Harvest.YieldPerNode) + (node.rules and node.rules.extraYield or 0)
end

-- Le nœud est cassé : chaque joueur qui y a bien contribué reçoit la ressource et l'XP, le nœud disparaît puis
-- réapparaît.
local function breakNode(player: Player, profile: DataService.Profile, node: Node)
	node.alive = false
	node.instance:SetAttribute("Alive", false)
	clearVariantFx(node)
	setVisible(node.instance, false)

	local variant = node.variant
	local rules = node.rules
	local stackId = StackId.make(node.resource.id, variant.id)
	local yield = yieldOf(node)
	local name = StackId.displayName(stackId) or stackId

	local function reward(receiver: Player, receiverProfile: DataService.Profile): { [string]: any }
		-- Bimetal Sword : chance de doubler la récolte (un petit dépassement du sac est toléré)
		local double = rng:NextNumber() < EquipmentService.effects(receiverProfile).doubleChance
		local amount = if double then yield * 2 else yield
		local function store(id: string, qty: number)
			if rules and rules.store then
				rules.store(id, qty)
			else
				DataService.addStack(receiverProfile, id, qty)
			end
		end
		store(stackId, amount)
		QuestService.event(receiver, receiverProfile, "Gather", node.resource.id, amount)
		TrackingService.nodeBroken(
			receiver,
			node.resource.id,
			QuestService.isCurrent(receiverProfile, "MeetBram") or QuestService.isCurrent(receiverProfile, "FirstWood")
		)
		if variant.id ~= "Normal" then
			QuestService.event(receiver, receiverProfile, "Special", node.resource.id)
		end
		if variant.shardDrop > 0 then
			store("AncientShard", variant.shardDrop)
		end
		return {
			name = name,
			qty = amount,
			double = double,
			xp = ProgressionService.grantXp(
				receiver,
				receiverProfile,
				"Miner",
				node.resource.harvestXp * variant.xpMult * Economy.Harvest.NodeXpMult
			),
			icon = CraftService.iconOf(node.resource.id),
			color = variant.color,
		}
	end

	local infos: { [Player]: { [string]: any } } = { [player] = reward(player, profile) }
	for helper, damage in node.contributions do
		local helperProfile = DataService.get(helper)
		if
			helper ~= player
			and helperProfile
			and damage >= node.maxHp * Economy.Harvest.ShareThreshold
			and DataService.bagUsed(helperProfile) + yield <= DataService.bagSize(helperProfile)
		then
			infos[helper] = reward(helper, helperProfile)
		end
	end
	if rules and rules.owner then
		sendFx(node, "Break", player, infos[player])
		if rules.onHarvested then
			rules.onHarvested()
		end
		return
	end
	for _, viewer in Players:GetPlayers() do
		-- chacun voit voler sa propre récompense ; les autres voient celle du joueur qui a cassé le nœud
		local own = infos[viewer]
		fxRemote:FireClient(viewer, "Break", node.instance, if own then viewer else player, own or infos[player])
	end
	if variant.id == "Ancient" then
		AnnounceService.announce(`{player.DisplayName} found {name}!`, variant.color or Color3.new(1, 1, 1))
	end

	local generation = node.generation
	local luck = EquipmentService.effects(profile)
	task.delay(Economy.Harvest.RespawnSeconds, function()
		if node.instance.Parent and nodes[node.instance] == node and node.generation == generation then
			spawnNode(node, nil, luck)
		end
	end)
end

-- Cœur caché : en se fissurant, un nœud normal peut révéler qu'il était Pur ou Ancien
local function tryReveal(player: Player, node: Node, before: number, luck: EquipmentService.GearEffects)
	local threshold = node.maxHp * Economy.Harvest.RevealAt
	local special = node.rules and node.rules.onBroken
	if special or node.variant.id ~= "Normal" or before <= threshold or node.hp > threshold or node.hp <= 0 then
		return
	end
	local variant = drawVariant(Economy.Harvest.RevealPure, Economy.Harvest.RevealAncient, luck)
	if variant.id == "Normal" then
		return
	end
	applyVariant(node, variant)
	sendFx(node, "Reveal", player, { name = variant.name, color = variant.color })
end

-- Le joueur peut-il frapper ce nœud, d'après la zone et la place dans son sac ? Un nœud spécial a ses propres règles.
local function allowed(player: Player, profile: DataService.Profile, node: Node): (boolean, boolean)
	local rules = node.rules
	if rules and rules.owner then
		return rules.owner == player and not (rules.frozen and rules.frozen()), true
	end
	local zoneId = node.resource.zone
	return not zoneId or ProgressionService.hasZoneAccess(profile, zoneId),
		rules ~= nil or DataService.bagUsed(profile) + yieldOf(node) <= DataService.bagSize(profile)
end

-- Pioche ancienne : chaque coup abîme aussi les nœuds voisins (jamais un filon d'événement, un gardien ou une
-- zone fermée)
local function shockwave(player: Player, profile: DataService.Profile, source: Node, amount: number)
	local damage = math.floor(amount * 10 + 0.5) / 10
	if damage <= 0 then
		return
	end
	for _, node in nodes do
		if
			node == source
			or not node.alive
			or (node.rules and node.rules.onBroken)
			or (node.anchor.Position - source.anchor.Position).Magnitude > SHOCKWAVE_RADIUS
		then
			continue
		end
		local open, hasRoom = allowed(player, profile, node)
		if open and hasRoom then
			node.lastHit = os.clock()
			node.contributions[player] = (node.contributions[player] or 0) + damage
			setHp(node, math.max(0, node.hp - damage))
			sendFx(node, "Shock", player, { damage = damage })
			if node.hp <= 0 then
				breakNode(player, profile, node)
			end
		end
	end
end

local function hit(player: Player, target: unknown, aimed: unknown)
	-- 0. Requête valide : un nœud connu et vivant, un profil chargé
	if typeof(target) ~= "Instance" then
		return
	end
	local node = nodes[target]
	local profile = DataService.get(player)
	if not node or not node.alive or not profile then
		return
	end

	-- 1. Cadence (plus rapide avec la Steel Blade)
	local now = os.clock()
	local combo = combos[player] or Combo.new()
	local effects = EquipmentService.effects(profile)
	local interval = Economy.Harvest.SwingInterval / (1 + effects.swingSpeed)
	if now - combo.last < Combo.interval(combo, now, interval) * SWING_TOLERANCE then
		return
	end

	-- 2. Outil en main, distance, accès à la zone (un joueur qui passe à travers un mur ne peut pas miner)
	if not EquipmentService.isHolding(player) then
		return
	end
	local position = rootPosition(player)
	if not position then
		return
	end
	local offset = position - node.anchor.Position
	local flatDistance = Vector3.new(offset.X, 0, offset.Z).Magnitude - node.radius
	if
		flatDistance > Economy.Harvest.HitRange + DISTANCE_TOLERANCE
		or math.abs(offset.Y) > Economy.Harvest.HitHeight
	then
		return
	end
	local open, hasRoom = allowed(player, profile, node)
	if not open then
		return
	end

	-- 3. Place dans le sac
	if not hasRoom then
		fxRemote:FireClient(player, "BagFull")
		return
	end

	-- 4. Dégâts : outil équipé adapté au nœud (hache sur le bois...), parfois un « LUCKY HIT »
	local rules = node.rules
	local onBroken = rules and rules.onBroken
	if not onBroken and now - node.lastHit > Economy.Harvest.HpResetSeconds then
		setHp(node, node.maxHp) -- nœud entamé puis abandonné : il a récupéré
		node.contributions = {}
	end
	node.lastHit = now
	local weak = aimed == true
		and now - (lastWeakSpot[player] or 0) >= Economy.Harvest.WeakSpotInterval * SWING_TOLERANCE
	if weak then
		lastWeakSpot[player] = now
	end
	local gesture = Combo.nextGesture(combo, now)
	combo = Combo.hit(combo, now, weak)
	combos[player] = combo
	local damage: number = if rules and rules.weapon
		then EquipmentService.weaponDamage(profile)
		else (EquipmentService.harvestDamage(profile, node.resource.hitKind))
	damage *= 1 + DataService.secretBonuses(profile).harvest
	if node.variant.id == "Ancient" and not (rules and rules.weapon) then
		damage *= effects.veinDamageMult
	end
	local lucky = rng:NextNumber() < Economy.Harvest.LuckyHitChance
	if lucky then
		damage *= Economy.Harvest.LuckyHitMult
	end
	if weak then
		-- Quartz Sword : le BONUS du point faible est multiplié (+50 % devient +100 %)
		damage *= 1 + (Economy.Harvest.WeakSpotMult - 1) * effects.weakSpotMult
	end
	if Combo.isHeavy(gesture) then
		damage *= Economy.Harvest.Combo.HeavyMult
	end
	damage = math.floor(damage * 10 + 0.5) / 10
	local before = node.hp
	setHp(node, math.max(0, node.hp - damage))
	tryReveal(player, node, before, effects)
	sendFx(node, "Hit", player, {
		damage = damage,
		lucky = lucky,
		weak = weak,
		gesture = gesture,
		combo = combo.count,
	})

	node.contributions[player] = (node.contributions[player] or 0) + damage
	if onBroken then
		if node.hp <= 0 then
			node.alive = false
			node.instance:SetAttribute("Alive", false)
			clearVariantFx(node)
			setVisible(node.instance, false)
			onBroken(player, node.contributions)
		end
	elseif node.hp <= 0 then
		breakNode(player, profile, node)
	end
	if effects.shockwave > 0 then
		shockwave(player, profile, node, damage * effects.shockwave)
	end
end

local function setupNode(instance: Instance, rules: Rules?)
	if nodes[instance] then
		return
	end
	local resourceId = instance:GetAttribute("Resource")
	local resource = if typeof(resourceId) == "string" then Resources[resourceId] else nil
	if not resource or resource.harvestXp <= 0 or not resource.hp then
		warn(`[Harvest] {instance:GetFullName()} : attribut Resource invalide ({resourceId})`)
		return
	end

	-- Pièce de référence : la hitbox (PrimaryPart) d'un Model, ou la pièce elle-même.
	local anchor: BasePart? = if instance:IsA("BasePart")
		then instance
		elseif instance:IsA("Model") then instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if not anchor then
		warn(`[Harvest] {instance:GetFullName()} : aucune pièce de référence`)
		return
	end

	-- Ancien système (maintien d'un ProximityPrompt) : on retire les prompts restés dans la map.
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			descendant:Destroy()
		end
	end

	local hp: number = rules and rules.hp or resource.hp :: number
	local node: Node = {
		instance = instance,
		anchor = anchor,
		radius = math.max(anchor.Size.X, anchor.Size.Z) / 2,
		resource = resource,
		variant = NodeVariants.Normal,
		maxHp = hp,
		hp = hp,
		lastHit = 0,
		alive = false,
		generation = 0,
		rules = rules,
		contributions = {},
	}
	nodes[instance] = node
	instance:SetAttribute("MaxHp", hp)
	spawnNode(node, if rules and rules.variant then NodeVariants[rules.variant] else nil)
end

-- Ajoute un nœud spécial (événement, Profondeurs). Celui qui l'a créé le détruit.
function HarvestService.addSpecialNode(instance: Instance, rules: Rules)
	setupNode(instance, rules)
	CollectionService:AddTag(instance, NODE_TAG)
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

function HarvestService:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	fxRemote = remotes:WaitForChild("HarvestFx") :: RemoteEvent
	local hitRemote = remotes:WaitForChild("HarvestHit") :: RemoteEvent
	hitRemote.OnServerEvent:Connect(hit)
end

function HarvestService:Start()
	CollectionService:GetInstanceAddedSignal(NODE_TAG):Connect(function(instance)
		setupNode(instance)
	end)
	for _, instance in CollectionService:GetTagged(NODE_TAG) do
		setupNode(instance)
	end
	CollectionService:GetInstanceRemovedSignal(NODE_TAG):Connect(function(instance)
		nodes[instance] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		combos[player] = nil
		for _, node in nodes do
			if not node.rules then
				node.contributions[player] = nil
			end
		end
		lastWeakSpot[player] = nil
	end)
end

return HarvestService
