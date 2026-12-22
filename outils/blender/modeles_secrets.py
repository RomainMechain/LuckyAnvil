"""La Grande Enclume, la rotonde des secrets et leurs accessoires.

Usage (Blender en arrière-plan) :
  blender -b --python modeles_secrets.py -- <dossier_sortie> [noms...]

La rotonde est au centre du village : 10 colonnes, et au milieu la Grande Enclume sur un socle à 10 faces.
Chaque face porte une rune (pièces Rune_1 à Rune_10) qui s'allume quand le joueur retrouve une page.
Sol à z = 0. L'angle 0 (rune 1, socle 1) est du côté -Y, la façade ; on tourne ensuite dans le sens direct.
"""
import os
import sys
from math import pi, cos, sin, degrees

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lowpoly import Modele, PALETTE, manche_detaille
from briques import tourne

for i in range(1, 11):
    PALETTE[f"Rune_{i}"] = ((0.10, 0.08, 0.12), 0.0, 0.8)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEULS = args[1:]

N = 10
SOL = 0.24  # hauteur du dallage de la rotonde


def angle(i):
    return -pi / 2 + 2 * pi * i / N


def grande_enclume():
    """Enclume géante de fer noirci et de bronze, fissurée, sur un socle à dix faces gravées."""
    m = Modele("GrandeEnclume")
    m.cylindre("Pierre_sombre", 1.42, 1.36, 0.14, (0, 0, 0.07), seg=N)
    m.cylindre("Pierre", 1.15, 1.15, 0.62, (0, 0, 0.45), seg=N)
    m.cylindre("Pierre_sombre", 1.18, 1.18, 0.1, (0, 0, 0.81), seg=N)
    # runes : un signe différent sur chaque face, un peu en relief
    signes = [
        [(0, 0, 0.05, 0.34, 0), (0.07, 0.08, 0.14, 0.05, 35)],
        [(-0.07, 0, 0.05, 0.32, 0), (0.07, 0, 0.05, 0.32, 0), (0, 0, 0.16, 0.05, 25)],
        [(0, 0, 0.05, 0.3, 40), (0, 0, 0.05, 0.3, -40)],
        [(0, 0, 0.05, 0.34, 0), (0, 0.12, 0.2, 0.05, 0), (0, -0.05, 0.14, 0.05, 0)],
        [(-0.05, 0, 0.05, 0.34, 0), (0.05, 0.1, 0.15, 0.05, -40), (0.05, -0.04, 0.15, 0.05, -40)],
        [(0, 0.1, 0.05, 0.2, 45), (0.0, -0.08, 0.05, 0.2, -45), (-0.08, 0, 0.05, 0.3, 0)],
        [(0, 0, 0.05, 0.34, 0), (0, 0.1, 0.05, 0.22, 60), (0, 0.1, 0.05, 0.22, -60)],
        [(-0.08, 0, 0.05, 0.3, 20), (0.08, 0, 0.05, 0.3, -20), (0, -0.06, 0.16, 0.05, 0)],
        [(0, 0.11, 0.2, 0.05, 0), (0, -0.11, 0.2, 0.05, 0), (0, 0, 0.05, 0.28, -35)],
        [(0, 0, 0.05, 0.34, 0), (0, 0, 0.22, 0.05, 0), (0, 0, 0.05, 0.26, 45)],
    ]
    # les faces d'un cylindre à 10 côtés sont centrées entre deux sommets : demi-pas de décalage du cylindre
    for ob in m.objets:
        from mathutils import Matrix
        ob.data.transform(Matrix.Rotation(pi / N, 4, "Z"))
    for i in range(N):
        def faire(i=i):
            for x, z, l, h, rot in signes[i]:
                from mathutils import Matrix
                ob = m.boite(f"Rune_{i + 1}", (l * 1.35 if l > 0.06 else 0.07, 0.06, h * 1.35 if h > 0.06 else 0.07), (0, 0, 0))
                ob.data.transform(Matrix.Translation((x * 1.35, -1.105, 0.45 + z * 1.35)) @ Matrix.Rotation(rot * pi / 180, 4, "Y"))
        tourne(m, 360 * i / N, faire)
    # l'enclume : pied, taille, table et deux bigornes
    z = 0.86
    m.boite("Fer_noirci", (1.35, 0.95, 0.2), (0, 0, z + 0.1), biseau=0.05)
    m.boite("Fer_noirci", (1.05, 0.72, 0.16), (0, 0, z + 0.27), biseau=0.04)
    m.boite("Fer_noirci", (0.66, 0.5, 0.5), (0, 0, z + 0.55), biseau=0.06)
    m.boite("Fer_noirci", (0.98, 0.62, 0.16), (0, 0, z + 0.84), biseau=0.04)
    m.boite("Fer_sombre", (1.7, 0.78, 0.34), (0, 0, z + 1.08), biseau=0.05)
    m.boite("Fer", (1.62, 0.7, 0.05), (0, 0, z + 1.27), biseau=0.015)
    m.chaine("Fer_sombre", [(0.8, 0, z + 1.1), (1.15, 0, z + 1.13), (1.45, 0, z + 1.18), (1.72, 0, z + 1.26)],
             [0.3, 0.24, 0.14, 0.02], seg=8)
    m.boite("Fer_sombre", (0.42, 0.56, 0.2), (-1.0, 0, z + 1.13), biseau=0.04)
    # cerclages de bronze et rivets
    for x in (-0.62, 0.62):
        m.boite("Bronze", (0.12, 0.84, 0.4), (x, 0, z + 1.08), biseau=0.02)
        for y in (-1, 1):
            m.rivet("Laiton", (x, y * 0.42, z + 1.08), (0, y, 0), r=0.045)
    # emblème : une flamme en bronze sur chaque flanc
    for y in (-1, 1):
        m.contour_extrude("Bronze", [(0, 0.02), (0.13, 0.12), (0.1, 0.26), (0.03, 0.2), (0.02, 0.4), (-0.09, 0.26),
                                     (-0.13, 0.12)], 0.06, y=0)
        from mathutils import Matrix
        m.objets[-1].data.transform(Matrix.Translation((0, y * 0.27, z + 0.36)))
    # le coeur : fente de braises dans la table, allumée par le jeu
    m.boite("Coeur_forge", (0.9, 0.1, 0.03), (0.05, 0, z + 1.29))
    m.boite("Coeur_forge", (0.06, 0.34, 0.03), (-0.28, 0.02, z + 1.29))
    m.boite("Coeur_forge", (0.06, 0.26, 0.03), (0.3, -0.04, z + 1.29))
    return m.terminer(OUT, vue="decor")


def rotonde():
    """Dalle ronde à deux marches, dix colonnes, anneau de pierre et coupole ouverte."""
    m = Modele("RotondeSecrets")
    R = 3.05
    m.cylindre("Pierre_sombre", R + 0.75, R + 0.75, 0.12, (0, 0, 0.06), seg=30)
    m.cylindre("Pierre", R + 0.42, R + 0.42, 0.12, (0, 0, 0.18), seg=30)
    m.cylindre("Pierre_claire", R - 0.1, R - 0.1, 0.02, (0, 0, SOL + 0.005), seg=30)
    m.cylindre("Tuile_violette", 2.0, 2.0, 0.02, (0, 0, SOL + 0.012), seg=30)
    H = 2.75
    for i in range(N):
        a = angle(i) + pi / N
        x, y = R * cos(a), R * sin(a)
        m.boite("Pierre", (0.52, 0.52, 0.2), (x, y, SOL + 0.1), biseau=0.03, rot_z=degrees(a))
        m.cylindre("Pierre_claire", 0.18, 0.15, H - 0.4, (x, y, SOL + 0.2 + (H - 0.4) / 2), seg=8)
        m.cylindre("Laiton", 0.2, 0.2, 0.06, (x, y, SOL + 0.36), seg=8)
        m.boite("Pierre", (0.46, 0.46, 0.18), (x, y, SOL + H - 0.09), biseau=0.03, rot_z=degrees(a))
    # anneau : dix linteaux entre les colonnes, et une corniche
    for i in range(N):
        a0, a1 = angle(i) + pi / N, angle(i + 1) + pi / N
        am = (a0 + a1) / 2
        l = 2 * R * sin(pi / N) + 0.2
        c = R * cos(pi / N)
        m.boite("Pierre", (l, 0.42, 0.3), (c * cos(am), c * sin(am), SOL + H + 0.15), biseau=0.03,
                rot_z=degrees(am) + 90)
        m.boite("Tuile_violette", (l + 0.12, 0.6, 0.12), (c * cos(am), c * sin(am), SOL + H + 0.36), biseau=0.02,
                rot_z=degrees(am) + 90)
        m.boite("Or", (0.3, 0.06, 0.18), ((c + 0.22) * cos(am), (c + 0.22) * sin(am), SOL + H + 0.15),
                biseau=0.02, rot_z=degrees(am) + 90)
    # coupole ouverte : dix arcs qui se rejoignent dans un anneau (la fumée de l'enclume sort par là)
    for i in range(N):
        a = angle(i) + pi / N
        prof = [(R, SOL + H + 0.4), (R * 0.9, SOL + H + 0.95), (R * 0.68, SOL + H + 1.4), (R * 0.42, SOL + H + 1.66)]
        m.chaine("Bronze", [(r * cos(a), r * sin(a), z) for r, z in prof], [0.09, 0.085, 0.08, 0.075], seg=6)
    m.anneau("Or", R * 0.42, 0.1, (0, 0, SOL + H + 1.68), seg=20, seg_section=6)
    return m.terminer(OUT, vue="decor")


def piedestal():
    m = Modele("Piedestal")
    m.boite("Pierre", (0.62, 0.62, 0.14), (0, 0, 0.07), biseau=0.03)
    m.cylindre("Pierre_claire", 0.22, 0.19, 0.5, (0, 0, 0.38), seg=8)
    m.boite("Pierre", (0.58, 0.58, 0.12), (0, 0, 0.68), biseau=0.03)
    m.cylindre("Tissu", 0.25, 0.25, 0.05, (0, 0, 0.76), seg=12)
    m.anneau("Laiton", 0.25, 0.025, (0, 0, 0.77), seg=14)
    m.boite("Laiton", (0.36, 0.03, 0.15), (0, -0.3, 0.66), biseau=0.01)
    return m.terminer(OUT, vue="decor")


def trefle(m, cle, centre, r, y, ep=0.05, tige=None):
    """Trèfle à quatre feuilles à plat (plan XZ) : quatre coeurs."""
    cx, cz = centre
    for k in range(4):
        a = pi / 4 + k * pi / 2
        pts = []
        for px, pz in ((0, 0), (0.42, 0.3), (0.62, 0.72), (0.45, 1.0), (0.18, 1.02), (0, 0.84), (-0.18, 1.02),
                       (-0.45, 1.0), (-0.62, 0.72), (-0.42, 0.3)):
            x, z = px * r, pz * r
            pts.append((cx + x * cos(a) - z * sin(a), cz + x * sin(a) + z * cos(a)))
        m.contour_extrude(cle, pts, ep, y=y)
    m.cylindre(tige or cle, r * 0.14, r * 0.14, 0, None, seg=8, debut=(cx, y - ep * 0.7, cz), fin=(cx, y + ep * 0.7, cz))


def pioche_porte_bonheur(vue="outil"):
    """Pioche porte-bonheur (récompense du 2e jour) : tête dorée, trèfle émeraude, rubans verts."""
    m = Modele("PiochePorteBonheur")
    manche_detaille(m, -1.45, 1.5, (-1.3, -0.6), cle="Bois_clair", embout="Or")
    zt = 1.32
    m.boite("Or", (0.4, 0.36, 0.52), (0, 0, zt), biseau=0.06)
    for z in (zt - 0.22, zt + 0.22):
        m.boite("Laiton", (0.44, 0.4, 0.07), (0, 0, z), biseau=0.02)
    for s in (-1, 1):
        pts = [(s * 0.17, 0, zt + 0.04), (s * 0.5, 0, zt + 0.06), (s * 0.82, 0, zt - 0.05), (s * 1.06, 0, zt - 0.26)]
        m.chaine("Or", pts, [0.21, 0.18, 0.13, 0.085], seg=6)
        m.cylindre("Fer_clair", 0.085, 0.004, 0, None, seg=6, debut=(s * 1.06, 0, zt - 0.26),
                   fin=(s * 1.2, 0, zt - 0.46))
        m.cylindre("Emeraude", 0.2, 0.19, 0, None, seg=6, debut=(s * 0.4, 0, zt + 0.056), fin=(s * 0.48, 0, zt + 0.06))
    for y in (-1, 1):
        trefle(m, "Emeraude", (0, zt), 0.27, y * 0.24, ep=0.07, tige="Or")
    m.boite("Or", (0.12, 0.12, 0.12), (0, 0, zt + 0.36), biseau=0.03)
    m.cristal("Emeraude", (0, 0, zt + 0.38), (0, 0, zt + 0.7), 0.1, seg=6, base=0.35)
    # ruban noué sous la tête
    m.cylindre("Tissu_vert", 0.115, 0.115, 0.12, (0, 0, 0.86), seg=8)
    for s in (-1, 1):
        m.chaine("Tissu_vert", [(s * 0.08, -0.08, 0.86), (s * 0.22, -0.12, 0.7), (s * 0.2, -0.1, 0.5),
                                (s * 0.3, -0.12, 0.34)], [0.05, 0.05, 0.045, 0.02], seg=4)
    return m.terminer(OUT, origine=(0, 0, -0.95), vue=vue)


def marteau_de_forge():
    """Marteau tout simple, pour la scène de forge."""
    m = Modele("MarteauDeForge")
    manche_detaille(m, -1.1, 1.05, (-1.0, -0.35), r=0.09, embout="Fer_sombre")
    m.boite("Fer_sombre", (0.95, 0.46, 0.46), (0, 0, 1.2), biseau=0.06)
    for s in (-1, 1):
        m.boite("Fer_clair", (0.08, 0.5, 0.5), (s * 0.48, 0, 1.2), biseau=0.03)
    m.boite("Laiton", (0.2, 0.5, 0.5), (0, 0, 1.2), biseau=0.02)
    return m.terminer(OUT, origine=(0, 0, -0.8))


MODELES = {
    "GrandeEnclume": grande_enclume,
    "RotondeSecrets": rotonde,
    "Piedestal": piedestal,
    "PiochePorteBonheur": pioche_porte_bonheur,
    "MarteauDeForge": marteau_de_forge,
}

if __name__ == "__main__":
    for nom, f in MODELES.items():
        if not SEULS or nom in SEULS:
            f()
