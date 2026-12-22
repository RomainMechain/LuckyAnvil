--!strict
-- Messages dans le chat : à tout le serveur (nœud Ancien, découvertes, drops rares) ou à un seul joueur
-- (passage de niveau, zone débloquée). Le serveur ne peut pas écrire un message système dans le chat :
-- il envoie le texte aux clients (texte RichText construit par le serveur), et UIController l'affiche.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnnounceService = {}

local remote: RemoteEvent
local popupRemote: RemoteEvent

function AnnounceService:Init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Announce") :: RemoteEvent
	popupRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Popup") :: RemoteEvent
end

-- À tout le serveur
function AnnounceService.announce(text: string, color: Color3)
	print(`[Announce] {text}`)
	remote:FireAllClients(text, color:ToHex(), "server")
end

-- À tout le serveur, dans le chat seulement (quand une carte dit déjà la même chose)
function AnnounceService.chat(text: string, color: Color3)
	remote:FireAllClients(text, color:ToHex(), "chat")
end

-- À un seul joueur
function AnnounceService.tell(player: Player, text: string, color: Color3)
	print(`[Tell {player.Name}] {text}`)
	remote:FireClient(player, text, color:ToHex(), "private")
end

-- Grande carte ou dialogue (PopupController). kind : Say, Quest, Hint, Secret, WorldFirst, EventRecap.
-- Le client les affiche dans l'ordre d'envoi.
function AnnounceService.popup(player: Player, kind: string, data: { [string]: any })
	popupRemote:FireClient(player, kind, data)
end

return AnnounceService
