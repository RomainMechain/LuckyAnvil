--!strict
-- Choix des trois défis du jour : fonction pure, RNG injecté. Un défi par groupe, jamais au-dessus du niveau du joueur.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Challenges = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Challenges"))

export type Rng = () -> number -- renvoie un nombre dans [0, 1)

local ChallengeRoll = {}

function ChallengeRoll.pick(minerLevel: number, rng: Rng): { string }
	local picked: { string } = {}
	for _, group in Challenges.Groups do
		local pool: { string } = {}
		for _, challenge in Challenges.List do
			if challenge.group == group and challenge.minMiner <= minerLevel then
				table.insert(pool, challenge.id)
			end
		end
		table.insert(picked, pool[math.min(#pool, 1 + math.floor(rng() * #pool))])
	end
	return picked
end

return ChallengeRoll
