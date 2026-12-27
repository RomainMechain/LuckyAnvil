"""Icônes de l'interface qui n'ont pas de modèle en jeu : potions, parchemin, sac, pièce, trèfle, cadeau...
Rendu direct sur fond transparent, recadré ensuite par outils/recadrer_icones.py.

Usage : RENDU_TRANSPARENT=1 bash outils/blender/rendre.sh outils/blender/icones_ui.py <dossier> [noms...]
"""
import os
import sys
from math import pi, cos, sin

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lowpoly import Modele, PALETTE
from modeles_secrets import trefle, pioche_porte_bonheur
from briques import enclume

# Métaux moins miroir : sur fond transparent, ils n'ont rien à refléter et paraîtraient noirs
PALETTE["Or"] = ((1.0, 0.50, 0.03), 0.15, 0.4)
PALETTE["Bronze"] = ((0.42, 0.20, 0.04), 0.15, 0.5)
PALETTE["Laiton"] = ((0.85, 0.60, 0.22), 0.15, 0.4)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEULS = args[1:]


def fini(m):
    return m.terminer(OUT, vue="icone")


def fiole(m, r, liquide, bouchon="Bois_clair", etiquette=None):
    """Fiole ronde : verre plein de liquide, col, bouchon."""
    n = 12
    prof = [(0.35, 0.0), (0.72, 0.1), (0.98, 0.42), (1.0, 0.78), (0.8, 1.15), (0.42, 1.42), (0.3, 1.55), (0.3, 1.95)]
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        m.cylindre(liquide if z1 < 1.5 else "Vitre", r0 * r, r1 * r, (z1 - z0) * r, (0, 0, (z0 + z1) / 2 * r), seg=n)
    m.cylindre("Laiton", 0.42 * r, 0.42 * r, 0.14 * r, (0, 0, 1.56 * r), seg=n)
    m.cylindre("Vitre", 0.42 * r, 0.42 * r, 0.12 * r, (0, 0, 1.96 * r), seg=n)
    m.cylindre(bouchon, 0.27 * r, 0.33 * r, 0.36 * r, (0, 0, 2.18 * r), seg=n)
    # reflet
    m.caillou("Fleur_blanche", 0.13 * r, (-0.5 * r, -0.76 * r, 0.98 * r), echelle=(0.7, 0.3, 1.3), bruit=0, sol=False)


def petite_potion():
    m = Modele("PetitePotion")
    fiole(m, 1.0, "Feuillage_clair")
    for x, z, k in ((0.25, 0.5, 0.12), (-0.15, 0.35, 0.09), (0.05, 0.85, 0.08)):
        m.caillou("Fleur_blanche", k, (x, -0.93, z), echelle=(1, 0.3, 1), bruit=0, sol=False)
    return fini(m)


def grande_potion():
    m = Modele("PotionDeChance")
    fiole(m, 1.15, "Emeraude", bouchon="Or")
    for s in (-1, 1):
        m.chaine("Or", [(s * 0.45, 0, 1.75), (s * 1.0, 0, 1.75), (s * 1.3, 0, 1.3), (s * 1.12, 0, 0.8)],
                 [0.09, 0.09, 0.09, 0.09], seg=6)
    m.cylindre("Or", 0.5, 0.62, 0.16, (0, 0, 0.02), seg=12)
    trefle(m, "Or", (0, 0.72), 0.44, -1.18, ep=0.1)
    return fini(m)


def parchemin():
    m = Modele("Parchemin")
    m.boite("Enduit", (1.5, 0.05, 1.9), (0, 0, 0), biseau=0.0)
    for z in (-1.0, 1.0):
        m.cylindre("Paille", 0.2, 0.2, 0, None, seg=12, debut=(-0.85, 0, z), fin=(0.85, 0, z))
        for s in (-1, 1):
            m.cylindre("Bois_sombre", 0.12, 0.12, 0, None, seg=10, debut=(s * 0.85, 0, z), fin=(s * 1.02, 0, z))
            m.cylindre("Laiton", 0.17, 0.12, 0, None, seg=10, debut=(s * 1.0, 0, z), fin=(s * 1.14, 0, z))
    # un grand point d'interrogation à l'encre
    a = [pi * 0.95 - k * (pi * 1.35) / 7 for k in range(8)]
    pts = [(0.32 * cos(t), -0.06, 0.38 + 0.32 * sin(t)) for t in a] + [(0.0, -0.06, -0.02), (0.0, -0.06, -0.2)]
    m.chaine("Tissu", pts, [0.09] * len(pts), seg=6)
    m.caillou("Tissu", 0.12, (0, -0.06, -0.48), bruit=0, sol=False)
    return fini(m)


def sac():
    m = Modele("Sac")
    m.convexe_biseaute("Tissu_bleu", [(x * k, y * k2, z) for z, k, k2 in ((0, 0.85, 0.5), (0.35, 1.0, 0.62),
                       (1.3, 0.92, 0.55), (1.8, 0.62, 0.42)) for x in (-1, 1) for y in (-1, 1)], 0.12)
    m.boite("Bois_clair", (1.3, 0.26, 0.72), (0, -0.62, 0.5), biseau=0.08)
    m.boite("Laiton", (0.26, 0.1, 0.22), (0, -0.78, 0.68), biseau=0.03)
    m.boite("Bois_sombre", (1.86, 1.2, 0.2), (0, 0, 1.2), biseau=0.05)
    m.boite("Laiton", (0.3, 0.1, 0.3), (0, -0.62, 1.2), biseau=0.04)
    m.chaine("Bois_sombre", [(-0.3, 0, 1.8), (-0.26, 0, 2.08), (0, 0, 2.2), (0.26, 0, 2.08), (0.3, 0, 1.8)],
             [0.08] * 5, seg=6)
    m.cylindre("Tissu", 0.22, 0.22, 0, None, seg=10, debut=(-0.85, -0.1, 1.98), fin=(0.85, -0.1, 1.98))
    return fini(m)


def piece():
    m = Modele("Piece")
    m.cylindre("Or", 1.0, 1.0, 0, None, seg=28, debut=(0, -0.13, 0), fin=(0, 0.13, 0))
    m.anneau("Feuille_or", 0.92, 0.12, (0, -0.12, 0), axe="Y", seg=28)
    n = len(m.objets)
    enclume(m, "Bronze", (0, -0.17, -0.36), k=0.95)
    for ob in m.objets[n:]:
        for v in ob.data.vertices:
            v.co.y = -0.17 + (v.co.y + 0.17) * 0.25
    return fini(m)


def icone_trefle():
    m = Modele("Trefle")
    trefle(m, "Feuillage_clair", (0, 0), 1.0, 0, ep=0.28, tige="Feuillage")
    m.chaine("Feuillage", [(0, 0.02, -0.1), (0.12, 0.02, -0.75), (0.42, 0.02, -1.3)], [0.09, 0.09, 0.11], seg=6)
    return fini(m)


def cadeau():
    m = Modele("Cadeau")
    m.boite("Tuile_rouge", (1.6, 1.6, 1.15), (0, 0, 0.57), biseau=0.05)
    m.boite("Tissu", (1.78, 1.78, 0.36), (0, 0, 1.3), biseau=0.05)
    for t in ((0.34, 1.82, 1.52), (1.82, 0.34, 1.52)):
        m.boite("Or", t, (0, 0, 0.75), biseau=0.02)
    for s in (-1, 1):
        m.chaine("Or", [(0, 0, 1.5), (s * 0.4, 0, 1.95), (s * 0.75, 0, 1.9), (s * 0.6, 0, 1.6), (0, 0, 1.52)],
                 [0.09, 0.14, 0.15, 0.13, 0.09], seg=6)
    m.caillou("Feuille_or", 0.18, (0, 0, 1.6), bruit=0, sol=False)
    return fini(m)


def livre():
    m = Modele("Livre")
    m.boite("Tuile_violette", (1.6, 0.14, 2.1), (0, -0.24, 0), biseau=0.04)
    m.boite("Tuile_violette", (1.6, 0.14, 2.1), (0, 0.24, 0), biseau=0.04)
    m.boite("Tuile_violette", (0.16, 0.6, 2.1), (-0.76, 0, 0), biseau=0.04)
    m.boite("Enduit", (1.46, 0.36, 1.96), (0.0, 0, 0))
    for x in (-0.7, 0.7):
        for z in (-0.95, 0.95):
            m.boite("Or", (0.3, 0.2, 0.3), (x, -0.25, z), biseau=0.04)
    n = len(m.objets)
    enclume(m, "Or", (-0.05, -0.33, -0.4), k=1.0)
    for ob in m.objets[n:]:
        for v in ob.data.vertices:
            v.co.y = -0.33 + (v.co.y + 0.33) * 0.3
    m.boite("Tissu", (0.16, 0.04, 0.5), (0.35, 0, -1.15))
    return fini(m)


def engrenage():
    m = Modele("Engrenage")
    m.anneau("Fer_lame", 0.72, 0.3, (0, 0, 0), axe="Y", seg=24)
    from mathutils import Matrix
    for k in range(8):
        a = k * 45
        ob = m.boite("Fer_lame", (0.36, 0.42, 0.42), (0, 0, 0), biseau=0.05)
        ob.data.transform(Matrix.Rotation(a * pi / 180, 4, "Y") @ Matrix.Translation((0, 0, 1.08)))
    m.anneau("Fer_clair", 0.5, 0.07, (0, -0.2, 0), axe="Y", seg=20)
    return fini(m)


def cloche():
    m = Modele("Cloche")
    prof = [(1.05, 0.0), (0.88, 0.22), (0.72, 0.7), (0.6, 1.15), (0.32, 1.45), (0.1, 1.55)]
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        m.cylindre("Or", r0, r1, z1 - z0, (0, 0, (z0 + z1) / 2), seg=16)
    m.anneau("Feuille_or", 1.02, 0.09, (0, 0, 0.04), seg=20)
    m.anneau("Laiton", 0.74, 0.05, (0, 0, 0.66), seg=20)
    m.caillou("Bronze", 0.24, (0, 0, -0.12), bruit=0, sol=False)
    m.anneau("Laiton", 0.2, 0.07, (0, 0, 1.72), axe="Y", seg=12)
    return fini(m)


def quete():
    """Fanion d'objectif : parchemin avec un point d'exclamation doré."""
    m = Modele("Quete")
    m.cylindre("Tuile_violette", 1.0, 1.0, 0, None, seg=6, debut=(0, -0.12, 0), fin=(0, 0.12, 0))
    m.anneau("Or", 0.98, 0.1, (0, -0.06, 0), axe="Y", seg=6)
    m.contour_extrude("Feuille_or", [(-0.13, -0.12), (0.13, -0.12), (0.2, 0.58), (-0.2, 0.58)], 0.2, y=-0.2)
    m.caillou("Feuille_or", 0.17, (0, -0.2, -0.4), bruit=0, sol=False)
    return fini(m)


def icone_enclume():
    m = Modele("Enclume")
    enclume(m, "Fer_lame", (0, 0, 0), k=2.0)
    m.boite("Braises", (0.9, 0.3, 0.05), (0, 0, 1.34))
    return fini(m)


def texte(m, cle, mot, ep, y, bord=0.0, k=2.0):
    """Mot en relief dans la police des titres (Luckiest Guy), centré, debout face à la caméra."""
    import bmesh
    import bpy
    from mathutils import Matrix
    courbe = bpy.data.curves.new(mot, "FONT")
    courbe.body = mot
    courbe.font = bpy.data.fonts.load(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                   "../../assets/identite/LuckiestGuy-Regular.ttf"))
    courbe.align_x, courbe.align_y = "CENTER", "CENTER"
    courbe.size, courbe.extrude, courbe.offset = k, ep / 2, bord
    courbe.bevel_depth, courbe.bevel_resolution = 0.04, 1
    ob = bpy.data.objects.new(mot, courbe)
    m.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    bm = bmesh.new()
    bm.from_mesh(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh())
    bmesh.ops.transform(bm, matrix=Matrix.Translation((0, y, 0)) @ Matrix.Rotation(pi / 2, 4, "X"), verts=bm.verts)
    bpy.data.objects.remove(ob)
    return m.ajouter(bm, cle)


def double_xp():
    """« 2X » blanc cerné de violet devant une étoile dorée : le gamepass XP ×2."""
    m = Modele("DoubleXp")
    etoile = []
    for k in range(10):
        r = 1.8 if k % 2 == 0 else 1.08
        etoile.append((r * sin(k * pi / 5), r * cos(k * pi / 5) + 0.12))
    m.contour_extrude("Bronze", [(x * 1.1, (z - 0.12) * 1.1 + 0.12) for x, z in etoile], 0.3, y=0.45)
    m.contour_extrude("Or", etoile, 0.4, y=0.3)
    texte(m, "Tuile_violette", "2X", 0.36, 0.0, bord=0.13, k=3.1)
    texte(m, "Fleur_blanche", "2X", 0.34, -0.28, k=3.1)
    return fini(m)


def boutique():
    """Échoppe à auvent rayé, le symbole des boutiques Roblox."""
    m = Modele("Boutique")
    m.boite("Enduit", (2.3, 1.0, 1.5), (0, 0.1, 0.75), biseau=0.05)
    m.boite("Bois_sombre", (2.5, 1.2, 0.2), (0, 0.1, 0.1), biseau=0.04)
    m.boite("Bois_sombre", (0.66, 0.1, 1.12), (-0.62, -0.42, 0.72), biseau=0.03)
    m.boite("Vitre", (0.98, 0.1, 0.66), (0.46, -0.42, 0.9), biseau=0.02)
    m.boite("Bois_sombre", (1.16, 0.18, 0.12), (0.46, -0.45, 0.52), biseau=0.02)
    # auvent : bandes inclinées terminées par des festons
    n, l = 6, 0.48
    for k in range(n):
        x = (k - (n - 1) / 2) * l
        cle = "Tuile_rouge" if k % 2 == 0 else "Fleur_blanche"
        m.convexe(cle, [(x + s * l / 2 * e, y, z) for s in (-1, 1)
                        for y, z, e in ((0.3, 2.3, 0.86), (0.3, 1.6, 0.86), (-0.95, 1.55, 1.0), (-0.95, 1.4, 1.0))])
        m.cylindre(cle, l / 2, l / 2, 0, None, seg=16, debut=(x, -0.97, 1.42), fin=(x, -0.83, 1.42))
    return fini(m)


def grand_sac():
    """Sac violet et or qui déborde de minerais : le gamepass du sac doublé."""
    m = Modele("GrandSac")
    m.convexe_biseaute("Tuile_violette", [(x * k, y * k2, z) for z, k, k2 in ((0, 1.15, 0.68), (0.4, 1.38, 0.82),
                       (1.35, 1.25, 0.74), (1.75, 1.0, 0.62)) for x in (-1, 1) for y in (-1, 1)], 0.14)
    m.boite("Bois_clair", (1.5, 0.28, 0.82), (0, -0.84, 0.56), biseau=0.08)
    m.boite("Bois_sombre", (1.58, 0.32, 0.22), (0, -0.86, 0.92), biseau=0.05)
    m.boite("Or", (0.34, 0.12, 0.36), (0, -1.04, 0.86), biseau=0.04)
    for s in (-1, 1):
        m.boite("Bois_clair", (0.34, 0.86, 0.74), (s * 1.4, 0, 0.56), biseau=0.08)
        m.boite("Or", (0.2, 0.1, 0.7), (s * 0.95, -0.76, 1.35), biseau=0.03)
    m.boite("Or", (2.16, 1.36, 0.18), (0, 0, 1.78), biseau=0.05)
    # butin : pépites et cristaux qui dépassent
    m.caillou("Or", 0.42, (-0.62, -0.2, 2.02), bruit=0.12, sol=False)
    m.caillou("Cuivre", 0.38, (0.12, -0.36, 1.98), bruit=0.14, sol=False)
    m.caillou("Fer_clair", 0.36, (0.68, -0.22, 1.98), bruit=0.14, sol=False)
    m.cristal("Quartz", (0.42, 0.1, 1.8), (0.86, 0.05, 2.95), 0.24)
    m.cristal("Quartz", (0.14, 0.15, 1.8), (0.2, 0.1, 2.75), 0.19)
    m.cristal("Emeraude", (-0.25, 0.1, 1.8), (-0.42, 0.05, 2.95), 0.24)
    m.cristal("Emeraude", (-0.7, 0.2, 1.8), (-1.08, 0.15, 2.6), 0.18)
    return fini(m)


def chance_serveur():
    """Un grand trèfle vert cerné d'or, entouré de petits trèfles dorés : la chance de tout le serveur."""
    m = Modele("ChanceServeur")
    for k in range(5):
        a = pi * (1.1 + 0.2 * k)
        trefle(m, "Feuille_or_clair", (1.5 * cos(a), 1.36 * sin(a) + 0.2), 0.46, -0.5, ep=0.18)
    trefle(m, "Or", (0, 0.5), 1.3, 0.12, ep=0.2)
    trefle(m, "Tuile_verte", (0, 0.5), 1.08, -0.1, ep=0.3)
    return fini(m)


def huile():
    """Burette d'huile en cuivre, flamme sur le ventre : rallume la lanterne dans les Profondeurs."""
    m = Modele("Huile")
    n = 16
    for r0, r1, z0, z1, cle in ((0.98, 1.02, 0.0, 0.16, "Laiton"), (0.98, 0.98, 0.16, 1.0, "Cuivre"),
                                (1.02, 1.02, 1.0, 1.14, "Laiton"), (0.96, 0.34, 1.14, 1.8, "Cuivre"),
                                (0.38, 0.38, 1.8, 1.94, "Laiton"), (0.24, 0.24, 1.94, 2.1, "Cuivre_sombre"),
                                (0.32, 0.2, 2.1, 2.34, "Laiton")):
        m.cylindre(cle, r0, r1, z1 - z0, (0, 0, (z0 + z1) / 2), seg=n)
    # bec et anse
    m.chaine("Laiton", [(0.6, 0, 1.3), (1.15, 0, 1.75), (1.45, 0, 2.3), (1.72, 0, 2.52)], [0.17, 0.13, 0.1, 0.08], seg=8)
    m.chaine("Laiton", [(-0.5, 0, 1.6), (-1.25, 0, 1.75), (-1.5, 0, 1.15), (-1.25, 0, 0.5), (-0.95, 0, 0.42)],
             [0.1, 0.12, 0.12, 0.12, 0.1], seg=8)
    m.caillou("Toile_jaune", 0.16, (1.84, 0, 2.18), echelle=(0.85, 0.85, 1.3), bruit=0, sol=False)
    # flamme en relief
    flamme = [(0, 0.98), (0.17, 0.76), (0.32, 0.5), (0.3, 0.27), (0.16, 0.14), (-0.16, 0.14), (-0.3, 0.27),
              (-0.3, 0.48), (-0.17, 0.58), (-0.1, 0.78)]
    m.contour_extrude("Braises", flamme, 0.14, y=-0.98)
    m.contour_extrude("Toile_jaune", [(x * 0.5, 0.14 + (z - 0.14) * 0.52) for x, z in flamme], 0.14, y=-1.05)
    return fini(m)


MODELES = {
    "DoubleXp": double_xp, "Boutique": boutique,
    "GrandSac": grand_sac, "ChanceServeur": chance_serveur, "Huile": huile,
    "PetitePotion": petite_potion, "PotionDeChance": grande_potion, "Parchemin": parchemin, "Sac": sac,
    "Piece": piece, "Trefle": icone_trefle, "Cadeau": cadeau, "Livre": livre, "Engrenage": engrenage,
    "Cloche": cloche, "Quete": quete, "Enclume": icone_enclume,
}

if __name__ == "__main__":
    for nom, f in MODELES.items():
        if not SEULS or nom in SEULS:
            f()
