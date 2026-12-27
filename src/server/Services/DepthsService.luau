--!strict
-- Les Profondeurs : expédition en solo sous le vieux puits du village (Config/Depths, règles dans Shared/DepthsRules).
--
-- Une expédition = une lanterne consommée. Chaque étage est une salle construite pour ce joueur seul (DepthsRooms) ;
-- au bout, trois portes (filon, gardien, mystère) et une corde. L'huile baisse sans arrêt, plus vite en bas.
--   Remonter par la corde : tout le butin est gardé.
--   Lanterne éteinte, mort ou déconnexion : la moitié du butin est perdue, jamais ce que le joueur avait avant.
--   Lanterne éteinte avec une fiole d'huile (gagnée ou achetée) : le joueur peut la rallumer sur place, une fois.
-- Le butin attend dans le profil (profile.depths.satchel) et n'entre dans le sac qu'à la fin.
--
-- Le client ne décide rien : il demande à descendre (remote DepthsAction), le serveur suit sa position pour les portes
-- et les coups du gardien. L'état visible est dans des attributs du joueur : DepthsFloor (nil hors expédition),
-- DepthsOil, DepthsMaxOil. Le reste (salle, butin, zones de danger, bilan) passe par le remote DepthsEvent.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Depths = require(Config:WaitForChild("Depths"))
local Economy = require(Config:WaitForChild("Economy"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Resources = require(Config:WaitForChild("Resources"))
local Villagers = require(Config:WaitForChild("Villagers"))
local DepthsLayout = require(Shared:WaitForChild("DepthsLayout"))
local DepthsRules = require(Shared:WaitForChild("DepthsRules"))
local StackId = require(Shared:WaitForChild("StackId"))
local DepthsRooms = require(ServerStorage:WaitForChild("DepthsRooms"))
local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local CraftService = require(script.Parent:WaitForChild("CraftService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))
local HarvestService = require(script.Parent:WaitForChild("HarvestService"))
local HintService = require(script.Parent:WaitForChild("HintService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local TrackingService = require(script.Parent:WaitForChild("TrackingService"))

local ORIGIN = Vector3.new(2000, -300, 0) -- loin de la vallée et de la Mine
local SLOT_GAP = 400 -- entre les salles de deux joueurs
local SIDE_GAP = 300 -- entre la salle quittée et la suivante
local TICK = 0.1
local FADE = 0.45 -- secondes : le client a le temps de passer au noir
local LATENCY = 0.12 -- le serveur voit le joueur un peu en retard : les coups tombent un peu après leur annonce
local ENTRANCE_TAG = "DepthsEntrance"
local WELL_SEARCH = 60
local ANNOUNCE_FLOOR = 5 -- record personnel annoncé dans le chat à partir de cet étage
local RECORD_COLOR = Color3.fromRGB(110, 235, 225)
local FLASK = Depths.Flask.Id

type Run = {
	player: Player,
	profile: DataService.Profile,
	slot: number,
	side: number,
	floor: number,
	oil: number, -- 1 = réservoir d'une lanterne normale
	maxOil: number,
	startedAt: number,
	enteredAt: number, -- arrivée dans la salle
	busy: boolean, -- changement de salle : ni huile ni portes
	sealed: boolean, -- gardien ou éboulement : portes et corde fermées
	doorsShut: boolean, -- portes pas encore gagnées (la corde, elle, reste libre)
	over: boolean,
	room: DepthsRooms.Room?,
	safeUntil: number, -- après un coup
	refills: number, -- fioles d'huile utilisées
	choice: { ends: number, buying: boolean }?, -- lanterne éteinte : tout est en pause, le joueur choisit
	lantern: Model?,
	connections: { RBXScriptConnection },
}

local DepthsService = {}

local runs: { [Player]: Run } = {}
local lastAction: { [Player]: number } = {}
local exits: { Vector3 } = {} -- place du puits, une fois trouvé
local rng = Random.new()
local event: RemoteEvent

local function nextNumber(): number
	return rng:NextNumber()
end

local function send(run: Run, kind: string, data: { [string]: any }?)
	event:FireClient(run.player, kind, data or {})
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- ===== Butin =====

local function valueOf(id: string): number
	local info = CraftService.parseStack(id)
	local resource = info and Resources[info.baseId]
	return if info and resource then resource.value * info.variant.sellMult else 0
end

-- Butin affichable, le plus précieux d'abord
local function lootView(loot: DepthsRules.Loot): { { [string]: any } }
	local list = {}
	for id, qty in loot do
		local info = CraftService.parseStack(id)
		if info then
			table.insert(list, {
				id = id,
				name = CraftService.stackName(id),
				qty = qty,
				icon = CraftService.iconOf(info.baseId),
				color = info.variant.color,
				value = valueOf(id),
			})
		end
	end
	table.sort(list, function(a, b)
		return if a.value ~= b.value then a.value > b.value else a.id < b.id
	end)
	return list
end

local function sendSatchel(run: Run)
	local depths = run.profile.depths
	send(run, "Satchel", { items = lootView(depths.satchel), coins = depths.coins })
end

local function addLoot(run: Run, loot: DepthsRules.Loot, coins: number?)
	local depths = run.profile.depths
	for id, qty in loot do
		depths.satchel[id] = (depths.satchel[id] or 0) + qty
	end
	depths.coins += coins or 0
	sendSatchel(run)
end

-- Verse le butin dans le sac (même au-delà de sa taille) et vide la sacoche
local function settle(profile: DataService.Profile, everything: boolean): (DepthsRules.Loot, DepthsRules.Loot, number)
	local depths = profile.depths
	local found, coins = depths.satchel, depths.coins
	local kept = if everything then found else DepthsRules.keepHalf(found, valueOf)
	if not everything then
		coins = math.ceil(coins * Depths.KeptWhenLost)
	end
	depths.satchel, depths.coins = {}, 0
	local lost: DepthsRules.Loot = {}
	for id, qty in found do
		local missing = qty - (kept[id] or 0)
		if missing > 0 then
			lost[id] = missing
		end
	end
	for id, qty in kept do
		DataService.addStack(profile, id, qty)
	end
	if coins > 0 then
		DataService.addCoins(profile, coins, "Gameplay", "Depths")
	end
	DataService.markDirty(profile)
	return kept, lost, coins
end

local function setOil(run: Run, oil: number)
	run.oil = math.clamp(oil, 0, run.maxOil)
	run.player:SetAttribute("DepthsOil", math.floor(run.oil * 1000 + 0.5) / 1000)
end

-- ===== Lanterne tenue =====

local function holdLantern(run: Run)
	local character = run.player.Character
	local hand = character and (character:FindFirstChild("LeftHand") or character:FindFirstChild("Left Arm"))
	if not hand or not hand:IsA("BasePart") then
		return
	end
	local lantern = DepthsRooms.place("LanterneMineur", 1.25, hand.CFrame, false, character :: Instance)
	if not lantern then
		return
	end
	lantern.Name = "DepthsLantern"
	for _, piece in lantern:GetDescendants() do
		if piece:IsA("BasePart") then
			piece.Anchored = false
			piece.Massless = true
			piece.CastShadow = false
			local weld = Instance.new("Weld")
			weld.Part0 = hand
			weld.Part1 = piece
			-- la lanterne pend sous la main, bras le long du corps
			weld.C0 = CFrame.new(0, -0.25, -0.1) * lantern:GetPivot():ToObjectSpace(piece.CFrame)
			weld.Parent = piece
		elseif piece:IsA("Light") then
			piece:Destroy() -- la lumière suit l'huile : DepthsController
		end
	end
	run.lantern = lantern
end

-- ===== Fin =====

local function exitFrame(): CFrame
	local well = exits[1]
	if not well then
		return CFrame.new(MapLayout.Hub.spawn + Vector3.new(0, 5, 0))
	end
	local toVillage = (MapLayout.Hub.spawn - well) * Vector3.new(1, 0, 1)
	local direction = if toVillage.Magnitude > 1 then toVillage.Unit else Vector3.zAxis
	local spot = well + direction * 11
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(spot + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
	local ground = if hit then hit.Position else spot
	return CFrame.lookAlong(ground + Vector3.new(0, 4, 0), direction)
end

local function clean(run: Run)
	for _, connection in run.connections do
		connection:Disconnect()
	end
	if run.lantern then
		run.lantern:Destroy()
	end
	if run.room then
		DepthsRooms.destroy(run.room)
		run.room = nil
	end
	if runs[run.player] == run then
		runs[run.player] = nil
	end
end

local function finish(run: Run, reason: "Climb" | "Dark")
	if run.over then
		return
	end
	run.over = true
	local player, profile = run.player, run.profile
	if run.choice then
		run.choice = nil
		TrackingService.relightChoice(player, run.floor, "Climb")
	end
	local seconds = os.clock() - run.startedAt
	local kept, lost, coins = settle(profile, reason == "Climb")
	local previous = profile.depths.best
	local record = run.floor > previous
	local recordCoins = DepthsRules.recordCoins(previous, run.floor)
	profile.depths.best = math.max(previous, run.floor)
	profile.depths.runs += 1
	if recordCoins > 0 then
		DataService.addCoins(profile, recordCoins, "Gameplay", "DepthsRecord")
	end
	local flasks = DepthsRules.recordFlasks(previous, run.floor)
	if flasks > 0 then
		DataService.addConsumable(profile, FLASK, flasks)
	end
	DataService.markDirty(profile)
	TrackingService.expedition(player, run.floor, reason, seconds, ProgressionService.getLevel(profile, "Miner"))

	send(run, "Fade", { dark = reason == "Dark" })
	task.wait(if reason == "Dark" then 1.6 else FADE)
	local root = rootOf(player)
	if root then -- mort : la réapparition ramène déjà au village
		local exit = exitFrame()
		pcall(function()
			player:RequestStreamAroundAsync(exit.Position, 3)
		end)
		local character = player.Character
		if character then
			character:PivotTo(exit)
		end
	end
	player:SetAttribute("DepthsFloor", nil)
	player:SetAttribute("DepthsOil", nil)
	player:SetAttribute("DepthsMaxOil", nil)
	clean(run)
	send(run, "End", {
		reason = reason,
		floor = run.floor,
		best = profile.depths.best,
		record = record,
		recordCoins = recordCoins,
		flasks = flasks,
		seconds = seconds,
		kept = lootView(kept),
		lostCount = DepthsRules.count(lost),
		coins = coins,
	})
	if record and run.floor >= ANNOUNCE_FLOOR then
		AnnounceService.chat(`{player.DisplayName} reached floor {run.floor} of the Depths!`, RECORD_COLOR)
	end
	print(`[Profondeurs] {player.Name} : {reason}, étage {run.floor}, {math.floor(seconds)} s`)
end

-- ===== Lanterne éteinte : rallumer ou remonter =====
-- Le choix est en pause : ni coups, ni récolte, ni portes. Une fiole achetée passe toujours par le sac du joueur
-- (ConsumableService) : si l'achat arrive trop tard, elle y reste pour la prochaine descente.

local function flasksOf(run: Run): number
	return DataService.getConsumable(run.profile, FLASK)
end

local function canRelight(run: Run): boolean
	if run.refills >= Depths.Flask.PerRun or not rootOf(run.player) then
		return false
	end
	-- Sans fiole, l'achat n'est proposé que s'il y a quelque chose à sauver
	return flasksOf(run) > 0 or (Monetization.Products.OilFlask.id ~= 0 and next(run.profile.depths.satchel) ~= nil)
end

local function offerRelight(run: Run)
	local flasks = flasksOf(run)
	run.busy = true
	run.choice = { ends = os.clock() + Depths.Flask.ChoiceSeconds, buying = flasks == 0 }
	local satchel = run.profile.depths.satchel
	send(run, "LightsOut", {
		floor = run.floor,
		loot = lootView(satchel),
		count = DepthsRules.count(satchel),
		kept = DepthsRules.count(DepthsRules.keepHalf(satchel, valueOf)),
		flasks = flasks,
	})
end

local function relight(run: Run)
	local choice = run.choice
	if not choice or run.over or flasksOf(run) < 1 then
		return
	end
	DataService.addConsumable(run.profile, FLASK, -1)
	run.refills += 1
	run.choice = nil
	run.busy = false
	run.safeUntil = os.clock() + Depths.Flask.Grace
	setOil(run, Depths.Flask.Oil)
	TrackingService.relightChoice(run.player, run.floor, if choice.buying then "Bought" else "Owned")
	send(run, "Relit")
	print(`[Profondeurs] {run.player.Name} rallume sa lanterne, étage {run.floor}`)
end

local function waitChoice(run: Run)
	while run.choice and not run.over do
		task.wait(TICK)
	end
end

-- ===== Dangers : zones annoncées au sol =====

local function active(run: Run, room: DepthsRooms.Room): boolean
	return not run.over and run.room == room
end

-- Annonce des zones (coordonnées de la salle), puis frappe. look : point que regarde le gardien.
local function threaten(
	run: Run,
	room: DepthsRooms.Room,
	attackId: string,
	shapes: { DepthsRules.Shape },
	delay: number
)
	local origin = room.origin
	local shown = {}
	for i, shape in shapes do
		local copy: any = table.clone(shape :: any)
		copy.x += origin.X
		copy.z += origin.Z
		copy.y = DepthsRooms.ground(room, shape.x, shape.z).Y
		shown[i] = copy
	end
	send(run, "Telegraph", { attack = attackId, shapes = shown, seconds = delay })
	task.delay(delay + LATENCY, function()
		local root = rootOf(run.player)
		local now = os.clock()
		if not active(run, room) or run.busy or not root or now < run.safeUntil then
			return
		end
		local x, z = root.Position.X - origin.X, root.Position.Z - origin.Z
		for _, shape in shapes do
			if DepthsRules.hits(shape, x, z, -Depths.Guardian.Leniency) then
				run.safeUntil = now + Depths.Guardian.HitGrace
				setOil(run, run.oil - Depths.HitCost)
				send(run, "Struck", { x = shape.x + origin.X, z = shape.z + origin.Z })
				return
			end
		end
	end)
end

-- Ce qu'il reste à faire dans la salle, affiché sous l'étage. done : les portes sont ouvertes.
local function sendGoal(run: Run, text: string, done: boolean?)
	send(run, "Goal", { text = text, done = done == true })
end

local function openDoors(run: Run, room: DepthsRooms.Room)
	if run.doorsShut then
		run.doorsShut = false
		DepthsRooms.setOpen(room, true)
		sendGoal(run, "Doors open! Pick one, or take the rope", true)
	end
end

-- Enferme le joueur (combat, éboulement), ou le libère
local function seal(run: Run, room: DepthsRooms.Room, closed: boolean)
	run.sealed = closed
	if closed then
		run.doorsShut = true
		DepthsRooms.setOpen(room, false)
	else
		openDoors(run, room)
	end
	local prompt = room.rope:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = not closed
	end
end

-- ===== Gardien =====

local function guardianLoop(run: Run, room: DepthsRooms.Room, guardian: Model)
	local floor = run.floor
	local centre = room.layout.centre
	local previous: string? = nil
	task.wait(Depths.Guardian.FirstAttack)
	while active(run, room) and guardian:GetAttribute("Alive") do
		waitChoice(run)
		local root = rootOf(run.player)
		if root then
			local attack = DepthsRules.pickAttack(floor, previous, nextNumber)
			previous = attack.id
			local x, z = root.Position.X - room.origin.X, root.Position.Z - room.origin.Z
			local shapes = DepthsRules.attack(attack, centre.x, centre.z, x, z, nextNumber)
			threaten(run, room, attack.id, shapes, DepthsRules.telegraph(floor))
		end
		local ratio = (guardian:GetAttribute("Hp") :: number) / (guardian:GetAttribute("MaxHp") :: number)
		task.wait(DepthsRules.attackInterval(floor, ratio))
	end
end

local function guardianBroken(run: Run, room: DepthsRooms.Room, guardian: Model)
	if not active(run, room) then
		return
	end
	local config = Depths.Guardian
	local floor = run.floor
	local ore = DepthsRules.pickOre(floor, nextNumber)
	local qty = rng:NextInteger(config.OreMin, config.OreMax) + DepthsRules.extraYield(floor)
	local loot: DepthsRules.Loot = { [StackId.make(ore, "Pure")] = 3, [ore] = qty - 3 }
	if nextNumber() < config.ShardChance + config.ShardPerFloor * floor then
		loot.AncientShard = 1
	end
	addLoot(run, loot)
	setOil(run, run.oil + Depths.GuardianOil)
	local xp = ProgressionService.grantXp(run.player, run.profile, "Miner", config.Xp + config.XpPerFloor * floor)
	send(run, "GuardianDown", { guardian = guardian, loot = lootView(loot), xp = xp })
	seal(run, room, false)
end

local function setupGuardian(run: Run, room: DepthsRooms.Room)
	local guardian = DepthsRooms.guardian(room)
	if not guardian then
		openDoors(run, room) -- modèle absent : la salle reste ouverte
		return
	end
	seal(run, room, true)
	sendGoal(run, "Break the guardian!")
	HarvestService.addSpecialNode(guardian, {
		hp = DepthsRules.guardianHp(run.floor),
		owner = run.player,
		frozen = function()
			return run.choice ~= nil
		end,
		weapon = true,
		variant = "Normal",
		onBroken = function()
			guardianBroken(run, room, guardian)
		end,
	})
	guardian:SetAttribute("DisplayName", "Stone Guardian")
	task.spawn(guardianLoop, run, room, guardian)
end

-- ===== Mystère =====

local function newPrompt(parent: Instance, action: string, object: string, hold: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = parent
	return prompt
end

local function chestLoot(run: Run, share: number): (DepthsRules.Loot, number)
	local chest = Depths.Chest
	local ore = DepthsRules.pickOre(run.floor, nextNumber)
	local qty = math.max(2, math.floor((chest.OreBase + chest.OrePerFloor * run.floor) * share + 0.5))
	local pure = math.max(1, qty // 3)
	return { [StackId.make(ore, "Pure")] = pure, [ore] = qty - pure },
		math.floor((chest.Coins + chest.CoinsPerFloor * run.floor) * share + 0.5)
end

local function rockfall(run: Run, room: DepthsRooms.Room, chest: Model)
	seal(run, room, true)
	send(run, "Trap", { chest = chest })
	sendGoal(run, "Survive!")
	local rain = nil
	for _, attack in Depths.Attacks do
		rain = if attack.id == "Rain" then attack else rain
	end
	task.wait(0.8)
	for _ = 1, Depths.Trap.Waves do
		waitChoice(run)
		local root = rootOf(run.player)
		if not active(run, room) then
			return
		end
		if root and rain then
			local x, z = root.Position.X - room.origin.X, root.Position.Z - room.origin.Z
			local shapes = DepthsRules.attack(rain, 0, 0, x, z, nextNumber)
			threaten(run, room, "Rain", shapes, DepthsRules.telegraph(run.floor))
		end
		task.wait(Depths.Trap.Interval)
	end
	task.wait(1)
	if not active(run, room) then
		return
	end
	local loot, coins = chestLoot(run, Depths.Trap.OreShare)
	addLoot(run, loot, coins)
	send(run, "Chest", { chest = chest, loot = lootView(loot), coins = coins, trap = true })
	seal(run, room, false)
end

local function openChest(run: Run, room: DepthsRooms.Room, chest: Model, trapped: boolean)
	chest:SetAttribute("Opened", true)
	if trapped then
		rockfall(run, room, chest)
		return
	end
	local loot, coins = chestLoot(run, 1)
	addLoot(run, loot, coins)
	setOil(run, run.oil + Depths.ChestOil)
	send(run, "Chest", { chest = chest, loot = lootView(loot), coins = coins })
	openDoors(run, room)
end

-- Fresque : l'énigme d'une recette cachée. Déjà connue : parfois un ingrédient révélé, sinon quelques pièces.
local function studyMural(run: Run, mural: Model)
	mural:SetAttribute("Opened", true)
	local riddle, isNew = HintService.rumor(run.profile, nextNumber(), Villagers.RumorPool)
	local revealed = false
	local coins = 0
	if not isNew then
		revealed = nextNumber() < Depths.MuralReveal and HintService.reveal(run.profile)
		if not revealed then
			coins = Depths.MuralCoins
			addLoot(run, {}, coins)
		end
	end
	send(run, "Mural", { riddle = riddle, revealed = revealed, coins = coins })
end

local function setupMystery(run: Run, room: DepthsRooms.Room)
	local wanted = if RunService:IsStudio() then run.player:GetAttribute("DevMystery") :: any else nil -- !depths 4 Mural
	local kind = wanted or DepthsRules.mystery(nextNumber)
	if kind == "Mural" and Recipes.secretCount(run.profile.discovered) >= #Recipes.Hidden then
		kind = "Treasure" -- plus rien à apprendre
	end
	local frame = DepthsRooms.spotFrame(room, room.layout.centre)
	local object: Model?
	if kind == "Mural" then
		object = DepthsRooms.place("Fresque", 3.8, frame, true, room.model)
	else
		object = DepthsRooms.place("CoffreBas", 3, frame, true, room.model)
		local lid = object and DepthsRooms.place("CoffreCouvercle", 3, frame * CFrame.new(0, 2.04, 1.47), true, object)
		if lid then
			lid.Name = "Lid"
		end
	end
	if not object then
		openDoors(run, room)
		return
	end
	sendGoal(run, if kind == "Mural" then "Study the mural to open the doors" else "Open the chest to unlock the doors")
	object.Name = kind
	if kind == "Trap" then
		object.Name = "Treasure" -- le client ne doit pas pouvoir deviner le piège
	end
	DepthsRooms.addHitbox(object)
	local prompt = if kind == "Mural"
		then newPrompt(object.PrimaryPart :: BasePart, "Study", "Ancient Mural", 0.8)
		else newPrompt(object.PrimaryPart :: BasePart, "Open", "Forgotten Chest", 0.6)
	prompt.Triggered:Connect(function(player)
		if player ~= run.player or not active(run, room) or run.busy or object:GetAttribute("Opened") then
			return
		end
		prompt.Enabled = false
		if kind == "Mural" then
			studyMural(run, object)
			openDoors(run, room)
		else
			openChest(run, room, object, kind == "Trap")
		end
	end)
end

-- ===== Salles =====

local function shuffled<T>(list: { T }): { T }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

-- Après une salle Mystère, pas de seconde porte Mystère : un autre filon la remplace. Sinon, enchaîner les coffres
-- rendrait presque toute l'huile dépensée.
local function doorPlans(run: Run, kind: Depths.DoorKind): { DepthsRooms.DoorPlan }
	local nextFloor = run.floor + 1
	local ore = DepthsRules.pickOre(nextFloor, nextNumber)
	local weapon = EquipmentService.equippedItem(run.profile, "Weapon")
	local perSecond = EquipmentService.weaponDamage(run.profile) * 1.3 / Economy.Harvest.SwingInterval -- 1,3 : points faibles
	local seconds = math.max(5, math.floor(DepthsRules.guardianHp(nextFloor) / perSecond / 5 + 0.5) * 5)
	local weaponName = if weapon then Recipes.ById[weapon.id].name else "no weapon"
	local third: DepthsRooms.DoorPlan = { kind = "Mystery", title = "MYSTERY", detail = "Treasure, trap or secret" }
	if kind == "Mystery" then
		local other = ore
		for _ = 1, 8 do
			other = if other == ore then DepthsRules.pickOre(nextFloor, nextNumber) else other
		end
		third = { kind = "Vein", ore = other, title = "VEIN", detail = Resources[other].name }
	end
	return shuffled({
		{ kind = "Vein" :: Depths.DoorKind, ore = ore, title = "VEIN", detail = Resources[ore].name },
		{ kind = "Guardian" :: Depths.DoorKind, title = "GUARDIAN", detail = `~{seconds}s with {weaponName}` },
		third,
	} :: { DepthsRooms.DoorPlan })
end

local function goalText(left: number): string
	return `Mine {left} more to open the doors`
end

local function placeNodes(run: Run, room: DepthsRooms.Room, kind: Depths.DoorKind, ore: string): number
	local spots = room.layout.nodes
	local left = 0 -- nœuds à casser avant l'ouverture des portes
	local effects = EquipmentService.effects(run.profile)
	for i, resourceId in DepthsRules.nodeOres(run.floor, ore, #spots, nextNumber) do
		local node = DepthsRooms.node(room, resourceId, spots[i])
		if node then
			left += 1
			HarvestService.addSpecialNode(node, {
				owner = run.player,
				frozen = function()
					return run.choice ~= nil
				end,
				variant = DepthsRules.variant(
					run.floor,
					effects.pureNodeChanceMult,
					effects.ancientNodeChanceMult,
					nextNumber
				),
				extraYield = DepthsRules.extraYield(run.floor),
				store = function(id, qty)
					if not run.over then
						addLoot(run, { [id] = qty })
					end
				end,
				onHarvested = function()
					left -= 1
					if kind ~= "Vein" or not active(run, room) or not run.doorsShut then
						return
					elseif left <= 0 then
						openDoors(run, room)
					else
						sendGoal(run, goalText(left))
					end
				end,
			})
		end
	end
	left = math.min(left, Depths.GateNodes)
	return left
end

-- Construit la salle de l'étage run.floor et y amène le joueur (écran déjà noir)
local function enterRoom(run: Run, kind: Depths.DoorKind, ore: string)
	local player = run.player
	local floor = run.floor
	local previous = run.room
	run.side = 1 - run.side
	local origin = ORIGIN + Vector3.new(run.slot * SLOT_GAP, 0, run.side * SIDE_GAP)
	local layout = DepthsLayout.generate(kind, DepthsRules.nodeCount(floor, kind, nextNumber), nextNumber)
	local room = DepthsRooms.build(player, origin, layout, DepthsRules.theme(floor).id, doorPlans(run, kind))
	run.room = room
	run.sealed = false
	run.doorsShut = true
	DepthsRooms.setOpen(room, false)
	local prompt = newPrompt(room.rope, "Climb up", "Rope to the village", 0.7)
	prompt.Triggered:Connect(function(who)
		if who == player and active(run, room) and not run.busy and not run.sealed then
			finish(run, "Climb")
		end
	end)
	local toBreak = placeNodes(run, room, kind, ore)
	room.model.Parent = workspace

	pcall(function()
		player:RequestStreamAroundAsync(room.spawn.Position, 4)
	end)
	local character = player.Character
	local ready = not run.over and rootOf(player) ~= nil and character ~= nil
	if ready then
		(character :: Model):PivotTo(room.spawn)
	end
	if previous then
		DepthsRooms.destroy(previous)
	end
	if not ready then
		return -- mort ou parti pendant la descente : finish nettoie la salle
	end
	player:SetAttribute("DepthsFloor", floor)
	run.enteredAt = os.clock()
	run.busy = false
	send(run, "Floor", { floor = floor, kind = kind, ore = Resources[ore].name, room = room.model })
	sendSatchel(run)
	if kind == "Guardian" then
		setupGuardian(run, room)
	elseif kind == "Mystery" then
		setupMystery(run, room)
	elseif toBreak > 0 then
		sendGoal(run, goalText(toBreak))
	else
		openDoors(run, room)
	end
end

local function goDown(run: Run, door: DepthsRooms.Door)
	run.busy = true
	send(run, "Fade")
	task.wait(FADE)
	if run.over then
		return
	end
	run.floor += 1
	local ore = door.ore or DepthsRules.pickOre(run.floor, nextNumber)
	local ok, err = pcall(enterRoom, run, door.kind, ore)
	if not ok then
		-- Une salle qui ne se construit pas ne doit rien coûter au joueur
		warn(`[Profondeurs] Salle impossible (étage {run.floor}) : {err}`)
		finish(run, "Climb")
	end
end

-- Porte franchie : le joueur est sous l'arche. Dès le seuil, sans dépendre de la roche du couloir
local function crossedDoor(run: Run, position: Vector3): DepthsRooms.Door?
	local room = run.room
	if not room or run.doorsShut or os.clock() - run.enteredAt < Depths.MinRoomSeconds then
		return nil
	end
	for _, door in room.doors do
		local offset = door.frame:PointToObjectSpace(position)
		if math.abs(offset.X) < 4 and offset.Z > 0 and offset.Z < DepthsLayout.TunnelLength + 4 then
			return door
		end
	end
	return nil
end

local function step(run: Run, dt: number)
	if run.over then
		return
	end
	local choice = run.choice
	if choice then
		if choice.buying and flasksOf(run) > 0 then
			relight(run) -- la fiole achetée vient d'arriver
		elseif os.clock() > choice.ends then
			task.spawn(finish, run, "Dark")
		end
		return
	end
	if run.busy then
		return
	end
	if os.clock() - run.enteredAt > Depths.MinRoomSeconds then
		setOil(run, run.oil - DepthsRules.burnPerSecond(run.floor) * dt)
	end
	if run.oil <= 0 then
		if canRelight(run) then
			offerRelight(run)
		else
			task.spawn(finish, run, "Dark")
		end
		return
	end
	local root = rootOf(run.player)
	local room = run.room
	if not root or not room then
		return
	end
	if root.Position.Y < room.origin.Y - 14 and run.player.Character then
		run.player.Character:PivotTo(room.spawn) -- passé sous le sol
		return
	end
	local door = crossedDoor(run, root.Position)
	if door then
		task.spawn(goDown, run, door)
	end
end

-- ===== Départ =====

local function freeSlot(): number
	local used: { [number]: boolean } = {}
	for _, run in runs do
		used[run.slot] = true
	end
	local slot = 0
	while used[slot] do
		slot += 1
	end
	return slot
end

-- Lance une expédition. kind : première salle imposée (outils de développement)
function DepthsService.start(player: Player, oil: number, floor: number, kind: Depths.DoorKind?): boolean
	local profile = DataService.get(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if runs[player] or not profile or not humanoid or not rootOf(player) then
		return false
	end
	settle(profile, false) -- reste d'une expédition interrompue
	local run: Run = {
		player = player,
		profile = profile,
		slot = freeSlot(),
		side = 1,
		floor = floor,
		oil = oil,
		maxOil = oil,
		startedAt = os.clock(),
		enteredAt = os.clock(),
		busy = true,
		sealed = false,
		doorsShut = true,
		over = false,
		room = nil,
		safeUntil = 0,
		refills = 0,
		choice = nil,
		lantern = nil,
		connections = {},
	}
	runs[player] = run
	table.insert(
		run.connections,
		humanoid.Died:Connect(function()
			finish(run, "Dark")
		end)
	)
	player:SetAttribute("DepthsMaxOil", oil)
	setOil(run, oil)
	send(run, "Fade")
	task.spawn(function()
		task.wait(FADE)
		if run.over then
			return
		end
		holdLantern(run)
		local ok, err = pcall(enterRoom, run, kind or "Vein", DepthsRules.pickOre(floor, nextNumber))
		if not ok then
			warn(`[Profondeurs] Salle impossible (étage {floor}) : {err}`)
			finish(run, "Climb")
		end
	end)
	return true
end

function DepthsService.isDown(player: Player): boolean
	return runs[player] ~= nil
end

local function nearWell(player: Player): boolean
	local root = rootOf(player)
	local well = exits[1]
	return root ~= nil and well ~= nil and (root.Position - well).Magnitude <= Depths.EnterDistance + 6
end

type ActionResult = { ok: boolean, message: string? }

local function enter(player: Player, stackId: unknown): ActionResult
	local now = os.clock()
	if now - (lastAction[player] or 0) < 1 then
		return { ok = false }
	end
	lastAction[player] = now
	local profile = DataService.get(player)
	if not profile or runs[player] or typeof(stackId) ~= "string" then
		return { ok = false }
	end
	if ProgressionService.getLevel(profile, "Miner") < Depths.RequiredMinerLevel then
		return { ok = false, message = `You need Miner level {Depths.RequiredMinerLevel} to go down` }
	end
	if not nearWell(player) then
		return { ok = false, message = "Come closer to the old well" }
	end
	local info = CraftService.parseStack(stackId)
	if not info or info.baseId ~= Depths.LanternId then
		return { ok = false }
	end
	if not DataService.removeStacks(profile, { [stackId] = 1 }) then
		return { ok = false, message = "You need a lantern to go down" }
	end
	if not DepthsService.start(player, Depths.LanternOil[info.variant.id], 1) then
		DataService.addStack(profile, stackId, 1)
		return { ok = false }
	end
	return { ok = true }
end

-- Vide l'huile (outil de développement)
function DepthsService.setOil(player: Player, oil: number)
	local run = runs[player]
	if run then
		setOil(run, oil)
	end
end

-- ===== Entrée : le vieux puits =====

local function findWell(): Vector3?
	local map = workspace:FindFirstChild("Map")
	local best, closest = nil, WELL_SEARCH
	for _, model in if map then map:GetDescendants() else {} do
		if model:IsA("Model") and model.Name == "Puits" then
			local position = model:GetPivot().Position
			local gap = ((position - Depths.Well) * Vector3.new(1, 0, 1)).Magnitude
			if gap < closest then
				best, closest = position, gap
			end
		end
	end
	return best
end

local function setupEntrance()
	local well = findWell()
	if not well then
		warn("[Profondeurs] Puits du village introuvable : entrée posée à sa place habituelle")
	end
	local position = well or Depths.Well
	exits[1] = position
	local entrance = Instance.new("Part")
	entrance.Name = "DepthsEntrance"
	entrance.Size = Vector3.new(1, 1, 1)
	entrance.Position = position + Vector3.new(0, 3.5, 0)
	entrance.Anchored = true
	entrance.CanCollide = false
	entrance.CanQuery = false
	entrance.CanTouch = false
	entrance.Transparency = 1
	local prompt = newPrompt(entrance, "Look down", "The Depths", 0)
	prompt.Name = "DepthsPrompt" -- le client ouvre la fenêtre
	prompt.MaxActivationDistance = Depths.EnterDistance
	CollectionService:AddTag(entrance, ENTRANCE_TAG)
	entrance.Parent = workspace
end

-- Cadeau de Bram : la première lanterne, dès que le joueur a le niveau
local function checkGift(player: Player, profile: DataService.Profile)
	local depths = profile.depths
	if depths.gift or ProgressionService.getLevel(profile, "Miner") < Depths.RequiredMinerLevel then
		return
	end
	depths.gift = true
	DataService.addStack(profile, Depths.LanternId, 1)
	DataService.addConsumable(profile, FLASK, 1)
	AnnounceService.popup(player, "Say", {
		speaker = "Bram",
		lines = {
			"You're strong enough now. See the old well, next to the forge? It goes down... way down.",
			"Take this lantern. When its oil runs out, you drop half of what you found. So climb back in time!",
			"And here's an oil flask, just in case. It relights your lantern once.",
		},
		modal = false,
	})
end

local function onProfile(player: Player)
	local profile = DataService.get(player)
	if not profile or runs[player] then
		return
	end
	if next(profile.depths.satchel) or profile.depths.coins > 0 then
		settle(profile, false)
		AnnounceService.tell(player, "Your lantern went out in the Depths. You kept half of your loot.", RECORD_COLOR)
	end
	checkGift(player, profile)
end

function DepthsService:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	event = remotes:WaitForChild("DepthsEvent") :: RemoteEvent
	local action = remotes:WaitForChild("DepthsAction") :: RemoteFunction
	action.OnServerInvoke = function(player: Player, stackId: unknown)
		return enter(player, stackId)
	end
	local relightRemote = remotes:WaitForChild("DepthsRelight") :: RemoteFunction
	relightRemote.OnServerInvoke = function(player: Player, useFlask: unknown): boolean
		local run = runs[player]
		if not run or not run.choice or run.over then
			return false
		end
		if useFlask == true then
			relight(run) -- vérifie qu'il en a une
			return run.choice == nil
		end
		task.spawn(finish, run, "Dark")
		return true
	end
	DataService.onDirty(function(player)
		task.defer(onProfile, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		local run = runs[player]
		if run then
			run.over = true -- le butin reste dans le profil : la moitié sera rendue au retour
			clean(run)
		end
	end)
end

function DepthsService:Start()
	setupEntrance()
	for _, player in Players:GetPlayers() do
		task.defer(onProfile, player)
	end
	while true do
		local dt = task.wait(TICK)
		for _, run in runs do
			step(run, dt)
		end
	end
end

return DepthsService
