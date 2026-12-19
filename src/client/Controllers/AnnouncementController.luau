--!strict
-- Affiche dans le chat les annonces envoyées par le serveur (AnnounceService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local AnnouncementController = {}

local function display(text: string, hexColor: string)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if general and general:IsA("TextChannel") then
		-- Texte construit par le serveur (les DisplayName Roblox ne peuvent pas contenir < ou >).
		general:DisplaySystemMessage(`<font color="#{hexColor}"><b>{text}</b></font>`)
	end
end

function AnnouncementController:Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
	remote.OnClientEvent:Connect(display)
end

return AnnouncementController
