--!strict
-- Animations de frappe procédurales (côté client), corps entier : trois gestes par type d'outil, qui
-- s'enchaînent pendant un combo ; le troisième est un coup lourd (Shared/Combo).
--
-- Plutôt qu'un asset d'animation, on décale les articulations du personnage par-dessus l'animation en cours
-- (pose « outil en main » du script Animate) : joint.Transform = décalage * joint.Transform, à chaque
-- PreSimulation (méthode recommandée par Roblox, marche avec les Motor6D comme avec les AnimationConstraint).
-- Avantages : timing exact, calé sur la cadence des coups, réglable dans ce fichier.
--
-- Un coup = 5 phases : élan (pose en cours → windup), frappe rapide (→ strike), arrêt sur image à l'impact
-- (« hit-stop »), rebond de l'outil, retour au repos. L'élan part de la pose en cours : les gestes d'un combo se
-- fondent l'un dans l'autre. `impactTime` donne l'instant de l'impact : HarvestController envoie le coup au
-- serveur et joue les effets à ce moment-là. Les jambes ne bougent que si le personnage est à l'arrêt (sinon la
-- marche garde la main).
-- Les décalages ne sont pas répliqués : chaque client joue aussi le coup des autres joueurs quand le serveur
-- annonce un impact (HarvestFx « Hit »).

local RunService = game:GetService("RunService")

export type Style = "Pickaxe" | "Axe" | "Weapon" | "Hands"

type Pose = { [string]: CFrame } -- nom d'articulation → décalage

type Gesture = {
	windup: number, -- fin de l'élan (s)
	impact: number, -- instant de l'impact (s)
	hold: number, -- fin de l'arrêt sur image (s)
	duration: number, -- fin du retour (s)
	windupPose: Pose,
	strikePose: Pose,
}

local IDENTITY = CFrame.new()
local REBOUND = 0.2 -- part de l'élan que l'outil reprend en rebondissant
local rad = math.rad
local function A(x: number, y: number, z: number): CFrame
	return CFrame.Angles(rad(x), rad(y), rad(z))
end
-- Bassin : déplacement (studs) et rotation de tout le corps
local function R(y: number, z: number, pitch: number?, yaw: number?): CFrame
	return CFrame.new(0, y, z) * A(pitch or 0, yaw or 0, 0)
end

local LEGS: { [string]: boolean } = {
	Root = true,
	LeftHip = true,
	LeftKnee = true,
	LeftAnkle = true,
	RightHip = true,
	RightKnee = true,
	RightAnkle = true,
}

-- Pose + jambes : copie des articulations de `legs` dans `pose`
local function with(legs: Pose, pose: Pose): Pose
	local result = table.clone(legs)
	for name, offset in pose do
		result[name] = offset
	end
	return result
end

-- Appuis au sol, réutilisés par les gestes. +X lève la cuisse vers l'avant, −X plie le genou.
local READY_L: Pose = {
	Root = R(-0.05, 0.2),
	LeftHip = A(16, 0, 0),
	LeftKnee = A(-18, 0, 0),
	RightHip = A(-14, 0, 0),
	RightKnee = A(-14, 0, 0),
}
local LUNGE_L: Pose = { -- fente, pied gauche devant
	Root = R(-0.3, -0.45),
	LeftHip = A(46, 0, 0),
	LeftKnee = A(-48, 0, 0),
	LeftAnkle = A(6, 0, 0),
	RightHip = A(-24, 0, 0),
	RightKnee = A(-18, 0, 0),
	RightAnkle = A(20, 0, 0),
}
local READY_R: Pose = {
	Root = R(-0.05, 0.2),
	RightHip = A(16, 0, 0),
	RightKnee = A(-18, 0, 0),
	LeftHip = A(-14, 0, 0),
	LeftKnee = A(-14, 0, 0),
}
local LUNGE_R: Pose = { -- fente, pied droit devant
	Root = R(-0.3, -0.45),
	RightHip = A(46, 0, 0),
	RightKnee = A(-48, 0, 0),
	RightAnkle = A(6, 0, 0),
	LeftHip = A(-24, 0, 0),
	LeftKnee = A(-18, 0, 0),
	LeftAnkle = A(20, 0, 0),
}
local LEAP: Pose = { -- petit saut, genoux repliés (élan du coup lourd)
	Root = R(1.1, 0.25),
	LeftHip = A(38, 0, 0),
	LeftKnee = A(-62, 0, 0),
	RightHip = A(4, 0, 0),
	RightKnee = A(-58, 0, 0),
	LeftAnkle = A(-15, 0, 0),
	RightAnkle = A(-25, 0, 0),
}
local SLAM: Pose = { -- réception très basse
	Root = R(-0.62, -0.5),
	LeftHip = A(72, 0, 0),
	LeftKnee = A(-84, 0, 0),
	LeftAnkle = A(14, 0, 0),
	RightHip = A(-8, 0, 0),
	RightKnee = A(-62, 0, 0),
	RightAnkle = A(34, 0, 0),
}

local QUICK = { windup = 0.15, impact = 0.23, hold = 0.29, duration = 0.5 }
local HEAVY = { windup = 0.26, impact = 0.35, hold = 0.44, duration = 0.72 }

local function gesture(timing: typeof(QUICK), windupPose: Pose, strikePose: Pose): Gesture
	return {
		windup = timing.windup,
		impact = timing.impact,
		hold = timing.hold,
		duration = timing.duration,
		windupPose = windupPose,
		strikePose = strikePose,
	}
end

-- Repères des articulations R15 : épaule, +X lève le bras vers l'avant, +Y le ramène vers la gauche ;
-- taille (Waist), +X penche en arrière, +Y tourne le buste vers la gauche.
local STYLES: { [string]: { Gesture } } = {
	-- Pioche : par-dessus l'épaule droite, par-dessus l'épaule gauche, puis saut et coup à deux mains
	Pickaxe = {
		gesture(
			QUICK,
			with(READY_L, {
				RightShoulder = A(65, 0, 10),
				RightElbow = A(25, 0, 0),
				LeftShoulder = A(110, 0, -25),
				LeftElbow = A(30, 0, 0),
				Waist = A(16, -18, 0),
				Neck = A(8, 12, 0),
			}),
			with(LUNGE_L, {
				RightShoulder = A(-72, 0, 5),
				LeftShoulder = A(35, 0, -20),
				LeftElbow = A(10, 0, 0),
				Waist = A(-30, 14, 0),
				Neck = A(14, -8, 0),
			})
		),
		gesture(
			QUICK,
			with(READY_R, {
				RightShoulder = A(62, 34, 0),
				RightElbow = A(48, 0, 0),
				LeftShoulder = A(120, 0, -10),
				LeftElbow = A(50, 0, 0),
				Waist = A(12, 34, 6),
				Neck = A(6, -24, 0),
			}),
			with(LUNGE_R, {
				RightShoulder = A(-66, -14, 0),
				LeftShoulder = A(28, 0, -30),
				LeftElbow = A(10, 0, 0),
				Waist = A(-28, -24, -5),
				Neck = A(12, 16, 0),
			})
		),
		gesture(
			HEAVY,
			with(LEAP, {
				RightShoulder = A(98, 0, 14),
				RightElbow = A(42, 0, 0),
				LeftShoulder = A(165, 0, -18),
				LeftElbow = A(45, 0, 0),
				Waist = A(26, 0, 0),
				Neck = A(-8, 0, 0),
			}),
			with(SLAM, {
				RightShoulder = A(-64, 0, 8),
				LeftShoulder = A(48, 0, -18),
				Waist = A(-46, 0, 0),
				Neck = A(30, 0, 0),
			})
		),
	},
	-- Hache : grand coup de droite à gauche, revers, puis rotation de tout le corps
	Axe = {
		-- Le poignet tourne la hache à plat (rotation autour de l'avant-bras), l'épaule balaie
		gesture(
			QUICK,
			with(READY_L, {
				RightShoulder = A(30, -60, 0),
				RightWrist = A(0, -85, 0),
				LeftShoulder = A(40, -50, 0),
				Waist = A(4, -42, 0),
				Neck = A(0, 30, 0),
			}),
			with(LUNGE_L, {
				RightShoulder = A(0, 40, 0),
				RightWrist = A(0, -85, 0),
				LeftShoulder = A(20, 30, 0),
				Waist = A(-12, 36, 0),
				Neck = A(4, -26, 0),
			})
		),
		gesture(
			QUICK,
			with(READY_R, {
				RightShoulder = A(20, 62, 0),
				RightElbow = A(30, 0, 0),
				RightWrist = A(0, 95, 0),
				LeftShoulder = A(50, 20, -20),
				LeftElbow = A(40, 0, 0),
				Waist = A(4, 44, 0),
				Neck = A(0, -32, 0),
			}),
			with(LUNGE_R, {
				RightShoulder = A(2, -34, 0),
				RightWrist = A(0, 95, 0),
				LeftShoulder = A(-20, 0, -40),
				Waist = A(-10, -34, 0),
				Neck = A(4, 24, 0),
			})
		),
		gesture(
			HEAVY,
			with(READY_L, {
				Root = R(-0.2, 0.25, 0, -48),
				RightShoulder = A(48, -72, 0),
				RightElbow = A(18, 0, 0),
				RightWrist = A(0, -85, 0),
				LeftShoulder = A(62, -60, 0),
				Waist = A(10, -40, 0),
				Neck = A(0, 58, 0),
			}),
			with(SLAM, {
				Root = R(-0.5, -0.55, 0, 34),
				RightShoulder = A(-8, 52, 0),
				RightWrist = A(0, -85, 0),
				LeftShoulder = A(10, 40, -20),
				Waist = A(-18, 40, 0),
				Neck = A(8, -44, 0),
			})
		),
	},
	-- Arme : taillade en diagonale, revers, puis coup sauté (dans le vide ou, plus tard, sur un monstre)
	Weapon = {
		gesture(
			{ windup = 0.13, impact = 0.2, hold = 0.24, duration = 0.42 },
			with(READY_L, {
				RightShoulder = A(95, -35, 25),
				RightElbow = A(30, 0, 0),
				LeftShoulder = A(20, 0, -30),
				Waist = A(6, -32, 0),
				Neck = A(0, 22, 0),
			}),
			with(LUNGE_L, {
				RightShoulder = A(-45, 45, -15),
				LeftShoulder = A(-30, 0, -35),
				Waist = A(-14, 32, 0),
				Neck = A(6, -22, 0),
			})
		),
		gesture(
			{ windup = 0.13, impact = 0.2, hold = 0.24, duration = 0.42 },
			with(READY_R, {
				RightShoulder = A(30, 78, 0),
				RightElbow = A(50, 0, 0),
				LeftShoulder = A(-15, 0, -25),
				Waist = A(4, 38, 0),
				Neck = A(0, -28, 0),
			}),
			with(LUNGE_R, {
				RightShoulder = A(10, -55, 0),
				LeftShoulder = A(-40, 0, -45),
				Waist = A(-8, -34, 0),
				Neck = A(4, 24, 0),
			})
		),
		gesture(
			{ windup = 0.22, impact = 0.31, hold = 0.39, duration = 0.66 },
			with(LEAP, {
				RightShoulder = A(120, 0, 10),
				RightElbow = A(35, 0, 0),
				LeftShoulder = A(140, 0, -25),
				LeftElbow = A(40, 0, 0),
				Waist = A(24, 0, 0),
			}),
			with(SLAM, {
				RightShoulder = A(-55, 10, 0),
				LeftShoulder = A(30, 0, -25),
				Waist = A(-38, 0, 0),
				Neck = A(26, 0, 0),
			})
		),
	},
	-- Mains nues : direct du droit, direct du gauche, puis les deux poings
	Hands = {
		gesture(
			{ windup = 0.13, impact = 0.2, hold = 0.25, duration = 0.42 },
			with(READY_L, {
				RightShoulder = A(-25, -10, 0),
				RightElbow = A(80, 0, 0),
				LeftShoulder = A(55, 0, -10),
				LeftElbow = A(70, 0, 0),
				Waist = A(0, -30, 0),
				Neck = A(0, 22, 0),
			}),
			with(LUNGE_L, {
				RightShoulder = A(20, 15, 0),
				LeftShoulder = A(20, 0, -15),
				LeftElbow = A(95, 0, 0),
				Waist = A(-10, 34, 0),
				Neck = A(4, -26, 0),
			})
		),
		gesture(
			{ windup = 0.13, impact = 0.2, hold = 0.25, duration = 0.42 },
			with(READY_R, {
				LeftShoulder = A(-25, 10, 0),
				LeftElbow = A(85, 0, 0),
				RightShoulder = A(-20, 0, 0),
				RightElbow = A(70, 0, 0),
				Waist = A(0, 30, 0),
				Neck = A(0, -22, 0),
			}),
			with(LUNGE_R, {
				LeftShoulder = A(92, -12, 0),
				RightShoulder = A(-50, 0, 10),
				RightElbow = A(85, 0, 0),
				Waist = A(-10, -34, 0),
				Neck = A(4, 26, 0),
			})
		),
		gesture(
			HEAVY,
			with(LEAP, {
				RightShoulder = A(105, 0, 15),
				RightElbow = A(45, 0, 0),
				LeftShoulder = A(175, 0, -15),
				LeftElbow = A(45, 0, 0),
				Waist = A(26, 0, 0),
			}),
			with(SLAM, {
				RightShoulder = A(-30, 0, 5),
				LeftShoulder = A(55, 0, -5),
				Waist = A(-44, 0, 0),
				Neck = A(28, 0, 0),
			})
		),
	},
}

type Active = {
	gesture: Gesture,
	start: number,
	speed: number,
	from: Pose, -- pose au moment où le geste commence
	legs: number, -- poids des jambes (0 en marche, 1 à l'arrêt)
	frozen: number?,
}

local SwingAnimator = {}
SwingAnimator.Styles = STYLES -- exposé pour régler les poses en jeu (freeze)

local active: { [Model]: Active } = {}
local jointCache: { [Model]: { [string]: Instance } } = setmetatable({}, { __mode = "k" }) :: any
local JOINTS = {
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftShoulder",
	"LeftElbow",
	"Waist",
	"Neck",
	"Root",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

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
	for _, joint in character:GetDescendants() do
		if (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) and table.find(JOINTS, joint.Name) then
			joints[joint.Name] = joint
		end
	end
	jointCache[character] = joints
	return joints
end

-- Pose du geste au temps t (à vitesse 1) pour une articulation
local function sample(swing: Active, t: number, joint: string): CFrame
	local g = swing.gesture
	local windup = g.windupPose[joint] or IDENTITY
	local strike = g.strikePose[joint] or IDENTITY
	if t < g.windup then
		return (swing.from[joint] or IDENTITY):Lerp(windup, easeOut(t / g.windup))
	elseif t < g.impact then
		return windup:Lerp(strike, easeIn((t - g.windup) / (g.impact - g.windup)))
	elseif t < g.hold then
		return strike
	end
	-- l'outil rebondit, puis le corps revient au repos
	local back = math.min(1, (t - g.hold) / (g.duration - g.hold))
	local rebound = strike:Lerp(windup, REBOUND)
	if back < 0.3 then
		return strike:Lerp(rebound, easeOut(back / 0.3))
	end
	return rebound:Lerp(IDENTITY, easeInOut((back - 0.3) / 0.7))
end

local function gestureOf(styleName: string, index: number?): Gesture
	local style = STYLES[styleName] or STYLES.Hands
	return style[math.clamp(index or 1, 1, #style)]
end

-- Fin de l'élan et instant de l'impact (s), pour ce geste joué à cette vitesse
function SwingAnimator.windupTime(styleName: string, index: number?, speed: number?): number
	return gestureOf(styleName, index).windup / (speed or 1)
end

function SwingAnimator.impactTime(styleName: string, index: number?, speed: number?): number
	return gestureOf(styleName, index).impact / (speed or 1)
end

local function timeOf(swing: Active, now: number): number
	return swing.frozen or (now - swing.start) * swing.speed
end

-- Joue un geste (1, 2 ou 3 = lourd). `fromTime` : commencer en cours de route (coups des autres joueurs,
-- annoncés à l'impact).
function SwingAnimator.play(character: Model, styleName: string, index: number?, speed: number?, fromTime: number?)
	local now = os.clock()
	local previous = active[character]
	local from: Pose = {}
	if previous then
		local t = timeOf(previous, now)
		for _, name in JOINTS do
			from[name] = sample(previous, t, name)
		end
	end
	local rate = speed or 1
	active[character] = {
		gesture = gestureOf(styleName, index),
		start = now - (fromTime or 0) / rate,
		speed = rate,
		from = from,
		legs = if previous then previous.legs else 0,
	}
end

-- Pose figée (réglage des angles dans Studio) : t en secondes depuis le début du geste.
function SwingAnimator.freeze(character: Model, styleName: string, index: number, t: number)
	active[character] = {
		gesture = gestureOf(styleName, index),
		start = 0,
		speed = 1,
		from = {},
		legs = 1,
		frozen = t,
	}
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
	written[joint] = { offset = offset, result = joint.Transform }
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

RunService.PreSimulation:Connect(function(dt)
	local now = os.clock()
	for character, swing in active do
		if not character.Parent then
			active[character] = nil
			continue
		end
		local t = timeOf(swing, now)
		if t > swing.gesture.duration then
			active[character] = nil
			release(character)
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if animator and animator.EvaluationThrottled then
			continue -- personnage lointain : animations mises en pause par le moteur
		end
		-- jambes : seulement à l'arrêt
		local root = character.PrimaryPart
		local moving = false
		if root then
			local velocity = root.AssemblyLinearVelocity
			moving = velocity.X * velocity.X + velocity.Z * velocity.Z > 4
		end
		swing.legs = math.clamp(swing.legs + (if moving then -dt else dt) * 9, 0, 1)
		for name, joint in jointsOf(character) do
			local offset = sample(swing, t, name)
			if LEGS[name] then
				offset = IDENTITY:Lerp(offset, swing.legs)
			end
			apply(joint, offset)
		end
	end
end)

return SwingAnimator
