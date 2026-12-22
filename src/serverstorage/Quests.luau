--!strict
-- L'histoire de la Grande Enclume, en quêtes (une seule à la fois, dans l'ordre).
-- Dans ServerStorage : certaines étapes parlent d'une recette cachée. Le client ne reçoit que la quête en cours,
-- et jamais la solution d'un secret (seulement les énigmes et les coups de pouce écrits ici).
--
-- Le maître forgeron Aldric a disparu, la Grande Enclume du village s'est éteinte. Le joueur est le nouvel
-- apprenti de Bram. Chaque recette cachée est une page perdue du livre d'Aldric : la retrouver rallume l'Enclume.

export type Goal =
	{ kind: "Talk", id: string } -- parler à un habitant
	| { kind: "Gather", id: string, qty: number } -- récolter (compté depuis le début de la quête)
	| { kind: "Forge", id: string, qty: number } -- forger une recette connue
	| { kind: "Secrets", qty: number } -- nombre de recettes cachées découvertes
	| { kind: "Visit", id: string } -- s'approcher d'un lieu (tag de la map)
	| { kind: "Sell" }
	| { kind: "Deliver" }
	| { kind: "Level", id: string, qty: number }
	| { kind: "Zone", id: string }

export type Quest = {
	id: string,
	chapter: number,
	title: string,
	detail: string,
	goal: Goal,
	target: { kind: string, id: string? }?, -- repère à l'écran (déduit du but sinon)
	talk: { string }?, -- but « Talk » : ce que dit l'habitant quand on lui parle (la quête est alors finie)
	say: { string }?, -- ce que dit Bram au début de la quête
	gift: { [string]: number }?, -- donné quand la quête commence (ressources)
	hints: { string }?, -- coups de pouce, après chaque essai raté à l'enclume
	-- récompenses
	coins: number?,
	xp: { [string]: number }?,
	consumables: { [string]: number }?,
	stacks: { [string]: number }?,
}

local Quests = {}

Quests.Chapters = table.freeze({
	"The Cold Anvil",
	"Copper and Fire",
	"Into the Deep",
	"The Lost Pages",
})

local list: { Quest } = {
	-- ===== Chapitre 1 : le but du jeu en quelques minutes =====
	{
		id = "MeetBram",
		chapter = 1,
		title = "Meet Bram",
		detail = "The blacksmith is waiting at the Forge",
		goal = { kind = "Talk", id = "Bram" },
		talk = {
			"So you're the new apprentice! I'm Bram. Welcome to Anvil Village.",
			"Our Great Anvil went cold the day Master Aldric vanished. His recipe book was torn apart: 10 pages, all lost.",
			"Find those secret recipes and the Anvil will burn again. But first, let's teach you the trade.",
		},
		coins = 25,
	},
	{
		id = "FirstWood",
		chapter = 1,
		title = "Gather wood",
		detail = "Hit a tree and aim at the glowing mark",
		goal = { kind = "Gather", id = "Wood", qty = 6 },
		say = {
			"Bring me some wood from the meadow behind the Forge. Aim at the glowing mark on the trunk: it hits harder!",
		},
		coins = 20,
		xp = { Miner = 10 },
	},
	{
		id = "FirstStone",
		chapter = 1,
		title = "Gather stone",
		detail = "Break the grey rocks",
		goal = { kind = "Gather", id = "Stone", qty = 3 },
		say = { "Good arms! Now some stone. There are rocks in the same meadow." },
		coins = 20,
		xp = { Miner = 10 },
	},
	{
		id = "FirstHandle",
		chapter = 1,
		title = "Forge 2 Wooden Handles",
		detail = "Use the anvil at the Forge",
		goal = { kind = "Forge", id = "WoodenHandle", qty = 2 },
		say = { "Come to my anvil. Pick a recipe on the left, then hit FORGE. Easy!" },
		coins = 25,
	},
	{
		id = "FirstPickaxe",
		chapter = 1,
		title = "Forge a Stone Pickaxe",
		detail = "Every item rolls a rarity. Good luck!",
		goal = { kind = "Forge", id = "StonePickaxe", qty = 1 },
		say = { "Now a real tool. The anvil decides its rarity, from Common to Mythic. Higher level, better luck!" },
		coins = 40,
	},
	{
		id = "TheSecret",
		chapter = 1,
		title = "Hear Bram's secret",
		detail = "He found something in Aldric's workshop",
		goal = { kind = "Talk", id = "Bram" },
		talk = {
			'Look at this: a burnt scrap from Aldric\'s book! It says: "Nothing is ever lost in a forge."',
			"It must be a secret recipe. No one will give you the answer: you have to GUESS it.",
			"Take my 10 Debris, open the EXPERIMENT tab of the anvil and try. When it glows, you are close!",
		},
		coins = 25,
	},
	{
		id = "FirstSecret",
		chapter = 1,
		title = "Guess the secret recipe",
		detail = '"Nothing is ever lost in a forge."',
		goal = { kind = "Secrets", qty = 1 },
		target = { kind = "Tag", id = "Workbench" },
		gift = { Debris = 10, WoodenHandle = 1 },
		hints = {
			'Bram: "Hmm. What do we usually throw away in a forge?"',
			'Bram: "All that Debris must be good for something. ALL of it."',
			'Bram: "10 Debris... and every blade needs a handle, doesn\'t it?"',
		},
		coins = 150,
	},
	{
		id = "GreatAnvil",
		chapter = 1,
		title = "See the Great Anvil",
		detail = "Your first page lit a rune, in the village center",
		goal = { kind = "Visit", id = "GreatAnvil" },
		say = {
			"By my beard, you did it! A rune just lit up on the Great Anvil. Go and see it!",
			"Every page gives you a power for life. And each secret item can do something no other item does.",
		},
		consumables = { HintScroll = 1 },
	},
	{
		id = "FirstSale",
		chapter = 1,
		title = "Sell something to Mira",
		detail = "The Merchant buys ore and forged items",
		goal = { kind = "Sell" },
		target = { kind = "Tag", id = "Merchant" },
		say = { "You need coins for a bigger bag and Hint Scrolls. Mira, the Merchant, buys everything." },
		coins = 50,
	},
	{
		id = "FirstOrder",
		chapter = 1,
		title = "Deliver a village order",
		detail = "Orders pay much better than the Merchant",
		goal = { kind = "Deliver" },
		target = { kind = "Tag", id = "Orders" },
		say = { "Folks post their orders on the board next to the Great Anvil. They pay well!" },
		coins = 50,
		consumables = { MinorLuckPotion = 1 },
	},

	-- ===== Chapitre 2 : le cuivre, jusqu'à la porte de la Mine =====
	{
		id = "CopperIngots",
		chapter = 2,
		title = "Forge 3 Copper Ingots",
		detail = "Copper waits in the canyon",
		goal = { kind = "Forge", id = "CopperIngot", qty = 3 },
		say = { "Time for metal. The copper veins are in the canyon, south-east of the village." },
		coins = 60,
	},
	{
		id = "CopperPickaxe",
		chapter = 2,
		title = "Forge a Copper Pickaxe",
		detail = "Rocks will break much faster",
		goal = { kind = "Forge", id = "CopperPickaxe", qty = 1 },
		coins = 100,
		xp = { Blacksmith = 40 },
	},
	{
		id = "CopperAxe",
		chapter = 2,
		title = "Forge a Copper Axe",
		detail = "The right tool for wood",
		goal = { kind = "Forge", id = "CopperAxe", qty = 1 },
		coins = 100,
	},
	{
		id = "Miner10",
		chapter = 2,
		title = "Reach Miner level 10",
		detail = "Break anything: the Deep Mine will open",
		goal = { kind = "Level", id = "Miner", qty = 10 },
		say = { "Aldric was last seen going down the Deep Mine. You're not ready yet. Get stronger!" },
		coins = 250,
	},
	{
		id = "EnterMine",
		chapter = 2,
		title = "Enter the Deep Mine",
		detail = "Follow the north road",
		goal = { kind = "Zone", id = "DeepMine" },
		consumables = { HintScroll = 1 },
	},

	-- ===== Chapitre 3 : la Mine profonde =====
	{
		id = "IronIngots",
		chapter = 3,
		title = "Forge 3 Iron Ingots",
		detail = "Iron veins are long to break. Hold on!",
		goal = { kind = "Forge", id = "IronIngot", qty = 3 },
		say = { "Iron! Aldric's notes speak of alloys and of a true smith's own tool. Keep experimenting." },
		coins = 200,
	},
	{
		id = "IronPickaxe",
		chapter = 3,
		title = "Forge an Iron Pickaxe",
		detail = "You will feel the difference",
		goal = { kind = "Forge", id = "IronPickaxe", qty = 1 },
		coins = 300,
	},
	{
		id = "ThreePages",
		chapter = 3,
		title = "Find 3 lost pages",
		detail = "Ask Olga for rumors, use Hint Scrolls, experiment",
		goal = { kind = "Secrets", qty = 3 },
		target = { kind = "Npc", id = "Olga" },
		say = { "The Anvil is getting warmer. Olga, at the tavern, hears every rumor. Go and ask her." },
		coins = 500,
		consumables = { MinorLuckPotion = 1 },
	},
	{
		id = "SilverPickaxe",
		chapter = 3,
		title = "Forge a Silver Pickaxe",
		detail = "The best pickaxe anyone knows",
		goal = { kind = "Forge", id = "SilverPickaxe", qty = 1 },
		coins = 600,
	},

	-- ===== Chapitre 4 : les pages perdues =====
	{
		id = "SixPages",
		chapter = 4,
		title = "Find 6 lost pages",
		detail = "Quartz, silver, ancient shards... mix them!",
		goal = { kind = "Secrets", qty = 6 },
		target = { kind = "Npc", id = "Olga" },
		say = { "Six pages, and the flame will be back. Aldric knew how to use what the earth hides." },
		coins = 1500,
		consumables = { HintScroll = 2 },
	},
	{
		id = "AllPages",
		chapter = 4,
		title = "Relight the Great Anvil",
		detail = "Find all 10 lost pages",
		goal = { kind = "Secrets", qty = 10 },
		target = { kind = "Npc", id = "Olga" },
		say = { "Only the hardest pages are left. When the last rune lights up, you will be the new Master." },
		coins = 5000,
		consumables = { LuckPotion = 1 },
	},
}

for _, quest in list do
	table.freeze(quest)
end
Quests.List = table.freeze(list)

-- Dernier mot de Bram quand l'histoire est finie
Quests.Epilogue = "The Great Anvil burns again, Master! Now make it sing: a Mythic is waiting for you."

return table.freeze(Quests)
