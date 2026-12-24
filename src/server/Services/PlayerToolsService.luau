--!strict
-- Petits services de confort demandés par l'interface :
--   Recall       cloche de rappel : retour au village après 3 s sans bouger (Economy.Recall)
--   SaveSettings réglages du joueur (volumes, caméra), nettoyés par Config/Settings puis sauvegardés

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Rules = require(Config:WaitForChild("Economy")).Recall
local Settings = require(Config:WaitForChild("Settings"))
local MapLayout = require(ServerStorage:WaitForChild("MapLayout"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local SETTINGS_COOLDOWN = 0.3

local PlayerToolsService = {}

local readyAt: { [Player]: number } = {}
local lastSettings: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Attend la fin du sort : la réponse arrive au client quand le joueur est au village (ou que c'est annulé)
local function recall(player: Player): { ok: boolean, message: string?, cooldown: number? }
	if player:GetAttribute("DepthsFloor") then
		return { ok = false, message = "The bell can't be heard down here! Find a rope." }
	end
	local now = os.clock()
	local wait = (readyAt[player] or 0) - now
	if wait > 0 then
		return { ok = false, message = `The bell is resting ({math.ceil(wait)}s)`, cooldown = wait }
	end
	local root = rootOf(player)
	if not root then
		return { ok = false }
	end
	readyAt[player] = now + Rules.CastSeconds + 0.5 -- pas deux sorts en même temps
	local start = root.Position
	while os.clock() - now < Rules.CastSeconds do
		task.wait(0.1)
		if rootOf(player) ~= root or (root.Position - start).Magnitude > Rules.MaxMove then
			return { ok = false, message = "Recall cancelled: stand still!" }
		end
	end
	readyAt[player] = os.clock() + Rules.CooldownSeconds
	local character = player.Character :: Model
	character:PivotTo(CFrame.new(MapLayout.Hub.spawn + Vector3.new(0, 5, 0)))
	return { ok = true, cooldown = Rules.CooldownSeconds }
end

function PlayerToolsService:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local recallRemote = remotes:WaitForChild("Recall") :: RemoteFunction
	recallRemote.OnServerInvoke = recall
	local settingsRemote = remotes:WaitForChild("SaveSettings") :: RemoteEvent
	settingsRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
		local profile = DataService.get(player)
		local now = os.clock()
		if profile and now - (lastSettings[player] or 0) >= SETTINGS_COOLDOWN then
			lastSettings[player] = now
			profile.settings = Settings.sanitize(payload)
			DataService.markDirty(profile)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		lastSettings[player] = nil
	end)
end

return PlayerToolsService
