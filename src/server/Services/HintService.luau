--!strict
-- Parchemin d'indice : révèle un ingrédient (type ET quantité) d'une recette cachée pas encore découverte.
-- On continue la recette déjà entamée ; sinon on prend la plus accessible (niveau requis le plus bas).
-- Le client ne reçoit QUE les ingrédients révélés et l'énigme de la recette (recipe.hint) : ni son nom,
-- ni son id, ni les autres ingrédients (règle « les recettes cachées ne quittent pas le serveur »).

local ServerStorage = game:GetService("ServerStorage")

local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))

export type HintView = {
	riddle: string,
	revealed: { { id: string, qty: number } },
	slots: number, -- nombre de types d'ingrédients de la recette (3 au plus)
}

local HintService = {}

local function sortedIngredients(recipe: Recipes.Recipe): { string }
	local ids = {}
	for id in recipe.ingredients do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

-- Recettes cachées non découvertes, la plus accessible d'abord.
local function candidates(profile: DataService.Profile): { Recipes.Recipe }
	local list = {}
	for _, recipe in Recipes.List do
		if recipe.hidden and not profile.discovered[recipe.id] then
			table.insert(list, recipe)
		end
	end
	table.sort(list, function(a, b)
		if a.minLevel ~= b.minLevel then
			return a.minLevel < b.minLevel
		end
		return a.id < b.id
	end)
	return list
end

-- Révèle un ingrédient. Renvoie false si tout est déjà révélé ou découvert (le parchemin n'est pas consommé).
function HintService.reveal(profile: DataService.Profile): boolean
	local list = candidates(profile)
	local target: Recipes.Recipe? = nil
	-- 1. Une recette déjà entamée et pas complète
	for _, recipe in list do
		local revealed = profile.hints[recipe.id]
		if revealed and #revealed < #sortedIngredients(recipe) then
			target = recipe
			break
		end
	end
	-- 2. Sinon la plus accessible sans indice
	if not target then
		for _, recipe in list do
			if not profile.hints[recipe.id] then
				target = recipe
				break
			end
		end
	end
	if not target then
		return false
	end
	local revealed = profile.hints[target.id] or {}
	for _, id in sortedIngredients(target) do
		if not table.find(revealed, id) then
			table.insert(revealed, id)
			break
		end
	end
	profile.hints[target.id] = revealed
	DataService.markDirty(profile)
	return true
end

-- Rumeur d'un habitant : l'énigme d'une recette cachée pas encore découverte, parmi les `pool` plus accessibles.
-- Elle est notée dans le livre (indice sans ingrédient révélé). Renvoie l'énigme et si elle est nouvelle.
-- `pick` : nombre dans [0, 1[ choisi par l'appelant.
function HintService.rumor(profile: DataService.Profile, pick: number, pool: number): (string?, boolean)
	local list = {}
	for _, recipe in candidates(profile) do
		if recipe.hint and #list < pool then
			table.insert(list, recipe)
		end
	end
	if #list == 0 then
		return nil, false
	end
	local recipe = list[math.min(#list, 1 + math.floor(pick * #list))]
	local isNew = profile.hints[recipe.id] == nil
	if isNew then
		profile.hints[recipe.id] = {}
		DataService.markDirty(profile)
	end
	return recipe.hint, isNew
end

-- Indices visibles par le client (recettes cachées pas encore découvertes seulement).
function HintService.view(profile: DataService.Profile): { HintView }
	local views = {}
	for _, recipe in candidates(profile) do
		local revealed = profile.hints[recipe.id]
		if revealed then
			local ingredients = {}
			for _, id in revealed do
				table.insert(ingredients, { id = id, qty = recipe.ingredients[id] })
			end
			table.insert(views, {
				riddle = recipe.hint or "",
				revealed = ingredients,
				slots = #sortedIngredients(recipe),
			})
		end
	end
	return views
end

return HintService
