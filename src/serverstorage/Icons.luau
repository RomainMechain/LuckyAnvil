--!strict
-- Icônes des ressources et objets, affichées dans l'interface : id de l'objet → "rbxassetid://<id>".
-- Ce module est côté serveur : le client reçoit l'icône avec chaque objet de son inventaire ou de son livre,
-- ce qui évite d'exposer la liste des objets cachés.
--
-- Pour remplir : dans Studio, View > Asset Manager > Bulk Import, importe les PNG de assets/icones_ui/,
-- puis clic droit sur chaque image > Copy ID, et colle ici "rbxassetid://<ID>".
-- Une chaîne vide = pas encore d'icône : l'interface affiche une tuile de remplacement.

local Icons: { [string]: string } = {
	-- Ressources
	Wood = "rbxassetid://111441792197340",
	Stone = "rbxassetid://105839636766381",
	Copper = "rbxassetid://76114535146528",
	Iron = "rbxassetid://111508336841377",
	Quartz = "rbxassetid://89520641207327",
	Silver = "rbxassetid://119142856829012",
	AncientShard = "rbxassetid://127434579724276", -- EclatAncien.png
	Debris = "rbxassetid://92072067476175", -- Debris.png

	-- Intermédiaires
	WoodenHandle = "rbxassetid://93209344246862", -- MancheEnBois.png
	CopperIngot = "rbxassetid://78134730348833", -- Lingot_Cuivre.png
	IronIngot = "rbxassetid://105992492830802", -- Lingot_Fer_lame.png
	SilverIngot = "rbxassetid://98652433295735", -- Lingot_Argent.png
	CutQuartz = "rbxassetid://134224151025481", -- QuartzTaille.png
	LightSteel = "rbxassetid://102094602334386", -- AcierLeger.png

	-- Outils
	StonePickaxe = "rbxassetid://97836756562256",
	CopperPickaxe = "rbxassetid://129758390538930", -- PiocheEnCuivre.png
	CopperAxe = "rbxassetid://130075743827295",
	IronPickaxe = "rbxassetid://98797455185548", -- PiocheEnFer.png
	SilverPickaxe = "rbxassetid://109498241014631",
	SmithsHammer = "rbxassetid://101144096411344", -- MarteauDuForgeron.png
	ProspectorsPickaxe = "rbxassetid://91704003729673",
	AncientPickaxe = "rbxassetid://102515411931628", -- PiocheAncienne.png

	-- Armes et bijou
	WoodenSword = "rbxassetid://96845920795908",
	StoneMace = "rbxassetid://127433580743180",
	CopperDagger = "rbxassetid://99983002272350",
	CopperSword = "rbxassetid://106106108359239", -- EpeeEnCuivre.png
	WoodenShield = "rbxassetid://112216487665712",
	IronSword = "rbxassetid://100455859379792", -- EpeeEnFer.png
	IronSpear = "rbxassetid://139112298615965",
	IronWarAxe = "rbxassetid://125217454265703",
	IronShield = "rbxassetid://108868353784304", -- BouclierEnFer.png
	SilverSword = "rbxassetid://120499644001238",
	SteelBlade = "rbxassetid://112128828923782", -- LameDAcier.png
	DebrisDagger = "rbxassetid://105270355522481",
	LuckTalisman = "rbxassetid://104803540433052", -- TalismanDeChance.png
	BimetalSword = "rbxassetid://81868182470234", -- EpeeBimetal.png
	QuartzSword = "rbxassetid://113784620169603", -- EpeeDeQuartz.png
	AncientBlade = "rbxassetid://130229800785709", -- LameAncienne.png

	-- Récompense quotidienne
	LuckyPickaxe = "rbxassetid://120520694787669",

	-- Consommables (outils/blender/icones_ui.py)
	MinorLuckPotion = "rbxassetid://103509554182696",
	LuckPotion = "rbxassetid://78095448162750",
	HintScroll = "rbxassetid://95387391607749",

	-- Les Profondeurs
	MinersLantern = "rbxassetid://96302702724146", -- LanterneMineur.png
	OilFlask = "rbxassetid://85754071185053", -- Huile.png
}

return table.freeze(Icons)
