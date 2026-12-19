--!strict
-- Annonces dans le chat de tous les joueurs du serveur (nœud Ancien, plus tard découvertes et drops rares).
-- Le serveur ne peut pas écrire un message système dans le chat : il envoie le texte aux clients,
-- et AnnouncementController l'affiche.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnnounceService = {}

local remote: RemoteEvent

function AnnounceService:Init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
end

function AnnounceService.announce(text: string, color: Color3)
	print(`[Announce] {text}`)
	remote:FireAllClients(text, color:ToHex())
end

return AnnounceService
