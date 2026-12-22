--!strict
-- Effets de caméra, à un seul endroit pour qu'ils ne se marchent pas dessus : champ de vision (sprint, zoom
-- d'impact) et secousses. Chaque effet est un ressort amorti : il s'ajoute aux autres et revient tout seul.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BASE_FOV = 70
local FOV_SPEED = 7 -- vitesse du changement de champ de vision du sprint
local PUNCH_DECAY = 14
local SHAKE_DECAY = 11

local CameraFeel = {}

CameraFeel.enabled = true -- réglage du joueur : secousses et zooms d'impact

local sprintTarget, sprintFov = 0, 0
local punch = 0
local shake = 0

-- Champ de vision élargi pendant le sprint (0 pour l'arrêter)
function CameraFeel.setSprint(extraFov: number)
	sprintTarget = extraFov
end

-- Zoom bref à l'impact (degrés)
function CameraFeel.punch(amount: number)
	if CameraFeel.enabled then
		punch = math.max(punch, amount)
	end
end

-- Secousse (radians). Réduite sur mobile, où l'écran est petit.
function CameraFeel.shake(amount: number)
	if not CameraFeel.enabled then
		return
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		amount *= 0.6
	end
	shake = math.max(shake, amount)
end

RunService:BindToRenderStep("CameraFeel", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType == Enum.CameraType.Scriptable then
		return
	end
	sprintFov += (sprintTarget - sprintFov) * math.min(1, FOV_SPEED * dt)
	punch *= math.exp(-PUNCH_DECAY * dt)
	shake *= math.exp(-SHAKE_DECAY * dt)
	camera.FieldOfView = BASE_FOV + sprintFov - punch
	if shake > 0.0005 then
		camera.CFrame *= CFrame.Angles((math.random() - 0.5) * shake * 2, (math.random() - 0.5) * shake * 2, 0)
	end
end)

return CameraFeel
