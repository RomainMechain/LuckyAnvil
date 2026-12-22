--!strict
-- Histoire de la Grande Enclume (ServerStorage/Quests) : une quête à la fois, sauvegardée dans le profil.
-- Les autres services signalent ce que fait le joueur (QuestService.event) ; les buts qui se lisent dans le profil
-- (niveau, zone, nombre de secrets) sont vérifiés à chaque changement. Récompense automatique, puis quête suivante.
--
-- Les dialogues et les cartes « quête finie » passent par AnnounceService.popup, dans l'ordre : le client les
-- affiche les uns après les autres. Ne dépend pas de CraftService (qui, lui, appelle ce module).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local Professions = require(Config:WaitForChild("Professions"))
local Quests = require(ServerStorage:WaitForChild("Quests"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local TrackingService = require(script.Parent:WaitForChild("TrackingService"))

local NARRATOR = "Bram"
local VISIT_DISTANCE = 30
local VETERAN_LEVEL = 5 -- profil commencé avant l'ajout des quêtes : on passe l'apprentissage

local QuestService = {}

local checking: { [Player]: boolean } = {}

function QuestService.current(profile: DataService.Profile): Quests.Quest?
	return Quests.List[profile.quest.index]
end

function QuestService.isCurrent(profile: DataService.Profile, questId: string): boolean
	local quest = QuestService.current(profile)
	return quest ~= nil and quest.id == questId
end

-- Avancement du but : (fait, demandé)
local function progressOf(profile: DataService.Profile, quest: Quests.Quest): (number, number)
	local goal = quest.goal
	local count = profile.quest.count
	if goal.kind == "Gather" then
		return count, goal.qty
	elseif goal.kind == "Forge" then
		-- une recette déjà forgée avant la quête compte (sauf quand il en faut plusieurs)
		if goal.qty == 1 and profile.discovered[goal.id] then
			return 1, 1
		end
		return count, goal.qty
	elseif goal.kind == "Secrets" then
		return Recipes.secretCount(profile.discovered), goal.qty
	elseif goal.kind == "Level" then
		return ProgressionService.getLevel(profile, goal.id), goal.qty
	elseif goal.kind == "Zone" then
		return if profile.zones[goal.id] then 1 else 0, 1
	end
	return count, 1 -- Talk, Visit, Sell, Deliver
end

-- modal : dialogue à lire (le joueur est venu parler) ; sinon petite réplique qui ne bloque pas le jeu
local function say(player: Player, lines: { string }, modal: boolean?)
	AnnounceService.popup(player, "Say", { speaker = NARRATOR, lines = lines, modal = modal == true })
end

local function topUp(profile: DataService.Profile, quest: Quests.Quest)
	for id, qty in quest.gift or {} do
		local missing = qty - DataService.getStack(profile, id)
		if missing > 0 then
			DataService.addStack(profile, id, missing)
		end
	end
end

local function reward(player: Player, profile: DataService.Profile, quest: Quests.Quest)
	local lines: { string } = {}
	if quest.coins then
		DataService.addCoins(profile, quest.coins, "Gameplay", `Quest {quest.id}`)
		table.insert(lines, `+{quest.coins} coins`)
	end
	for professionId, xp in quest.xp or {} do
		local gained = ProgressionService.grantXp(player, profile, professionId, xp)
		table.insert(lines, `+{gained} {Professions.ById[professionId].name} XP`)
	end
	for id, qty in quest.consumables or {} do
		DataService.addConsumable(profile, id, qty)
		table.insert(lines, `+{qty} {Consumables.ById[id].name}`)
	end
	for id, qty in quest.stacks or {} do
		DataService.addStack(profile, id, qty)
		table.insert(lines, `+{qty} {id}`)
	end
	print(`[Quest] {player.Name} finit {quest.id}`)
	TrackingService.questDone(player, quest.id)
	AnnounceService.popup(player, "Quest", { title = quest.title, rewards = lines })
end

-- Commence la quête si besoin, la valide si son but est atteint, et recommence avec la suivante.
local function check(player: Player, profile: DataService.Profile)
	if checking[player] then
		return -- les récompenses modifient le profil, ce qui rappelle cette fonction
	end
	checking[player] = true
	local ok, err = pcall(function()
		local state = profile.quest
		if
			state.index == 1
			and not state.started
			and ProgressionService.getLevel(profile, "Blacksmith") >= VETERAN_LEVEL
		then
			while Quests.List[state.index].chapter == 1 do
				state.index += 1
			end
		end
		while true do
			local quest = Quests.List[state.index]
			if not quest then
				break
			end
			if not state.started then
				state.started = true
				if state.index == 1 then
					TrackingService.joined(player)
				end
				topUp(profile, quest)
				DataService.markDirty(profile)
				local have, wanted = progressOf(profile, quest)
				if quest.say and have < wanted then
					say(player, quest.say)
				end
			end
			local have, wanted = progressOf(profile, quest)
			if have < wanted then
				break
			end
			state.index += 1
			state.count, state.fails, state.started = 0, 0, false
			reward(player, profile, quest)
			if not Quests.List[state.index] then
				say(player, { Quests.Epilogue })
			end
		end
	end)
	checking[player] = nil
	if not ok then
		warn(`[Quest] {err}`)
	end
end

export type EventListener = (
	player: Player,
	profile: DataService.Profile,
	kind: string,
	id: string?,
	qty: number?
) -> ()
local eventListeners: { EventListener } = {}

-- Pour suivre les mêmes événements que les quêtes (défis du jour)
function QuestService.onEvent(listener: EventListener)
	table.insert(eventListeners, listener)
end

-- Le joueur a fait quelque chose : kind = Gather, Forge, Sell, Deliver, Visit ; et pour les défis seulement :
-- Special (nœud Pur ou Ancien), Rare (objet Rare ou mieux), Experiment (combinaison inconnue)
function QuestService.event(player: Player, profile: DataService.Profile, kind: string, id: string?, qty: number?)
	for _, listener in eventListeners do
		listener(player, profile, kind, id, qty)
	end
	local quest = QuestService.current(profile)
	if not quest or quest.goal.kind ~= kind then
		return
	end
	local wantedId = (quest.goal :: any).id
	if wantedId and wantedId ~= id then
		return
	end
	profile.quest.count += qty or 1
	DataService.markDirty(profile)
	check(player, profile)
end

-- Le joueur parle à un habitant. Renvoie true si la quête s'en charge (le dialogue part par popup).
function QuestService.talk(player: Player, profile: DataService.Profile, npcId: string): boolean
	local quest = QuestService.current(profile)
	if quest and quest.goal.kind == "Talk" and quest.goal.id == npcId then
		say(player, quest.talk or {}, true)
		profile.quest.count = 1
		DataService.markDirty(profile)
		check(player, profile)
		return true
	end
	if npcId ~= NARRATOR then
		return false
	end
	if not quest then
		say(player, { Quests.Epilogue })
		return true
	end
	-- Bram rappelle la quête en cours, et redonne ce qu'il faut si le joueur l'a perdu ou vendu
	topUp(profile, quest)
	local lines = quest.say
	say(player, { if lines then lines[#lines] else `{quest.title}. {quest.detail}.` })
	return true
end

-- Combinaison ratée. Renvoie true si la quête en cours rend tout (premier secret à deviner).
function QuestService.failedCraft(player: Player, profile: DataService.Profile): boolean
	local quest = QuestService.current(profile)
	local hints = quest and quest.hints
	if not quest or not hints then
		return false
	end
	profile.quest.fails += 1
	AnnounceService.popup(player, "Hint", { text = hints[math.min(profile.quest.fails, #hints)] })
	return true
end

-- Ce que voit le client : seulement la quête en cours, jamais la solution d'un secret
function QuestService.view(profile: DataService.Profile)
	local quest = QuestService.current(profile)
	if not quest then
		return nil
	end
	local have, wanted = progressOf(profile, quest)
	local goal: any = quest.goal
	local rewards: { [string]: any } = { coins = quest.coins or 0, items = {} }
	for id, qty in quest.consumables or {} do
		table.insert(rewards.items, { id = id, name = Consumables.ById[id].name, qty = qty })
	end
	return {
		index = profile.quest.index,
		total = #Quests.List,
		chapter = quest.chapter,
		chapterName = Quests.Chapters[quest.chapter],
		id = quest.id,
		title = quest.title,
		detail = quest.detail,
		have = math.min(have, wanted),
		wanted = wanted,
		goal = { kind = goal.kind, id = goal.id },
		target = quest.target,
		rewards = rewards,
	}
end

function QuestService:Start()
	DataService.onDirty(function(player)
		task.defer(function()
			local profile = DataService.get(player)
			if profile then
				check(player, profile)
			end
		end)
	end)
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		if profile then
			check(player, profile)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		checking[player] = nil
	end)
	-- But « Visit » : le joueur s'approche d'un objet de la map portant ce tag
	while true do
		task.wait(0.5)
		for _, player in Players:GetPlayers() do
			local profile = DataService.get(player)
			local quest = profile and QuestService.current(profile)
			if profile and quest and quest.goal.kind == "Visit" then
				local id: string = (quest.goal :: any).id
				local character = player.Character
				local position = character and character:GetPivot().Position
				for _, place in CollectionService:GetTagged(id) do
					if
						position
						and place:IsA("PVInstance")
						and (place:GetPivot().Position - position).Magnitude < VISIT_DISTANCE
					then
						QuestService.event(player, profile, "Visit", id)
						break
					end
				end
			end
		end
	end
end

return QuestService
