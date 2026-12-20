--!strict
-- Animations de frappe procédurales (côté client) : une par type d'outil.
--
-- Plutôt qu'un asset d'animation, on décale les articulations du personnage par-dessus l'animation en cours
-- (pose « outil en main » du script Animate) : joint.Transform = décalage * joint.Transform, à chaque
-- PreSimulation (méthode recommandée par Roblox, marche avec les Motor6D comme avec les AnimationConstraint).
-- Avantages : timing exact, calé sur la cadence des coups, réglable dans ce fichier.
--
-- Un coup = 4 phases : élan (rest → windup), frappe rapide (windup → strike), arrêt sur image à l'impact
-- (« hit-stop »), retour (strike → rest). `impactTime` donne l'instant de l'impact : HarvestController
-- envoie le coup au serveur et joue les effets à ce moment-là.
-- Les décalages ne sont pas répliqués : chaque client joue aussi le coup des autres joueurs quand le serveur
-- annonce un impact (HarvestFx « Hit »).

local RunService = game:GetService("RunService")

export type Style = "Pickaxe" | "Axe" | "Weapon" | "Hands"

type Pose = { [string]: CFrame } -- nom d'articulation → décalage

type StyleDef = {
	windup: number, -- fin de l'élan (s)
	impact: number, -- instant de l'impact (s)
	hold: number, -- fin de l'arrêt sur image (s)
	duration: number, -- fin du retour (s)
	windupPose: Pose,
	strikePose: Pose,
}

local IDENTITY = CFrame.new()
local rad = math.rad
local function A(x: number, y: number, z: number): CFrame
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

-- Repères des articulations R15 : épaule, +X lève le bras vers l'avant, +Y le ramène vers la gauche ;
-- taille (Waist), +X penche en arrière, +Y tourne le buste vers la gauche.
local STYLES: { [string]: StyleDef } = {
	-- Pioche : coup vertical par-dessus la tête, à deux mains, buste qui plonge
	Pickaxe = {
		windup = 0.15,
		impact = 0.23,
		hold = 0.29,
		duration = 0.45,
		windupPose = {
			RightShoulder = A(65, 0, 10),
			RightElbow = A(25, 0, 0),
			LeftShoulder = A(110, 0, -25),
			LeftElbow = A(30, 0, 0),
			Waist = A(14, 0, 0),
			Neck = A(10, 0, 0),
		},
		strikePose = {
			RightShoulder = A(-75, 0, 5),
			RightElbow = A(0, 0, 0),
			LeftShoulder = A(35, 0, -20),
			LeftElbow = A(10, 0, 0),
			Waist = A(-26, 0, 0),
			Neck = A(-12, 0, 0),
		},
	},
	-- Hache : grand coup latéral, de la droite vers la gauche, en tournant le buste
	Axe = {
		windup = 0.16,
		impact = 0.24,
		hold = 0.30,
		duration = 0.46,
		-- Le poignet tourne la hache à plat (rotation autour de l'avant-bras), l'épaule balaie de droite à gauche
		windupPose = {
			RightShoulder = A(30, -60, 0),
			RightWrist = A(0, -85, 0),
			LeftShoulder = A(40, -50, 0),
			Waist = A(2, -35, 0),
			Neck = A(0, 15, 0),
		},
		strikePose = {
			RightShoulder = A(0, 40, 0),
			RightWrist = A(0, -85, 0),
			LeftShoulder = A(20, 30, 0),
			Waist = A(-6, 30, 0),
			Neck = A(0, -15, 0),
		},
	},
	-- Arme : taillade en diagonale (coup dans le vide ou, plus tard, sur un monstre)
	Weapon = {
		windup = 0.13,
		impact = 0.2,
		hold = 0.24,
		duration = 0.4,
		windupPose = {
			RightShoulder = A(95, -35, 25),
			RightElbow = A(30, 0, 0),
			Waist = A(6, -25, 0),
		},
		strikePose = {
			RightShoulder = A(-45, 45, -15),
			RightElbow = A(0, 0, 0),
			Waist = A(-10, 25, 0),
		},
	},
	-- Mains nues : coup de poing
	Hands = {
		windup = 0.12,
		impact = 0.18,
		hold = 0.22,
		duration = 0.36,
		windupPose = {
			RightShoulder = A(-25, -10, 0),
			RightElbow = A(80, 0, 0),
			Waist = A(0, -25, 0),
		},
		strikePose = {
			RightShoulder = A(20, 15, 0),
			RightElbow = A(0, 0, 0),
			Waist = A(-6, 20, 0),
		},
	},
}

type Active = { style: StyleDef, start: number }

local SwingAnimator = {}
SwingAnimator.Styles = STYLES -- exposé pour régler les poses en jeu (freeze)

local active: { [Model]: Active } = {}
local jointCache: { [Model]: { [string]: Instance } } = setmetatable({}, { __mode = "k" }) :: any

local function easeOut(t: number): number
	return 1 - (1 - t) * (1 - t)
end

local function easeIn(t: number): number
	return t * t * t
end

local function easeInOut(t: number): number
	return if t < 0.5 then 2 * t * t else 1 - (-2 * t + 2) ^ 2 / 2
end

-- Articulations du personnage, par nom (Motor6D ou AnimationConstraint selon la version des avatars)
local function jointsOf(character: Model): { [string]: Instance }
	local cached = jointCache[character]
	if cached then
		return cached
	end
	local joints = {}
	for _, name in { "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "Waist", "Neck" } do
		local joint = character:FindFirstChild(name, true)
		if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			joints[name] = joint
		end
	end
	jointCache[character] = joints
	return joints
end

-- Pose du coup au temps t : (pose de départ, pose d'arrivée, avancement 0..1)
local function sample(style: StyleDef, t: number, joint: string): CFrame
	local windup = style.windupPose[joint] or IDENTITY
	local strike = style.strikePose[joint] or IDENTITY
	if t < style.windup then
		return IDENTITY:Lerp(windup, easeOut(t / style.windup))
	elseif t < style.impact then
		return windup:Lerp(strike, easeIn((t - style.windup) / (style.impact - style.windup)))
	elseif t < style.hold then
		return strike
	end
	return strike:Lerp(IDENTITY, easeInOut(math.min(1, (t - style.hold) / (style.duration - style.hold))))
end

-- Instant de l'impact (s) pour ce style
function SwingAnimator.impactTime(styleName: string): number
	local style = STYLES[styleName] or STYLES.Hands
	return style.impact
end

-- Joue un coup. `fromTime` permet de commencer en cours de route (coups des autres joueurs, annoncés à l'impact).
function SwingAnimator.play(character: Model, styleName: string, fromTime: number?)
	local style = STYLES[styleName] or STYLES.Hands
	active[character] = { style = style, start = os.clock() - (fromTime or 0) }
end

-- Pose figée (réglage des angles dans Studio) : t en secondes depuis le début du coup.
function SwingAnimator.freeze(character: Model, styleName: string, t: number)
	local style = STYLES[styleName] or STYLES.Hands
	active[character] = { style = style, start = math.huge, frozen = t } :: any
end

-- Ce qu'on a écrit dans chaque articulation à l'image précédente. Si l'Animator ne l'a pas réécrite entre-temps
-- (aucune piste ne l'anime), on retire d'abord notre ancien décalage : sinon il s'accumulerait.
local written: { [Instance]: { offset: CFrame, result: CFrame } } = setmetatable({}, { __mode = "k" }) :: any

local function baseTransform(joint: any): CFrame
	local last = written[joint]
	if last and joint.Transform == last.result then
		return last.offset:Inverse() * joint.Transform
	end
	return joint.Transform
end

local function apply(joint: any, offset: CFrame)
	local result = offset * baseTransform(joint)
	joint.Transform = result
	written[joint] = { offset = offset, result = result }
end

local function release(character: Model)
	for _, joint in jointsOf(character) do
		local j = joint :: any
		if written[j] then
			j.Transform = baseTransform(j)
			written[j] = nil
		end
	end
end

function SwingAnimator.stop(character: Model)
	active[character] = nil
	release(character)
end

RunService.PreSimulation:Connect(function()
	local now = os.clock()
	for character, swing in active do
		if not character.Parent then
			active[character] = nil
			continue
		end
		local t = (swing :: any).frozen or (now - swing.start)
		if t > swing.style.duration then
			active[character] = nil
			release(character)
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if animator and animator.EvaluationThrottled then
			continue -- personnage lointain : animations mises en pause par le moteur
		end
		for name, joint in jointsOf(character) do
			apply(joint, sample(swing.style, t, name))
		end
	end
end)

return SwingAnimator
