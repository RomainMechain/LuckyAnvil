--!strict
-- Messages dans le chat : à tout le serveur (nœud Ancien, découvertes, drops rares) ou à un seul joueur
-- (passage de niveau, zone débloquée). Le serveur ne peut pas écrire un message système dans le chat :
-- il envoie le texte aux clients, et AnnouncementController l'affiche.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnnounceService = {}

local remote: RemoteEvent

function AnnounceService:Init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
end

-- À tout le serveur
function AnnounceService.announce(text: string, color: Color3)
	print(`[Announce] {text}`)
	remote:FireAllClients(text, color:ToHex())
end

-- À un seul joueur
function AnnounceService.tell(player: Player, text: string, color: Color3)
	print(`[Tell {player.Name}] {text}`)
	remote:FireClient(player, text, color:ToHex())
end

return AnnounceService
