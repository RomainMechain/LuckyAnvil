--!strict
-- Mesures anonymes envoyées à Roblox (AnalyticsService), à lire sur le Creator Hub → Analytics :
--   Funnel  : où les nouveaux joueurs abandonnent (étapes de l'histoire, dans l'ordre) ;
--   Economy : d'où viennent les pièces et où elles partent ;
--   Custom  : ItemForged, SecretFound, Experiment, NodeBroken, VeinBroken, QuestSeconds, Expedition,
--             ExpeditionSeconds, RelightChoice, InvitedJoin, FriendsMet.
-- Roblox compte déjà les visites, la durée de jeu, le retour des joueurs et les ventes : rien à refaire ici.
--
-- Ne dépend d'aucun service : les autres l'appellent. Une mesure ratée ne doit jamais gêner le jeu (pcall).
-- Roblox n'enregistre rien depuis Studio : les mesures y sont seulement affichées dans l'Output.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local STUDIO = RunService:IsStudio()
local FLUSH = 60 -- secondes entre deux envois groupés (limite Roblox : 120 + 20 par joueur, par minute)

-- Étapes du début de partie. NE JAMAIS changer un numéro après publication : le tableau de bord garde l'historique
-- par numéro. Une nouvelle étape s'ajoute à la fin.
local ONBOARDING = {
	"Joined",
	"MeetBram",
	"FirstNode",
	"FirstWood",
	"FirstStone",
	"FirstHandle",
	"FirstPickaxe",
	"TheSecret",
	"FirstSecret",
	"GreatAnvil",
	"FirstSale",
	"FirstOrder",
	"CopperIngots",
	"CopperPickaxe",
	"CopperAxe",
	"Miner10",
	"EnterMine",
	"IronPickaxe",
}
local stepOf: { [string]: number } = {}
for step, name in ONBOARDING do
	stepOf[name] = step
end

local TrackingService = {}

type Session = { stepAt: number, nodes: { [string]: number }, firstNode: boolean }
local sessions: { [Player]: Session } = {}

local function session(player: Player): Session
	local current = sessions[player]
	if not current then
		current = { stepAt = os.clock(), nodes = {}, firstNode = false }
		sessions[player] = current
	end
	return current
end

local function send(label: string, call: () -> ())
	if STUDIO then
		print(`[Track] {label}`)
		return
	end
	local ok, err = pcall(call)
	if not ok then
		warn(`[Track] {label} : {err}`)
	end
end

-- Jusqu'à trois champs pour trier les mesures (« Rarity - Epic »)
local function fields(...: string): { [string]: string }
	local result: { [string]: string } = {}
	for i, value in { ... } do
		result[`CustomField0{i}`] = value
	end
	return result
end

local function custom(player: Player, name: string, value: number, ...: string)
	local values = fields(...)
	send(`{player.Name} {name} = {value} {table.concat({ ... }, ", ")}`, function()
		AnalyticsService:LogCustomEvent(player, name, value, values)
	end)
end

local function step(player: Player, name: string)
	local number = stepOf[name]
	if number then
		send(`{player.Name} étape {number} {name}`, function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, number, name)
		end)
	end
end

-- Niveaux par tranches de 5, pour garder peu de valeurs différentes
local function levelField(level: number): string
	local low = (level - 1) // 5 * 5 + 1
	return `Level - {low} to {low + 4}`
end

-- ===== Appelé par les autres services =====

-- Première arrivée d'un nouveau joueur
function TrackingService.joined(player: Player)
	session(player).stepAt = os.clock()
	step(player, "Joined")
end

function TrackingService.questDone(player: Player, questId: string)
	step(player, questId)
	local current = session(player)
	local now = os.clock()
	custom(player, "QuestSeconds", math.floor(now - current.stepAt + 0.5), `Quest - {questId}`)
	current.stepAt = now
end

-- learning : le joueur en est aux premières récoltes de l'histoire
function TrackingService.nodeBroken(player: Player, resourceId: string, learning: boolean)
	local current = session(player)
	current.nodes[resourceId] = (current.nodes[resourceId] or 0) + 1
	if learning and not current.firstNode then
		current.firstNode = true
		step(player, "FirstNode")
	end
end

function TrackingService.itemForged(player: Player, recipeId: string, rarityId: string, level: number)
	custom(player, "ItemForged", 1, `Rarity - {rarityId}`, `Recipe - {recipeId}`, levelField(level))
end

function TrackingService.experiment(player: Player, close: boolean, level: number)
	custom(player, "Experiment", 1, `Close - {if close then "yes" else "no"}`, levelField(level))
end

function TrackingService.secretFound(player: Player, recipeId: string, count: number, level: number)
	custom(player, "SecretFound", count, `Recipe - {recipeId}`, levelField(level))
end

function TrackingService.veinBroken(player: Player, participants: number)
	custom(player, "VeinBroken", participants, `Players - {participants}`)
end

-- Expédition dans les Profondeurs : étage atteint, et comment elle s'est finie (Climb ou Dark)
function TrackingService.expedition(player: Player, floor: number, reason: string, seconds: number, level: number)
	custom(player, "Expedition", floor, `End - {reason}`, levelField(level))
	custom(player, "ExpeditionSeconds", math.floor(seconds + 0.5), `Floor - {floor}`)
end

-- Lanterne éteinte : ce que choisit le joueur (Bought, Owned ou Climb)
function TrackingService.relightChoice(player: Player, floor: number, choice: string)
	custom(player, "RelightChoice", floor, `Choice - {choice}`)
end

-- Joueur arrivé grâce à l'invitation d'un autre
function TrackingService.invitedJoin(player: Player)
	custom(player, "InvitedJoin", 1)
end

-- Amis déjà sur le serveur à l'arrivée du joueur
function TrackingService.friendsMet(player: Player, count: number)
	custom(player, "FriendsMet", count)
end

-- amount > 0 : gagné ; < 0 : dépensé. kind : nom d'une valeur d'Enum.AnalyticsEconomyTransactionType.
function TrackingService.coins(player: Player, amount: number, balance: number, kind: string, source: string)
	if amount == 0 then
		return
	end
	send(`{player.Name} pièces {amount} ({kind}, {source}), solde {balance}`, function()
		AnalyticsService:LogEconomyEvent(
			player,
			if amount > 0 then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			"Coins",
			math.abs(amount),
			balance,
			kind,
			source
		)
	end)
end

-- ===== Envois groupés =====

local function flush(player: Player)
	local current = sessions[player]
	if not current then
		return
	end
	local nodes = current.nodes
	current.nodes = {}
	for resourceId, count in nodes do
		custom(player, "NodeBroken", count, `Resource - {resourceId}`)
	end
end

function TrackingService:Start()
	Players.PlayerRemoving:Connect(function(player)
		flush(player)
		task.defer(function()
			sessions[player] = nil
		end)
	end)
	while true do
		task.wait(FLUSH)
		for _, player in Players:GetPlayers() do
			flush(player)
		end
	end
end

return TrackingService
