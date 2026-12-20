--!strict
-- Icônes des ressources et objets, affichées dans l'interface : id de l'objet → "rbxassetid://<id>".
-- Ce module est côté serveur : le client reçoit l'icône avec chaque objet de son inventaire ou de son livre,
-- ce qui évite d'exposer la liste des objets cachés.
--
-- Pour remplir : dans Studio, View > Asset Manager > Bulk Import, importe les PNG de assets/icones_ui/,
-- puis clic droit sur chaque image > Copy ID, et colle ici "rbxassetid://<ID>".
-- Une chaîne vide = pas encore d'icône : l'interface affiche une tuile de remplacement.

local Icons: { [string]: string } = {
	-- Ressources (pas encore de PNG)
	Wood = "",
	Stone = "",
	Copper = "",
	Iron = "",
	Quartz = "",
	Silver = "",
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
	StonePickaxe = "",
	CopperPickaxe = "rbxassetid://129758390538930", -- PiocheEnCuivre.png
	CopperAxe = "",
	IronPickaxe = "rbxassetid://98797455185548", -- PiocheEnFer.png
	SilverPickaxe = "",
	SmithsHammer = "rbxassetid://101144096411344", -- MarteauDuForgeron.png
	ProspectorsPickaxe = "",
	AncientPickaxe = "rbxassetid://102515411931628", -- PiocheAncienne.png

	-- Armes et bijou
	WoodenSword = "",
	StoneMace = "",
	CopperDagger = "",
	CopperSword = "rbxassetid://106106108359239", -- EpeeEnCuivre.png
	WoodenShield = "",
	IronSword = "rbxassetid://100455859379792", -- EpeeEnFer.png
	IronSpear = "",
	IronWarAxe = "",
	IronShield = "rbxassetid://108868353784304", -- BouclierEnFer.png
	SilverSword = "",
	SteelBlade = "rbxassetid://112128828923782", -- LameDAcier.png
	DebrisDagger = "",
	LuckTalisman = "rbxassetid://104803540433052", -- TalismanDeChance.png
	BimetalSword = "rbxassetid://81868182470234", -- EpeeBimetal.png
	QuartzSword = "rbxassetid://113784620169603", -- EpeeDeQuartz.png
	AncientBlade = "rbxassetid://130229800785709", -- LameAncienne.png
}

return table.freeze(Icons)
