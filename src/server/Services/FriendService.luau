--!strict
-- Jouer entre amis : chaque ami Roblox présent sur le serveur donne un peu d'XP en plus (Economy.Friends), à lui
-- comme au joueur. Le bonus porte sur l'XP et jamais sur la chance : les chances affichées restent exactes.
--
-- Le serveur vérifie lui-même l'amitié auprès de Roblox, puis pose l'attribut FriendXp sur le joueur (0,1 = +10 %).
-- L'attribut sert à l'affichage (FriendsController) ; un client ne peut pas le changer pour le serveur.
-- Une amitié créée en cours de partie compte à la connexion suivante : Roblox garde sa réponse en mémoire.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy")).Friends
local TrackingService = require(script.Parent:WaitForChild("TrackingService"))

local ATTRIBUTE = "FriendXp"
local RETRIES = 3
local RETRY_DELAY = 5

local FriendService = {}

local friendsOf: { [Player]: { [Player]: true } } = {}
local simulated: { [Player]: number } = {} -- amis fictifs (outils de développement)

local function refresh(player: Player)
	local count = simulated[player] or 0
	for _ in friendsOf[player] or {} do
		count += 1
	end
	player:SetAttribute(ATTRIBUTE, math.min(count, Rules.MaxFriends) * Rules.XpPerFriend)
end

-- ===== Présence =====

function FriendService.add(player: Player)
	friendsOf[player] = friendsOf[player] or {}
	refresh(player)
end

-- Deux amis sur le même serveur. Sans effet si l'un des deux est déjà reparti.
function FriendService.link(a: Player, b: Player)
	local ofA, ofB = friendsOf[a], friendsOf[b]
	if not ofA or not ofB or ofA[b] then
		return
	end
	ofA[b] = true
	ofB[a] = true
	refresh(a)
	refresh(b)
end

function FriendService.remove(player: Player)
	local friends = friendsOf[player]
	friendsOf[player] = nil
	simulated[player] = nil
	for friend in friends or {} do
		local others = friendsOf[friend]
		if others then
			others[player] = nil
			refresh(friend)
		end
	end
end

function FriendService.simulate(player: Player, count: number)
	simulated[player] = math.max(0, math.floor(count))
	refresh(player)
end

-- ===== XP =====

-- Appliqué par ProgressionService à toute l'XP gagnée en jouant
function FriendService.xpMultiplier(player: Player): number
	return 1 + (player:GetAttribute(ATTRIBUTE) :: number? or 0)
end

-- ===== Connexions =====

local function areFriends(a: Player, b: Player): boolean
	for attempt = 1, RETRIES do
		local ok, result = pcall(a.IsFriendsWithAsync, a, b.UserId)
		if ok then
			return result
		end
		if attempt < RETRIES then
			task.wait(RETRY_DELAY)
			if not a.Parent or not b.Parent then
				return false
			end
		end
	end
	return false
end

-- Chaque arrivant est comparé aux joueurs déjà là : toute paire est donc vérifiée une seule fois.
local function onPlayerAdded(player: Player)
	FriendService.add(player)

	local joinData = player:GetJoinData()
	local inviter = joinData and joinData.ReferredByPlayerId
	if inviter and inviter ~= 0 then
		TrackingService.invitedJoin(player)
	end

	local met = 0
	for other in table.clone(friendsOf) do
		if other ~= player and areFriends(other, player) then
			FriendService.link(player, other)
			met += 1
		end
	end
	if met > 0 then
		TrackingService.friendsMet(player, met)
	end
end

function FriendService:Start()
	Players.PlayerRemoving:Connect(FriendService.remove)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		if not friendsOf[player] then
			task.spawn(onPlayerAdded, player)
		end
	end
end

return FriendService
