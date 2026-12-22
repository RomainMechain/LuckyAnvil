--!strict
-- Prochain objectif du joueur : fonction pure, calculée à partir de la vue du profil. Rien n'est sauvegardé :
-- l'objectif découle de ce que le joueur a déjà forgé, il est donc toujours à jour, même après une absence.

export type Ingredient = { id: string, name: string, qty: number }
export type Recipe = { id: string, name: string, minLevel: number, discovered: boolean, ingredients: { Ingredient } }

export type View = {
	smithLevel: number,
	minerLevel: number,
	bagFull: boolean,
	mineOpen: boolean, -- Mine profonde débloquée
	mineLevel: number, -- niveau de Mineur demandé par la Mine
	stacks: { [string]: number }, -- quantités par type de base (variantes comprises)
	recipes: { [string]: Recipe }, -- recettes connues
	secretsFound: number,
	secretsTotal: number,
	deepResources: { [string]: boolean }, -- ressources de la Mine profonde
}

export type Target =
	{ kind: "Resource", id: string } -- le lieu ou le nœud le plus proche
	| { kind: "Tag", id: string } -- Workbench, Merchant
	| { kind: "Mine" } -- porte de la Mine
	| { kind: "Npc", id: string }

export type Objective = {
	title: string,
	detail: string,
	progress: number?, -- 0..1
	target: Target,
}

local Objective = {}

-- Ordre conseillé : chaque étape donne envie de la suivante
local PATH = {
	"WoodenHandle",
	"StonePickaxe",
	"CopperIngot",
	"CopperDagger",
	"CopperPickaxe",
	"CopperAxe",
	"CopperSword",
	"IronIngot",
	"IronPickaxe",
	"IronSword",
	"CutQuartz",
	"SilverIngot",
	"SilverPickaxe",
	"SilverSword",
}
Objective.Path = PATH

type Need = { id: string, name: string, have: number, total: number }

-- Ce qu'il manque pour forger `recipe` : ressources brutes à récolter, puis intermédiaires à forger
local function missing(view: View, recipe: Recipe): (Need?, Recipe?)
	local left = table.clone(view.stacks)
	local raw: { [string]: Need } = {}
	local order: { string } = {}
	local craft: Recipe? = nil
	local function need(id: string, name: string, qty: number)
		local have = math.min(left[id] or 0, qty)
		left[id] = (left[id] or 0) - have
		local sub = view.recipes[id]
		if sub then
			if qty > have then
				for _, ingredient in sub.ingredients do
					need(ingredient.id, ingredient.name, ingredient.qty * (qty - have))
				end
				craft = craft or sub -- le plus profond d'abord
			end
		else
			local entry = raw[id]
			if not entry then
				entry = { id = id, name = name, have = 0, total = 0 }
				raw[id] = entry
				table.insert(order, id)
			end
			entry.have += have
			entry.total += qty
		end
	end
	for _, ingredient in recipe.ingredients do
		need(ingredient.id, ingredient.name, ingredient.qty)
	end
	for _, id in order do
		if raw[id].have < raw[id].total then
			return raw[id], nil
		end
	end
	return nil, craft
end

function Objective.next(view: View): Objective
	if view.bagFull then
		return {
			title = "Empty your bag",
			detail = "Sell at the Merchant, or forge something",
			target = { kind = "Tag", id = "Merchant" },
		}
	end
	for _, id in PATH do
		local recipe = view.recipes[id]
		if not recipe or recipe.discovered then
			continue
		end
		local raw, craft = missing(view, recipe)
		if raw and view.deepResources[raw.id] and not view.mineOpen then
			if view.minerLevel < view.mineLevel then
				return {
					title = `Reach Miner level {view.mineLevel}`,
					detail = "Break ore to open the Deep Mine",
					progress = view.minerLevel / view.mineLevel,
					target = { kind = "Resource", id = "Copper" },
				}
			end
			return {
				title = "Enter the Deep Mine",
				detail = "Iron, silver and quartz await",
				target = { kind = "Mine" },
			}
		end
		if view.smithLevel < recipe.minLevel then
			return {
				title = `Reach Smith level {recipe.minLevel}`,
				detail = `Forge anything to unlock the {recipe.name}`,
				progress = view.smithLevel / recipe.minLevel,
				target = { kind = "Tag", id = "Workbench" },
			}
		end
		if raw then
			return {
				title = `Gather {raw.name} {raw.have}/{raw.total}`,
				detail = `To forge: {recipe.name}`,
				progress = raw.have / raw.total,
				target = { kind = "Resource", id = raw.id },
			}
		end
		local wanted = craft or recipe
		return {
			title = `Forge: {wanted.name}`,
			detail = if craft then `Needed for the {recipe.name}` else "You have everything you need!",
			target = { kind = "Tag", id = "Workbench" },
		}
	end
	return {
		title = `Secret recipes {view.secretsFound}/{view.secretsTotal}`,
		detail = "Ask Olga at the tavern for rumors",
		progress = view.secretsFound / math.max(1, view.secretsTotal),
		target = { kind = "Npc", id = "Olga" },
	}
end

return Objective
