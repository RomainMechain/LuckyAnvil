# Couleurs et matériaux des pièces

Chaque modèle FBX est découpé en une MeshPart par couleur. Le nom de la pièce est le nom du matériau ci-dessous. Si l'importeur de Studio ne reprend pas les couleurs, appliquer ces valeurs.

Toutes les pièces lumineuses (`Neon`) des objets cachés gagnent à avoir une PointLight de la même couleur.

| Pièce (nom de MeshPart) | Couleur RVB | Matériau conseillé |
| --- | --- | --- |
| `Manche` | 158, 121, 85 | Wood |
| `Bande` | 118, 89, 63 | SmoothPlastic |
| `Bois_clair` | 206, 173, 129 | Wood |
| `Bois_sombre` | 162, 129, 93 | Wood |
| `Pierre` | 166, 166, 170 | SmoothPlastic |
| `Pierre_sombre` | 93, 93, 101 | SmoothPlastic |
| `Corde` | 221, 203, 166 | SmoothPlastic |
| `Cuivre` | 243, 155, 80 | Metal |
| `Fer` | 134, 144, 160 | Metal |
| `Feuillage` | 97, 170, 89 | SmoothPlastic |
| `Feuillage_clair` | 149, 203, 105 | SmoothPlastic |
| `Ecorce` | 144, 111, 80 | Wood |
| `Cuivre_sombre` | 173, 108, 63 | Metal |
| `Cuivre_clair` | 255, 206, 160 | Metal |
| `Lingot` | 243, 155, 80 | Metal (recolorer : cuivre, fer ou argent) |
| `Fer_lame` | 162, 179, 197 | Metal |
| `Fer_clair` | 229, 237, 246 | Metal |
| `Laiton` | 231, 206, 149 | Metal |
| `Argent` | 239, 241, 246 | Metal |
| `Argent_sombre` | 179, 184, 197 | Metal |
| `Argent_clair` | 252, 253, 255 | Foil |
| `Tissu` | 196, 69, 63 | SmoothPlastic |
| `Quartz` | 249, 170, 218 | Glass |
| `Braises` | 255, 160, 63 | Neon |
| `Pierre_noire` | 53, 53, 60 | SmoothPlastic |
| `Turquoise` | 89, 237, 225 | Neon |
| `Bronze` | 170, 147, 101 | Metal |
| `Fer_sombre` | 93, 97, 108 | Metal |
| `Fer_noirci` | 53, 56, 66 | SmoothPlastic |
| `Coeur` | 255, 218, 241 | Neon |
| `Lueur` | 179, 225, 255 | Neon |
| `Metal_chaud` | 196, 97, 56 | Neon |
| `Emplacements` | 249, 225, 149 | Neon |

## Bâtiments du hub

Chaque toit reprend la couleur de la fenêtre d'interface du bâtiment : Forge orange, Marchand jaune, Boutique verte, Records violet.

| Pièce (nom de MeshPart) | Couleur RVB | Matériau conseillé |
| --- | --- | --- |
| `Enduit` | 236, 222, 190 | Plaster |
| `Tuile` | 214, 112, 64 | SmoothPlastic |
| `Tuile_verte` | 82, 168, 92 | SmoothPlastic |
| `Tuile_violette` | 150, 98, 214 | SmoothPlastic |
| `Toile_jaune` | 255, 196, 64 | Fabric |
| `Vitre` | 160, 205, 235 | Glass, transparence 0,3 |
| `Eau` | 90, 175, 235 | Glass, transparence 0,25 |
| `Or` | 255, 191, 31 | Metal |
| `Ecran` | 43, 30, 77 | SmoothPlastic |
| `Potion` | 90, 220, 110 | Glass, transparence 0,2 |

## Map, village et habitants (V1.1)

Pièces des modèles de `modeles_nature.py`, `modeles_village.py` et `modeles_travail.py`. `Lampe` et `Vitre` s'allument la nuit. `Fissure_*` et `Entaille_*` sont invisibles par défaut : le client les révèle quand le nœud perd ses PV.

| Pièce | RVB | Matériau | Remarque |
| --- | --- | --- | --- |
| `Feuillage_sombre` | 66, 134, 74 | SmoothPlastic |  |
| `Sapin` | 58, 124, 88 | SmoothPlastic |  |
| `Sapin_clair` | 92, 158, 104 | SmoothPlastic |  |
| `Sapin_sombre` | 40, 94, 74 | SmoothPlastic |  |
| `Bouleau` | 236, 230, 216 | Wood |  |
| `Bouleau_marque` | 74, 66, 62 | SmoothPlastic |  |
| `Feuille_or` | 238, 178, 62 | SmoothPlastic |  |
| `Feuille_or_clair` | 252, 212, 98 | SmoothPlastic |  |
| `Mousse` | 118, 160, 78 | Grass |  |
| `Pierre_claire` | 200, 200, 204 | SmoothPlastic |  |
| `Roche_ocre` | 118, 82, 66 | SmoothPlastic |  |
| `Roche_ocre_claire` | 166, 118, 90 | SmoothPlastic |  |
| `Entaille` | 240, 206, 150 | Wood |  |
| `Fleur_bleue` | 110, 140, 245 | SmoothPlastic |  |
| `Fleur_rose` | 245, 140, 190 | SmoothPlastic |  |
| `Fleur_blanche` | 248, 246, 238 | SmoothPlastic |  |
| `Champi_lueur` | 120, 220, 255 | Neon | lumineux |
| `Fissure_1` | 44, 40, 48 | SmoothPlastic | transparence 1 |
| `Fissure_2` | 44, 40, 48 | SmoothPlastic | transparence 1 |
| `Entaille_1` | 240, 206, 150 | Wood | transparence 1 |
| `Entaille_2` | 240, 206, 150 | Wood | transparence 1 |
| `Paille` | 238, 200, 104 | SmoothPlastic |  |
| `Paille_sombre` | 206, 164, 78 | SmoothPlastic |  |
| `Terre` | 112, 78, 56 | Ground |  |
| `Tuile_bleue` | 86, 126, 184 | SmoothPlastic |  |
| `Tuile_rouge` | 188, 72, 62 | SmoothPlastic |  |
| `Tissu_bleu` | 76, 116, 206 | Fabric |  |
| `Tissu_vert` | 80, 164, 100 | Fabric |  |
| `Lampe` | 255, 214, 140 | Neon |  |
| `Laine` | 244, 240, 230 | Fabric |  |
| `Plume` | 214, 150, 92 | SmoothPlastic |  |
| `Bec` | 248, 176, 50 | SmoothPlastic |  |
| `Oeil` | 26, 24, 32 | SmoothPlastic |  |
| `Peau_sombre` | 62, 54, 54 | SmoothPlastic |  |
| `Aile_gauche` | 255, 160, 80 | SmoothPlastic |  |
| `Aile_droite` | 255, 160, 80 | SmoothPlastic |  |
| `Legume` | 242, 138, 50 | SmoothPlastic |  |
