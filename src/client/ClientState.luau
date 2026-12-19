--!strict
-- Dernière vue du profil envoyée par le serveur (ClientStateService). En lecture seule côté client :
-- l'interface affiche ces données, et toute action passe par un remote vérifié par le serveur.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Stack = {
	id: string, -- « Copper_Pure »
	baseId: string, -- « Copper »
	name: string, -- « Pure Copper »
	qty: number,
	variant: string, -- Normal, Pure, Ancient
	luckPerUnit: number,
	category: string, -- Resource ou Intermediate
	icon: string?,
}

export type Item = {
	uid: string,
	id: string,
	name: string,
	category: string,
	rarity: string,
	traits: { string },
	icon: string?,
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
}

export type State = {
	coins: number,
	professions: { [string]: Profession },
	stacks: { Stack },
	items: { Item },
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

local listeners: { (State) -> () } = {}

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
	ClientState.current = state
	for _, listener in listeners do
		task.spawn(listener, state)
	end
end)

return ClientState
