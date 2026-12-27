--!strict
-- Profil des joueurs, sauvegardé avec ProfileStore (par-dessus DataStoreService).
--
-- Pourquoi ProfileStore : verrou de session (un profil n'est ouvert que sur UN serveur à la fois, ce qui empêche
-- la duplication d'objets quand un joueur change vite de serveur), sauvegarde automatique, sauvegarde garantie
-- à la déconnexion et à l'arrêt du serveur, et Reconcile() qui ajoute aux anciens profils les champs créés plus tard.
--
-- L'inventaire a deux parties :
--   stacks : ressources et intermédiaires, simples compteurs (« Wood = 12 », « CopperIngot = 2 »)
--   items  : objets finis, chacun unique (rareté, plus tard traits), avec un identifiant
-- Les données doivent rester sérialisables : nombres, chaînes, booléens, tables (pas d'Instance ni de Color3).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Professions = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Professions"))
local Economy = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy"))
local Monetization = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Monetization"))
local Settings = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Settings"))
local Secrets = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Secrets"))
local Rarities = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Rarities"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local ProfileStore = require(ServerScriptService:WaitForChild("Packages"):WaitForChild("ProfileStore"))
local TrackingService = require(script.Parent:WaitForChild("TrackingService"))

-- Changer ce nom repart de profils vides (utile pour un reset complet avant la sortie).
local STORE_NAME = "PlayerData"

export type Item = {
	uid: string,
	id: string, -- id de la recette / de l'objet
	rarity: string, -- id de Config/Rarities
	traits: { string }, -- ids de Config/Traits
	protected: boolean?, -- protégé par le joueur : ni vente, ni recyclage
}

export type LuckBoost = {
	bonus: number,
	expiresAt: number,
	source: string, -- id du consommable
}

export type DailyProgress = {
	lastDay: number, -- jour (UTC) de la dernière récompense : os.time() // 86400, 0 = jamais
	streak: number, -- dernier jour de la série réclamé (1 à 7)
}

export type ProfessionProgress = {
	level: number,
	xp: number, -- XP accumulée dans le niveau en cours
}

export type QuestProgress = {
	index: number, -- quête en cours dans ServerStorage/Quests (au-delà de la liste : histoire finie)
	count: number, -- avancement des buts qui se comptent
	fails: number, -- essais ratés pendant la quête : débloque les coups de pouce
	started: boolean, -- cadeau de départ donné et réplique dite
}

export type ChallengeState = {
	day: number, -- jour UTC du tirage (os.time() // 86400)
	tasks: { { id: string, count: number } }, -- Config/Challenges
	claimed: boolean, -- coffre déjà ouvert
}

-- Noms d'Enum.AnalyticsEconomyTransactionType
export type CoinKind = "Gameplay" | "TimedReward" | "Shop"

-- Les Profondeurs. Le butin en cours est dans le profil : si le joueur quitte (ou si le serveur s'arrête) pendant une
-- expédition, il en retrouve la moitié à son retour, comme quand la lanterne s'éteint.
export type DepthsProgress = {
	best: number, -- étage le plus profond
	runs: number, -- expéditions terminées
	gift: boolean, -- première lanterne offerte
	satchel: { [string]: number },
	coins: number, -- pièces trouvées pendant l'expédition en cours
}

export type Order = {
	id: string, -- ressource, intermédiaire ou objet demandé
	qty: number,
	coins: number, -- récompense, fixée à la création de la commande
	xp: number,
	client: string, -- habitant qui demande (Config/Villagers)
	readyAt: number, -- os.time à partir duquel la commande est affichée (0 = tout de suite)
}

export type Profile = {
	coins: number,
	stacks: { [string]: number },
	items: { Item },
	professions: { [string]: ProfessionProgress },
	discovered: { [string]: boolean }, -- recettes cachées découvertes
	zones: { [string]: boolean }, -- zones débloquées (la Prairie est toujours accessible)
	consumables: { [string]: number }, -- potions, parchemins (Config/Consumables)
	-- Potion de chance active : bonus additif jusqu'à expiresAt (os.time). bonus = 0 : aucune potion.
	-- Le temps court aussi hors ligne (heure réelle, comme la plupart des boosts Roblox).
	luckBoost: LuckBoost,
	daily: DailyProgress, -- récompense quotidienne
	receipts: { string }, -- derniers achats Robux traités (PurchaseId), contre le double traitement
	bagLevel: number, -- agrandissements du sac achetés (Economy.Shop.BagUpgrades)
	hintPurchases: number, -- parchemins d'indice achetés en pièces (le prix monte à chaque achat)
	hints: { [string]: { string } }, -- recette cachée -> ingrédients révélés par des parchemins d'indice
	orders: { Order }, -- commandes du village en cours (OrderService)
	equipped: { [string]: string }, -- emplacement (Pickaxe, Axe, Weapon) -> uid de l'objet équipé
	quest: QuestProgress, -- histoire (QuestService)
	best: { [string]: number }, -- maîtrise : meilleure rareté obtenue par recette (index de Config/Rarities)
	heat: number, -- chaleur de l'enclume : objets forgés depuis le dernier Épique
	journal: { { [string]: number } }, -- essais ratés à l'enclume (types de base et quantités), les plus récents d'abord
	challenges: ChallengeState, -- défis du jour (ChallengeService)
	depths: DepthsProgress, -- expéditions (DepthsService)
	badges: { [string]: boolean }, -- badges Roblox déjà donnés (AchievementService)
	worldFirsts: number, -- recettes cachées que ce joueur a trouvées avant tout le monde
	settings: Settings.Settings,
}

local function makeTemplate(): Profile
	local professions: { [string]: ProfessionProgress } = {}
	for _, profession in Professions.List do
		professions[profession.id] = { level = 1, xp = 0 }
	end
	return {
		coins = 0,
		stacks = {},
		items = {},
		professions = professions,
		discovered = {},
		zones = {},
		consumables = {},
		luckBoost = { bonus = 0, expiresAt = 0, source = "" },
		daily = { lastDay = 0, streak = 0 },
		receipts = {},
		bagLevel = 0,
		hintPurchases = 0,
		hints = {},
		orders = {},
		equipped = {},
		quest = { index = 1, count = 0, fails = 0, started = false },
		best = {},
		heat = 0,
		journal = {},
		challenges = { day = 0, tasks = {}, claimed = false },
		depths = { best = 0, runs = 0, gift = false, satchel = {}, coins = 0 },
		badges = {},
		worldFirsts = 0,
		settings = table.clone(Settings.Default),
	}
end

local realStore = ProfileStore.New(STORE_NAME, makeTemplate())
-- Essais dans Studio sans toucher à sa sauvegarde : poser l'attribut MockProfiles = true sur ServerStorage avant Play.
-- Chaque partie commence alors avec un profil vierge, jamais enregistré.
local mock = RunService:IsStudio() and ServerStorage:GetAttribute("MockProfiles") == true
local playerStore = if mock then realStore.Mock else realStore

local DataService = {}

-- Sessions ProfileStore ouvertes, par joueur. Un joueur absent de cette table n'a pas (encore) de profil.
local sessions: { [Player]: ProfileStore.Profile<Profile> } = {}

-- Met à jour les données sauvegardées avant un changement de format que Reconcile() ne sait pas faire
-- (Reconcile complète les clés du modèle, pas les éléments d'une liste comme les objets).
local function migrate(data: Profile)
	for _, item in data.items do
		if (item :: any).traits == nil then
			item.traits = {} -- objets forgés avant l'ajout des traits
		end
		-- maîtrise : les objets déjà possédés comptent
		local rarity = Rarities.ById[item.rarity]
		if rarity and rarity.index > (data.best[item.id] or -1) then
			data.best[item.id] = rarity.index
		end
	end
end

-- ===== Changements du profil =====
-- Chaque modification marque le profil « sale » ; ClientStateService envoie alors la nouvelle vue au client.
-- Les fonctions ci-dessous (addStack, addItem...) le font toutes seules ; une modification directe du profil
-- (ex. profile.discovered[id] = true) doit appeler DataService.markDirty(profile).

local owners: { [Profile]: Player } = setmetatable({}, { __mode = "k" }) :: any
local dirtyListeners: { (Player) -> () } = {}

function DataService.onDirty(listener: (Player) -> ())
	table.insert(dirtyListeners, listener)
end

function DataService.markDirty(profile: Profile)
	local player = owners[profile]
	if player then
		for _, listener in dirtyListeners do
			listener(player)
		end
	end
end

local function loadProfile(player: Player)
	local session = playerStore:StartSessionAsync(`Player_{player.UserId}`, {
		-- Abandonne si le joueur part pendant le chargement
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if session == nil then
		-- Échec (DataStore indisponible, ou session bloquée ailleurs) : on ne joue pas sans sauvegarde.
		player:Kick("Could not load your data. Please rejoin.")
		return
	end

	session:AddUserId(player.UserId) -- conformité RGPD (suppression des données sur demande)
	session:Reconcile()
	migrate(session.Data)
	session.OnSessionEnd:Connect(function()
		sessions[player] = nil
		-- La session peut se terminer parce qu'un autre serveur a pris le profil
		player:Kick("Your data was opened on another server. Please rejoin.")
	end)

	if player.Parent == Players then
		sessions[player] = session
		owners[session.Data] = player
		print(
			`[Data] Profil de {player.Name} chargé ({if mock
				then "essai, non sauvegardé"
				else ProfileStore.DataStoreState})`
		)
		DataService.markDirty(session.Data) -- première vue envoyée au client
	else
		session:EndSession() -- parti pendant le chargement
	end
end

function DataService:Init()
	Players.PlayerAdded:Connect(loadProfile)
	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			session:EndSession() -- sauvegarde finale et libération du verrou
		end
	end)
	ProfileStore.OnError:Connect(function(message: string, storeName: string, key: string)
		warn(`[Data] Erreur ProfileStore ({storeName}/{key}) : {message}`)
	end)
end

-- Session ProfileStore (sauvegarde forcée, LastSavedData) : utilisée pour les achats Robux.
function DataService.getSession(player: Player): ProfileStore.Profile<Profile>?
	return sessions[player]
end

-- Profil du joueur, ou nil s'il n'est pas encore chargé. Les modifications sont sauvegardées automatiquement.
function DataService.get(player: Player): Profile?
	local session = sessions[player]
	return if session then session.Data else nil
end

function DataService.getStack(profile: Profile, id: string): number
	return profile.stacks[id] or 0
end

function DataService.addStack(profile: Profile, id: string, qty: number)
	local newQty = DataService.getStack(profile, id) + qty
	profile.stacks[id] = if newQty > 0 then newQty else nil
	DataService.markDirty(profile)
end

function DataService.hasStacks(profile: Profile, wanted: { [string]: number }): boolean
	for id, qty in wanted do
		if DataService.getStack(profile, id) < qty then
			return false
		end
	end
	return true
end

-- Retire tout ou rien : renvoie false (sans rien retirer) s'il manque quelque chose.
function DataService.removeStacks(profile: Profile, wanted: { [string]: number }): boolean
	if not DataService.hasStacks(profile, wanted) then
		return false
	end
	for id, qty in wanted do
		DataService.addStack(profile, id, -qty)
	end
	return true
end

function DataService.addItem(profile: Profile, id: string, rarity: string, traits: { string }): Item
	local item: Item = { uid = HttpService:GenerateGUID(false), id = id, rarity = rarity, traits = traits }
	table.insert(profile.items, item)
	DataService.markDirty(profile)
	return item
end

-- kind et source servent aux mesures (TrackingService) : ex. "Shop", "BagUpgrade"
function DataService.addCoins(profile: Profile, amount: number, kind: CoinKind, source: string)
	local before = profile.coins
	profile.coins = math.max(0, before + amount)
	local player = owners[profile]
	if player then
		TrackingService.coins(player, profile.coins - before, profile.coins, kind, source)
	end
	DataService.markDirty(profile)
end

function DataService.getConsumable(profile: Profile, id: string): number
	return profile.consumables[id] or 0
end

function DataService.addConsumable(profile: Profile, id: string, qty: number)
	local newQty = DataService.getConsumable(profile, id) + qty
	profile.consumables[id] = if newQty > 0 then newQty else nil
	DataService.markDirty(profile)
end

-- Bonus permanents des pages retrouvées (Config/Secrets)
function DataService.secretBonuses(profile: Profile): Secrets.Bonuses
	return Secrets.bonuses(Recipes.secretCount(profile.discovered))
end

-- ===== Sac =====
-- Capacité : unités de ressources et d'intermédiaires (les objets finis n'y comptent pas).

function DataService.bagSize(profile: Profile): number
	local size = Economy.Bag.BaseSize
		+ profile.bagLevel * Economy.Shop.BagSlotsPerUpgrade
		+ DataService.secretBonuses(profile).bag
	local player = owners[profile]
	for _, pass in Monetization.GamePasses do
		if pass.bagMult and player and player:GetAttribute(`Pass_{pass.key}`) == true then
			size *= pass.bagMult -- attribut posé par MonetizationService
		end
	end
	return size
end

function DataService.bagUsed(profile: Profile): number
	local used = 0
	for _, qty in profile.stacks do
		used += qty
	end
	return used
end

-- Remet le profil à zéro (outils de développement).
function DataService.reset(player: Player): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	session.Data = makeTemplate()
	owners[session.Data] = player
	DataService.markDirty(session.Data)
	return true
end

return DataService
