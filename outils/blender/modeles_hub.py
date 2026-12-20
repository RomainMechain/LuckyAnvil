"""Bâtiments et décor du hub (la ville) : forge, étal du marchand, boutique, fontaine,
tableau des records et maisons.

Usage (Blender en arrière-plan) :
  blender -b --python modeles_hub.py -- <dossier_sortie> [nom_du_modele]

Conventions : sol à z = 0, façade (côté joueur) vers -Y, comme l'établi. 1 unité ≈ 4,5 studs une fois
mis à l'échelle dans Roblox (MapLayout donne la plus grande dimension de chaque bâtiment en studs).
Chaque bâtiment reprend la couleur de sa fenêtre d'interface : Forge orange, Marchand jaune,
Boutique verte, Records violet.
"""
import os
import sys
from math import pi, cos, sin, atan2, degrees, sqrt

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lowpoly import Modele

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEUL = args[1] if len(args) > 1 else None


# ------------------------------------------------------------------ briques communes
def poutre(m, cle, a, b, ep=0.22):
    """Poutre de section carrée entre deux points (colombages, contreventements)."""
    m.cylindre(cle, ep * 0.7, ep * 0.7, 0, None, seg=4, debut=a, fin=b)


def toit_deux_pans(m, cle, longueur, profondeur, z_bas, hauteur, debord=0.35, ep=0.22, y0=0.0):
    """Toit à deux pans, faîtage le long de X. Renvoie la hauteur du faîtage."""
    demi = profondeur / 2 + debord
    pente = degrees(atan2(hauteur, profondeur / 2))
    long_pan = sqrt(demi ** 2 + (hauteur * demi / (profondeur / 2)) ** 2)
    z_faite = z_bas + hauteur
    for s in (-1, 1):
        # centre du pan : à mi-chemin entre le faîtage et le bas du débord
        cy = y0 + s * demi / 2
        cz = z_faite - (hauteur * demi / (profondeur / 2)) / 2
        m.boite(cle, (longueur + 2 * debord, long_pan, ep), (0, cy, cz + ep / 2), biseau=0.03,
                rot_x=-s * pente)
    # faîtage
    m.boite(cle, (longueur + 2 * debord + 0.1, 0.32, 0.22), (0, y0, z_faite + ep), biseau=0.04)
    return z_faite


def pignon(m, cle, x, profondeur, z_bas, hauteur, ep=0.2, y0=0.0):
    """Triangle de pignon (mur sous le toit) au bout x."""
    pts = []
    for dx in (-ep / 2, ep / 2):
        pts += [(x + dx, y0 - profondeur / 2, z_bas), (x + dx, y0 + profondeur / 2, z_bas),
                (x + dx, y0, z_bas + hauteur)]
    m.convexe(cle, pts)


def tonneau(m, pos, r=0.38, h=0.9):
    x, y, z = pos
    m.cylindre("Bois_sombre", r * 0.9, r * 0.9, h, (x, y, z + h / 2), seg=10)
    m.cylindre("Bois_sombre", r, r, h * 0.55, (x, y, z + h / 2), seg=10)
    for dz in (0.12, h - 0.12):
        m.cylindre("Fer_sombre", r * 1.03, r * 1.03, 0.07, (x, y, z + dz), seg=10)


def caisse(m, pos, t=0.7, rot=0.0):
    x, y, z = pos
    m.boite("Bois_clair", (t, t, t), (x, y, z + t / 2), biseau=0.03, rot_z=rot)
    m.boite("Bois_sombre", (t * 1.02, t * 1.02, 0.1), (x, y, z + 0.08), rot_z=rot)
    m.boite("Bois_sombre", (t * 1.02, t * 1.02, 0.1), (x, y, z + t - 0.08), rot_z=rot)


def enclume(m, cle, pos, k=1.0):
    """Petite enclume (même silhouette que celle de l'établi)."""
    x, y, z = pos
    m.boite(cle, (0.55 * k, 0.42 * k, 0.2 * k), (x, y, z + 0.1 * k), biseau=0.03 * k)
    m.boite(cle, (0.3 * k, 0.25 * k, 0.25 * k), (x, y, z + 0.32 * k))
    m.boite(cle, (0.85 * k, 0.38 * k, 0.22 * k), (x, y, z + 0.55 * k), biseau=0.03 * k)
    m.cylindre(cle, 0.14 * k, 0.02 * k, 0, None, seg=6,
               debut=(x + 0.42 * k, y, z + 0.57 * k), fin=(x + 0.85 * k, y, z + 0.6 * k))


def fiole(m, pos, k=1.0, cle="Quartz"):
    x, y, z = pos
    m.cylindre(cle, 0.12 * k, 0.12 * k, 0.22 * k, (x, y, z + 0.11 * k), seg=8)
    m.cylindre(cle, 0.05 * k, 0.05 * k, 0.12 * k, (x, y, z + 0.28 * k), seg=6)
    m.cylindre("Bois_clair", 0.06 * k, 0.06 * k, 0.06 * k, (x, y, z + 0.37 * k), seg=6)


def pile_de_pieces(m, pos, n=5):
    x, y, z = pos
    for i in range(n):
        m.cylindre("Or", 0.13, 0.13, 0.04, (x + (i % 2) * 0.02, y, z + 0.02 + i * 0.045), seg=10)


def fenetre(m, x, y, z, l=1.0, h=1.0, jardiniere=True):
    """Fenêtre en façade (face -Y) : cadre, vitre, croisillons, jardinière fleurie."""
    m.boite("Bois_sombre", (l + 0.2, 0.14, h + 0.2), (x, y, z), biseau=0.02)
    m.boite("Vitre", (l, 0.16, h), (x, y - 0.01, z))
    m.boite("Bois_sombre", (0.07, 0.2, h), (x, y - 0.02, z))
    m.boite("Bois_sombre", (l, 0.2, 0.07), (x, y - 0.02, z))
    if jardiniere:
        m.boite("Bois_clair", (l + 0.15, 0.3, 0.22), (x, y - 0.2, z - h / 2 - 0.12), biseau=0.02)
        for i in range(4):
            fx = x - l / 2 + 0.15 + i * (l - 0.3) / 3
            m.caillou("Feuillage", 0.13, (fx, y - 0.22, z - h / 2 + 0.02), bruit=0.1, sol=False)
            m.caillou("Tissu" if i % 2 == 0 else "Toile_jaune", 0.06, (fx, y - 0.3, z - h / 2 + 0.1),
                      bruit=0.05, sol=False)


def porte(m, x, y, z_sol, l=1.2, h=2.0):
    m.boite("Bois_clair", (l + 0.3, 0.16, h + 0.15), (x, y, z_sol + (h + 0.15) / 2), biseau=0.02)
    m.boite("Bois_sombre", (l, 0.2, h), (x, y - 0.02, z_sol + h / 2), biseau=0.02)
    for dx in (-l / 4, l / 4):
        m.boite("Bande", (0.04, 0.22, h * 0.95), (x + dx, y - 0.03, z_sol + h / 2))
    m.cylindre("Laiton", 0.06, 0.06, 0.08, (x + l * 0.32, y - 0.15, z_sol + h * 0.48), seg=6)


# ------------------------------------------------------------------ forge
def forge():
    """Halle ouverte en pierre et poutres, grand foyer et cheminée. L'établi est posé dessous."""
    m = Modele("Forge")
    L, P = 8.0, 5.0
    m.boite("Pierre", (L + 0.6, P + 0.6, 0.3), (0, 0, 0.15), biseau=0.06)
    # dallage : quelques dalles plus sombres
    for i in range(14):
        x = -L / 2 + 0.5 + (i * 2.17) % (L - 1)
        y = -P / 2 + 0.6 + (i * 1.31) % (P - 1.2)
        m.boite("Pierre_sombre", (0.7, 0.55, 0.04), (x, y, 0.31), rot_z=(i * 37) % 20 - 10)
    # mur du fond (avec moellons en relief) et murets latéraux
    m.boite("Pierre", (L, 0.6, 3.1), (0, P / 2 - 0.3, 0.3 + 1.55), biseau=0.05)
    for i in range(18):
        x = -L / 2 + 0.4 + (i * 1.93) % (L - 0.8)
        z = 0.6 + (i * 0.71) % 2.5
        m.boite("Pierre_sombre", (0.55, 0.12, 0.3), (x, P / 2 - 0.62, z), biseau=0.02)
    for s in (-1, 1):
        m.boite("Pierre", (0.6, P - 0.6, 1.2), (s * (L / 2 - 0.3), -0.3, 0.9), biseau=0.05)
    # poteaux et sablières
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.38, 0.38, 3.2), (s * (L / 2 - 0.3), -P / 2 + 0.3, 0.3 + 1.6), biseau=0.03)
        poutre(m, "Bois_sombre", (s * (L / 2 - 0.3), -P / 2 + 0.3, 2.6), (s * (L / 2 - 1.3), -P / 2 + 0.3, 3.4))
    m.boite("Bois_sombre", (L + 0.2, 0.4, 0.4), (0, -P / 2 + 0.3, 3.5), biseau=0.03)
    m.boite("Bois_sombre", (0.4, P, 0.4), (-L / 2 + 0.3, 0, 3.5), biseau=0.03)
    m.boite("Bois_sombre", (0.4, P, 0.4), (L / 2 - 0.3, 0, 3.5), biseau=0.03)
    # toit orange (couleur de la Forge)
    pignon(m, "Bois_clair", -L / 2 + 0.3, P, 3.7, 1.6)
    pignon(m, "Bois_clair", L / 2 - 0.3, P, 3.7, 1.6)
    toit_deux_pans(m, "Tuile", L, P, 3.7, 1.6, debord=0.45)
    # foyer dans le mur du fond, à droite, et cheminée
    fx = 2.4
    m.boite("Pierre_sombre", (1.9, 0.5, 1.7), (fx, P / 2 - 0.75, 0.3 + 0.85), biseau=0.05)
    m.boite("Braises", (1.2, 0.2, 0.75), (fx, P / 2 - 1.0, 0.75))
    m.boite("Pierre_noire", (1.3, 0.3, 0.12), (fx, P / 2 - 1.0, 0.38))
    m.boite("Pierre", (2.1, 0.7, 0.25), (fx, P / 2 - 0.85, 2.1), biseau=0.04)
    m.boite("Pierre", (1.4, 1.3, 5.2), (fx, P / 2 - 0.2, 0.3 + 2.6 + 1.6), biseau=0.06)
    m.boite("Pierre_sombre", (1.65, 1.55, 0.3), (fx, P / 2 - 0.2, 7.35), biseau=0.04)
    m.boite("Braises", (0.9, 0.8, 0.05), (fx, P / 2 - 0.2, 7.5))
    # tas de charbon, tonneau d'eau, râtelier d'outils
    for i in range(6):
        m.caillou("Pierre_noire", 0.22, (fx - 1.3 + (i % 3) * 0.25, P / 2 - 1.15 - (i // 3) * 0.25, 0.3),
                  bruit=0.2)
    tonneau(m, (-L / 2 + 1.0, -P / 2 + 1.1, 0.3))
    m.cylindre("Eau", 0.33, 0.33, 0.04, (-L / 2 + 1.0, -P / 2 + 1.1, 1.18), seg=10)
    m.boite("Bois_sombre", (2.2, 0.15, 0.15), (-2.0, P / 2 - 0.68, 2.3))
    for i, cle in enumerate(("Fer", "Cuivre", "Fer_lame", "Fer")):
        x = -2.8 + i * 0.55
        m.cylindre("Manche", 0.05, 0.05, 0, None, seg=5, debut=(x, P / 2 - 0.72, 1.0), fin=(x, P / 2 - 0.72, 2.3))
        m.boite(cle, (0.5 if i % 2 == 0 else 0.18, 0.08, 0.2), (x, P / 2 - 0.75, 2.05), biseau=0.02)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ marchand
def marchand():
    """Étal couvert d'une toile rayée jaune et crème, comptoir avec balance, pièces et minerais."""
    m = Modele("Marchand")
    L, P = 5.0, 2.8
    m.boite("Bois_sombre", (L + 0.4, P + 0.4, 0.2), (0, 0, 0.1), biseau=0.03)
    # comptoir
    m.boite("Bois_clair", (L, 1.0, 0.16), (0, -P / 2 + 0.6, 1.15), biseau=0.03)
    m.boite("Bois_clair", (L - 0.1, 0.12, 0.95), (0, -P / 2 + 0.2, 0.67))
    for i in range(9):
        m.boite("Bois_sombre", (0.07, 0.15, 0.95), (-L / 2 + 0.3 + i * (L - 0.6) / 8, -P / 2 + 0.16, 0.67))
    # poteaux : ceux de devant plus courts (toile en pente vers l'avant)
    for x in (-L / 2 + 0.1, L / 2 - 0.1):
        m.boite("Bois_sombre", (0.2, 0.2, 2.35), (x, -P / 2 + 0.1, 0.2 + 1.175), biseau=0.02)
        m.boite("Bois_sombre", (0.2, 0.2, 2.95), (x, P / 2 - 0.1, 0.2 + 1.475), biseau=0.02)
    # toile rayée en pente
    y0, z0, y1, z1 = P / 2 + 0.2, 3.2, -P / 2 - 0.45, 2.55
    long_toile = sqrt((y0 - y1) ** 2 + (z0 - z1) ** 2)
    pente = degrees(atan2(z0 - z1, y0 - y1))
    n = 8
    larg = (L + 0.6) / n
    for i in range(n):
        cle = "Toile_jaune" if i % 2 == 0 else "Enduit"
        x = -(L + 0.6) / 2 + larg * (i + 0.5)
        m.boite(cle, (larg, long_toile, 0.08), (x, (y0 + y1) / 2, (z0 + z1) / 2), rot_x=pente)
        # lambrequin festonné
        m.boite(cle, (larg, 0.06, 0.32), (x, y1, z1 - 0.16))
        m.cylindre(cle, larg / 2, larg / 2, 0.06, None, seg=8,
                   debut=(x, y1 - 0.03, z1 - 0.32), fin=(x, y1 + 0.03, z1 - 0.32))
    # étagère du fond
    m.boite("Bois_sombre", (L - 0.4, 0.5, 0.1), (0, P / 2 - 0.4, 1.6))
    m.boite("Bois_sombre", (L - 0.4, 0.1, 1.6), (0, P / 2 - 0.15, 1.0))
    for i, cle in enumerate(("Cuivre", "Fer", "Argent", "Cuivre", "Fer")):
        m.boite(cle, (0.45, 0.22, 0.16), (-1.8 + i * 0.9, P / 2 - 0.4, 1.73), biseau=0.03)
    # sur le comptoir : balance, pile de pièces, minerais
    bx = -1.4
    m.cylindre("Laiton", 0.2, 0.25, 0.08, (bx, -P / 2 + 0.6, 1.27), seg=8)
    m.cylindre("Laiton", 0.04, 0.04, 0.7, (bx, -P / 2 + 0.6, 1.62), seg=6)
    m.boite("Laiton", (0.9, 0.05, 0.05), (bx, -P / 2 + 0.6, 1.95))
    for s in (-1, 1):
        m.cylindre("Laiton", 0.18, 0.12, 0.05, (bx + s * 0.42, -P / 2 + 0.6, 1.62), seg=8)
        poutre(m, "Laiton", (bx + s * 0.42, -P / 2 + 0.6, 1.64), (bx + s * 0.42, -P / 2 + 0.6, 1.95), ep=0.03)
    pile_de_pieces(m, (-0.4, -P / 2 + 0.5, 1.23), 6)
    pile_de_pieces(m, (-0.15, -P / 2 + 0.7, 1.23), 4)
    m.caillou("Cuivre", 0.18, (0.7, -P / 2 + 0.6, 1.23), bruit=0.2)
    m.caillou("Pierre", 0.2, (1.15, -P / 2 + 0.55, 1.23), bruit=0.2)
    m.prisme_cristal("Quartz", (1.6, -P / 2 + 0.6, 1.23), (1.65, -P / 2 + 0.6, 1.65), 0.09)
    m.prisme_cristal("Quartz", (1.75, -P / 2 + 0.65, 1.23), (1.95, -P / 2 + 0.62, 1.5), 0.07)
    # caisses, tonneau et sac à côté
    caisse(m, (-L / 2 - 0.7, 0.5, 0.0), 0.8, rot=10)
    caisse(m, (-L / 2 - 0.6, 0.45, 0.8), 0.6, rot=-8)
    tonneau(m, (L / 2 + 0.6, 0.6, 0.0))
    m.caillou("Corde", 0.4, (L / 2 + 0.55, -0.6, 0.0), echelle=(1, 1, 1.2), bruit=0.12)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ boutique
def boutique():
    """Petite maison à colombages, toit vert, vitrine de potions et parchemins devant la porte."""
    m = Modele("Boutique")
    L, P, H = 6.0, 4.6, 3.0
    zs = 0.5
    m.boite("Pierre", (L + 0.3, P + 0.3, zs), (0, 0, zs / 2), biseau=0.06)
    m.boite("Enduit", (L, P, H), (0, 0, zs + H / 2))
    # colombages
    for x in (-L / 2, L / 2):
        for y in (-P / 2, P / 2):
            m.boite("Bois_sombre", (0.3, 0.3, H), (x, y, zs + H / 2))
    for z in (zs + 0.1, zs + H - 0.1):
        m.boite("Bois_sombre", (L + 0.1, 0.3, 0.25), (0, -P / 2, z))
        m.boite("Bois_sombre", (L + 0.1, 0.3, 0.25), (0, P / 2, z))
    for s in (-1, 1):
        poutre(m, "Bois_sombre", (s * L / 2, -P / 2 - 0.05, zs + 0.2), (s * (L / 2 - 1.1), -P / 2 - 0.05, zs + H - 0.2))
        poutre(m, "Bois_sombre", (s * (L / 2 - 1.1), -P / 2 - 0.05, zs + 0.2), (s * L / 2, -P / 2 - 0.05, zs + H - 0.2))
    porte(m, 0, -P / 2 - 0.06, zs, l=1.2, h=2.1)
    for s in (-1, 1):
        fenetre(m, s * 1.65, -P / 2 - 0.06, zs + 1.6, l=0.9, h=0.9)
    # toit vert (couleur de la Boutique) et pignons
    pignon(m, "Enduit", -L / 2, P, zs + H, 1.7)
    pignon(m, "Enduit", L / 2, P, zs + H, 1.7)
    toit_deux_pans(m, "Tuile_verte", L, P, zs + H, 1.7, debord=0.4)
    m.boite("Pierre", (0.8, 0.8, 2.2), (-1.6, 0.9, zs + H + 1.4), biseau=0.04)
    m.boite("Pierre_sombre", (0.95, 0.95, 0.2), (-1.6, 0.9, zs + H + 2.5))
    # auvent au-dessus de la porte
    m.boite("Tuile_verte", (1.9, 0.9, 0.1), (0, -P / 2 - 0.4, zs + 2.45), rot_x=18)
    for s in (-1, 1):
        poutre(m, "Bois_sombre", (s * 0.85, -P / 2, zs + 2.0), (s * 0.85, -P / 2 - 0.75, zs + 2.35), ep=0.12)
    # étal devant : table avec potions de chance et parchemins
    tx = 2.1
    m.boite("Bois_clair", (1.4, 0.8, 0.1), (tx, -P / 2 - 0.9, 0.85), biseau=0.02)
    for dx in (-0.6, 0.6):
        for dy in (-0.3, 0.3):
            m.boite("Bois_sombre", (0.08, 0.08, 0.8), (tx + dx, -P / 2 - 0.9 + dy, 0.4))
    for i in range(3):
        fiole(m, (tx - 0.45 + i * 0.3, -P / 2 - 0.8, 0.9), k=1.0, cle="Potion")
    for i in range(2):
        x = tx + 0.35 + i * 0.25
        m.cylindre("Enduit", 0.07, 0.07, 0, None, seg=6, debut=(x - 0.1, -P / 2 - 1.15, 0.97),
                   fin=(x + 0.1, -P / 2 - 0.85, 0.97))
        m.cylindre("Corde", 0.075, 0.075, 0, None, seg=6, debut=(x - 0.02, -P / 2 - 1.03, 0.97),
                   fin=(x + 0.02, -P / 2 - 0.97, 0.97))
    caisse(m, (-2.3, -P / 2 - 0.7, 0.0), 0.7, rot=12)
    tonneau(m, (-2.95, -P / 2 - 0.25, 0.0), r=0.32, h=0.8)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ fontaine
def fontaine():
    """Bassin octogonal en pierre, vasque, enclume dorée au sommet (emblème du jeu), pièces au fond."""
    m = Modele("Fontaine")
    R = 3.0
    m.cylindre("Pierre_sombre", R + 0.45, R + 0.5, 0.25, (0, 0, 0.125), seg=8)
    m.cylindre("Pierre", R + 0.05, R + 0.05, 0.3, (0, 0, 0.4), seg=8)
    a = R * cos(pi / 8)
    cote = 2 * R * sin(pi / 8)
    for i in range(8):
        t = i * pi / 4 + pi / 8
        m.boite("Pierre", (cote + 0.05, 0.4, 0.75), (a * cos(t), a * sin(t), 0.25 + 0.375 + 0.2),
                rot_z=degrees(t) + 90, biseau=0.04)
        m.boite("Pierre_sombre", (cote + 0.12, 0.55, 0.12), (a * cos(t), a * sin(t), 1.24),
                rot_z=degrees(t) + 90, biseau=0.02)
    m.cylindre("Eau", R - 0.2, R - 0.2, 0.08, (0, 0, 1.0), seg=8)
    for i in range(11):
        t = i * 2.4
        rr = 0.9 + (i * 0.37) % 1.6
        m.cylindre("Or", 0.1, 0.1, 0.03, (rr * cos(t), rr * sin(t), 0.96), seg=8)
    # colonne, vasque et eau de la vasque
    m.cylindre("Pierre", 0.4, 0.32, 1.8, (0, 0, 1.0 + 0.9), seg=8)
    m.cylindre("Pierre_sombre", 0.5, 0.5, 0.15, (0, 0, 1.12), seg=8)
    m.cylindre("Pierre", 0.35, 1.15, 0.45, (0, 0, 2.95), seg=8)
    m.cylindre("Eau", 1.0, 1.0, 0.06, (0, 0, 3.15), seg=8)
    # filets d'eau qui retombent de la vasque
    for i in range(4):
        t = i * pi / 2 + pi / 4
        rz = [(1.0, 3.12), (1.35, 3.32), (1.7, 3.2), (1.95, 2.7), (2.12, 1.9), (2.2, 1.02)]
        pts = [(r * cos(t), r * sin(t), z) for r, z in rz]
        m.chaine("Eau", pts, [0.06, 0.06, 0.065, 0.07, 0.08, 0.1], seg=5)
    # socle et enclume dorée
    m.cylindre("Pierre_sombre", 0.3, 0.38, 0.4, (0, 0, 3.35), seg=8)
    enclume(m, "Or", (0, 0, 3.55), k=1.25)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ tableau des records
def tableau_records():
    """Grand panneau sur deux poteaux, petit toit violet et trophée doré. L'écran (SurfaceGui) est
    une pièce ajoutée par MapBuilder devant le panneau sombre."""
    m = Modele("TableauRecords")
    W, H = 5.0, 2.8
    zb = 1.0
    for s in (-1, 1):
        m.caillou("Pierre", 0.45, (s * (W / 2 + 0.05), 0, 0), echelle=(1, 1, 0.6), bruit=0.12)
        m.boite("Bois_sombre", (0.32, 0.32, zb + H + 0.6), (s * (W / 2 + 0.05), 0, (zb + H + 0.6) / 2), biseau=0.03)
    m.boite("Bois_clair", (W + 0.1, 0.3, H + 0.3), (0, 0, zb + H / 2), biseau=0.05)
    m.boite("Ecran", (W - 0.3, 0.1, H - 0.3), (0, -0.16, zb + H / 2))
    # petit toit violet
    for s in (-1, 1):
        m.boite("Tuile_violette", (W + 0.9, 0.75, 0.12), (0, s * 0.3, zb + H + 0.65), rot_x=-s * 25, biseau=0.02)
    m.boite("Tuile_violette", (W + 1.0, 0.2, 0.16), (0, 0, zb + H + 0.83))
    # trophée au sommet
    zt = zb + H + 0.95
    m.cylindre("Or", 0.3, 0.3, 0.12, (0, 0, zt + 0.06), seg=8)
    m.cylindre("Or", 0.08, 0.08, 0.3, (0, 0, zt + 0.27), seg=6)
    m.cylindre("Or", 0.15, 0.42, 0.5, (0, 0, zt + 0.67), seg=10)
    for s in (-1, 1):
        m.anneau("Or", 0.17, 0.045, (s * 0.45, 0, zt + 0.72), axe="Y", seg=10)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ maisons
def maison(nom, etages=1, toit="Tuile", largeur=5.0):
    """Maison d'habitation à colombages (décor des rues). Deux variantes."""
    m = Modele(nom)
    L, P, H = largeur, 4.2, 2.8 * etages
    zs = 0.4
    m.boite("Pierre", (L + 0.3, P + 0.3, zs), (0, 0, zs / 2), biseau=0.05)
    m.boite("Enduit", (L, P, H), (0, 0, zs + H / 2))
    for x in (-L / 2, L / 2):
        for y in (-P / 2, P / 2):
            m.boite("Bois_sombre", (0.28, 0.28, H), (x, y, zs + H / 2))
    for e in range(etages + 1):
        z = zs + 0.1 + e * (H - 0.2) / etages
        m.boite("Bois_sombre", (L + 0.1, 0.28, 0.22), (0, -P / 2, z))
        m.boite("Bois_sombre", (L + 0.1, 0.28, 0.22), (0, P / 2, z))
    porte(m, -L / 4, -P / 2 - 0.06, zs, l=1.0, h=1.9)
    fenetre(m, L / 4, -P / 2 - 0.06, zs + 1.5, l=0.85, h=0.85)
    for e in range(1, etages):
        for s in (-1, 1):
            fenetre(m, s * L / 4, -P / 2 - 0.06, zs + e * 2.8 + 1.4, l=0.8, h=0.85, jardiniere=(s == 1))
    pignon(m, "Enduit", -L / 2, P, zs + H, 1.6)
    pignon(m, "Enduit", L / 2, P, zs + H, 1.6)
    toit_deux_pans(m, toit, L, P, zs + H, 1.6, debord=0.4)
    m.boite("Pierre", (0.7, 0.7, 1.8), (L / 2 - 0.9, 0.8, zs + H + 1.2), biseau=0.04)
    m.boite("Pierre_sombre", (0.85, 0.85, 0.18), (L / 2 - 0.9, 0.8, zs + H + 2.1))
    tonneau(m, (L / 2 + 0.55, -P / 2 + 0.4, 0.0), r=0.3, h=0.75)
    return m.terminer(OUT, vue="decor")


MODELES = {
    "forge": forge,
    "marchand": marchand,
    "boutique": boutique,
    "fontaine": fontaine,
    "records": tableau_records,
    "maison": lambda: maison("Maison", etages=1, toit="Tuile", largeur=5.0),
    "maison_haute": lambda: maison("MaisonHaute", etages=2, toit="Pierre_sombre", largeur=4.4),
}

for nom, f in MODELES.items():
    if SEUL is None or SEUL == nom:
        f()
