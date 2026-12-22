"""Village et campagne : maisons, taverne, beffroi, moulin, étals, mobilier de rue, ferme.

Usage : blender -b --python modeles_village.py -- <dossier_sortie> [nom_du_modele ...]
Conventions : sol à z = 0, façade vers -Y. Pièces « Vitre » et « Lampe » allumées la nuit par le client.
"""
import os
import random
import sys
from math import pi, cos, sin

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
from lowpoly import Modele
from briques import (poutre, toit_deux_pans, pignon, tonneau, caisse, enclume, fenetre, porte, tourne, lanterne,
                     cheminee, soubassement, volets)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEULS = args[1:]


# ------------------------------------------------------------------ maisons
def mur_colombage(m, l, y, z0, h, croix=()):
    """Colombages d'une façade (-Y) : montants, traverses, croix de Saint-André."""
    n = max(2, round(l / 1.5))
    for i in range(n + 1):
        m.boite("Bois_sombre", (0.2, 0.16, h), (-l / 2 + i * l / n, y, z0 + h / 2))
    for z in (z0 + 0.1, z0 + h - 0.1):
        m.boite("Bois_sombre", (l + 0.15, 0.2, 0.2), (0, y, z))
    for i in croix:
        x0, x1 = -l / 2 + i * l / n, -l / 2 + (i + 1) * l / n
        poutre(m, "Bois_sombre", (x0, y - 0.02, z0 + 0.15), (x1, y - 0.02, z0 + h - 0.15), ep=0.13)
        poutre(m, "Bois_sombre", (x1, y - 0.02, z0 + 0.15), (x0, y - 0.02, z0 + h - 0.15), ep=0.13)


def etage(m, L, P, z, h, facade, cote=True, volet="Tissu_vert"):
    """Un niveau : murs d'enduit, colombages sur les 4 faces, fenêtres latérales."""
    m.boite("Enduit", (L, P, h), (0, 0, z + h / 2))
    n = max(2, round(L / 1.5))
    mur_colombage(m, L, -P / 2, z, h, facade)
    tourne(m, 180, lambda: mur_colombage(m, L, -P / 2, z, h, (0, n - 1)))
    np_ = max(2, round(P / 1.5))
    for a in (90, -90):
        def face():
            mur_colombage(m, P, -L / 2, z, h, (0,) if np_ > 2 else ())
            if cote:
                xf = P / np_ * (0.5 if np_ % 2 == 0 else 0.0)
                fenetre(m, xf, -L / 2 - 0.05, z + h * 0.55, l=0.75, h=0.85, jardiniere=False)
                volets(m, xf, -L / 2 - 0.06, z + h * 0.55, 0.75, 0.85, volet)
        tourne(m, a, face)


def maison1():
    """Chaumière d'un étage, toit de paille épais, jardinet."""
    m = Modele("Maison1")
    L, P, H, zs = 5.4, 4.2, 2.5, 0.45
    soubassement(m, L, P, zs)
    etage(m, L, P, zs, H, (0,), volet="Tissu_bleu")
    porte(m, 0.0, -P / 2 - 0.08, zs, l=1.05, h=1.95)
    fenetre(m, 1.75, -P / 2 - 0.08, zs + 1.4, l=0.85, h=0.85)
    volets(m, 1.75, -P / 2 - 0.09, zs + 1.4, 0.85, 0.85, "Tissu_bleu")
    for s in (-1, 1):
        pignon(m, "Enduit", s * L / 2, P, zs + H, 2.2)
        poutre(m, "Bois_sombre", (s * (L / 2 + 0.1), 0, zs + H), (s * (L / 2 + 0.1), 0, zs + H + 2.0), ep=0.16)
    toit_deux_pans(m, "Paille", L, P, zs + H, 2.2, debord=0.55)
    cheminee(m, -1.6, 1.0, zs + H, zs + H + 2.6)
    m.boite("Pierre", (1.5, 0.6, 0.22), (0, -P / 2 - 0.5, 0.11), biseau=0.04)
    lanterne(m, 0.85, -P / 2 - 0.3, zs + 2.0, 0.8)
    # massif de fleurs le long du mur
    for i in range(5):
        x = 1.0 + i * 0.4
        m.caillou("Feuillage", 0.24, (x, -P / 2 - 0.45, 0.1), bruit=0.15)
        m.caillou(("Fleur_rose", "Toile_jaune", "Fleur_blanche")[i % 3], 0.08, (x, -P / 2 - 0.58, 0.34), bruit=0, subdiv=1, sol=False)
    tonneau(m, (-L / 2 - 0.55, -P / 2 + 0.6, 0.0), r=0.34, h=0.85)
    return m.terminer(OUT, vue="decor")


def maison2():
    """Maison à deux niveaux, étage en encorbellement, toit de tuiles et lucarne."""
    m = Modele("Maison2")
    L, P, H, zs = 5.0, 4.2, 2.5, 0.45
    soubassement(m, L, P, zs)
    etage(m, L, P, zs, H, (), volet="Tissu_vert")
    z2, L2, P2 = zs + H + 0.2, L + 0.5, P + 0.7
    m.boite("Bois_sombre", (L2, P2, 0.22), (0, 0, zs + H + 0.1), biseau=0.02)
    for i in range(6):  # abouts de solives
        m.boite("Bois_clair", (0.2, P2 + 0.25, 0.18), (-L2 / 2 + 0.35 + i * (L2 - 0.7) / 5, 0, zs + H - 0.05))
    etage(m, L2, P2, z2, 2.3, (0, 3), volet="Tissu_vert")
    porte(m, -1.25, -P / 2 - 0.08, zs, l=1.1, h=2.0)
    fenetre(m, 1.2, -P / 2 - 0.08, zs + 1.4, l=1.15, h=0.95)
    for x in (-0.75, 0.75):
        fenetre(m, x, -P2 / 2 - 0.08, z2 + 1.3, l=0.75, h=0.95)
    zt = z2 + 2.3
    for s in (-1, 1):
        pignon(m, "Enduit", s * L2 / 2, P2, zt, 2.4)
        poutre(m, "Bois_sombre", (s * (L2 / 2 + 0.1), 0, zt), (s * (L2 / 2 + 0.1), 0, zt + 2.2), ep=0.16)
        poutre(m, "Bois_sombre", (s * (L2 / 2 + 0.1), -1.1, zt + 0.9), (s * (L2 / 2 + 0.1), 1.1, zt + 0.9), ep=0.14)
    toit_deux_pans(m, "Tuile", L2, P2, zt, 2.4, debord=0.4)
    # lucarne
    m.boite("Enduit", (1.2, 1.4, 1.1), (0, -1.35, zt + 1.05))
    fenetre(m, 0, -2.1, zt + 1.05, l=0.6, h=0.65, jardiniere=False)
    tourne(m, 90, lambda: toit_deux_pans(m, "Tuile", 1.5, 1.3, 0, 0.6, debord=0.2), pos=(0, -1.35, zt + 1.6))
    cheminee(m, 1.7, 0.9, zt + 0.6, zt + 3.1)
    m.boite("Pierre", (1.6, 0.6, 0.22), (-1.25, -P / 2 - 0.5, 0.11), biseau=0.04)
    lanterne(m, -0.4, -P / 2 - 0.3, zs + 1.95, 0.8)
    caisse(m, (L / 2 + 0.6, -0.9, 0.0), 0.7, rot=8)
    return m.terminer(OUT, vue="decor")


def maison3():
    """Maison haute à balcon fleuri et escalier extérieur, toit bleu ardoise."""
    m = Modele("Maison3")
    L, P, H, zs = 4.6, 4.4, 2.4, 0.45
    soubassement(m, L, P, zs)
    m.boite("Pierre", (L, P, H), (0, 0, zs + H / 2), biseau=0.04)  # rez-de-chaussée en pierre
    alea = random.Random(5)
    for i in range(34):
        c = ("Pierre_sombre", "Pierre_claire")[i % 2]
        z = zs + alea.uniform(0.2, H - 0.2)
        s = 1 if i % 4 < 2 else -1
        if i % 2:
            m.boite(c, (0.5, 0.06, 0.24), (alea.uniform(-L / 2 + 0.3, L / 2 - 0.3), s * (P / 2 + 0.01), z), biseau=0.02)
        else:
            m.boite(c, (0.06, 0.5, 0.24), (s * (L / 2 + 0.01), alea.uniform(-P / 2 + 0.3, P / 2 - 0.3), z), biseau=0.02)
    z2 = zs + H
    etage(m, L + 0.2, P + 0.2, z2, 2.4, (0,), volet="Tissu")
    porte(m, 0.9, -P / 2 - 0.08, zs, l=1.1, h=1.95)
    fenetre(m, -1.1, -P / 2 - 0.08, zs + 1.4, l=0.9, h=0.85)
    # balcon
    yb = -P / 2 - 0.65
    m.boite("Bois_clair", (L - 0.2, 1.1, 0.14), (0, yb, z2 + 0.05), biseau=0.02)
    for s in (-1, 1):
        poutre(m, "Bois_sombre", (s * 1.8, -P / 2, z2 - 0.9), (s * 1.8, yb - 0.35, z2), ep=0.16)
    for i in range(10):
        m.boite("Bois_sombre", (0.07, 0.07, 0.75), (-L / 2 + 0.2 + i * (L - 0.4) / 9, yb - 0.5, z2 + 0.45))
    m.boite("Bois_sombre", (L - 0.1, 0.12, 0.1), (0, yb - 0.5, z2 + 0.85))
    for x in (-1.3, 0, 1.3):
        m.boite("Bois_clair", (0.9, 0.26, 0.24), (x, yb - 0.68, z2 + 0.62), biseau=0.02)
        for k in range(3):
            m.caillou("Feuillage", 0.16, (x - 0.28 + k * 0.28, yb - 0.7, z2 + 0.78), bruit=0.1, sol=False)
            m.caillou(("Tissu", "Fleur_rose", "Toile_jaune")[k], 0.075, (x - 0.28 + k * 0.28, yb - 0.8, z2 + 0.9), bruit=0, subdiv=1, sol=False)
    porte(m, 0.8, -P / 2 - 0.16, z2 + 0.1, l=0.95, h=1.8)
    fenetre(m, -0.95, -P / 2 - 0.16, z2 + 1.35, l=0.8, h=0.9, jardiniere=False)
    zt = z2 + 2.4
    for s in (-1, 1):
        pignon(m, "Enduit", s * (L / 2 + 0.1), P + 0.2, zt, 2.6)
    toit_deux_pans(m, "Tuile_bleue", L + 0.2, P + 0.2, zt, 2.6, debord=0.45)
    cheminee(m, -1.4, 1.0, zt + 0.5, zt + 3.2)
    lanterne(m, 0.05, -P / 2 - 0.3, zs + 1.95, 0.8)
    tonneau(m, (-L / 2 - 0.5, -P / 2 + 0.3, 0.0), r=0.32, h=0.8)
    tonneau(m, (-L / 2 - 0.55, -P / 2 + 1.1, 0.0), r=0.32, h=0.8)
    return m.terminer(OUT, vue="decor")


def maison4():
    """Maison en L : corps principal et aile avancée avec grande fenêtre."""
    m = Modele("Maison4")
    L, P, H, zs = 6.4, 3.8, 2.6, 0.45
    soubassement(m, L, P, zs)
    etage(m, L, P, zs, H, (0,), volet="Tissu")
    zt = zs + H
    for s in (-1, 1):
        pignon(m, "Enduit", s * L / 2, P, zt, 2.0)
    toit_deux_pans(m, "Tuile_rouge", L, P, zt, 2.0, debord=0.4)

    def aile():
        soubassement(m, 3.6, 2.8, zs)
        etage(m, 3.6, 2.8, zs, H, (), cote=False)
        pignon(m, "Enduit", 1.8, 2.8, zt, 1.7)
        toit_deux_pans(m, "Tuile_rouge", 3.9, 2.8, zt, 1.7, debord=0.35)
    tourne(m, -90, aile, pos=(1.6, -2.4, 0))
    fenetre(m, 1.6, -4.28, zs + 1.4, l=1.3, h=1.1)
    porte(m, -0.75, -P / 2 - 0.08, zs, l=1.1, h=2.0)
    fenetre(m, -2.35, -P / 2 - 0.08, zs + 1.4, l=0.8, h=0.85)
    # auvent sur poteaux
    m.boite("Tuile_rouge", (2.2, 1.3, 0.12), (-0.75, -P / 2 - 0.6, zs + 2.45), rot_x=15)
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.14, 0.14, 2.7), (-0.75 + s * 0.95, -P / 2 - 1.1, 1.35))
    m.boite("Pierre", (2.2, 1.2, 0.2), (-0.75, -P / 2 - 0.7, 0.1), biseau=0.03)
    lanterne(m, -0.75, -P / 2 - 1.0, zs + 1.9, 0.8)
    cheminee(m, -2.1, 0.8, zt + 0.5, zt + 2.8)
    for i in range(3):
        m.cylindre("Ecorce", 0.16, 0.16, 0, None, seg=7, debut=(-L / 2 - 0.35, -0.9 + i * 0.34, 0.16), fin=(-L / 2 - 0.35 - 0.02, 0.7 + i * 0.05, 0.16))
    return m.terminer(OUT, vue="decor")


def taverne():
    """Grande taverne : pierre et colombages, enseigne à chope, terrasse avec tables et tonneaux."""
    m = Modele("Taverne")
    L, P, H, zs = 8.0, 5.2, 2.7, 0.5
    soubassement(m, L, P, zs)
    etage(m, L, P, zs, H, (0, 4), volet="Tissu")
    z2 = zs + H + 0.2
    m.boite("Bois_sombre", (L + 0.5, P + 0.6, 0.22), (0, 0, zs + H + 0.1), biseau=0.02)
    etage(m, L + 0.4, P + 0.5, z2, 2.3, (0, 5), volet="Tissu")
    porte(m, 0, -P / 2 - 0.08, zs, l=1.7, h=2.15)
    for s in (-1, 1):
        fenetre(m, s * 1.95, -P / 2 - 0.08, zs + 1.45, l=1.1, h=1.0)
        lanterne(m, s * 1.15, -P / 2 - 0.32, zs + 2.1, 0.9)
    for x in (-2.0, 0, 2.0):
        fenetre(m, x, -P / 2 - 0.33, z2 + 1.25, l=0.85, h=0.95)
    zt = z2 + 2.3
    for s in (-1, 1):
        pignon(m, "Enduit", s * (L / 2 + 0.2), P + 0.5, zt, 2.7)
        poutre(m, "Bois_sombre", (s * (L / 2 + 0.3), 0, zt), (s * (L / 2 + 0.3), 0, zt + 2.4), ep=0.18)
    toit_deux_pans(m, "Tuile_rouge", L + 0.4, P + 0.5, zt, 2.7, debord=0.45)
    for x in (-2.2, 2.2):
        m.boite("Enduit", (1.2, 1.5, 1.1), (x, -1.55, zt + 1.1))
        fenetre(m, x, -2.35, zt + 1.1, l=0.6, h=0.65, jardiniere=False)
        tourne(m, 90, lambda: toit_deux_pans(m, "Tuile_rouge", 1.6, 1.3, 0, 0.6, debord=0.2), pos=(x, -1.55, zt + 1.65))
    cheminee(m, 2.9, 1.1, zt + 0.6, zt + 3.5, t=0.95)
    # enseigne : chope de bière
    m.boite("Fer_noirci", (0.08, 1.3, 0.08), (3.2, -P / 2 - 0.95, z2 + 0.5))
    m.boite("Bois_clair", (0.14, 0.95, 0.95), (3.2, -P / 2 - 1.1, z2 - 0.15), biseau=0.04)
    for s in (-1, 1):
        m.boite("Toile_jaune", (0.06, 0.38, 0.45), (3.2 + s * 0.09, -P / 2 - 1.15, z2 - 0.2), biseau=0.02)
        m.boite("Fleur_blanche", (0.08, 0.46, 0.15), (3.2 + s * 0.09, -P / 2 - 1.15, z2 + 0.08), biseau=0.03)
    # terrasse
    m.boite("Pierre", (2.4, 0.8, 0.26), (0, -P / 2 - 0.55, 0.13), biseau=0.04)
    for x in (-3.0, 2.6):
        y = -P / 2 - 2.0
        m.cylindre("Bois_clair", 0.65, 0.65, 0.1, (x, y, 0.85), seg=10)
        m.cylindre("Bois_sombre", 0.1, 0.22, 0.8, (x, y, 0.4), seg=6)
        for k in range(3):
            a = 2 * pi * k / 3 + x
            m.cylindre("Bois_sombre", 0.24, 0.2, 0.48, (x + cos(a) * 1.05, y + sin(a) * 0.95, 0.24), seg=8)
        for k in range(2):
            m.cylindre("Bois_sombre", 0.1, 0.09, 0.2, (x - 0.2 + k * 0.45, y + 0.1, 1.0), seg=8)
            m.cylindre("Fleur_blanche", 0.09, 0.07, 0.05, (x - 0.2 + k * 0.45, y + 0.1, 1.12), seg=8)
    for i, (x, z) in enumerate(((-L / 2 - 0.6, 0), (-L / 2 - 0.6, 0.0), (-L / 2 - 0.6, 0.72))):
        yy = (-1.6, -0.75, -1.18)[i]
        m.cylindre("Bois_sombre", 0.4, 0.4, 0, None, seg=10, debut=(x - 0.5, yy, z + 0.4), fin=(x + 0.4, yy, z + 0.4))
        for dx in (-0.35, 0.25):
            m.cylindre("Fer_sombre", 0.42, 0.42, 0, None, seg=10, debut=(x + dx - 0.04, yy, z + 0.4), fin=(x + dx + 0.04, yy, z + 0.4))
    return m.terminer(OUT, vue="decor")


def beffroi():
    """Beffroi à horloge : repère visible de toute la vallée."""
    m = Modele("Beffroi")
    B, H = 3.0, 8.2
    soubassement(m, B + 0.5, B + 0.5, 0.7)
    m.boite("Pierre", (B, B, H), (0, 0, 0.7 + H / 2), biseau=0.06)
    alea = random.Random(9)
    for i in range(60):
        c = ("Pierre_sombre", "Pierre_claire")[i % 2]
        a, z, o = i % 4, 0.9 + alea.uniform(0, H - 0.5), alea.uniform(-B / 2 + 0.4, B / 2 - 0.4)
        d = B / 2 + 0.01
        x, y = ((o, -d), (d, o), (o, d), (-d, o))[a]
        m.boite(c, (0.55, 0.06, 0.26) if a % 2 == 0 else (0.06, 0.55, 0.26), (x, y, z), biseau=0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k in range(9):
                m.boite("Pierre_claire", (0.42 + 0.12 * (k % 2),) * 2 + (0.8,), (sx * B / 2, sy * B / 2, 1.1 + k * 0.92), biseau=0.03)
    porte(m, 0, -B / 2 - 0.08, 0.7, l=1.1, h=2.0)
    # horloge sur les 4 faces
    zc = 7.1
    for a in range(4):
        def cadran():
            y = -B / 2 - 0.05
            m.cylindre("Bois_sombre", 1.0, 1.0, 0, None, seg=16, debut=(0, y + 0.05, zc), fin=(0, y - 0.1, zc))
            m.cylindre("Fleur_blanche", 0.86, 0.86, 0, None, seg=16, debut=(0, y, zc), fin=(0, y - 0.13, zc))
            for k in range(12):
                t = 2 * pi * k / 12
                m.boite("Fer_noirci", (0.07, 0.04, 0.07), (cos(t) * 0.72, y - 0.14, zc + sin(t) * 0.72))
            m.boite("Fer_noirci", (0.08, 0.04, 0.6), (0, y - 0.16, zc + 0.24))
            m.boite("Fer_noirci", (0.42, 0.04, 0.09), (0.18, y - 0.16, zc))
            m.boite("Vitre", (0.45, 0.1, 1.1), (0, y, 4.6))
            m.boite("Pierre_claire", (0.75, 0.12, 0.16), (0, y, 5.28))
        tourne(m, a * 90, cadran)
    # clocher ouvert
    zt = 0.7 + H
    m.boite("Pierre_claire", (B + 0.5, B + 0.5, 0.3), (0, 0, zt + 0.15), biseau=0.05)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.boite("Bois_sombre", (0.32, 0.32, 1.9), (sx * 1.25, sy * 1.25, zt + 1.2), biseau=0.03)
    m.cylindre("Or", 0.62, 0.3, 0.75, (0, 0, zt + 1.35), seg=10)
    m.cylindre("Or", 0.7, 0.62, 0.14, (0, 0, zt + 0.95), seg=10)
    m.caillou("Fer_noirci", 0.12, (0, 0, zt + 0.88), bruit=0, subdiv=1, sol=False)
    m.boite("Bois_sombre", (2.7, 0.2, 0.2), (0, 0, zt + 1.85))
    m.boite("Bois_sombre", (3.1, 3.1, 0.22), (0, 0, zt + 2.2), biseau=0.03)
    import bmesh
    for k, (r0, r1, z0, z1) in enumerate(((2.5, 1.65, 2.25, 3.2), (1.75, 0.95, 3.1, 4.5), (1.05, 0.04, 4.4, 6.4))):
        m.cylindre("Tuile_violette" if k != 1 else "Tuile_bleue", r0, r1, z1 - z0, (0, 0, zt + (z0 + z1) / 2), seg=8)
    m.cylindre("Or", 0.05, 0.03, 0.9, (0, 0, zt + 6.7), seg=6)
    m.caillou("Or", 0.16, (0, 0, zt + 6.5), bruit=0, subdiv=2, sol=False)
    m.contour_extrude("Or", [(0.05, zt + 6.75), (0.75, zt + 6.88), (0.05, zt + 7.05)], 0.05)
    return m.terminer(OUT, vue="decor")


def moulin():
    """Moulin à vent : tour ronde enduite, galerie, coiffe. Les ailes sont un modèle à part (MoulinAiles)."""
    m = Modele("Moulin")
    m.cylindre("Pierre", 2.5, 2.35, 1.0, (0, 0, 0.5), seg=12)
    m.cylindre("Enduit", 2.2, 1.55, 6.0, (0, 0, 4.0), seg=12)
    for i in range(12):
        a = 2 * pi * i / 12
        poutre(m, "Bois_sombre", (cos(a) * 2.2, sin(a) * 2.2, 1.0), (cos(a) * 1.55, sin(a) * 1.55, 7.0), ep=0.12)
    m.cylindre("Bois_clair", 2.75, 2.75, 0.16, (0, 0, 2.9), seg=12)
    for i in range(12):
        a, b = 2 * pi * i / 12, 2 * pi * (i + 1) / 12
        m.boite("Bois_sombre", (0.1, 0.1, 0.85), (cos(a) * 2.62, sin(a) * 2.62, 3.35))
        poutre(m, "Bois_sombre", (cos(a) * 2.62, sin(a) * 2.62, 3.75), (cos(b) * 2.62, sin(b) * 2.62, 3.75), ep=0.09)
        poutre(m, "Bois_sombre", (cos(a) * 1.98, sin(a) * 1.98, 2.1), (cos(a) * 2.6, sin(a) * 2.6, 2.85), ep=0.1)
    porte(m, 0, -2.38, 0.35, l=1.1, h=1.95)
    fenetre(m, 0, -1.86, 4.6, l=0.65, h=0.8, jardiniere=False)
    for a in (90, 180, 270):
        tourne(m, a, lambda: fenetre(m, 0, -1.72, 5.6, l=0.6, h=0.7, jardiniere=False))
    m.cylindre("Tuile_rouge", 1.95, 1.6, 0.7, (0, 0, 7.3), seg=12)
    m.cylindre("Tuile", 1.68, 0.95, 0.8, (0, 0, 8.0), seg=12)
    m.cylindre("Tuile_rouge", 1.0, 0.06, 0.8, (0, 0, 8.75), seg=12)
    m.cylindre("Bois_sombre", 0.22, 0.2, 0, None, seg=8, debut=(0, -0.8, 7.35), fin=(0, -2.35, 7.35))
    for i in range(3):
        m.caillou("Corde", 0.38, (1.9 + (i % 2) * 0.5, -2.2 + i * 0.35, 0), echelle=(1, 0.8, 1.2), bruit=0.1)
    return m.terminer(OUT, vue="decor")


def moulin_ailes():
    """Ailes du moulin, dans le plan XZ, axe à l'origine (tournées par le client)."""
    m = Modele("MoulinAiles")
    m.cylindre("Fer_sombre", 0.32, 0.26, 0, None, seg=8, debut=(0, 0.15, 0), fin=(0, -0.25, 0))
    for k in range(4):
        a = pi / 2 * k
        u, v = Vector((cos(a), 0, sin(a))), Vector((-sin(a), 0, cos(a)))
        poutre(m, "Bois_sombre", (0, 0, 0), u * 4.2, ep=0.17)
        for j in range(7):
            p = u * (1.1 + j * 0.5)
            poutre(m, "Bois_clair", p, p + v * 1.1, ep=0.07)
        poutre(m, "Bois_clair", u * 1.1 + v * 1.1, u * 4.1 + v * 1.1, ep=0.08)
        import bmesh
        bm = bmesh.new()
        pts = [u * 1.15 + v * 0.1, u * 4.05 + v * 0.1, u * 4.05 + v * 1.05, u * 1.15 + v * 1.05]
        av = [bm.verts.new(p + Vector((0, 0.05, 0))) for p in pts]
        ar = [bm.verts.new(p + Vector((0, 0.09, 0))) for p in pts]
        bm.faces.new(av); bm.faces.new(list(reversed(ar)))
        for i in range(4):
            bm.faces.new((av[i], av[(i + 1) % 4], ar[(i + 1) % 4], ar[i]))
        m.ajouter(bm, "Laine" if k % 2 else "Tissu")
    return m.terminer(OUT, vue="decor")


def grange():
    m = Modele("Grange")
    L, P, H = 7.0, 5.4, 3.0
    soubassement(m, L, P, 0.35)
    m.boite("Tissu", (L, P, H), (0, 0, 0.35 + H / 2))
    for s in (-1, 1):
        for i in range(12):
            m.boite("Bois_sombre", (0.05, 0.05, H), (-L / 2 + 0.3 + i * (L - 0.6) / 11, s * (P / 2 + 0.01), 0.35 + H / 2))
        for i in range(9):
            m.boite("Bois_sombre", (0.05, 0.05, H), (s * (L / 2 + 0.01), -P / 2 + 0.3 + i * (P - 0.6) / 8, 0.35 + H / 2))
        pignon(m, "Tissu", s * L / 2, P, 0.35 + H, 2.4)
    for x in (-L / 2, L / 2):
        for y in (-P / 2, P / 2):
            m.boite("Fleur_blanche", (0.3, 0.3, H), (x, y, 0.35 + H / 2))
    # grande porte à croix blanches
    for s in (-1, 1):
        x = s * 0.85
        m.boite("Bois_clair", (1.6, 0.14, 2.5), (x, -P / 2 - 0.08, 1.6))
        for dz in (-1.17, 1.17):
            m.boite("Fleur_blanche", (1.6, 0.2, 0.16), (x, -P / 2 - 0.1, 1.6 + dz))
        for dx in (-0.72, 0.72):
            m.boite("Fleur_blanche", (0.16, 0.2, 2.5), (x + dx, -P / 2 - 0.1, 1.6))
        poutre(m, "Fleur_blanche", (x - 0.7, -P / 2 - 0.16, 0.45), (x + 0.7, -P / 2 - 0.16, 2.75), ep=0.12)
        poutre(m, "Fleur_blanche", (x + 0.7, -P / 2 - 0.16, 0.45), (x - 0.7, -P / 2 - 0.16, 2.75), ep=0.12)
    toit_deux_pans(m, "Paille", L, P, 0.35 + H, 2.4, debord=0.5)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ mobilier et décor de rue
def puits():
    m = Modele("Puits")
    for r in range(3):
        for i in range(10):
            a = 2 * pi * (i + 0.5 * (r % 2)) / 10
            m.boite(("Pierre", "Pierre_claire", "Pierre_sombre")[(i * 7 + r) % 3], (0.68, 0.32, 0.34), (cos(a) * 1.0, sin(a) * 1.0, 0.17 + r * 0.34),
                    rot_z=a * 180 / pi + 90, biseau=0.04)
    m.cylindre("Eau", 0.88, 0.88, 0.05, (0, 0, 0.55), seg=12)
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.2, 0.2, 2.7), (s * 1.05, 0, 1.35), biseau=0.02)
        poutre(m, "Bois_sombre", (s * 1.05, 0, 2.0), (s * 0.55, 0, 2.55), ep=0.12)
    m.cylindre("Bois_clair", 0.13, 0.13, 0, None, seg=8, debut=(-1.05, 0, 2.05), fin=(1.05, 0, 2.05))
    m.cylindre("Corde", 0.17, 0.17, 0, None, seg=8, debut=(-0.25, 0, 2.05), fin=(0.25, 0, 2.05))
    m.cylindre("Corde", 0.025, 0.025, 0, None, seg=4, debut=(0.05, -0.15, 2.0), fin=(0.05, -0.15, 1.4))
    m.cylindre("Bois_clair", 0.2, 0.25, 0.36, (0.05, -0.15, 1.25), seg=8)
    m.anneau("Fer_sombre", 0.24, 0.025, (0.05, -0.15, 1.35), seg=8)
    poutre(m, "Fer_sombre", (1.05, 0, 2.05), (1.35, 0, 2.05), ep=0.07)
    poutre(m, "Fer_sombre", (1.35, 0, 2.05), (1.35, 0, 1.75), ep=0.07)
    toit_deux_pans(m, "Tuile", 2.5, 1.7, 2.6, 0.8, debord=0.15)
    return m.terminer(OUT, vue="decor")


def roue(m, x, y, z, r):
    """Roue dans le plan XZ, axe selon Y."""
    m.anneau("Bois_sombre", r, 0.075, (x, y, z), axe="Y", seg=14)
    m.anneau("Fer_sombre", r + 0.07, 0.03, (x, y, z), axe="Y", seg=14)
    for i in range(8):
        a = 2 * pi * i / 8
        poutre(m, "Bois_clair", (x, y, z), (x + cos(a) * r, y, z + sin(a) * r), ep=0.07)
    m.cylindre("Fer_sombre", 0.12, 0.12, 0, None, seg=8, debut=(x, y - 0.13, z), fin=(x, y + 0.13, z))


def charrette():
    m = Modele("Charrette")
    m.boite("Bois_clair", (2.6, 1.4, 0.1), (0, 0, 0.95))
    for y in (-0.7, 0.7):
        for z in (1.12, 1.38):
            m.boite("Bois_clair", (2.7, 0.07, 0.2), (0, y, z), biseau=0.015)
        for x in (-1.2, 0, 1.2):
            m.boite("Bois_sombre", (0.1, 0.12, 0.75), (x, y, 1.2))
        roue(m, 0.35, y * 1.28, 0.72, 0.64)
        poutre(m, "Bois_sombre", (1.2, y * 0.75, 0.9), (2.9, y * 0.55, 0.62), ep=0.11)
    m.boite("Bois_clair", (0.07, 1.4, 0.45), (-1.3, 0, 1.25))
    for i in range(9):
        m.caillou("Paille" if i % 2 else "Paille_sombre", 0.42, (-0.85 + (i % 4) * 0.5, -0.35 + (i % 3) * 0.35, 1.2 + (i % 2) * 0.2),
                  echelle=(1.2, 1, 0.8), bruit=0.2, sol=False)
    m.cylindre("Manche", 0.035, 0.035, 0, None, seg=5, debut=(-0.4, 0.1, 1.3), fin=(-0.9, 0.35, 2.5))
    return m.terminer(OUT, vue="decor")


def etal(nom, toile, contenu):
    """Étal de marché à toile rayée et cagettes garnies."""
    m = Modele(nom)
    for x in (-1.5, 1.5):
        m.boite("Bois_sombre", (0.14, 0.14, 2.3), (x, -0.75, 1.15))
        m.boite("Bois_sombre", (0.14, 0.14, 2.8), (x, 0.75, 1.4))
    for i in range(7):
        c = toile if i % 2 == 0 else "Laine"
        x = -1.5 + i * 0.5
        m.boite(c, (0.5, 2.15, 0.06), (x, -0.05, 2.62), rot_x=14)
        m.boite(c, (0.5, 0.05, 0.26), (x, -1.1, 2.24))
        m.cylindre(c, 0.25, 0.25, 0, None, seg=8, debut=(x, -1.125, 2.12), fin=(x, -1.075, 2.12))
    m.boite("Bois_clair", (3.1, 1.2, 0.1), (0, -0.3, 0.85))
    m.boite("Bois_sombre", (3.0, 0.08, 0.75), (0, -0.85, 0.42))
    for i in range(3):
        x = -1.0 + i
        m.boite("Bois_clair", (0.85, 0.8, 0.22), (x, -0.35, 1.0), rot_x=0)
        cle, forme = contenu[i]
        for k in range(9):
            px, py = x - 0.26 + (k % 3) * 0.26, -0.58 + (k // 3) * 0.24
            if forme == "rond":
                m.caillou(cle, 0.14, (px, py, 1.17), bruit=0.05, sol=False)
            elif forme == "long":
                m.cristal(cle, (px, py - 0.1, 1.15), (px, py + 0.16, 1.22), 0.07, seg=5, base=0.75, aplati=1)
                m.caillou("Feuillage_clair", 0.07, (px, py - 0.13, 1.17), bruit=0.1, subdiv=1, sol=False)
            else:
                m.boite(cle, (0.24, 0.3, 0.1 + 0.07 * (k % 2)), (px, py, 1.15), biseau=0.03)
    caisse(m, (1.95, -0.6, 0), 0.6, rot=12)
    m.caillou("Corde", 0.36, (-1.95, -0.4, 0), echelle=(1, 1, 1.2), bruit=0.1)
    return m.terminer(OUT, vue="decor")


def banc():
    m = Modele("Banc")
    for y in (-0.22, 0.02, 0.26):
        m.boite("Bois_clair", (2.2, 0.2, 0.08), (0, y, 0.55), biseau=0.02)
    for z in (0.85, 1.1):
        m.boite("Bois_clair", (2.2, 0.07, 0.18), (0, 0.42, z), biseau=0.02)
    for x in (-0.9, 0.9):
        m.boite("Fer_noirci", (0.1, 0.65, 0.08), (x, 0.03, 0.48))
        m.boite("Fer_noirci", (0.1, 0.08, 0.5), (x, -0.25, 0.25))
        m.boite("Fer_noirci", (0.1, 0.08, 1.2), (x, 0.36, 0.6))
    return m.terminer(OUT, vue="decor")


def lampadaire():
    m = Modele("Lampadaire")
    m.cylindre("Pierre", 0.36, 0.3, 0.3, (0, 0, 0.15), seg=8)
    m.boite("Bois_sombre", (0.2, 0.2, 3.3), (0, 0, 1.75), biseau=0.03)
    m.boite("Bois_sombre", (1.1, 0.14, 0.14), (0.4, 0, 3.25))
    poutre(m, "Bois_sombre", (0.05, 0, 2.7), (0.6, 0, 3.2), ep=0.1)
    m.cylindre("Fer_noirci", 0.025, 0.025, 0.3, (0.8, 0, 3.05), seg=4)
    lanterne(m, 0.8, 0, 2.6, 1.25)
    m.boite("Fer_noirci", (0.26, 0.26, 0.08), (0, 0, 3.42))
    return m.terminer(OUT, vue="decor")


def cloture():
    m = Modele("Cloture")
    for x in (-1.5, 0, 1.5):
        m.boite("Bois_sombre", (0.18, 0.18, 1.15), (x, 0, 0.57), biseau=0.03)
        m.cylindre("Bois_sombre", 0.13, 0.02, 0.14, (x, 0, 1.2), seg=4)
    for z, r in ((0.42, 1.0), (0.85, -1.0)):
        for s in (-1, 1):
            m.boite("Bois_clair", (1.6, 0.08, 0.17), (s * 0.75, -0.1, z + 0.02 * r * s), biseau=0.02)
    return m.terminer(OUT, vue="decor")


def panneau():
    """Poteau indicateur à quatre flèches (les textes sont posés dans Roblox)."""
    m = Modele("PoteauIndicateur")
    m.caillou("Pierre", 0.4, (0, 0, 0), echelle=(1, 1, 0.6), bruit=0.12)
    m.boite("Bois_sombre", (0.2, 0.2, 3.5), (0, 0, 1.75), biseau=0.03)
    m.cylindre("Bois_sombre", 0.2, 0.02, 0.25, (0, 0, 3.6), seg=4)
    return m.terminer(OUT, vue="decor")


def botte_foin():
    m = Modele("BotteFoin")
    m.cylindre("Paille", 0.8, 0.8, 0, None, seg=12, debut=(-0.65, 0, 0.78), fin=(0.65, 0, 0.78))
    for x in (-0.35, 0.35):
        m.anneau("Corde", 0.81, 0.03, (x, 0, 0.78), axe="X", seg=12)
    for s in (-1, 1):
        for r in (0.55, 0.3):
            m.anneau("Paille_sombre", r, 0.05, (s * 0.66, 0, 0.78), axe="X", seg=10)
    return m.terminer(OUT, vue="decor")


def tas_de_bois():
    m = Modele("TasDeBois")
    n = 0
    for rang, nb in enumerate((5, 4, 3)):
        for i in range(nb):
            y = (i - (nb - 1) / 2) * 0.52
            z = 0.26 + rang * 0.44
            m.cylindre("Ecorce", 0.26, 0.25, 0, None, seg=8, debut=(-1.2, y, z), fin=(1.2 + 0.1 * (n % 3), y, z))
            for x in (-1.21, 1.21 + 0.1 * (n % 3)):
                m.cylindre("Entaille", 0.2, 0.2, 0, None, seg=8, debut=(x - 0.01, y, z), fin=(x + 0.01, y, z))
            n += 1
    for x in (-0.8, 0.8):
        for s in (-1, 1):
            m.boite("Bois_sombre", (0.12, 0.12, 1.2), (x, s * 1.4, 0.6))
    return m.terminer(OUT, vue="decor")


def marchandises():
    m = Modele("Marchandises")
    caisse(m, (0, 0, 0), 0.9, rot=8)
    caisse(m, (0.95, 0.15, 0), 0.75, rot=-12)
    caisse(m, (0.15, 0.05, 0.9), 0.65, rot=25)
    tonneau(m, (-0.95, 0.1, 0), r=0.42, h=1.05)
    tonneau(m, (-0.6, -0.8, 0), r=0.38, h=0.95)
    m.caillou("Corde", 0.4, (0.55, -0.75, 0), echelle=(1, 1, 1.15), bruit=0.1)
    m.caillou("Corde", 0.34, (1.15, -0.65, 0), echelle=(1.1, 0.9, 1.0), bruit=0.1)
    return m.terminer(OUT, vue="decor")


def linge():
    m = Modele("CordeLinge")
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.14, 0.14, 2.5), (s * 2.2, 0, 1.25))
        m.boite("Bois_sombre", (0.1, 0.9, 0.1), (s * 2.2, 0, 2.35))
    m.tube("Corde", [(-2.2, 0, 2.3), (0, 0, 2.12), (2.2, 0, 2.3)], [0.025] * 3, seg=4)
    for i, (c, l, h) in enumerate((("Tissu_bleu", 0.7, 0.95), ("Laine", 0.95, 1.2), ("Tissu", 0.6, 0.8), ("Toile_jaune", 0.75, 1.0))):
        x = -1.5 + i
        m.boite(c, (l, 0.05, h), (x, 0.0, 2.12 - h / 2), biseau=0.01, rot_x=(-6, 4, -3, 7)[i])
        for d in (-0.25, 0.25):
            m.boite("Bois_clair", (0.05, 0.09, 0.14), (x + d * l, 0, 2.14))
    return m.terminer(OUT, vue="decor")


def potager():
    m = Modele("Potager")
    for y in (-1.1, 0, 1.1):
        m.boite("Terre", (3.8, 0.75, 0.24), (0, y, 0.1), biseau=0.09)
    for i in range(7):
        x = -1.65 + i * 0.55
        m.feuillage((x, -1.1, 0.4), 0.24, subdiv=2, bruit=0.2)  # choux
        for k in range(4):  # carottes
            a = k * 1.6 + i
            m.cristal("Feuillage_clair", (x, 0, 0.2), (x + cos(a) * 0.16, sin(a) * 0.16, 0.58), 0.045, seg=4, base=0.4, aplati=0.4)
        m.caillou("Legume", 0.09, (x, 0, 0.23), bruit=0, subdiv=1, sol=False)
        if i % 2 == 0:  # citrouilles
            m.caillou("Legume", 0.32, (x, 1.1, 0.4), echelle=(1.1, 1.1, 0.8), bruit=0.05, subdiv=2, sol=False)
            m.cylindre("Feuillage", 0.05, 0.035, 0.18, (x, 1.1, 0.7), seg=5)
        else:
            m.caillou("Feuillage", 0.18, (x, 1.1, 0.26), echelle=(1.6, 1.2, 0.5), bruit=0.2, sol=False)
    return m.terminer(OUT, vue="decor")


def ble():
    m = Modele("Ble")
    alea = random.Random(3)
    for i in range(42):
        x, y = -1.6 + (i % 7) * 0.53 + alea.uniform(-0.12, 0.12), -1.3 + (i // 7) * 0.52 + alea.uniform(-0.12, 0.12)
        f = Vector((x + alea.uniform(-0.12, 0.12), y + alea.uniform(-0.12, 0.12), alea.uniform(0.95, 1.25)))
        m.cylindre("Paille_sombre", 0.03, 0.025, 0, None, seg=3, debut=(x, y, 0), fin=f)
        m.cristal("Paille", f - Vector((0, 0, 0.12)), f + Vector((0.03, 0, 0.32)), 0.085, seg=4, base=0.35, aplati=1)
    return m.terminer(OUT, vue="decor")


def epouvantail():
    m = Modele("Epouvantail")
    m.boite("Bois_sombre", (0.13, 0.13, 2.3), (0, 0.05, 1.15))
    m.boite("Bois_sombre", (2.1, 0.11, 0.11), (0, 0.05, 1.65))
    m.boite("Tissu_bleu", (0.75, 0.42, 0.9), (0, 0, 1.4), biseau=0.08)
    for s in (-1, 1):
        m.boite("Tissu_bleu", (0.65, 0.3, 0.3), (s * 0.62, 0.02, 1.65), biseau=0.05)
        for k in range(3):
            m.cristal("Paille", (s * 0.92, 0, 1.65), (s * 1.25, 0.08 * (k - 1), 1.6 + 0.1 * (k - 1)), 0.05, seg=4)
    m.boite("Tissu", (0.25, 0.05, 0.25), (0.15, -0.22, 1.3))
    m.caillou("Corde", 0.33, (0, 0, 2.2), bruit=0.06, subdiv=2, sol=False)
    for s in (-1, 1):
        m.boite("Oeil", (0.08, 0.05, 0.08), (s * 0.12, -0.31, 2.25))
    m.boite("Oeil", (0.22, 0.05, 0.04), (0, -0.3, 2.08))
    m.cylindre("Paille_sombre", 0.55, 0.5, 0.06, (0, 0, 2.42), seg=10)
    m.cylindre("Paille", 0.32, 0.16, 0.42, (0, 0, 2.62), seg=8)
    return m.terminer(OUT, vue="decor")


def pont():
    """Pont de bois en dos d'âne, le long de Y (longueur 8)."""
    m = Modele("Pont")
    n = 16
    def h(t):
        return 0.35 + 0.85 * sin(pi * t)
    for i in range(n):
        t = (i + 0.5) / n
        pente = (h(t + 0.02) - h(t - 0.02)) / (0.04 * 8)
        from math import atan, degrees
        m.boite("Bois_clair" if i % 3 else "Bois_sombre", (2.8, 8 / n * 0.98, 0.14), (0, -4 + 8 * t, h(t)), rot_x=degrees(atan(pente)), biseau=0.02)
    for s in (-1, 1):
        pts = [(s * 1.25, -4 + 8 * k / 8, h(k / 8) - 0.18) for k in range(9)]
        for a, b in zip(pts, pts[1:]):
            poutre(m, "Bois_sombre", a, b, ep=0.26)
        for k in range(0, 9, 2):
            x, y, z = pts[k]
            m.boite("Bois_sombre", (0.18, 0.18, 1.25), (s * 1.38, y, z + 0.75), biseau=0.02)
            m.cylindre("Bois_sombre", 0.14, 0.02, 0.14, (s * 1.38, y, z + 1.43), seg=4)
        for k in range(0, 8, 2):
            for dz in (0.75, 1.2):
                poutre(m, "Bois_clair", (s * 1.38, pts[k][1], pts[k][2] + dz), (s * 1.38, pts[k + 2][1], pts[k + 2][2] + dz), ep=0.1)
        for y in (-1.6, 1.6):
            m.cylindre("Bois_sombre", 0.17, 0.2, 2.6, (s * 1.1, y, -0.5), seg=7)
    return m.terminer(OUT, vue="decor")


def barque():
    m = Modele("Barque")
    import bmesh
    sections = [(-1.7, 0.42, 0.3), (-0.9, 0.62, 0.12), (0.2, 0.66, 0.1), (1.1, 0.48, 0.16), (1.8, 0.05, 0.4)]
    for ech, cle in ((1.0, "Bois_clair"), (0.86, "Bois_sombre")):
        bm = bmesh.new()
        ann = []
        for x, w, z in sections:
            x, w, z2 = x * (1 if ech == 1 else 0.93), w * ech, z + (0 if ech == 1 else 0.08)
            ann.append([bm.verts.new(p) for p in ((x, -w, 0.62), (x, -w * 0.72, z2), (x, w * 0.72, z2), (x, w, 0.62))])
        for a, b in zip(ann, ann[1:]):
            for k in range(3):
                bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
        bm.faces.new(ann[0])
        if ech == 1:
            m.ajouter(bm, cle)
        else:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            m.ajouter_tel_quel(bm, cle)
    for a, b in zip(sections, sections[1:]):
        for s in (-1, 1):
            poutre(m, "Bois_sombre", (a[0], s * a[1], 0.64), (b[0], s * b[1], 0.64), ep=0.1)
    for x in (-0.8, 0.4):
        m.boite("Bois_clair", (0.3, 1.1, 0.07), (x, 0, 0.5))
    m.cylindre("Manche", 0.035, 0.035, 0, None, seg=5, debut=(-1.2, -0.3, 0.6), fin=(1.2, 0.25, 0.75))
    m.boite("Bois_clair", (0.45, 0.2, 0.04), (1.35, 0.28, 0.76), rot_z=13)
    return m.terminer(OUT, vue="decor")


def porte_ville():
    """Porte du village : deux tourelles de pierre et une arche de bois couverte. Passage de 4 de large."""
    m = Modele("PorteVille")
    alea = random.Random(4)
    for s in (-1, 1):
        x = s * 3.1
        m.boite("Pierre", (1.9, 1.9, 5.0), (x, 0, 2.5), biseau=0.08)
        for i in range(26):
            a, z, o = i % 4, alea.uniform(0.3, 4.7), alea.uniform(-0.6, 0.6)
            px, py = ((o, -0.96), (0.96, o), (o, 0.96), (-0.96, o))[a]
            m.boite(("Pierre_sombre", "Pierre_claire")[i % 2], (0.55, 0.06, 0.28) if a % 2 == 0 else (0.06, 0.55, 0.28), (x + px, py, z), biseau=0.02)
        m.boite("Pierre_claire", (2.3, 2.3, 0.3), (x, 0, 5.1), biseau=0.05)
        for dx in (-0.85, 0, 0.85):
            for dy in (-0.85, 0.85):
                m.boite("Pierre", (0.5, 0.5, 0.55), (x + dx, dy, 5.5), biseau=0.04)
        m.cylindre("Tuile_violette", 1.35, 0.05, 1.7, (x, 0, 6.4), seg=8)
        m.cylindre("Or", 0.07, 0.03, 0.5, (x, 0, 7.4), seg=6)
        m.boite("Vitre", (0.3, 0.08, 0.8), (x, -0.96, 3.6))
        lanterne(m, s * 1.95, -0.75, 3.1, 1.2)
        # bannière
        m.boite("Fer_noirci", (1.0, 0.06, 0.06), (x, -1.05, 2.95))
        m.contour_extrude("Tuile_violette", [(x - 0.42, 2.92), (x + 0.42, 2.92), (x + 0.42, 1.4), (x, 1.05), (x - 0.42, 1.4)], 0.05, y=-1.06)
        enclume(m, "Or", (x, -1.12, 1.85), k=0.45)
    m.boite("Bois_sombre", (4.4, 0.5, 0.4), (0, 0, 4.0), biseau=0.04)
    m.boite("Bois_sombre", (4.4, 0.35, 0.3), (0, 0, 5.0), biseau=0.04)
    for s in (-1, 1):
        poutre(m, "Bois_sombre", (s * 2.1, 0, 3.0), (s * 1.1, 0, 3.9), ep=0.24)
    toit_deux_pans(m, "Tuile_violette", 4.2, 1.7, 5.1, 0.8, debord=0.15)
    return m.terminer(OUT, vue="decor")


def fanions():
    """Guirlande de fanions entre deux points hauts (longueur 10, le long de X)."""
    m = Modele("Fanions")
    pts = [Vector((-5 + i, 0, -1.1 * (1 - ((i - 5) / 5) ** 2))) for i in range(11)]
    m.tube("Corde", pts, [0.03] * 11, seg=4)
    for i in range(20):
        t = (i + 0.5) / 2
        k = min(int(t), 9)
        p = pts[k].lerp(pts[k + 1], t - k)
        m.contour_extrude(("Tissu", "Toile_jaune", "Tissu_bleu", "Tuile_violette")[i % 4], [(p.x - 0.18, p.z), (p.x + 0.18, p.z), (p.x, p.z - 0.45)], 0.03)
    return m.terminer(OUT, vue="decor")


def tableau_commandes():
    """Tableau d'affichage des commandes du village (parchemins épinglés)."""
    m = Modele("TableauCommandes")
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.2, 0.2, 2.9), (s * 1.45, 0, 1.45), biseau=0.02)
    m.boite("Bois_clair", (2.8, 0.14, 1.7), (0, 0, 1.75), biseau=0.02)
    for z in (0.92, 2.58):
        m.boite("Bois_sombre", (3.0, 0.22, 0.14), (0, 0, z))
    toit_deux_pans(m, "Tuile", 3.0, 0.9, 2.75, 0.45, debord=0.15)
    for i, (x, z, l, h) in enumerate(((-0.95, 1.9, 0.6, 0.8), (-0.15, 1.65, 0.65, 0.9), (0.75, 1.95, 0.6, 0.7), (0.85, 1.25, 0.5, 0.4), (-0.95, 1.2, 0.45, 0.4))):
        m.boite("Enduit", (l, 0.04, h), (x, -0.09, z), rot_x=2)
        m.caillou("Tissu", 0.05, (x, -0.13, z + h / 2 - 0.08), bruit=0, subdiv=1, sol=False)
        for k in range(3):
            m.boite("Bande", (l * 0.65, 0.05, 0.035), (x, -0.1, z + h * 0.15 - k * 0.13))
    lanterne(m, 1.45, -0.3, 2.3, 0.8)
    return m.terminer(OUT, vue="decor")


MODELES = {
    "Maison1": maison1, "Maison2": maison2, "Maison3": maison3, "Maison4": maison4, "Taverne": taverne,
    "Beffroi": beffroi, "Moulin": moulin, "MoulinAiles": moulin_ailes, "Grange": grange, "Puits": puits,
    "Charrette": charrette,
    "EtalLegumes": lambda: etal("EtalLegumes", "Tissu_vert", (("Legume", "long"), ("Tissu", "rond"), ("Feuillage_clair", "rond"))),
    "EtalPain": lambda: etal("EtalPain", "Tissu", (("Paille", "carre"), ("Paille_sombre", "rond"), ("Bois_clair", "carre"))),
    "EtalTissus": lambda: etal("EtalTissus", "Tissu_bleu", (("Tissu_bleu", "carre"), ("Tuile_violette", "carre"), ("Toile_jaune", "carre"))),
    "Banc": banc, "Lampadaire": lampadaire, "Cloture": cloture, "PoteauIndicateur": panneau, "BotteFoin": botte_foin,
    "TasDeBois": tas_de_bois, "Marchandises": marchandises, "CordeLinge": linge, "Potager": potager, "Ble": ble,
    "Epouvantail": epouvantail, "Pont": pont, "Barque": barque, "PorteVille": porte_ville, "Fanions": fanions,
    "TableauCommandes": tableau_commandes,
}

for nom, f in MODELES.items():
    if not SEULS or nom in SEULS:
        f()
