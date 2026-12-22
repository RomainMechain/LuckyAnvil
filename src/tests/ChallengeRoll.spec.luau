--!strict
-- Défis du jour : un par groupe, faisables au niveau du joueur, tous atteignables par le tirage.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Challenges = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Challenges"))
local ChallengeRoll = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ChallengeRoll"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	local random = Random.new(7)
	local function rng(): number
		return random:NextNumber()
	end
	local groupsOk, levelOk = true, true
	local seen: { [string]: boolean } = {}
	for level = 1, 30 do
		for _ = 1, 60 do
			local picked = ChallengeRoll.pick(level, rng)
			groupsOk = groupsOk and #picked == #Challenges.Groups
			for i, id in picked do
				local challenge = Challenges.ById[id]
				groupsOk = groupsOk and challenge.group == Challenges.Groups[i]
				levelOk = levelOk and challenge.minMiner <= level
				seen[id] = true
			end
		end
	end
	check(groupsOk, "Défis : un par groupe")
	check(levelOk, "Défis : jamais au-dessus du niveau")
	local all = true
	for _, challenge in Challenges.List do
		all = all and seen[challenge.id] == true
	end
	check(all, "Défis : tous peuvent sortir")
	check(#ChallengeRoll.pick(1, function()
		return 0.999999
	end) == 3, "Défis : tirage à la borne haute")
end
