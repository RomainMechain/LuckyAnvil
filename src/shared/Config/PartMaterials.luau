--!strict
-- Couleur et matériau de chaque pièce des modèles (docs/05_couleurs_et_materiaux.md).
-- Chaque modèle FBX est découpé en une MeshPart par couleur, nommée d'après la clé ci-dessous :
-- ModelService applique ces valeurs au chargement. light = true : Neon + PointLight de la même couleur.

export type PartMaterial = {
	color: Color3,
	material: Enum.Material,
	light: boolean?,
}

local function def(r: number, g: number, b: number, material: Enum.Material, light: boolean?): PartMaterial
	return table.freeze({ color = Color3.fromRGB(r, g, b), material = material, light = light })
end

local M = Enum.Material

return table.freeze({
	Manche = def(158, 121, 85, M.Wood),
	Bande = def(118, 89, 63, M.SmoothPlastic),
	Bois_clair = def(206, 173, 129, M.Wood),
	Bois_sombre = def(162, 129, 93, M.Wood),
	Pierre = def(166, 166, 170, M.SmoothPlastic),
	Pierre_sombre = def(93, 93, 101, M.SmoothPlastic),
	Corde = def(221, 203, 166, M.SmoothPlastic),
	Cuivre = def(243, 155, 80, M.Metal),
	Fer = def(134, 144, 160, M.Metal),
	Feuillage = def(97, 170, 89, M.SmoothPlastic),
	Feuillage_clair = def(149, 203, 105, M.SmoothPlastic),
	Ecorce = def(144, 111, 80, M.Wood),
	Cuivre_sombre = def(173, 108, 63, M.Metal),
	Cuivre_clair = def(255, 206, 160, M.Metal),
	Lingot = def(243, 155, 80, M.Metal), -- recolorer : cuivre, fer ou argent
	Fer_lame = def(162, 179, 197, M.Metal),
	Fer_clair = def(229, 237, 246, M.Metal),
	Laiton = def(231, 206, 149, M.Metal),
	Argent = def(239, 241, 246, M.Metal),
	Argent_sombre = def(179, 184, 197, M.Metal),
	Argent_clair = def(252, 253, 255, M.Foil),
	Tissu = def(196, 69, 63, M.SmoothPlastic),
	Quartz = def(249, 170, 218, M.Glass),
	Braises = def(255, 160, 63, M.Neon, true),
	Pierre_noire = def(53, 53, 60, M.SmoothPlastic),
	Turquoise = def(89, 237, 225, M.Neon, true),
	Bronze = def(170, 147, 101, M.Metal),
	Fer_sombre = def(93, 97, 108, M.Metal),
	Fer_noirci = def(53, 56, 66, M.SmoothPlastic),
	Coeur = def(255, 218, 241, M.Neon, true),
	Lueur = def(179, 225, 255, M.Neon, true),
	Metal_chaud = def(196, 97, 56, M.Neon, true),
	-- Neon seulement quand un ingrédient est posé (docs) : éteint par défaut
	Emplacements = def(249, 225, 149, M.SmoothPlastic),
})
