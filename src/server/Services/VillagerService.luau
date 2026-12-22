--!strict
-- Discussion avec les habitants et rumeurs (docs/01 : « PNJ qui donnent des rumeurs »).
-- Les habitants sont affichés par les clients ; le serveur ne garde que leur place (tag NpcSpot) pour vérifier
-- la distance, et choisit la rumeur : l'énigme (recipe.hint) d'une recette cachée pas encore découverte.
-- Une rumeur entendue s'inscrit dans le livre de recettes (indice sans ingrédient révélé) : le parchemin
-- d'indice, payant, garde tout son intérêt puisque lui seul révèle les ingrédients.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Villagers = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Villagers"))
local DayCycle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DayCycle"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local HintService = require(script.Parent:WaitForChild("HintService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local SPOT_TAG = "NpcSpot"
local COOLDOWN = 0.8
local TOLERANCE = 6

export type TalkResult = { text: string, rumor: boolean, new: boolean }

local VillagerService = {}

local lastTalk: { [Player]: number } = {}

local function near(player: Player, npcId: string): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, spot in CollectionService:GetTagged(SPOT_TAG) do
		if spot:IsA("BasePart") and spot:GetAttribute("NpcId") == npcId then
			return (spot.Position - root.Position).Magnitude <= Villagers.TalkDistance + TOLERANCE
		end
	end
	return false
end

function VillagerService.talk(player: Player, npcId: unknown): TalkResult?
	local villager = if typeof(npcId) == "string" then Villagers.ById[npcId] else nil
	local profile = DataService.get(player)
	local now = os.clock()
	if not villager or not profile or now - (lastTalk[player] or 0) < COOLDOWN or not near(player, villager.id) then
		return nil
	end
	lastTalk[player] = now
	if villager.nightOnly and not DayCycle.isNight(DayCycle.now()) then
		return nil
	end

	if QuestService.talk(player, profile, villager.id) then
		return nil -- le dialogue de quête part par popup
	end

	local window = os.time() // Villagers.RumorSeconds
	if villager.rumors then
		-- Même joueur, même habitant, même tranche de temps → même rumeur (reparler ne donne rien de plus)
		local seed = player.UserId % 1_000_003 * 31 + window * 17 + #villager.id * 7 + string.byte(villager.id)
		local riddle, isNew = HintService.rumor(profile, Random.new(seed):NextNumber(), Villagers.RumorPool)
		if riddle then
			return { text = riddle, rumor = true, new = isNew }
		end
	end
	return { text = villager.lines[math.random(1, #villager.lines)], rumor = false, new = false }
end

local function setupSpot(spot: Instance)
	local villager = Villagers.ById[tostring(spot:GetAttribute("NpcId"))]
	if not villager or not spot:IsA("BasePart") or spot:FindFirstChild("TalkPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = if villager.rumors then "Ask for rumors" else "Talk"
	prompt.ObjectText = villager.name
	prompt.MaxActivationDistance = Villagers.TalkDistance - 3
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- dessiné par PromptController (client)
	prompt.Parent = spot
end

function VillagerService:Init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Talk") :: RemoteFunction
	remote.OnServerInvoke = function(player: Player, npcId: unknown)
		return VillagerService.talk(player, npcId)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastTalk[player] = nil
	end)
end

function VillagerService:Start()
	CollectionService:GetInstanceAddedSignal(SPOT_TAG):Connect(setupSpot)
	for _, spot in CollectionService:GetTagged(SPOT_TAG) do
		setupSpot(spot)
	end
end

return VillagerService
