--!strict
-- Test des objectifs : enchaînement récolte → intermédiaire → objet, niveaux, Mine, sac plein, secrets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Objective = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Objective"))

type Check = (ok: boolean, message: string) -> ()

local function recipe(id: string, minLevel: number, ingredients: { [string]: number }): Objective.Recipe
	local list = {}
	for ingredientId, qty in ingredients do
		table.insert(list, { id = ingredientId, name = ingredientId, qty = qty })
	end
	return { id = id, name = id, minLevel = minLevel, discovered = false, ingredients = list }
end

return function(check: Check)
	local view: Objective.View = {
		smithLevel = 1,
		minerLevel = 1,
		bagFull = false,
		mineOpen = false,
		mineLevel = 10,
		stacks = {},
		recipes = {
			WoodenHandle = recipe("WoodenHandle", 1, { Wood = 3 }),
			StonePickaxe = recipe("StonePickaxe", 1, { Stone = 3, WoodenHandle = 1 }),
			CopperPickaxe = recipe("CopperPickaxe", 3, { WoodenHandle = 1 }),
			IronIngot = recipe("IronIngot", 1, { Iron = 3 }),
		},
		secretsFound = 2,
		secretsTotal = 10,
		deepResources = { Iron = true },
	}
	check(Objective.next(view).title == "Gather Wood 0/3", "Objectif : première récolte")
	view.stacks = { Wood = 3 }
	check(Objective.next(view).title == "Forge: WoodenHandle", "Objectif : forger quand tout est là")
	view.recipes.WoodenHandle.discovered = true
	view.stacks = { Wood = 3, Stone = 3 }
	check(Objective.next(view).title == "Forge: WoodenHandle", "Objectif : intermédiaire manquant d'abord")
	view.stacks = { WoodenHandle = 1, Stone = 1 }
	check(Objective.next(view).title == "Gather Stone 1/3", "Objectif : ressource manquante")
	view.recipes.StonePickaxe.discovered = true
	check(Objective.next(view).title == "Reach Smith level 3", "Objectif : niveau de Forgeron")
	view.recipes.CopperPickaxe.discovered = true
	check(Objective.next(view).title == "Reach Miner level 10", "Objectif : niveau de Mineur pour la Mine")
	view.minerLevel = 10
	check(Objective.next(view).target.kind == "Mine", "Objectif : entrer dans la Mine")
	view.mineOpen = true
	check(Objective.next(view).title == "Gather Iron 0/3", "Objectif : récolter du fer")
	view.recipes.IronIngot.discovered = true
	check(Objective.next(view).target.kind == "Npc", "Objectif : chercher les secrets")
	view.tracked = "StonePickaxe"
	check(Objective.next(view).title == "Gather Stone 1/3", "Objectif : recette suivie")
	view.tracked = nil
	view.stacks = { Wood = 4 }
	view.quest =
		{ title = "Handles", detail = "", have = 0, wanted = 2, goal = { kind = "Forge", id = "WoodenHandle" } }
	check(Objective.next(view).title == "Gather Wood 4/6", "Quête : quantité multipliée")
	view.quest = { title = "Meet", detail = "", have = 0, wanted = 1, goal = { kind = "Talk", id = "Bram" } }
	check(Objective.next(view).target.kind == "Npc", "Quête : parler à un habitant")
	view.quest = { title = "Wood", detail = "", have = 2, wanted = 6, goal = { kind = "Gather", id = "Wood" } }
	check(Objective.next(view).title == "Wood 2/6", "Quête : récolte avec son avancement")
	view.bagFull = true
	check(Objective.next(view).title == "Empty your bag", "Quête : sac plein avant de récolter")
	view.quest = { title = "Meet", detail = "", have = 0, wanted = 1, goal = { kind = "Talk", id = "Bram" } }
	check(Objective.next(view).title == "Meet", "Quête : parler reste possible sac plein")
	view.quest = nil
	view.stacks = {}
	check(Objective.next(view).title == "Empty your bag", "Objectif : sac plein en priorité")
end
