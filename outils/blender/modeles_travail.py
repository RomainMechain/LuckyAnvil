"""Lieux de travail et vie : mine, carrière, camp de bûcherons, établi, animaux, accessoires des habitants.

Usage : blender -b --python modeles_travail.py -- <dossier_sortie> [nom_du_modele ...]
Accessoires (Acc_*) : origine au centre de la tête ou du torse (cube de 1.2 de côté environ), face vers -Y.
"""
import os
import random
import sys
from math import pi, cos, sin

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
from lowpoly import Modele
from briques import poutre, toit_deux_pans, tonneau, caisse, enclume, lanterne, tourne

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEULS = args[1:]
GRIS = ("Pierre_claire", "Pierre", "Pierre_sombre")
SOMBRE = ("Pierre", "Pierre_sombre", "Pierre_noire")


# ------------------------------------------------------------------ établi
def etabli():
    """L'établi « Lucky Anvil » : plan massif à 3 emplacements, enclume sur billot, four à soufflet, outils."""
    m = Modele("Etabli")
    m.boite("Bois_clair", (2.7, 1.25, 0.2), (0, 0, 1.42), biseau=0.04)
    for i in range(4):
        m.boite("Bois_sombre", (2.72, 0.025, 0.03), (0, -0.46 + i * 0.31, 1.515))
    m.boite("Bois_sombre", (2.8, 0.14, 0.26), (0, -0.62, 1.36), biseau=0.03)
    for x in (-1.15, 1.15):
        for y in (-0.48, 0.48):
            m.boite("Bois_sombre", (0.24, 0.24, 1.32), (x, y, 0.66), biseau=0.04)
            m.boite("Fer_noirci", (0.28, 0.28, 0.1), (x, y, 0.12))
        poutre(m, "Bois_sombre", (x, -0.45, 0.5), (x, 0.45, 1.15), ep=0.12)
    m.boite("Bois_clair", (2.3, 1.0, 0.09), (0, 0, 0.45))
    # sous l'établi : lingots, caisse d'outils, minerai
    for i, c in enumerate(("Cuivre", "Fer", "Cuivre", "Argent")):
        m.boite(c, (0.36, 0.18, 0.13), (-0.8 + (i % 2) * 0.42, -0.2 + (i // 2) * 0.24, 0.56), biseau=0.03)
    caisse(m, (0.55, 0.05, 0.5), 0.5, rot=6)
    # les 3 emplacements gravés, cerclés de laiton
    for x in (-0.85, 0, 0.85):
        m.cylindre("Emplacements", 0.29, 0.29, 0.035, (x, -0.05, 1.535), seg=14)
        m.anneau("Laiton", 0.33, 0.04, (x, -0.05, 1.54), seg=14)
        for k in range(4):
            a = pi / 4 + k * pi / 2
            m.boite("Laiton", (0.09, 0.09, 0.05), (x + cos(a) * 0.35, -0.05 + sin(a) * 0.35, 1.55), rot_z=45)
    # râtelier arrière : marteau, pince, lime
    m.boite("Bois_sombre", (2.5, 0.1, 0.12), (0, 0.62, 2.25))
    for x in (-1.15, 1.15):
        m.boite("Bois_sombre", (0.12, 0.12, 0.9), (x, 0.62, 1.9))
    for x, c, w in ((-0.75, "Fer", 0.34), (-0.3, "Cuivre", 0.26), (0.15, "Fer_sombre", 0.4)):
        m.cylindre("Manche", 0.035, 0.035, 0, None, seg=5, debut=(x, 0.56, 1.65), fin=(x, 0.56, 2.25))
        m.boite(c, (w, 0.12, 0.17), (x, 0.55, 2.24), biseau=0.03)
    for s in (-1, 1):
        poutre(m, "Fer_noirci", (0.62 + s * 0.09, 0.56, 1.65), (0.62 - s * 0.05, 0.56, 2.28), ep=0.045)
    lanterne(m, 1.0, 0.5, 2.0, 0.75)
    # enclume sur billot cerclé
    ax = 2.35
    m.cylindre("Ecorce", 0.52, 0.48, 0.85, (ax, 0, 0.42), seg=9)
    m.cylindre("Entaille", 0.46, 0.46, 0.04, (ax, 0, 0.86), seg=9)
    m.cylindre("Fer_sombre", 0.54, 0.53, 0.09, (ax, 0, 0.62), seg=9)
    z = 0.88
    m.boite("Fer_sombre", (0.68, 0.5, 0.16), (ax, 0, z + 0.08), biseau=0.04)
    m.boite("Fer", (0.4, 0.3, 0.26), (ax, 0, z + 0.28), biseau=0.04)
    m.boite("Fer", (0.98, 0.42, 0.24), (ax, 0, z + 0.52), biseau=0.045)
    m.boite("Fer_clair", (0.86, 0.33, 0.03), (ax, 0, z + 0.65))
    m.tube("Fer", [(ax + 0.46, 0, z + 0.53), (ax + 0.75, 0, z + 0.56), (ax + 1.02, 0, z + 0.62)], [0.17, 0.11, 0.02], seg=7)
    m.cylindre("Manche", 0.04, 0.04, 0, None, seg=6, debut=(ax - 0.5, -0.25, z + 0.71), fin=(ax + 0.2, 0.05, z + 0.71))
    m.boite("Fer_sombre", (0.2, 0.36, 0.18), (ax + 0.24, 0.07, z + 0.74), biseau=0.03, rot_z=23)
    m.boite("Metal_chaud", (0.4, 0.09, 0.05), (ax - 0.12, -0.11, z + 0.68), rot_z=-12)
    # four en pierre à soufflet
    fx = -2.35
    alea = random.Random(8)
    m.boite("Pierre", (1.15, 1.1, 1.35), (fx, 0.05, 0.67), biseau=0.08)
    for i in range(16):
        c = ("Pierre_sombre", "Pierre_claire")[i % 2]
        zz = 0.15 + (i % 4) * 0.33
        if i < 8:
            xx = fx + alea.uniform(-0.45, 0.45)
            if zz > 1.0 or abs(xx - fx) > 0.32:
                m.boite(c, (0.26, 0.05, 0.18), (xx, -0.51, zz), biseau=0.015)
        else:
            m.boite(c, (0.05, 0.28, 0.18), (fx + (0.585 if i % 2 else -0.585), alea.uniform(-0.35, 0.45), zz), biseau=0.015)
    m.boite("Pierre_noire", (0.62, 0.08, 0.55), (fx, -0.5, 0.55), biseau=0.03)
    m.boite("Braises", (0.5, 0.06, 0.32), (fx, -0.53, 0.47))
    for k in range(5):
        m.caillou("Pierre_noire" if k % 2 else "Braises", 0.09, (fx - 0.2 + k * 0.1, -0.56, 0.33), bruit=0.2, subdiv=1, sol=False)
    m.boite("Pierre_claire", (0.85, 0.16, 0.16), (fx, -0.52, 0.9), biseau=0.03)
    m.boite("Pierre_sombre", (1.3, 1.25, 0.14), (fx, 0.05, 1.41), biseau=0.04)
    m.boite("Pierre", (0.6, 0.6, 1.15), (fx, 0.2, 2.0), biseau=0.05)
    m.boite("Pierre_sombre", (0.75, 0.75, 0.12), (fx, 0.2, 2.6), biseau=0.03)
    m.boite("Braises", (0.36, 0.36, 0.03), (fx, 0.2, 2.67))
    m.convexe("Bande", [(fx - 0.62, -0.05, 0.5), (fx - 0.62, 0.1, 0.5), (fx - 1.25, -0.25, 0.32), (fx - 1.25, 0.3, 0.32),
                        (fx - 1.25, -0.25, 0.85), (fx - 1.25, 0.3, 0.85)])
    for zz in (0.3, 0.87):
        m.boite("Bois_clair", (0.75, 0.62, 0.06), (fx - 1.02, 0.02, zz), biseau=0.02)
    m.cylindre("Fer_sombre", 0.06, 0.08, 0, None, seg=6, debut=(fx - 0.5, 0.02, 0.5), fin=(fx - 0.75, 0.02, 0.54))
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ mine
def entree_mine():
    """Portail de la mine : cadre de poutres, blason, éboulis, rails et lanternes. Passage de 3 de large."""
    m = Modele("EntreeMine")
    for i, (x, z, e) in enumerate(((-3.0, 0.7, 1.25), (3.05, 0.8, 1.3), (-2.8, 2.4, 1.1), (2.9, 2.6, 1.15), (-1.7, 4.1, 1.1),
                                   (1.75, 4.2, 1.05), (0, 4.85, 1.25), (-3.7, 0.4, 0.7), (3.9, 0.4, 0.75))):
        m.roche((x, 0.7, z), (e, 1.0, e * 0.85), n=20, biseau=0.06, cles=GRIS, sol=z < 1, graine=i + 200)
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.5, 0.55, 3.5), (s * 1.8, -0.15, 1.75), biseau=0.05)
        m.boite("Fer_noirci", (0.58, 0.62, 0.16), (s * 1.8, -0.15, 0.7), biseau=0.02)
        m.boite("Fer_noirci", (0.58, 0.62, 0.16), (s * 1.8, -0.15, 2.8), biseau=0.02)
        poutre(m, "Bois_sombre", (s * 1.75, -0.15, 2.5), (s * 0.95, -0.15, 3.45), ep=0.26)
        lanterne(m, s * 1.8, -0.75, 2.75, 1.4)
        poutre(m, "Fer_noirci", (s * 1.8, -0.4, 3.12), (s * 1.8, -0.75, 3.12), ep=0.05)
    m.boite("Bois_sombre", (4.7, 0.65, 0.5), (0, -0.15, 3.65), biseau=0.05)
    m.boite("Bois_clair", (3.1, 0.18, 0.85), (0, -0.55, 4.25), biseau=0.05)
    for s in (-1, 1):  # pioches croisées
        poutre(m, "Manche", (s * 0.55, -0.75, 4.7), (-s * 0.55, -0.75, 5.75), ep=0.1)
        m.tube("Fer_lame", [(-s * 0.95, -0.77, 5.35), (-s * 0.6, -0.77, 5.78), (-s * 0.1, -0.77, 5.92)], [0.03, 0.11, 0.03], seg=5)
    return m.terminer(OUT, vue="decor")


def etai():
    """Cadre de soutènement de galerie (largeur 4, hauteur 3.4)."""
    m = Modele("Etai")
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.34, 0.36, 3.2), (s * 2.0, 0, 1.6), biseau=0.04)
        poutre(m, "Bois_sombre", (s * 1.95, 0, 2.2), (s * 1.15, 0, 3.1), ep=0.2)
        m.boite("Fer_noirci", (0.4, 0.42, 0.1), (s * 2.0, 0, 2.75))
        m.caillou("Pierre_sombre", 0.3, (s * 2.05, -0.15, 0), bruit=0.2)
    m.boite("Bois_sombre", (4.7, 0.42, 0.36), (0, 0, 3.3), biseau=0.04)
    for x in (-1.3, 0.1, 1.4):
        m.boite("Bois_clair", (0.35, 1.5, 0.1), (x, 0, 3.53), rot_z=x * 6)
    lanterne(m, 0.9, 0, 2.75, 1.0)
    return m.terminer(OUT, vue="decor")


def rail():
    """Tronçon de voie droit, longueur 4 le long de Y."""
    m = Modele("Rail")
    for i in range(5):
        m.boite("Bois_sombre", (1.7, 0.3, 0.12), (0.03 * (i % 2), -1.6 + i * 0.8, 0.06), biseau=0.02, rot_z=(i % 3 - 1) * 2)
    for x in (-0.55, 0.55):
        m.boite("Fer_sombre", (0.14, 4.0, 0.06), (x, 0, 0.14))
        m.boite("Fer", (0.08, 4.0, 0.12), (x, 0, 0.21))
        for i in range(5):
            m.boite("Fer_noirci", (0.24, 0.1, 0.05), (x, -1.6 + i * 0.8, 0.15))
    return m.terminer(OUT, vue="decor")


def wagonnet(nom, minerai, clair):
    m = Modele(nom)
    zb = 0.45
    m.boite("Fer_sombre", (1.0, 1.75, 0.14), (0, 0, zb), biseau=0.02)
    pts = [(sx * 0.55, sy * 0.8, zb + 0.08) for sx in (-1, 1) for sy in (-1, 1)] + \
          [(sx * 0.78, sy * 1.05, zb + 0.95) for sx in (-1, 1) for sy in (-1, 1)]
    m.convexe("Bois_clair", pts)
    for s in (-1, 1):
        for y in (-0.55, 0.55):
            poutre(m, "Fer_noirci", (s * 0.57, y * 0.8, zb + 0.08), (s * 0.81, y, zb + 0.97), ep=0.1)
            m.cylindre("Fer", 0.25, 0.25, 0, None, seg=10, debut=(s * 0.5, y, 0.25), fin=(s * 0.62, y, 0.25))
            m.cylindre("Fer_noirci", 0.09, 0.09, 0, None, seg=6, debut=(s * 0.45, y, 0.25), fin=(s * 0.67, y, 0.25))
        m.boite("Fer_noirci", (0.1, 2.2, 0.12), (s * 0.79, 0, zb + 0.97), biseau=0.02)
        m.boite("Fer_noirci", (1.65, 0.1, 0.12), (0, s * 1.06, zb + 0.97), biseau=0.02)
    for i in range(12):
        a, r = i * 2.4, 0.13 * i ** 0.5 * 1.15
        m.roche((cos(a) * r, sin(a) * r * 1.7, zb + 1.02 + 0.16 * (1 - r)), (0.24, 0.24, 0.2), n=10, biseau=0, sol=False,
                cles=(clair, minerai, minerai) if i % 3 else SOMBRE, graine=i)
    return m.terminer(OUT, vue="decor")


def lanterne_mine():
    m = Modele("LanterneMine")
    m.caillou("Pierre_sombre", 0.4, (0, 0, 0), echelle=(1, 1, 0.6), bruit=0.15)
    m.boite("Bois_sombre", (0.18, 0.18, 2.4), (0, 0, 1.2), biseau=0.03)
    m.boite("Bois_sombre", (0.9, 0.13, 0.13), (0.3, 0, 2.3))
    lanterne(m, 0.62, 0, 1.92, 1.25)
    return m.terminer(OUT, vue="decor")


def stalagmites(nom, graine, inverse=False):
    m = Modele(nom)
    alea = random.Random(graine)
    for i, (x, y, h, r) in enumerate(((0, 0, 3.0, 0.55), (0.8, 0.25, 1.9, 0.4), (-0.7, 0.4, 1.5, 0.36), (0.2, -0.7, 1.1, 0.3), (-0.55, -0.45, 0.7, 0.24))):
        s = -1 if inverse else 1
        pts = [(x, y, -0.1 * s), (x + 0.04, y, h * 0.3 * s), (x - 0.03, y + 0.03, h * 0.65 * s), (x, y, h * s)]
        m.tube("Pierre_sombre" if i % 2 else "Pierre", pts, [r * 1.35, r * 0.85, r * 0.45, 0.02], seg=7, bruit=0.12)
    if not inverse:
        for i in range(4):
            a = i * 1.7
            m.roche((cos(a) * 1.2, sin(a) * 1.1, 0.08), (0.25, 0.22, 0.17), n=10, biseau=0, cles=SOMBRE, graine=graine + i)
    return m.terminer(OUT, vue="decor")


def tas_minerai():
    m = Modele("TasMinerai")
    alea = random.Random(6)
    for i in range(26):
        a, r = i * 2.4, 0.29 * i ** 0.5
        z = max(0.0, 0.85 - r * 0.62)
        t = alea.uniform(0.24, 0.36)
        cles = ("Cuivre_clair", "Cuivre", "Cuivre") if i % 5 == 0 else (("Fer_clair", "Fer_lame", "Fer") if i % 5 == 2 else GRIS)
        m.roche((cos(a) * r, sin(a) * r, z), (t, t, t * 0.8), n=10, biseau=0, sol=True, cles=cles, graine=i + 300)
    m.cylindre("Manche", 0.05, 0.05, 0, None, seg=6, debut=(0.9, -0.7, 0.4), fin=(1.5, -1.3, 1.6))
    m.boite("Fer", (0.42, 0.08, 0.5), (0.8, -0.6, 0.35), biseau=0.03, rot_z=45, rot_x=-35)
    return m.terminer(OUT, vue="decor")


def grue():
    """Grue de carrière en bois, avec contrepoids et bloc suspendu."""
    m = Modele("Grue")
    for x in (-1.0, 1.0):
        m.boite("Bois_sombre", (0.32, 2.6, 0.3), (x, 0, 0.15), biseau=0.03)
        for s in (-1, 1):
            poutre(m, "Bois_sombre", (x, s * 1.15, 0.3), (0, 0, 3.4), ep=0.2)
    m.boite("Bois_sombre", (2.6, 0.32, 0.26), (0, 0, 0.35), biseau=0.03)
    m.boite("Bois_clair", (0.42, 0.42, 5.2), (0, 0, 2.8), biseau=0.04)
    poutre(m, "Bois_clair", (0, 1.5, 4.7), (0, -4.2, 6.3), ep=0.32)
    poutre(m, "Bois_sombre", (0, 0, 3.5), (0, -2.0, 5.6), ep=0.2)
    m.cylindre("Corde", 0.04, 0.04, 0, None, seg=4, debut=(0, 1.4, 4.7), fin=(0, 0, 5.6))
    m.cylindre("Corde", 0.04, 0.04, 0, None, seg=4, debut=(0, 0, 5.6), fin=(0, -4.1, 6.25))
    m.boite("Pierre_sombre", (0.9, 0.7, 0.8), (0, 1.5, 4.2), biseau=0.05)
    m.cylindre("Fer_noirci", 0.28, 0.28, 0, None, seg=10, debut=(-0.12, -4.05, 6.15), fin=(0.12, -4.05, 6.15))
    m.cylindre("Corde", 0.04, 0.04, 0, None, seg=4, debut=(0, -4.1, 6.1), fin=(0, -4.1, 2.6))
    m.boite("Pierre_claire", (1.1, 0.9, 0.8), (0, -4.1, 1.95), biseau=0.06)
    m.boite("Corde", (0.09, 0.95, 0.86), (0, -4.1, 1.95))
    m.boite("Corde", (1.15, 0.09, 0.86), (0, -4.1, 1.95))
    m.cylindre("Bois_sombre", 0.3, 0.3, 0, None, seg=8, debut=(-0.75, 0.35, 1.1), fin=(0.75, 0.35, 1.1))
    m.cylindre("Corde", 0.34, 0.34, 0, None, seg=8, debut=(-0.3, 0.35, 1.1), fin=(0.3, 0.35, 1.1))
    return m.terminer(OUT, vue="decor")


def echafaudage():
    m = Modele("Echafaudage")
    for x in (-1.6, 1.6):
        for y in (-0.7, 0.7):
            m.boite("Bois_sombre", (0.17, 0.17, 4.4), (x, y, 2.2))
        poutre(m, "Bois_sombre", (x, -0.7, 0.3), (x, 0.7, 2.0), ep=0.1)
    for z in (1.9, 3.7):
        for k in range(4):
            m.boite("Bois_clair", (3.7, 0.38, 0.09), (0.05 * (k % 2), -0.6 + k * 0.4, z), biseau=0.015)
    poutre(m, "Bois_sombre", (-1.6, -0.75, 0.3), (1.6, -0.75, 1.8), ep=0.1)
    poutre(m, "Bois_sombre", (1.6, -0.75, 2.1), (-1.6, -0.75, 3.6), ep=0.1)
    for s in (-1, 1):
        poutre(m, "Bois_clair", (0.9 + s * 0.28, -1.35, 0), (0.9 + s * 0.28, -0.72, 2.3), ep=0.1)
    for k in range(6):
        t = (k + 0.7) / 6.5
        m.boite("Bois_clair", (0.56, 0.07, 0.07), (0.9, -1.35 + 0.63 * t, 2.3 * t))
    caisse(m, (-0.9, 0.1, 1.95), 0.55, rot=14)
    m.cylindre("Bois_sombre", 0.2, 0.24, 0.36, (0.3, 0.3, 3.92), seg=8)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ camp de bûcherons
def scierie():
    """Scierie ouverte : toit sur poteaux, banc de scie circulaire, tronc en cours de coupe, planches."""
    m = Modele("Scierie")
    m.boite("Bois_sombre", (6.4, 4.2, 0.2), (0, 0, 0.1))
    for i in range(11):
        m.boite("Bois_clair", (0.54, 4.15, 0.06), (-2.95 + i * 0.59, 0, 0.22))
    for x in (-2.9, 0, 2.9):
        for y in (-1.85, 1.85):
            m.boite("Bois_sombre", (0.26, 0.26, 3.0), (x, y, 1.7), biseau=0.03)
        poutre(m, "Bois_sombre", (x, -1.85, 2.6), (x, -1.15, 3.15), ep=0.15)
        poutre(m, "Bois_sombre", (x, 1.85, 2.6), (x, 1.15, 3.15), ep=0.15)
        m.boite("Bois_sombre", (0.24, 4.1, 0.24), (x, 0, 3.2))
    toit_deux_pans(m, "Tuile_verte", 6.4, 4.4, 3.25, 1.5, debord=0.45)
    m.boite("Bois_clair", (3.6, 1.0, 0.18), (-0.3, 0, 1.05), biseau=0.03)
    for x in (-1.8, 1.2):
        for y in (-0.38, 0.38):
            m.boite("Bois_sombre", (0.18, 0.18, 0.85), (x, y, 0.62))
    n = 18
    pts = []
    for i in range(n * 2):
        a, r = pi * i / n, 0.72 if i % 2 else 0.6
        pts.append((0.3 + cos(a) * r, 1.25 + sin(a) * r))
    m.contour_extrude("Fer_clair", pts, 0.05)
    m.cylindre("Fer_noirci", 0.14, 0.14, 0, None, seg=8, debut=(0.3, -0.12, 1.25), fin=(0.3, 0.12, 1.25))
    m.cylindre("Ecorce", 0.36, 0.34, 0, None, seg=9, debut=(-2.5, 0, 1.5), fin=(-0.25, 0, 1.5))
    m.cylindre("Entaille", 0.29, 0.29, 0, None, seg=9, debut=(-0.26, 0, 1.5), fin=(-0.23, 0, 1.5))
    for k in range(7):
        m.boite("Entaille", (2.2, 0.34, 0.09), (1.9 + 0.05 * (k % 2), 1.1 + 0.03 * (k % 3), 0.32 + k * 0.1), biseau=0.01, rot_z=(k % 3 - 1) * 2)
    m.caillou("Paille", 0.55, (0.4, -0.95, 0.2), echelle=(1.5, 1, 0.5), bruit=0.15)
    return m.terminer(OUT, vue="decor")


def tente():
    m = Modele("Tente")
    import bmesh
    for s in (-1, 1):
        bm = bmesh.new()
        ext = [(s * 1.45, -1.6, 0), (s * 1.45, 1.6, 0), (0.0, 1.5, 2.1), (0.0, -1.5, 2.1)]
        a = [bm.verts.new(p) for p in ext]
        b = [bm.verts.new((x - s * 0.07, y, z - 0.07 if z else 0)) for x, y, z in ext]
        bm.faces.new(a); bm.faces.new(list(reversed(b)))
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
        m.ajouter(bm, "Toile_jaune" if s == 1 else "Laine")
    m.convexe("Laine", [(-1.4, 1.5, 0), (1.4, 1.5, 0), (0, 1.45, 2.05), (-1.4, 1.55, 0), (1.4, 1.55, 0), (0, 1.5, 2.05)])
    for y in (-1.55, 1.55):
        for s in (-1, 1):
            poutre(m, "Bois_sombre", (s * 1.5, y, 0), (-s * 0.15, y, 2.35), ep=0.1)
    m.cylindre("Bois_sombre", 0.05, 0.05, 0, None, seg=5, debut=(0, -1.8, 2.13), fin=(0, 1.8, 2.13))
    m.boite("Tissu", (0.8, 1.9, 0.14), (-0.45, 0.3, 0.1), biseau=0.05)
    m.boite("Laine", (0.65, 0.35, 0.18), (-0.45, 1.05, 0.2), biseau=0.06)
    lanterne(m, 0.6, -0.9, 0.2, 0.9)
    return m.terminer(OUT, vue="decor")


def feu_de_camp():
    m = Modele("FeuDeCamp")
    for i in range(9):
        a = 2 * pi * i / 9
        m.roche((cos(a) * 0.85, sin(a) * 0.85, 0.1), (0.24, 0.2, 0.2), n=12, biseau=0, cles=GRIS, graine=i + 60)
    m.cylindre("Pierre_noire", 0.65, 0.6, 0.06, (0, 0, 0.03), seg=9)
    for i in range(5):
        a = 2 * pi * i / 5
        m.cylindre("Ecorce", 0.1, 0.08, 0, None, seg=6, debut=(cos(a) * 0.62, sin(a) * 0.62, 0.06), fin=(-cos(a) * 0.08, -sin(a) * 0.08, 0.75))
    for x, y, h, r in ((0, 0, 1.15, 0.26), (0.2, 0.1, 0.8, 0.19), (-0.18, 0.08, 0.75, 0.18), (0.02, -0.2, 0.7, 0.17)):
        m.cristal("Braises", (x, y, 0.1), (x * 0.7, y * 0.7, h), r, seg=5, base=0.3, aplati=1)
    for a in (0.6, 3.4):
        m.cylindre("Ecorce", 0.24, 0.24, 0, None, seg=8, debut=(cos(a) * 1.7 - sin(a) * 0.8, sin(a) * 1.7 + cos(a) * 0.8, 0.24),
                   fin=(cos(a) * 1.7 + sin(a) * 0.8, sin(a) * 1.7 - cos(a) * 0.8, 0.24))
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ animaux (face vers -Y)
def poule(nom, plume):
    m = Modele(nom)
    m.caillou(plume, 0.42, (0, 0.03, 0.62), echelle=(0.85, 1.15, 0.9), bruit=0.04, subdiv=2, sol=False)
    for k in range(5):
        a = (k - 2) * 0.35
        m.cristal(plume, (0, 0.35, 0.72), (sin(a) * 0.3, 0.75, 1.12), 0.1, seg=4, base=0.6, aplati=0.4)
    m.tube(plume, [(0, -0.25, 0.75), (0, -0.4, 1.0), (0, -0.44, 1.15)], [0.24, 0.17, 0.16], seg=7)
    m.caillou(plume, 0.19, (0, -0.46, 1.2), bruit=0.0, subdiv=2, sol=False)
    m.cristal("Bec", (0, -0.6, 1.19), (0, -0.82, 1.15), 0.07, seg=4, base=0.2, aplati=1)
    m.caillou("Tissu", 0.07, (0, -0.6, 1.05), bruit=0, subdiv=1, sol=False)
    for k in range(3):
        m.caillou("Tissu", 0.075, (0, -0.55 + k * 0.1, 1.4 + 0.02 * (k % 2)), echelle=(0.5, 1, 1.2), bruit=0, subdiv=1, sol=False)
    for s in (-1, 1):
        m.boite("Oeil", (0.03, 0.05, 0.05), (s * 0.165, -0.53, 1.25))
        m.caillou("Bois_clair" if plume == "Plume" else "Laine", 0.26, (s * 0.34, 0.08, 0.66), echelle=(0.3, 1.1, 0.7), bruit=0.05, subdiv=2, sol=False)
        m.cylindre("Bec", 0.035, 0.035, 0.3, (s * 0.14, 0.02, 0.15), seg=5)
        for d in (-0.1, 0, 0.1):
            m.boite("Bec", (0.035, 0.18, 0.03), (s * 0.14 + d * 0.7, -0.07, 0.015), rot_z=-d * 200)
    return m.terminer(OUT, vue="decor")


def mouton():
    m = Modele("Mouton")
    alea = random.Random(2)
    m.caillou("Laine", 0.72, (0, 0.05, 1.0), echelle=(0.9, 1.25, 0.85), bruit=0.05, subdiv=2, sol=False)
    for i in range(16):
        a, e = i * 2.4, -0.3 + (i / 15) * 1.5
        m.caillou("Laine", 0.26, (cos(a) * cos(e) * 0.58, 0.05 + sin(a) * cos(e) * 0.8, 1.0 + sin(e) * 0.52), bruit=0.08, subdiv=1, sol=False)
    m.caillou("Peau_sombre", 0.3, (0, -0.98, 1.22), echelle=(0.75, 1.1, 0.95), bruit=0.0, subdiv=2, sol=False)
    m.caillou("Laine", 0.24, (0, -0.82, 1.48), echelle=(1.1, 1, 0.7), bruit=0.08, subdiv=2, sol=False)
    for s in (-1, 1):
        m.cristal("Peau_sombre", (s * 0.2, -0.85, 1.35), (s * 0.5, -0.8, 1.25), 0.09, seg=5, base=0.5, aplati=0.5)
        m.boite("Fleur_blanche", (0.05, 0.05, 0.09), (s * 0.17, -1.2, 1.32))
        m.boite("Oeil", (0.05, 0.06, 0.05), (s * 0.18, -1.21, 1.32))
        for y in (-0.45, 0.55):
            m.cylindre("Peau_sombre", 0.1, 0.09, 0.62, (s * 0.32, y, 0.31), seg=6)
    return m.terminer(OUT, vue="decor")


def chat():
    m = Modele("Chat")
    c = "Pierre_noire"
    m.caillou(c, 0.3, (0, 0.1, 0.42), echelle=(0.75, 1.05, 1.15), bruit=0.02, subdiv=2, sol=False)
    m.caillou(c, 0.24, (0, -0.12, 0.88), echelle=(1.05, 0.95, 0.9), bruit=0.0, subdiv=2, sol=False)
    for s in (-1, 1):
        m.cristal(c, (s * 0.13, -0.1, 1.0), (s * 0.17, -0.1, 1.24), 0.08, seg=4, base=0.3, aplati=0.6)
        m.boite("Potion", (0.06, 0.03, 0.07), (s * 0.09, -0.35, 0.92))
        m.cylindre(c, 0.06, 0.07, 0.45, (s * 0.1, -0.16, 0.22), seg=6)
    m.boite("Fleur_rose", (0.05, 0.04, 0.03), (0, -0.36, 0.83))
    m.tube(c, [(0, 0.35, 0.15), (0.25, 0.5, 0.12), (0.42, 0.3, 0.14), (0.36, 0.08, 0.16)], [0.07, 0.065, 0.06, 0.04], seg=6)
    return m.terminer(OUT, vue="decor")


def papillon():
    """Deux ailes en pièces séparées (battues par le client) autour d'un corps."""
    m = Modele("Papillon")
    m.cylindre("Oeil", 0.04, 0.025, 0, None, seg=5, debut=(0, -0.22, 0), fin=(0, 0.22, 0))
    import bmesh
    for s, cle in ((-1, "Aile_gauche"), (1, "Aile_droite")):
        bm = bmesh.new()
        pts = [(0.03, -0.08), (0.28, -0.36), (0.5, -0.3), (0.46, -0.05), (0.3, 0.03), (0.4, 0.2), (0.26, 0.36), (0.08, 0.2)]
        h = [bm.verts.new((s * x, y, 0.012)) for x, y in pts]
        b = [bm.verts.new((s * x, y, -0.012)) for x, y in pts]
        bm.faces.new(h); bm.faces.new(list(reversed(b)))
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            bm.faces.new((h[i], h[j], b[j], b[i]))
        m.ajouter(bm, cle)
    return m.terminer(OUT, vue="decor")


def oiseau():
    m = Modele("Oiseau")
    m.caillou("Tissu_bleu", 0.2, (0, 0, 0), echelle=(0.8, 1.5, 0.8), bruit=0, subdiv=2, sol=False)
    m.caillou("Tissu_bleu", 0.13, (0, -0.3, 0.08), bruit=0, subdiv=2, sol=False)
    m.cristal("Bec", (0, -0.4, 0.07), (0, -0.56, 0.05), 0.04, seg=4, base=0.2, aplati=1)
    m.cristal("Tissu_bleu", (0, 0.22, 0), (0, 0.65, 0.03), 0.13, seg=4, base=0.8, aplati=0.2)
    import bmesh
    for s, cle in ((-1, "Aile_gauche"), (1, "Aile_droite")):
        bm = bmesh.new()
        pts = [(0.08, -0.16), (0.5, -0.24), (0.95, -0.02), (0.5, 0.1), (0.08, 0.16)]
        h = [bm.verts.new((s * x, y, 0.05)) for x, y in pts]
        b = [bm.verts.new((s * x, y, 0.02)) for x, y in pts]
        bm.faces.new(h); bm.faces.new(list(reversed(b)))
        for i in range(5):
            j = (i + 1) % 5
            bm.faces.new((h[i], h[j], b[j], b[i]))
        m.ajouter(bm, cle)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ accessoires des habitants
# Tête R15 ≈ cube de 1.2 : origine au centre de la tête, dessus à z = 0.6, face à y = -0.6
def acc_chapeau_paille():
    m = Modele("Acc_ChapeauPaille")
    m.cylindre("Paille", 1.12, 1.05, 0.08, (0, 0, 0.45), seg=14)
    m.cylindre("Paille", 0.68, 0.55, 0.5, (0, 0, 0.72), seg=12)
    m.cylindre("Tissu", 0.7, 0.68, 0.14, (0, 0, 0.55), seg=12)
    return m.terminer(OUT, vue="decor")


def acc_casque_mineur():
    m = Modele("Acc_CasqueMineur")
    m.cylindre("Toile_jaune", 0.74, 0.7, 0.3, (0, 0, 0.42), seg=12)
    m.cylindre("Toile_jaune", 0.7, 0.42, 0.26, (0, 0, 0.7), seg=12)
    m.cylindre("Toile_jaune", 0.42, 0.1, 0.1, (0, 0, 0.88), seg=12)
    m.cylindre("Toile_jaune", 0.88, 0.86, 0.06, (0, -0.06, 0.3), seg=12)
    m.boite("Toile_jaune", (0.14, 1.1, 0.1), (0, 0, 0.88), biseau=0.03)
    m.cylindre("Fer_sombre", 0.2, 0.22, 0, None, seg=9, debut=(0, -0.66, 0.6), fin=(0, -0.84, 0.6))
    m.cylindre("Lampe", 0.17, 0.17, 0, None, seg=9, debut=(0, -0.84, 0.6), fin=(0, -0.87, 0.6))
    return m.terminer(OUT, vue="decor")


def acc_capuche():
    m = Modele("Acc_Capuche")
    m.tube("Tuile_violette", [(0, 0.12, -0.75), (0, 0.12, -0.2), (0, 0.14, 0.35), (0, 0.22, 0.7), (0, 0.45, 0.95)], [0.98, 0.8, 0.78, 0.5, 0.05], seg=10)
    m.boite("Oeil", (1.0, 0.14, 1.0), (0, -0.6, -0.02), biseau=0.05)
    m.anneau("Or", 0.62, 0.07, (0, -0.62, 0.0), axe="Y", seg=12)
    for s in (-1, 1):
        m.boite("Champi_lueur", (0.15, 0.06, 0.1), (s * 0.22, -0.69, 0.06))
    return m.terminer(OUT, vue="decor")


def cheveux(nom, cle, forme):
    m = Modele(nom)
    m.cylindre(cle, 0.68, 0.6, 0.3, (0, 0.03, 0.52), seg=11)
    m.cylindre(cle, 0.6, 0.25, 0.16, (0, 0.03, 0.75), seg=11)
    m.boite(cle, (1.22, 0.45, 0.9), (0, 0.42, 0.18), biseau=0.12)
    for k in range(5):  # frange
        m.cristal(cle, (-0.46 + k * 0.23, -0.5, 0.68), (-0.42 + k * 0.23, -0.68, 0.3 + 0.06 * (k % 2)), 0.15, seg=5, base=0.4, aplati=0.6)
    if forme == "long":
        for s in (-1, 1):
            m.boite(cle, (0.2, 0.75, 1.2), (s * 0.6, 0.18, 0.05), biseau=0.08)
        m.boite(cle, (1.25, 0.32, 1.7), (0, 0.56, -0.25), biseau=0.12)
    elif forme == "chignon":
        m.caillou(cle, 0.36, (0, 0.38, 1.0), bruit=0.06, subdiv=2, sol=False)
        m.anneau("Tissu", 0.24, 0.06, (0, 0.32, 0.82), seg=9)
    elif forme == "epis":
        for k in range(7):
            a = k * 0.9
            m.cristal(cle, (cos(a) * 0.32, sin(a) * 0.32, 0.65), (cos(a) * 0.55, sin(a) * 0.55 + 0.05, 1.12), 0.2, seg=5, base=0.3, aplati=0.8)
    return m.terminer(OUT, vue="decor")


def acc_barbe(nom, cle):
    m = Modele(nom)
    for k in range(5):
        x = -0.4 + k * 0.2
        m.cristal(cle, (x, -0.56, -0.12), (x * 0.65, -0.68, -0.85 + abs(x) * 0.5), 0.17, seg=5, base=0.3, aplati=0.7)
    for s in (-1, 1):
        m.cristal(cle, (s * 0.04, -0.66, -0.1), (s * 0.42, -0.68, -0.2), 0.1, seg=5, base=0.35, aplati=0.8)
        m.boite(cle, (0.12, 0.4, 0.45), (s * 0.6, -0.35, -0.1), biseau=0.04)
    return m.terminer(OUT, vue="decor")


def acc_tablier(nom, cle):
    """Tablier : origine au centre du torse (2 de large, 1.6 de haut, 1 d'épaisseur)."""
    m = Modele(nom)
    m.boite(cle, (1.25, 0.08, 0.9), (0, -0.56, 0.2), biseau=0.03)
    m.boite(cle, (1.75, 0.09, 1.45), (0, -0.57, -0.95), biseau=0.03)
    m.boite("Bande", (2.12, 1.14, 0.16), (0, 0, -0.3), biseau=0.02)
    m.boite("Laiton", (0.26, 0.06, 0.24), (0.0, -0.6, -0.3), biseau=0.02)
    m.boite("Bande", (0.75, 0.05, 0.42), (0, -0.63, -0.85), biseau=0.02)
    for s in (-1, 1):
        m.boite("Bande", (0.14, 1.1, 0.07), (s * 0.5, 0, 0.83))
        m.boite("Bande", (0.14, 0.07, 1.15), (s * 0.5, 0.54, 0.27))
    return m.terminer(OUT, vue="decor")


def acc_sac():
    m = Modele("Acc_Sac")
    m.boite("Bande", (1.2, 0.6, 1.3), (0, 0.85, -0.05), biseau=0.12)
    m.boite("Manche", (1.25, 0.66, 0.4), (0, 0.85, 0.48), biseau=0.1)
    m.cylindre("Tissu", 0.22, 0.22, 0, None, seg=8, debut=(-0.72, 0.85, 0.85), fin=(0.72, 0.85, 0.85))
    for s in (-1, 1):
        m.boite("Laiton", (0.14, 0.06, 0.18), (s * 0.3, 0.53 + 0.65, 0.28))
        m.boite("Bande", (0.16, 1.15, 0.08), (s * 0.55, 0, 0.84))
        m.boite("Bande", (0.16, 0.08, 1.2), (s * 0.55, -0.55, 0.25))
    return m.terminer(OUT, vue="decor")


def acc_panier():
    m = Modele("Acc_Panier")
    m.cylindre("Paille", 0.42, 0.55, 0.45, (0, 0, 0), seg=10)
    m.anneau("Paille_sombre", 0.55, 0.06, (0, 0, 0.23), seg=10)
    m.anneau("Paille_sombre", 0.5, 0.05, (0, 0, 0.25), axe="Y", seg=12)
    for k in range(6):
        a = k * 1.05
        m.caillou("Tissu" if k % 2 else "Feuillage_clair", 0.17, (cos(a) * 0.26, sin(a) * 0.26, 0.26), bruit=0.05, sol=False)
    return m.terminer(OUT, vue="decor")


MODELES = {
    "Etabli": etabli, "EntreeMine": entree_mine, "Etai": etai, "Rail": rail,
    "WagonnetCuivre": lambda: wagonnet("WagonnetCuivre", "Cuivre", "Cuivre_clair"),
    "WagonnetFer": lambda: wagonnet("WagonnetFer", "Fer_lame", "Fer_clair"),
    "LanterneMine": lanterne_mine, "Stalagmites1": lambda: stalagmites("Stalagmites1", 5),
    "Stalactites1": lambda: stalagmites("Stalactites1", 9, True), "TasMinerai": tas_minerai, "Grue": grue,
    "Echafaudage": echafaudage, "Scierie": scierie, "Tente": tente, "FeuDeCamp": feu_de_camp,
    "Poule1": lambda: poule("Poule1", "Plume"), "Poule2": lambda: poule("Poule2", "Fleur_blanche"), "Mouton": mouton, "Chat": chat,
    "Papillon": papillon, "Oiseau": oiseau,
    "Acc_ChapeauPaille": acc_chapeau_paille, "Acc_CasqueMineur": acc_casque_mineur, "Acc_Capuche": acc_capuche,
    "Acc_CheveuxLongs": lambda: cheveux("Acc_CheveuxLongs", "Tuile", "long"),
    "Acc_CheveuxChignon": lambda: cheveux("Acc_CheveuxChignon", "Bande", "chignon"),
    "Acc_CheveuxEpis": lambda: cheveux("Acc_CheveuxEpis", "Paille", "epis"),
    "Acc_CheveuxGris": lambda: cheveux("Acc_CheveuxGris", "Pierre_claire", "court"),
    "Acc_BarbeRousse": lambda: acc_barbe("Acc_BarbeRousse", "Tuile"), "Acc_BarbeGrise": lambda: acc_barbe("Acc_BarbeGrise", "Pierre_claire"),
    "Acc_TablierCuir": lambda: acc_tablier("Acc_TablierCuir", "Manche"), "Acc_TablierBlanc": lambda: acc_tablier("Acc_TablierBlanc", "Laine"),
    "Acc_Sac": acc_sac, "Acc_Panier": acc_panier,
}

for nom, f in MODELES.items():
    if not SEULS or nom in SEULS:
        f()
