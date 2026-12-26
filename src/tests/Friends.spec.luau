--!strict
-- Bonus d'XP entre amis : qui compte, le plafond, et les départs. Des dossiers remplacent les joueurs
-- (FriendService n'utilise ici que leurs attributs).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Rules = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy")).Friends
local FriendService = require(ServerScriptService:WaitForChild("Services"):WaitForChild("FriendService"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	local players: { Player } = {}
	for i = 1, Rules.MaxFriends + 2 do
		players[i] = (Instance.new("Folder") :: any) :: Player
		FriendService.add(players[i])
	end
	local function bonus(i: number, friends: number): boolean
		return math.abs(FriendService.xpMultiplier(players[i]) - (1 + friends * Rules.XpPerFriend)) < 1e-9
	end

	check(bonus(1, 0), "Amis : aucun bonus quand on joue seul")
	FriendService.link(players[1], players[2])
	FriendService.link(players[2], players[1])
	check(bonus(1, 1) and bonus(2, 1), "Amis : bonus pour les deux, une paire ne compte qu'une fois")
	check(bonus(3, 0), "Amis : rien pour un inconnu")
	for i = 3, #players do
		FriendService.link(players[1], players[i])
	end
	check(bonus(1, Rules.MaxFriends), "Amis : bonus plafonné")
	check(bonus(3, 1), "Amis : l'ami d'un ami ne compte pas")
	FriendService.remove(players[1])
	check(bonus(2, 0) and bonus(3, 0), "Amis : bonus perdu au départ de l'ami")
	FriendService.link(players[1], players[2])
	check(bonus(2, 0), "Amis : un joueur reparti ne compte plus")
	for _, player in players do
		FriendService.remove(player)
	end
end
