--!strict
-- TEST À PLUSIEURS JOUEURS, côté client : exécute les ordres de server/Dev/MultiTest (Studio seulement).
-- Le robot passe par les mêmes remotes qu'un vrai joueur.

local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end
local errors: { string } = {}
LogService.MessageOut:Connect(function(message, kind)
	if kind == Enum.MessageType.MessageError then
		table.insert(errors, message)
	end
end)
local bot = ReplicatedStorage:WaitForChild("MultiBot", 15) :: RemoteFunction?
if not bot then
	return -- partie normale
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local state: any = nil
local announces: { string } = {}
local popups: { { kind: string, data: any } } = {}
local breaks = 0
local depthsEvents: { [string]: number } = {} -- messages des Profondeurs reçus, par type
(remotes:WaitForChild("StateUpdated") :: RemoteEvent).OnClientEvent:Connect(function(view)
	state = view
end);
(remotes:WaitForChild("Announce") :: RemoteEvent).OnClientEvent:Connect(function(text)
	table.insert(announces, text)
end);
(remotes:WaitForChild("Popup") :: RemoteEvent).OnClientEvent:Connect(function(kind, data)
	table.insert(popups, { kind = kind, data = data })
end);
(remotes:WaitForChild("DepthsEvent") :: RemoteEvent).OnClientEvent:Connect(function(kind)
	depthsEvents[kind] = (depthsEvents[kind] or 0) + 1
end);
(remotes:WaitForChild("HarvestFx") :: RemoteEvent).OnClientEvent:Connect(function(kind)
	if kind == "Break" then
		breaks += 1
	end
end)

local actions: { [string]: (...any) -> any } = {
	-- Frappe un nœud jusqu'à ce qu'il casse, ou pendant `seconds`. Renvoie nil si le nœud n'est pas encore chargé.
	hit = function(node: Instance?, seconds: number)
		if not node or not node:GetAttribute("Alive") then
			return nil
		end
		local remote = remotes:WaitForChild("HarvestHit") :: RemoteEvent
		local stop = os.clock() + seconds
		local hits = 0
		while os.clock() < stop and node:GetAttribute("Alive") do
			remote:FireServer(node, false)
			hits += 1
			task.wait(0.45)
		end
		return hits
	end,
	invoke = function(name: string, ...: any)
		return (remotes:WaitForChild(name) :: RemoteFunction):InvokeServer(...)
	end,
	seen = function()
		return { announces = announces, popups = popups, breaks = breaks, errors = errors, state = state }
	end,
	-- Maintient un ProximityPrompt jusqu'au bout, comme le ferait la touche E
	prompt = function(prompt: ProximityPrompt)
		prompt:InputHoldBegin()
		task.wait(prompt.HoldDuration + 0.2)
		prompt:InputHoldEnd()
		return true
	end,
	depths = function()
		return depthsEvents
	end,
	-- Outils vus par le client : « main [Hands] sac [] »
	hands = function()
		local player = game:GetService("Players").LocalPlayer
		local parts = {}
		for label, container in { main = player.Character, sac = player:FindFirstChildOfClass("Backpack") } :: any do
			local names = {}
			for _, child in container:GetChildren() do
				if child:IsA("Tool") then
					table.insert(names, child.Name)
				end
			end
			table.insert(parts, `{label} [{table.concat(names, ", ")}]`)
		end
		return table.concat(parts, " ")
	end,
	leave = function()
		task.delay(0.2, function()
			game:GetService("StudioTestService"):LeaveTest()
		end)
		return true
	end,
}

bot.OnClientInvoke = function(action: string, ...: any)
	return actions[action](...)
end
