"""Les Profondeurs : gardien de pierre, portes, coffre, fresque, colonnes en ruine et lanterne du mineur.

Usage (Blender en arrière-plan) :
  blender -b --python modeles_profondeurs.py -- <dossier_sortie> [noms...]

Sol à z = 0, façade du côté -Y. Le gardien est en deux morceaux pour être animé par le jeu : le corps, et un bras
dont l'origine est l'épaule (posé deux fois). Le couvercle du coffre a son origine à la charnière.
"""
import os
import sys
from math import pi, cos, sin

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lowpoly import Modele

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEULS = args[1:]

ROCHE = ("Pierre", "Pierre_sombre", "Pierre_noire")


def _corps(m):
    for s in (-1, 1):
        m.boite("Pierre_sombre", (0.68, 0.86, 0.26), (s * 0.46, -0.06, 0.13), biseau=0.05)
        m.roche((s * 0.46, 0, 0.55), (0.32, 0.36, 0.42), n=16, biseau=0.03, sol=False, cles=ROCHE, graine=4 + s)
        m.boite("Bronze", (0.7, 0.76, 0.1), (s * 0.46, 0, 0.34), biseau=0.02)
    m.boite("Pierre_sombre", (1.24, 0.78, 0.3), (0, 0, 0.95), biseau=0.06)
    m.boite("Bronze", (1.3, 0.84, 0.1), (0, 0, 1.06), biseau=0.02)
    # torse : un seul rocher, large aux épaules
    centre = (0, 0, 1.72)
    bvh = m.roche(centre, (1.12, 0.6, 0.72), n=26, biseau=0.05, sol=False,
                  cles=("Pierre_claire", "Pierre", "Pierre_sombre"), graine=11)
    m.boite("Pierre", (1.42, 0.86, 0.86), (0, 0.02, 1.7), biseau=0.2)
    m.fissures("Fissure_1", bvh, centre, n=5, largeur=0.05, longueur=1.5, graine=2)
    m.fissures("Fissure_2", bvh, centre, n=8, largeur=0.06, longueur=2.0, graine=5)
    # plastron de pierre, avec la rune de l'enclume
    m.boite("Pierre_sombre", (0.92, 0.12, 0.72), (0, -0.6, 1.72), biseau=0.05)
    y = -0.68
    m.boite("Turquoise", (0.5, 0.05, 0.09), (0, y, 1.9))
    m.boite("Turquoise", (0.16, 0.05, 0.26), (0, y, 1.74))
    m.boite("Turquoise", (0.36, 0.05, 0.08), (0, y, 1.58))
    m.boite("Turquoise", (0.12, 0.05, 0.12), (0, y, 1.45), rot_x=0)
    # épaules
    for s in (-1, 1):
        m.roche((s * 1.02, 0.02, 2.16), (0.44, 0.46, 0.36), n=18, biseau=0.04, sol=False, cles=ROCHE, graine=20 + s)
        m.boite("Bronze", (0.5, 0.62, 0.08), (s * 1.0, 0.0, 2.38), biseau=0.02)
        m.cristal("Turquoise", (s * 1.0, 0.12, 2.36), (s * 1.16, 0.2, 2.8), 0.1)
    # tête : bloc enfoncé dans les épaules, visière, yeux
    m.boite("Pierre", (0.74, 0.66, 0.6), (0, -0.14, 2.62), biseau=0.08)
    m.boite("Pierre_sombre", (0.8, 0.24, 0.16), (0, -0.42, 2.76), biseau=0.04)
    m.boite("Bronze", (0.8, 0.72, 0.12), (0, -0.14, 2.92), biseau=0.03)
    m.boite("Bronze", (0.14, 0.76, 0.22), (0, -0.14, 3.0), biseau=0.03)
    m.boite("Pierre_noire", (0.62, 0.06, 0.17), (0, -0.47, 2.6))
    for s in (-1, 1):
        m.boite("Turquoise", (0.17, 0.05, 0.09), (s * 0.16, -0.505, 2.6), rot_z=0)
    m.boite("Pierre_sombre", (0.5, 0.14, 0.18), (0, -0.44, 2.4), biseau=0.03)
    # mousse des siècles
    m.feuillage((-0.62, 0.1, 2.3), 0.24, (1.3, 1.2, 0.4), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    m.feuillage((0.5, -0.42, 1.98), 0.15, (1.3, 0.7, 0.5), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))


def _bras(m):
    m.boite("Pierre_sombre", (0.5, 0.52, 0.95), (0, 0, -0.42), biseau=0.12)
    m.boite("Pierre", (0.66, 0.68, 0.62), (0, -0.03, -1.0), biseau=0.12)
    m.boite("Bronze", (0.58, 0.6, 0.1), (0, 0, -0.62), biseau=0.03)
    m.boite("Bronze", (0.78, 0.8, 0.13), (0, -0.03, -1.32), biseau=0.03)
    m.boite("Pierre", (0.78, 0.82, 0.58), (0, -0.05, -1.68), biseau=0.12)
    for i in range(3):  # doigts repliés
        m.boite("Pierre_sombre", (0.2, 0.14, 0.4), (-0.25 + i * 0.25, -0.48, -1.7), biseau=0.04)
    for s in (-1, 1):
        m.boite("Turquoise", (0.05, 0.3, 0.07), (s * 0.33, -0.03, -1.0))
        m.boite("Turquoise", (0.05, 0.07, 0.3), (s * 0.33, -0.03, -1.0))


def gardien_corps():
    """Golem trapu : jambes courtes, torse en rocher fissuré, tête casquée de bronze, runes turquoise."""
    m = Modele("GardienCorps")
    _corps(m)
    return m.terminer(OUT, vue="decor")


def gardien_bras():
    """Bras de pierre : épaule à l'origine, poing énorme en bas."""
    m = Modele("GardienBras")
    _bras(m)
    return m.terminer(OUT, vue="decor")


def porte():
    """Arche de pierre taillée : ouverture de 1,6 × 2,3, clé de voûte, bandeaux de bronze."""
    m = Modele("PorteProfondeurs")
    m.boite("Pierre_sombre", (3.1, 1.2, 0.14), (0, 0, 0.07), biseau=0.03)
    m.boite("Pierre", (2.7, 1.0, 0.1), (0, 0, 0.18), biseau=0.02)
    for s in (-1, 1):
        x = s * 1.1
        m.boite("Pierre_sombre", (0.66, 0.78, 0.28), (x, 0, 0.36), biseau=0.04)
        for i in range(4):
            l = 0.52 + (0.05 if i % 2 else 0)
            m.boite("Pierre" if i % 2 else "Pierre_claire", (l, 0.6, 0.4), (x, 0, 0.7 + i * 0.41), biseau=0.04)
        m.boite("Bronze", (0.62, 0.7, 0.09), (x, 0, 2.3), biseau=0.02)
    # arc : sept claveaux
    R = 1.1
    for i in range(7):
        a = pi * (i + 0.5) / 7
        ob = m.boite("Pierre_claire" if i % 2 else "Pierre", (0.52, 0.62, 0.5), (0, 0, 0), biseau=0.04)
        from mathutils import Matrix
        ob.data.transform(Matrix.Translation((R * cos(a), 0, 2.34 + R * 0.8 * sin(a)))
                          @ Matrix.Rotation(pi / 2 - a, 4, "Y"))
    m.boite("Pierre_sombre", (0.5, 0.8, 0.62), (0, 0, 3.28), biseau=0.07)
    m.boite("Bronze", (0.3, 0.86, 0.3), (0, 0, 3.28), biseau=0.05)
    m.feuillage((-1.0, -0.1, 2.98), 0.2, (1.6, 1.4, 0.45), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    m.feuillage((1.25, -0.25, 0.5), 0.16, (1.4, 1, 0.5), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    for x, y, r in ((-1.75, -0.35, 0.2), (1.8, 0.2, 0.26), (1.6, -0.6, 0.14)):
        m.roche((x, y, r * 0.6), (r, r, r * 0.8), n=12, biseau=0.02, cles=ROCHE)
    return m.terminer(OUT, vue="decor")


def _bas(m):
    m.boite("Bois_sombre", (1.5, 0.96, 0.62), (0, 0, 0.35), biseau=0.03)
    for i in range(3):
        m.boite("Manche", (1.52, 0.98, 0.03), (0, 0, 0.17 + i * 0.19))
    for s in (-1, 1):
        m.boite("Bronze", (0.14, 1.02, 0.68), (s * 0.7, 0, 0.35), biseau=0.02)
        m.boite("Bronze", (0.1, 1.02, 0.68), (s * 0.28, 0, 0.35), biseau=0.02)
        for y in (-1, 1):
            m.rivet("Laiton", (s * 0.7, y * 0.51, 0.52), (0, y, 0), r=0.04)
            m.rivet("Laiton", (s * 0.7, y * 0.51, 0.18), (0, y, 0), r=0.04)
    m.boite("Pierre_noire", (1.3, 0.78, 0.04), (0, 0, 0.665))
    # trésor : tas d'or et deux cristaux, visibles une fois ouvert
    m.roche((0, 0, 0.66), (0.56, 0.32, 0.14), n=20, biseau=0.02, sol=False, cles=("Or", "Or", "Or"), graine=3)
    m.cristal("Quartz", (0.26, 0.05, 0.68), (0.36, 0.02, 0.98), 0.08)
    m.cristal("Lueur", (-0.3, -0.06, 0.66), (-0.36, -0.1, 0.92), 0.07)


def _couvercle(m):
    n = 6
    profil = [(0.49 * cos(pi * i / n), 0.68 + 0.36 * sin(pi * i / n)) for i in range(n + 1)]
    pts = [(x, y, z) for x in (-0.74, 0.74) for y, z in profil]
    m.convexe("Bois_sombre", pts)
    for x, l in ((-0.7, 0.14), (0.7, 0.14), (-0.28, 0.1), (0.28, 0.1)):
        gros = [(0.525 * cos(pi * i / n), 0.68 + 0.395 * sin(pi * i / n)) for i in range(n + 1)]
        m.convexe("Bronze", [(x + d * l / 2, y, z) for d in (-1, 1) for y, z in gros])
    m.boite("Or", (0.26, 0.08, 0.3), (0, -0.52, 0.68), biseau=0.03)
    m.boite("Pierre_noire", (0.06, 0.03, 0.12), (0, -0.565, 0.66))


def coffre_bas():
    m = Modele("CoffreBas")
    _bas(m)
    return m.terminer(OUT, vue="decor")


def coffre_couvercle():
    """Couvercle bombé ; origine à la charnière, au dos du coffre."""
    m = Modele("CoffreCouvercle")
    _couvercle(m)
    return m.terminer(OUT, origine=(0, 0.49, 0.68), vue="decor")


def coffre_icone():
    """Coffre fermé, pour l'icône seulement (pas de modèle à envoyer)."""
    m = Modele("IconeCoffre")
    _bas(m)
    _couvercle(m)
    return m.terminer(OUT, vue="icone")


def gardien_icone():
    """Gardien entier, de face, pour l'icône seulement."""
    m = Modele("IconeGardien")
    _corps(m)
    for s in (-1, 1):
        debut = len(m.objets)
        _bras(m)
        from mathutils import Matrix
        for ob in m.objets[debut:]:
            ob.data.transform(Matrix.Translation((s * 1.12, 0, 2.1)))
    return m.terminer(OUT, vue="icone")


def fresque():
    """Grande dalle gravée par Maître Aldric : une enclume, un marteau, des étoiles."""
    m = Modele("Fresque")
    m.boite("Pierre_sombre", (3.3, 0.7, 0.2), (0, 0, 0.1), biseau=0.04)
    m.boite("Pierre", (3.0, 0.42, 2.3), (0, 0.05, 1.3), biseau=0.08)
    m.boite("Pierre_noire", (2.6, 0.1, 1.86), (0, -0.16, 1.32), biseau=0.03)
    for s in (-1, 1):
        m.boite("Pierre_claire", (0.3, 0.58, 2.5), (s * 1.5, 0.02, 1.35), biseau=0.05)
        m.boite("Bronze", (0.36, 0.64, 0.1), (s * 1.5, 0.02, 2.3), biseau=0.02)
        m.boite("Bronze", (0.36, 0.64, 0.1), (s * 1.5, 0.02, 0.5), biseau=0.02)
    m.boite("Pierre_claire", (3.4, 0.62, 0.24), (0, 0.02, 2.6), biseau=0.05)
    y = -0.23
    # enclume
    m.boite("Turquoise", (0.95, 0.04, 0.17), (0, y, 1.2))
    m.contour_extrude("Turquoise", [(0.47, 1.285), (0.86, 1.285), (0.47, 1.12)], 0.04, y=y)
    m.boite("Turquoise", (0.34, 0.04, 0.24), (0, y, 1.0))
    m.boite("Turquoise", (0.7, 0.04, 0.12), (0, y, 0.82))
    # marteau levé
    ob = m.boite("Turquoise", (0.07, 0.04, 0.6), (-0.32, y, 1.72))
    m.boite("Turquoise", (0.36, 0.04, 0.17), (-0.32, y, 2.02))
    # étoiles et éclairs
    for x, z, r in ((0.35, 1.8, 0.1), (0.72, 2.0, 0.07), (0.86, 1.62, 0.06), (-0.92, 1.75, 0.07), (-1.02, 1.2, 0.06)):
        pts = []
        for i in range(8):
            a, k = pi * i / 4 + pi / 2, (r if i % 2 == 0 else r * 0.4)
            pts.append((x + k * cos(a), z + k * sin(a)))
        m.contour_extrude("Turquoise", pts, 0.04, y=y)
    for i in range(6):  # ligne d'écriture ancienne
        m.boite("Turquoise", (0.05, 0.04, 0.13 if i % 2 else 0.08), (-0.75 + i * 0.3, y, 0.56))
    m.feuillage((-1.35, -0.15, 0.3), 0.2, (1.4, 1, 0.5), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    m.feuillage((1.2, 0, 2.74), 0.18, (1.7, 1.1, 0.4), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    return m.terminer(OUT, vue="decor")


def _fut(m, z0, z1, r=0.36):
    n = int((z1 - z0) / 0.55)
    pas = (z1 - z0) / n
    for i in range(n):
        m.cylindre("Pierre_claire" if i % 2 else "Pierre", r, r * 0.98, pas - 0.03,
                   (0.012 * (-1) ** i, 0, z0 + pas * (i + 0.5)), seg=9)
        m.cylindre("Pierre_sombre", r * 0.93, r * 0.93, 0.05, (0, 0, z0 + pas * i), seg=9)


def colonne():
    m = Modele("ColonneRuine")
    m.boite("Pierre_sombre", (1.1, 1.1, 0.2), (0, 0, 0.1), biseau=0.04)
    m.boite("Pierre", (0.92, 0.92, 0.18), (0, 0, 0.28), biseau=0.04)
    _fut(m, 0.37, 3.12)
    m.cylindre("Bronze", 0.41, 0.41, 0.1, (0, 0, 0.62), seg=9)
    m.cylindre("Bronze", 0.41, 0.41, 0.1, (0, 0, 2.86), seg=9)
    m.boite("Pierre", (0.95, 0.95, 0.2), (0, 0, 3.22), biseau=0.04)
    m.boite("Pierre_sombre", (1.12, 1.12, 0.18), (0, 0, 3.41), biseau=0.04)
    m.feuillage((0.3, -0.3, 0.42), 0.17, (1.5, 1.3, 0.45), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    return m.terminer(OUT, vue="decor")


def colonne_brisee():
    m = Modele("ColonneBrisee")
    m.boite("Pierre_sombre", (1.1, 1.1, 0.2), (0, 0, 0.1), biseau=0.04)
    m.boite("Pierre", (0.92, 0.92, 0.18), (0, 0, 0.28), biseau=0.04)
    _fut(m, 0.37, 1.5)
    m.cylindre("Bronze", 0.41, 0.41, 0.1, (0, 0, 0.62), seg=9)
    m.convexe("Pierre_claire", [(0.33 * cos(i * 2 * pi / 9), 0.33 * sin(i * 2 * pi / 9), z)
                                for i in range(9) for z in (1.48, 1.62 + 0.2 * sin(i * 2.4))])
    # tambour tombé
    m.cylindre("Pierre", 0.36, 0.35, 0, None, seg=9, debut=(0.75, -0.3, 0.34), fin=(1.45, -0.55, 0.34))
    m.roche((-0.75, -0.35, 0.12), (0.2, 0.18, 0.16), n=12, biseau=0.02, cles=ROCHE)
    m.roche((0.5, 0.65, 0.1), (0.16, 0.14, 0.13), n=12, biseau=0.02, cles=ROCHE)
    m.feuillage((0.1, 0.1, 1.68), 0.2, (1.2, 1.2, 0.4), subdiv=1, cles=("Mousse", "Mousse", "Mousse"))
    return m.terminer(OUT, vue="decor")


def lanterne():
    """Lanterne du mineur : socle en bois, cage en cuivre, flamme derrière la vitre. Origine à l'anneau."""
    m = Modele("LanterneMineur")
    m.cylindre("Manche", 0.4, 0.4, 0.12, (0, 0, 0.06), seg=8)
    m.cylindre("Cuivre_sombre", 0.43, 0.38, 0.1, (0, 0, 0.16), seg=8)
    m.cylindre("Cuivre", 0.34, 0.34, 0.05, (0, 0, 0.23), seg=8)
    m.cylindre("Vitre", 0.27, 0.27, 0.62, (0, 0, 0.56), seg=8)
    m.cristal("Lampe", (0, 0, 0.27), (0, 0, 0.78), 0.14, seg=6, base=0.35, aplati=1)
    for i in range(4):
        a = pi / 4 + i * pi / 2
        m.cylindre("Cuivre", 0.035, 0.035, 0, None, seg=5,
                   debut=(0.31 * cos(a), 0.31 * sin(a), 0.22), fin=(0.31 * cos(a), 0.31 * sin(a), 0.9))
    m.cylindre("Cuivre", 0.36, 0.34, 0.07, (0, 0, 0.91), seg=8)
    m.cylindre("Cuivre_sombre", 0.38, 0.14, 0.24, (0, 0, 1.06), seg=8)
    m.cylindre("Cuivre", 0.1, 0.07, 0.12, (0, 0, 1.23), seg=8)
    m.anneau("Cuivre_clair", 0.2, 0.035, (0, 0, 1.47), axe="Y", seg=12, seg_section=5)
    return m.terminer(OUT, origine=(0, 0, 1.6), vue="decor")


TOUS = {
    "GardienCorps": gardien_corps, "GardienBras": gardien_bras, "PorteProfondeurs": porte, "CoffreBas": coffre_bas,
    "CoffreCouvercle": coffre_couvercle, "Fresque": fresque, "ColonneRuine": colonne, "ColonneBrisee": colonne_brisee,
    "LanterneMineur": lanterne,
}
ICONES = {"IconeCoffre": coffre_icone, "IconeGardien": gardien_icone}
for nom in SEULS or TOUS:
    (TOUS.get(nom) or ICONES[nom])()
