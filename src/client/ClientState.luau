--!strict
-- Dernière vue du profil envoyée par le serveur (ClientStateService). En lecture seule côté client :
-- l'interface affiche ces données, et toute action passe par un remote vérifié par le serveur.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Settings = require(Config:WaitForChild("Settings"))
local ServerLuck = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerLuck"))

export type Stack = {
	id: string, -- « Copper_Pure »
	baseId: string, -- « Copper »
	name: string, -- « Pure Copper »
	qty: number,
	variant: string, -- Normal, Pure, Ancient
	luckPerUnit: number,
	category: string, -- Resource ou Intermediate
	icon: string?,
	price: number, -- prix de vente d'une unité chez le marchand
}

export type Item = {
	uid: string,
	id: string,
	name: string,
	category: string,
	rarity: string,
	traits: { string },
	icon: string?,
	price: number, -- prix de vente chez le marchand
	locked: boolean, -- objet équipé ou protégé : invendable
	slot: string?, -- Pickaxe, Axe, Weapon (nil : non équipable)
	damage: number, -- dégâts par coup (base × rareté × traits)
	equipped: boolean,
	power: string?, -- pouvoir unique (objets cachés et exclusifs)
	salvageable: boolean,
	reforge: { coins: number, debris: number }?, -- prix d'une reforge (nil : pas de traits)
	protected: boolean, -- protégé par le joueur (bouton PROTECT du sac)
}

export type Quest = {
	index: number,
	total: number,
	chapter: number,
	chapterName: string,
	id: string,
	title: string,
	detail: string,
	have: number,
	wanted: number,
	goal: { kind: string, id: string? },
	target: { kind: string, id: string? }?,
	rewards: { coins: number, items: { { id: string, name: string, qty: number } } },
}

-- Une page du livre d'Aldric : tant qu'elle n'est pas trouvée, le client ne sait que qui l'a trouvée en premier
export type Page = { found: boolean, name: string?, power: string?, first: string? }

export type SecretsView = {
	count: number,
	total: number,
	pages: { Page },
	bonuses: { luck: number, harvest: number, bag: number, sell: number, title: string? },
}

export type Consumable = {
	id: string,
	name: string,
	description: string,
	qty: number,
	usable: boolean,
	icon: string?,
}

export type LuckBoost = {
	bonus: number,
	remaining: number, -- secondes restantes à la réception de la vue
	name: string,
}

export type DailyReward = {
	day: number,
	coins: number?,
	item: string?,
	amount: number?,
	name: string?,
	icon: string?,
	rarity: string?, -- objet exclusif
	description: string?,
}

export type Daily = {
	day: number, -- jour de la série à réclamer (ou réclamé aujourd'hui)
	available: boolean,
	streak: number,
	secondsToReset: number, -- à la réception de la vue
	rewards: { DailyReward },
}

export type Profession = {
	level: number,
	xp: number,
	xpToNext: number,
	title: string?,
}

export type Ingredient = {
	id: string,
	name: string,
	qty: number,
	icon: string?,
}

export type BookEntry = {
	id: string,
	name: string,
	category: string,
	description: string,
	minLevel: number,
	hidden: boolean,
	discovered: boolean,
	ingredients: { Ingredient },
	icon: string?,
	power: string?,
	minRarity: string?, -- rareté minimale garantie
	best: number?, -- maîtrise : index de la meilleure rareté obtenue
}

export type Hint = {
	riddle: string,
	revealed: { Ingredient },
	slots: number, -- nombre de types d'ingrédients de la recette
}

-- Essai raté à l'enclume. close : proche d'une recette cachée encore inconnue
export type Try = { items: { Ingredient }, close: boolean }

export type Challenge = { group: string, title: string, target: string?, have: number, wanted: number }

export type ChallengesView = {
	tasks: { Challenge },
	claimed: boolean, -- coffre du jour déjà ouvert
	taskCoins: number,
	chestCoins: number,
	secondsToReset: number,
}

export type Order = {
	index: number,
	id: string,
	name: string,
	icon: string?,
	category: string,
	qty: number,
	have: number, -- quantité que le joueur peut livrer
	coins: number,
	xp: number,
	client: string,
	wait: number, -- secondes avant l'arrivée de la commande (0 = disponible)
}

export type State = {
	coins: number,
	professions: { [string]: Profession },
	stacks: { Stack },
	items: { Item },
	consumables: { Consumable },
	luckBoost: LuckBoost?,
	gearLuck: number, -- bonus de chance de l'équipement (Talisman)
	firstItem: boolean, -- premier objet : rareté minimale garantie (Economy.Craft.FirstItemRarity)
	rerollCommon: number, -- chance de relancer un tirage Commun (Talisman)
	secretLuck: number, -- bonus permanent des pages retrouvées
	heat: number, -- chance ajoutée par la chaleur de l'enclume
	effects: { swingSpeed: number, oreSense: boolean },
	quest: Quest?, -- nil : histoire finie
	secrets: SecretsView,
	settings: Settings.Settings,
	daily: Daily,
	bag: { used: number, size: number }, -- unités de ressources et d'intermédiaires / capacité
	shop: { BagUpgrade: number?, MinorLuckPotion: number, HintScroll: number }, -- prix de la boutique
	hints: { Hint }, -- indices des parchemins (recettes cachées pas encore découvertes)
	challenges: ChallengesView,
	depths: { best: number, runs: number }, -- expéditions dans les Profondeurs
	journal: { Try }, -- essais ratés, du plus récent au plus ancien
	zones: { [string]: boolean }, -- zones débloquées
	orders: { Order }, -- commandes du village
	equipped: { [string]: string }, -- emplacement -> uid de l'objet équipé
	book: {
		entries: { BookEntry },
		total: number,
		discoveredCount: number,
		hiddenTotal: number,
		hiddenDiscovered: number,
	},
}

local ClientState = {}

ClientState.current = nil :: State?

local receivedAt = os.clock() -- moment de réception de la dernière vue (décompte de la potion)

local listeners: { (State) -> () } = {}

local function notify()
	local state = ClientState.current
	if state then
		for _, listener in listeners do
			task.spawn(listener, state)
		end
	end
end

-- Appelle `listener` à chaque nouvelle vue (et tout de suite si une vue existe déjà).
function ClientState.onChanged(listener: (State) -> ())
	table.insert(listeners, listener)
	if ClientState.current then
		task.spawn(listener, ClientState.current)
	end
end

function ClientState.level(professionId: string): number
	local state = ClientState.current
	local profession = state and state.professions[professionId]
	return if profession then profession.level else 1
end

-- Potion de chance active : bonus et secondes restantes (0, 0 sans potion), décomptés localement.
function ClientState.luckBoost(): (number, number)
	local state = ClientState.current
	local boost = state and state.luckBoost
	if not boost then
		return 0, 0
	end
	local remaining = boost.remaining - (os.clock() - receivedAt)
	if remaining <= 0 then
		return 0, 0
	end
	return boost.bonus, remaining
end

-- Bonus de chance propre au joueur, hors ingrédients et potion : équipement, pages retrouvées, chaleur de l'enclume
function ClientState.personalLuck(): number
	local state = ClientState.current
	return if state then state.gearLuck + state.secretLuck + state.heat else 0
end

-- Même chose, avec la chance offerte à tout le serveur
function ClientState.steadyLuck(): number
	return ClientState.personalLuck() + (ServerLuck.current())
end

-- Index de la rareté minimale garantie au prochain tirage (recette, premier objet du joueur)
function ClientState.minRarity(recipeRarity: string?): number
	local state = ClientState.current
	local index = if recipeRarity then Rarities.ById[recipeRarity].index else 0
	if state and state.firstItem then
		index = math.max(index, Rarities.ById[Economy.Craft.FirstItemRarity].index)
	end
	return index
end

-- Recette suivie (bouton TRACK du livre) : devient l'objectif jusqu'à ce qu'elle soit forgée
ClientState.tracked = nil :: string?

function ClientState.track(recipeId: string?)
	ClientState.tracked = recipeId
	notify()
end

-- Bonus de chance de l'équipement
function ClientState.gearLuck(): number
	local state = ClientState.current
	return if state then state.gearLuck else 0
end

-- Récompense quotidienne, avec le passage à minuit (UTC) décompté localement :
-- jour à afficher, disponible ou non, secondes avant le prochain jour.
function ClientState.daily(): (number, boolean, number)
	local state = ClientState.current
	if not state then
		return 1, false, 0
	end
	local daily = state.daily
	local remaining = daily.secondsToReset - (os.clock() - receivedAt)
	if daily.available then
		return daily.day, true, remaining
	end
	if remaining <= 0 then
		-- Minuit est passé depuis la dernière vue : la récompense suivante est disponible
		return daily.day % #daily.rewards + 1, true, remaining + 86400
	end
	return daily.day, false, remaining
end

-- « 5:02:09 »
function ClientState.formatClock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d:%02d", s // 3600, (s // 60) % 60, s % 60)
end

-- « 9:05 »
function ClientState.formatDuration(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

function ClientState.stack(id: string): Stack?
	local state = ClientState.current
	if not state then
		return nil
	end
	for _, stack in state.stacks do
		if stack.id == id then
			return stack
		end
	end
	return nil
end

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateUpdated") :: RemoteEvent
remote.OnClientEvent:Connect(function(state: State)
	receivedAt = os.clock()
	ClientState.current = state
	notify()
end)

-- La chance du serveur change aussi les chances affichées : au début du boost et à sa fin
workspace:GetAttributeChangedSignal("ServerLuckUntil"):Connect(function()
	notify()
	local _, remaining = ServerLuck.current()
	task.delay(remaining + 0.2, notify)
end)

return ClientState
