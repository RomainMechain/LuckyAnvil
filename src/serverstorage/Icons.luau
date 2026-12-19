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
	AncientShard = "", -- EclatAncien.png
	Debris = "", -- Debris.png

	-- Intermédiaires
	WoodenHandle = "", -- MancheEnBois.png
	CopperIngot = "", -- Lingot_Cuivre.png
	IronIngot = "", -- Lingot_Fer_lame.png
	SilverIngot = "", -- Lingot_Argent.png
	CutQuartz = "", -- QuartzTaille.png
	LightSteel = "", -- AcierLeger.png

	-- Outils
	StonePickaxe = "",
	CopperPickaxe = "", -- PiocheEnCuivre.png
	CopperAxe = "",
	IronPickaxe = "", -- PiocheEnFer.png
	SilverPickaxe = "",
	SmithsHammer = "", -- MarteauDuForgeron.png
	ProspectorsPickaxe = "",
	AncientPickaxe = "", -- PiocheAncienne.png

	-- Armes et bijou
	WoodenSword = "",
	StoneMace = "",
	CopperDagger = "",
	CopperSword = "", -- EpeeEnCuivre.png
	WoodenShield = "",
	IronSword = "", -- EpeeEnFer.png
	IronSpear = "",
	IronWarAxe = "",
	IronShield = "", -- BouclierEnFer.png
	SilverSword = "",
	SteelBlade = "", -- LameDAcier.png
	DebrisDagger = "",
	LuckTalisman = "", -- TalismanDeChance.png
	BimetalSword = "", -- EpeeBimetal.png
	QuartzSword = "", -- EpeeDeQuartz.png
	AncientBlade = "", -- LameAncienne.png
}

return table.freeze(Icons)
