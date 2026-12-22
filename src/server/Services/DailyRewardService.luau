--!strict
-- Récompense quotidienne (docs/03_economie_v1.md) : série de 7 jours, le 7e donne un Éclat ancien.
-- Rater un jour fait repartir la série au jour 1 ; après le jour 7, un nouveau cycle commence au jour 1.
--
-- Les jours sont comptés en UTC (os.time() // 86400) : même changement de jour pour tous les serveurs,
-- et l'heure du client n'entre jamais en jeu (impossible de tricher en changeant l'horloge du téléphone).
-- Le joueur réclame lui-même (remote ClaimDaily) : le serveur décide du jour et de la récompense.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local Consumables = require(Config:WaitForChild("Consumables"))
local Resources = require(Config:WaitForChild("Resources"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local SECONDS_PER_DAY = 86400
local COOLDOWN = 1 -- secondes entre deux demandes

export type Status = {
	day: number, -- jour de la série à réclamer (ou réclamé aujourd'hui), 1 à 7
	available: boolean, -- true : la récompense du jour n'a pas encore été prise
	streak: number, -- jours de la série déjà validés (0 si la série est cassée)
	secondsToReset: number, -- secondes avant le prochain jour (UTC)
}

export type ClaimResult = {
	status: string, -- Claimed, AlreadyClaimed, TooFast, Invalid
	day: number?,
	coins: number?,
	item: string?,
	amount: number?,
	gear: string?, -- objet exclusif donné
}

local DailyRewardService = {}

local lastRequest: { [Player]: number } = {}

local function today(): number
	return os.time() // SECONDS_PER_DAY
end

function DailyRewardService.status(profile: DataService.Profile): Status
	local now = today()
	local daily = profile.daily
	local claimedToday = daily.lastDay == now
	local continuing = claimedToday or daily.lastDay == now - 1
	local cycle = #Economy.DailyRewards
	local day: number
	if claimedToday then
		day = daily.streak
	elseif continuing then
		day = daily.streak % cycle + 1
	else
		day = 1
	end
	return {
		day = day,
		available = not claimedToday,
		streak = if continuing then daily.streak else 0,
		secondsToReset = SECONDS_PER_DAY - os.time() % SECONDS_PER_DAY,
	}
end

local function owns(profile: DataService.Profile, itemId: string): boolean
	for _, item in profile.items do
		if item.id == itemId then
			return true
		end
	end
	return false
end

-- Récompense réelle du jour : un objet exclusif déjà possédé devient des pièces (semaines suivantes)
function DailyRewardService.rewardFor(profile: DataService.Profile, day: number): any
	local reward: any = Economy.DailyRewards[day]
	if reward.gear and owns(profile, reward.gear) then
		return Economy.DailyDuplicate
	end
	return reward
end

local function give(profile: DataService.Profile, reward: any)
	if reward.gear then
		DataService.addItem(profile, reward.gear, reward.rarity, table.clone(reward.traits or {}))
	end
	if reward.coins then
		DataService.addCoins(profile, reward.coins, "TimedReward", "DailyGift")
	end
	if reward.item then
		local amount = reward.amount or 1
		if Consumables.ById[reward.item] then
			DataService.addConsumable(profile, reward.item, amount)
		elseif Resources[reward.item] then
			DataService.addStack(profile, reward.item, amount)
		end
	end
end

function DailyRewardService.claim(player: Player): ClaimResult
	local clock = os.clock()
	if lastRequest[player] and clock - lastRequest[player] < COOLDOWN then
		return { status = "TooFast" }
	end
	lastRequest[player] = clock

	local profile = DataService.get(player)
	if not profile then
		return { status = "Invalid" }
	end
	local status = DailyRewardService.status(profile)
	if not status.available then
		return { status = "AlreadyClaimed", day = status.day }
	end

	local reward = DailyRewardService.rewardFor(profile, status.day)
	profile.daily = { lastDay = today(), streak = status.day }
	give(profile, reward)
	DataService.markDirty(profile)
	print(`[Daily] {player.Name} réclame le jour {status.day}`)
	return {
		status = "Claimed",
		day = status.day,
		coins = reward.coins,
		item = reward.item,
		amount = reward.amount,
		gear = reward.gear,
	}
end

-- Outils de développement : décale la dernière récompense dans le passé pour simuler le passage des jours.
function DailyRewardService.shiftDays(profile: DataService.Profile, days: number)
	if profile.daily.lastDay > 0 then
		profile.daily.lastDay -= days
	end
	DataService.markDirty(profile)
end

function DailyRewardService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimDaily") :: RemoteFunction
	remote.OnServerInvoke = function(player: Player)
		return DailyRewardService.claim(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return DailyRewardService
