--!strict
-- Défis du jour : trois tâches par joueur, renouvelées à minuit UTC comme la récompense quotidienne. L'avancement vient
-- des mêmes événements que les quêtes (QuestService.onEvent). Chaque tâche paie des pièces ; les trois finies ouvrent
-- un coffre, réclamé par le joueur (remote ClaimChest).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Challenges = require(Config:WaitForChild("Challenges"))
local Consumables = require(Config:WaitForChild("Consumables"))
local ChallengeRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ChallengeRoll"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local DAY = 86400
local COOLDOWN = 0.5
local REFRESH = 20 -- secondes entre deux vérifications du changement de jour

local ChallengeService = {}

local rng = Random.new()
local lastClaim: { [Player]: number } = {}

local function level(profile: DataService.Profile): number
	return math.max(ProgressionService.getLevel(profile, "Miner"), ProgressionService.getLevel(profile, "Blacksmith"))
end

local function taskCoins(profile: DataService.Profile): number
	return Challenges.TaskCoins + Challenges.TaskCoinsPerLevel * level(profile)
end

local function chestCoins(profile: DataService.Profile): number
	return Challenges.ChestCoins + Challenges.ChestCoinsPerLevel * level(profile)
end

-- Nouveau jour (ou défi disparu de la config) : trois nouvelles tâches
local function renew(profile: DataService.Profile, force: boolean?): boolean
	local today = os.time() // DAY
	local current = profile.challenges
	local valid = current.day == today and #current.tasks == #Challenges.Groups
	for _, task in current.tasks do
		valid = valid and Challenges.ById[task.id] ~= nil
	end
	if valid and not force then
		return false
	end
	local tasks = {}
	local picked = ChallengeRoll.pick(ProgressionService.getLevel(profile, "Miner"), function()
		return rng:NextNumber()
	end)
	for _, id in picked do
		table.insert(tasks, { id = id, count = 0 })
	end
	profile.challenges = { day = today, tasks = tasks, claimed = false }
	return true
end

local function doneCount(profile: DataService.Profile): number
	local done = 0
	for _, task in profile.challenges.tasks do
		if task.count >= Challenges.ById[task.id].qty then
			done += 1
		end
	end
	return done
end

local function onEvent(player: Player, profile: DataService.Profile, kind: string, id: string?, qty: number?)
	renew(profile)
	for _, task in profile.challenges.tasks do
		local challenge = Challenges.ById[task.id]
		if
			challenge.kind == kind
			and (not challenge.target or challenge.target == id)
			and task.count < challenge.qty
		then
			task.count = math.min(challenge.qty, task.count + (qty or 1))
			if task.count >= challenge.qty then
				local coins = taskCoins(profile)
				DataService.addCoins(profile, coins, "TimedReward", `Task {challenge.id}`)
				AnnounceService.popup(player, "Challenge", {
					title = challenge.title,
					coins = coins,
					done = doneCount(profile),
					total = #profile.challenges.tasks,
				})
				print(`[Challenge] {player.Name} finit {challenge.id} (+{coins} pièces)`)
			end
			DataService.markDirty(profile)
		end
	end
end

local function claim(player: Player): { ok: boolean, rewards: { string }? }
	local now = os.clock()
	local profile = DataService.get(player)
	if not profile or now - (lastClaim[player] or 0) < COOLDOWN then
		return { ok = false }
	end
	lastClaim[player] = now
	renew(profile)
	local state = profile.challenges
	if state.claimed or doneCount(profile) < #state.tasks then
		return { ok = false }
	end
	state.claimed = true
	local coins = chestCoins(profile)
	DataService.addCoins(profile, coins, "TimedReward", "DailyChest")
	DataService.addConsumable(profile, Challenges.ChestPotion, 1)
	DataService.addStack(profile, "Debris", Challenges.ChestDebris)
	local rewards = {
		`+{coins} coins`,
		`+1 {Consumables.ById[Challenges.ChestPotion].name}`,
		`+{Challenges.ChestDebris} Debris`,
	}
	if rng:NextNumber() < Challenges.ChestScrollChance then
		DataService.addConsumable(profile, "HintScroll", 1)
		table.insert(rewards, `+1 {Consumables.ById.HintScroll.name}`)
	end
	print(`[Challenge] {player.Name} ouvre le coffre : {table.concat(rewards, ", ")}`)
	return { ok = true, rewards = rewards }
end

-- Outil de test : nouveaux défis, ou défis terminés
function ChallengeService.debug(player: Player, profile: DataService.Profile, action: string?)
	if action == "done" then
		for _, task in table.clone(profile.challenges.tasks) do
			local challenge = Challenges.ById[task.id]
			onEvent(player, profile, challenge.kind, challenge.target, challenge.qty)
		end
	else
		renew(profile, true)
		DataService.markDirty(profile)
	end
end

function ChallengeService.view(profile: DataService.Profile)
	renew(profile)
	local tasks = {}
	for i, task in profile.challenges.tasks do
		local challenge = Challenges.ById[task.id]
		tasks[i] = {
			group = challenge.group,
			title = challenge.title,
			target = challenge.target,
			have = math.min(task.count, challenge.qty),
			wanted = challenge.qty,
		}
	end
	return {
		tasks = tasks,
		claimed = profile.challenges.claimed,
		taskCoins = taskCoins(profile),
		chestCoins = chestCoins(profile),
		secondsToReset = DAY - os.time() % DAY,
	}
end

function ChallengeService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimChest") :: RemoteFunction
	remote.OnServerInvoke = claim
	QuestService.onEvent(onEvent)
	Players.PlayerRemoving:Connect(function(player)
		lastClaim[player] = nil
	end)
end

function ChallengeService:Start()
	while true do
		task.wait(REFRESH)
		for _, player in Players:GetPlayers() do
			local profile = DataService.get(player)
			if profile and renew(profile) then
				DataService.markDirty(profile) -- minuit est passé
			end
		end
	end
end

return ChallengeService
