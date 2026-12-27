--!strict
-- Règles des Profondeurs : fonctions pures (RNG injecté), testées dans tests/Depths.spec.
-- Le serveur s'en sert pour décider, le client pour afficher (huile restante, zones dangereuses).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Config")
local Depths = require(Config:WaitForChild("Depths"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))

export type Rng = () -> number -- renvoie un nombre dans [0, 1)
export type Loot = { [string]: number } -- id de pile -> quantité

-- Zone frappée, en coordonnées de la salle
export type Shape = {
	kind: "Circle" | "Ring" | "Strip",
	x: number,
	z: number,
	r: number, -- rayon, ou longueur d'une bande
	inner: number?, -- anneau : le centre est à l'abri ; bande : demi-largeur
	angle: number?, -- bande : direction en radians (0 = vers -Z)
}

local DepthsRules = {}

-- Dernière ligne d'un tableau trié par `fromFloor` qui s'applique à l'étage
local function rowFor<T>(rows: { T & { fromFloor: number } }, floor: number): T?
	local best: T? = nil
	for _, row in rows do
		if row.fromFloor <= floor then
			best = row
		end
	end
	return best
end

local function weighted<T>(list: { T & { weight: number } }, rng: Rng): T
	local total = 0
	for _, entry in list do
		total += entry.weight
	end
	local r = rng() * total
	for _, entry in list do
		r -= entry.weight
		if r < 0 then
			return entry
		end
	end
	return list[#list]
end

-- ===== Huile =====

-- Part du réservoir brûlée par seconde
function DepthsRules.burnPerSecond(floor: number): number
	return (1 + Depths.BurnPerFloor * (floor - 1)) / Depths.OilSeconds
end

function DepthsRules.secondsLeft(oil: number, floor: number): number
	return math.max(0, oil) / DepthsRules.burnPerSecond(floor)
end

-- ===== Étages =====

function DepthsRules.theme(floor: number): Depths.Theme
	return rowFor(Depths.Themes :: any, floor) :: any
end

function DepthsRules.pickOre(floor: number, rng: Rng): string
	local row = rowFor(Depths.Ores :: any, floor) :: any
	return (weighted(row.list, rng) :: any).id
end

function DepthsRules.extraYield(floor: number): number
	local row = rowFor(Depths.ExtraYield :: any, floor) :: any
	return if row then row.extra else 0
end

-- Minerais d'une salle : surtout celui de la porte, le reste au hasard de l'étage
function DepthsRules.nodeOres(floor: number, main: string, count: number, rng: Rng): { string }
	local ores = {}
	local wanted = math.ceil(count * Depths.MainOreShare)
	for i = 1, count do
		if i <= wanted then
			ores[i] = main
		else
			local other = DepthsRules.pickOre(floor, rng)
			ores[i] = if other == main and floor < 3 then Depths.FillerOre else other
		end
	end
	return ores
end

function DepthsRules.nodeCount(floor: number, kind: Depths.DoorKind, rng: Rng): number
	if kind == "Guardian" then
		return 0
	elseif kind == "Mystery" then
		return Depths.Nodes.Mystery
	elseif floor == 1 then
		return Depths.Nodes.First
	end
	local span = Depths.Nodes.VeinMax - Depths.Nodes.VeinMin + 1
	return Depths.Nodes.VeinMin + math.min(span - 1, math.floor(rng() * span))
end

-- Variante d'un nœud : plus on descend, plus les nœuds Purs et Anciens sont fréquents.
-- pureLuck et ancientLuck : effets de l'équipement du joueur (1 = aucun).
function DepthsRules.variant(floor: number, pureLuck: number, ancientLuck: number, rng: Rng): string
	local ancient = NodeVariants.Ancient.chance * (1 + Depths.AncientPerFloor * floor) * ancientLuck
	local pure = NodeVariants.Pure.chance * (1 + Depths.PurePerFloor * floor) * pureLuck
	local r = rng()
	return if r < ancient then "Ancient" elseif r < ancient + pure then "Pure" else "Normal"
end

-- ===== Gardien et mystère =====

function DepthsRules.guardianHp(floor: number): number
	return Depths.Guardian.BaseHp + Depths.Guardian.HpPerFloor * floor
end

function DepthsRules.telegraph(floor: number): number
	local config = Depths.Guardian
	return math.max(config.TelegraphMin, config.Telegraph + config.TelegraphPerFloor * (floor - 1))
end

function DepthsRules.attackInterval(floor: number, hpRatio: number): number
	local config = Depths.Guardian
	local interval = math.max(config.IntervalMin, config.Interval + config.IntervalPerFloor * (floor - 1))
	return if hpRatio <= config.EnragedAt then interval / config.EnragedSpeed else interval
end

-- Attaque suivante : au hasard parmi celles de l'étage, jamais deux fois la même
function DepthsRules.pickAttack(floor: number, previous: string?, rng: Rng): Depths.Attack
	local pool = {}
	for _, attack in Depths.Attacks do
		if attack.fromFloor <= floor and attack.id ~= previous then
			table.insert(pool, attack)
		end
	end
	return pool[math.min(#pool, 1 + math.floor(rng() * #pool))]
end

-- Zones frappées par une attaque : (gx, gz) le gardien, (px, pz) le joueur visé
function DepthsRules.attack(attack: Depths.Attack, gx: number, gz: number, px: number, pz: number, rng: Rng): { Shape }
	if attack.id == "Slam" then
		return { { kind = "Circle", x = px, z = pz, r = attack.r } }
	elseif attack.id == "Stomp" then
		return { { kind = "Circle", x = gx, z = gz, r = attack.r } }
	elseif attack.id == "Wave" then
		return { { kind = "Ring", x = gx, z = gz, r = attack.r, inner = attack.inner } }
	end
	local shapes: { Shape } = {}
	local count, spread = attack.count or 1, attack.spread or 0
	if attack.id == "Cracks" then
		local aim = math.atan2(gx - px, gz - pz) -- angle 0 = vers -Z
		for i = 1, count do
			local angle = aim + (i - (count + 1) / 2) * spread
			table.insert(shapes, { kind = "Strip", x = gx, z = gz, r = attack.r, inner = attack.inner, angle = angle })
		end
		return shapes
	end
	for i = 1, count do -- Rain : le premier rocher vise le joueur
		local angle = rng() * math.pi * 2
		local far = if i == 1 then 0 else spread * (0.45 + 0.55 * rng())
		table.insert(shapes, {
			kind = "Circle",
			x = px + math.cos(angle) * far,
			z = pz + math.sin(angle) * far,
			r = attack.r,
		})
	end
	return shapes
end

function DepthsRules.mystery(rng: Rng): string
	return (weighted(Depths.Mystery :: any, rng) :: any).id
end

-- Le point (x, z) est-il dans la zone ? `margin` > 0 l'élargit, < 0 la réduit.
function DepthsRules.hits(shape: Shape, x: number, z: number, margin: number): boolean
	local dx, dz = x - shape.x, z - shape.z
	if shape.kind == "Strip" then
		local angle = shape.angle or 0
		local forwardX, forwardZ = -math.sin(angle), -math.cos(angle)
		local along = dx * forwardX + dz * forwardZ
		local across = math.abs(dx * forwardZ - dz * forwardX)
		return along >= -margin and along <= shape.r + margin and across <= (shape.inner or 0) + margin
	end
	local distance = math.sqrt(dx * dx + dz * dz)
	if shape.kind == "Ring" and distance < (shape.inner or 0) - margin then
		return false
	end
	return distance <= shape.r + margin
end

-- ===== Fin d'expédition =====

-- Butin gardé quand la lanterne s'éteint : la moitié du total, arrondie en faveur du joueur. Les piles impaires
-- gardent leur unité restante une fois sur deux, en commençant par la plus précieuse.
function DepthsRules.keepHalf(loot: Loot, valueOf: (id: string) -> number): Loot
	local kept: Loot = {}
	local odd: { string } = {}
	for id, qty in loot do
		local half = math.floor(qty * Depths.KeptWhenLost)
		if half > 0 then
			kept[id] = half
		end
		if qty % 2 == 1 then
			table.insert(odd, id)
		end
	end
	table.sort(odd, function(a, b)
		local va, vb = valueOf(a), valueOf(b)
		return if va ~= vb then va > vb else a < b
	end)
	for i, id in odd do
		if i % 2 == 1 then
			kept[id] = (kept[id] or 0) + 1
		end
	end
	return kept
end

-- Pièces données pour les étages atteints pour la première fois
function DepthsRules.recordCoins(previousBest: number, reached: number): number
	local coins = 0
	for floor = previousBest + 1, reached do
		coins += Depths.RecordCoins * floor
	end
	return coins
end

-- Fioles d'huile offertes pour un nouveau record (étages 5, 10, 15...)
function DepthsRules.recordFlasks(previousBest: number, reached: number): number
	local every = Depths.Flask.GiftEvery
	return math.max(0, reached // every - previousBest // every)
end

function DepthsRules.count(loot: Loot): number
	local total = 0
	for _, qty in loot do
		total += qty
	end
	return total
end

return DepthsRules
