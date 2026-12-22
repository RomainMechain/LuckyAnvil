--!strict
-- Ce que le joueur vient d'obtenir et n'a pas encore regardé : badges « NEW » du sac et du livre, pastilles rouges
-- des boutons du HUD. Uniquement visuel, et remis à zéro à chaque connexion : rien n'est sauvegardé.
-- Clés : « item:uid », « stack:id », « boost:id », « recipe:id », « hint:énigme ».

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Novelty = {}

local seen: { [string]: boolean }? = nil -- nil tant que la première vue n'est pas arrivée
local fresh: { [string]: boolean } = {}
local listeners: { () -> () } = {}

local function notify()
	for _, listener in listeners do
		task.spawn(listener)
	end
end

local function keysOf(state: ClientState.State): { string }
	local keys: { string } = {}
	for _, item in state.items do
		table.insert(keys, `item:{item.uid}`)
	end
	for _, stack in state.stacks do
		table.insert(keys, `stack:{stack.id}`)
	end
	for _, consumable in state.consumables do
		table.insert(keys, `boost:{consumable.id}`)
	end
	local level = ClientState.level("Blacksmith")
	for _, entry in state.book.entries do
		if entry.minLevel <= level then
			table.insert(keys, `recipe:{entry.id}`) -- une recette devient nouvelle quand on peut enfin la forger
		end
	end
	for _, hint in state.hints do
		table.insert(keys, `hint:{hint.riddle}`)
	end
	return keys
end

function Novelty.isNew(key: string): boolean
	return fresh[key] == true
end

-- Nombre de nouveautés d'une famille (« item: », « recipe: »...)
function Novelty.count(prefix: string): number
	local total = 0
	for key in fresh do
		if string.sub(key, 1, #prefix) == prefix then
			total += 1
		end
	end
	return total
end

function Novelty.clear(key: string)
	if fresh[key] then
		fresh[key] = nil
		notify()
	end
end

-- Oublie toute une famille (fenêtre refermée)
function Novelty.clearAll(prefix: string)
	local changed = false
	for key in table.clone(fresh) do
		if string.sub(key, 1, #prefix) == prefix then
			fresh[key] = nil
			changed = true
		end
	end
	if changed then
		notify()
	end
end

function Novelty.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

ClientState.onChanged(function(state)
	local first = seen == nil
	local known = seen or {}
	seen = known
	local present: { [string]: boolean } = {}
	for _, key in keysOf(state) do
		present[key] = true
		if not known[key] then
			known[key] = true
			if not first then
				fresh[key] = true
			end
		end
	end
	for key in table.clone(fresh) do
		if not present[key] then
			fresh[key] = nil -- vendu, recyclé ou utilisé avant d'avoir été regardé
		end
	end
	notify()
end)

return Novelty
