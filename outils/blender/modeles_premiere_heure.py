"""Modèles de la première heure de jeu.
Usage : python3 modeles_premiere_heure.py -- <dossier_sortie> [nom_du_modele]
"""
import sys
sys.path.insert(0, "/home/claude")
from lowpoly import Modele, manche_detaille

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else "/home/claude/out"
SEUL = args[1] if len(args) > 1 else None


def pioche_en_pierre():
    """Tête en pierre taillée grossièrement, liée au manche par de la corde."""
    m = Modele("PiocheEnPierre")
    manche_detaille(m, -1.45, 1.42, (-1.25, -0.6), r=0.09, embout="Pierre_sombre")
    # tête : bloc central et deux pointes qui retombent légèrement
    m.caillou("Pierre", 0.27, (0, 0, 1.28), echelle=(1.1, 0.8, 0.85), bruit=0.12, sol=False)
    for s in (-1, 1):
        m.cristal("Pierre", (0, 0, 1.28), (s * 1.0, 0, 1.08), 0.2, seg=5, base=0.2, aplati=0.8)
    # liens en corde croisés devant et derrière, plus deux tours sous la tête
    for y in (-0.22, 0.22):
        m.cylindre("Corde", 0.05, 0.05, 0, None, seg=5, debut=(-0.17, y, 1.1), fin=(0.17, y, 1.46))
        m.cylindre("Corde", 0.05, 0.05, 0, None, seg=5, debut=(0.17, y, 1.1), fin=(-0.17, y, 1.46))
    for z in (0.9, 0.99, 1.08):
        m.cylindre("Corde", 0.125, 0.125, 0.07, (0, 0, z), seg=6)
    # éclats taillés sur la pierre et bout des pointes plus sombre
    for p in ((0.3, -0.17, 1.38), (-0.25, -0.18, 1.2), (0.1, 0.2, 1.45)):
        m.caillou("Pierre_sombre", 0.08, p, bruit=0.2, subdiv=0, sol=False)
    for s in (-1, 1):
        m.cristal("Pierre_sombre", (s * 0.82, 0, 1.11), (s * 1.02, 0, 1.07), 0.07, seg=5, base=0.2)
    return m.terminer(OUT, origine=(0, 0, -0.95))


def epee_en_bois():
    """Épée d'entraînement : lame plate arrondie, veinures, une écaille sur le tranchant."""
    m = Modele("EpeeEnBois")
    w = 0.23
    contour = [(w, 0.35), (w, 1.75), (0.15, 1.86), (0.17, 1.95), (w, 2.02), (w, 2.6),
               (0.19, 2.8), (0.11, 2.93), (0, 2.98), (-0.11, 2.93), (-0.19, 2.8),
               (-w, 2.6), (-w, 0.35)]
    m.contour_extrude("Bois_clair", contour, 0.11)
    # veinures sombres sur les deux faces
    for y in (-0.058, 0.058):
        m.boite("Bois_sombre", (0.025, 0.012, 1.1), (-0.08, y, 1.2))
        m.boite("Bois_sombre", (0.025, 0.012, 0.55), (0.07, y, 2.25))
        m.boite("Bois_sombre", (0.07, 0.012, 0.05), (0.04, y, 0.9))
    # garde en bois chevillée
    m.boite("Bois_sombre", (0.8, 0.2, 0.15), (0, 0, 0.28), biseau=0.03)
    for s in (-1, 1):
        m.boite("Bois_sombre", (0.1, 0.24, 0.2), (s * 0.42, 0, 0.28), biseau=0.03)
        m.rivet("Bois_clair", (s * 0.25, -0.1, 0.28), (0, -1, 0), r=0.035)
        m.rivet("Bois_clair", (s * 0.25, 0.1, 0.28), (0, 1, 0), r=0.035)
    m.cylindre("Manche", 0.075, 0.075, 0, None, seg=6, debut=(0, 0, -0.72), fin=(0, 0, 0.22))
    m.enroulement("Bande", -0.66, 0.16, 0.095, n=6)
    m.caillou("Bois_sombre", 0.13, (0, 0, -0.8), echelle=(1, 1, 0.9), bruit=0.0, subdiv=1, sol=False)
    return m.terminer(OUT, origine=(0, 0, -0.25))


def arbre():
    """Arbre low-poly au feuillage en blocs."""
    m = Modele("Arbre")
    m.cylindre("Ecorce", 0.6, 0.35, 0, None, seg=6, debut=(0, 0, 0), fin=(0, 0, 4.4))
    m.cylindre("Ecorce", 0.16, 0.08, 0, None, seg=5, debut=(0.1, 0, 2.8), fin=(1.3, 0.3, 4.0))
    m.cylindre("Ecorce", 0.15, 0.07, 0, None, seg=5, debut=(-0.1, 0, 3.2), fin=(-1.1, -0.4, 4.4))
    for x, y, r in ((0.55, 0.1, 0), (-0.45, 0.35, 120), (0.05, -0.55, 240)):
        m.boite("Ecorce", (0.5, 0.3, 0.3), (x, y, 0.12), biseau=0.05, rot_z=r)
    m.boite("Feuillage", (2.6, 2.6, 2.0), (0, 0, 5.3), biseau=0.18, rot_z=20)
    m.boite("Feuillage_clair", (1.9, 1.9, 1.6), (1.4, 0.4, 4.5), biseau=0.15, rot_z=45)
    m.boite("Feuillage_clair", (1.7, 1.7, 1.5), (-1.3, -0.5, 4.8), biseau=0.15, rot_z=10)
    m.boite("Feuillage", (1.5, 1.5, 1.3), (0.25, 0.3, 6.55), biseau=0.13, rot_z=35)
    m.boite("Feuillage_clair", (1.2, 1.2, 1.1), (-0.5, 0.9, 5.9), biseau=0.1, rot_z=60)
    return m.terminer(OUT, vue="decor")


def rocher():
    """Rocher gris arrondi, avec une petite pierre à côté."""
    m = Modele("Rocher")
    m.caillou("Pierre", 1.0, (0, 0, 0.55), echelle=(1.35, 1.05, 0.8), bruit=0.14)
    m.caillou("Pierre_sombre", 0.42, (1.25, 0.55, 0.2), echelle=(1.1, 1.0, 0.75), bruit=0.15)
    m.caillou("Pierre_sombre", 0.25, (-1.2, -0.5, 0.1), echelle=(1.0, 1.0, 0.7), bruit=0.15)
    return m.terminer(OUT, vue="decor")


def filon_de_cuivre():
    """Rocher sombre avec des pépites orangées qui dépassent."""
    m = Modele("FilonDeCuivre")
    centre = (0, 0, 0.62)
    m.caillou("Pierre_sombre", 1.0, centre, echelle=(1.25, 1.05, 0.85), bruit=0.13)
    from mathutils import Vector
    c = Vector(centre)
    # amas de pépites trapues, par groupes de deux ou trois
    for d, taille in (((0.6, -0.55, 0.55), 1.0), ((0.45, -0.75, 0.35), 0.7),
                      ((-0.55, -0.6, 0.45), 0.9), ((-0.35, -0.75, 0.6), 0.6),
                      ((0.1, -0.9, 0.1), 0.8), ((0.75, 0.3, 0.45), 0.9),
                      ((-0.3, 0.15, 0.95), 1.0), ((-0.1, 0.35, 0.95), 0.65),
                      ((-0.85, 0.35, 0.25), 0.8)):
        v = Vector(d).normalized()
        m.caillou("Cuivre", 0.22 * taille, c + v * (0.78 + 0.08 * taille),
                  echelle=(1, 1, 1.25), bruit=0.2, subdiv=0, sol=False)
    return m.terminer(OUT, vue="decor")


def etabli():
    """Plan de travail en bois massif, enclume sur souche et petit four."""
    m = Modele("Etabli")
    m.boite("Bois_clair", (2.6, 1.2, 0.25), (0, 0, 1.4), biseau=0.04)
    for x in (-1.1, 1.1):
        for y in (-0.45, 0.45):
            m.boite("Bois_sombre", (0.2, 0.2, 1.3), (x, y, 0.65), biseau=0.03)
    m.boite("Bois_sombre", (2.3, 1.0, 0.1), (0, 0, 0.45))
    # les 3 emplacements de l'établi (à passer en Neon quand ils sont occupés)
    for x in (-0.8, 0, 0.8):
        m.cylindre("Emplacements", 0.28, 0.28, 0.03, (x, 0, 1.54), seg=12)
    # enclume sur une souche, à droite
    ax = 2.25
    m.cylindre("Ecorce", 0.45, 0.5, 0.9, (ax, 0, 0.45), seg=7)
    m.boite("Fer", (0.55, 0.42, 0.2), (ax, 0, 1.0), biseau=0.03)
    m.boite("Fer", (0.3, 0.25, 0.25), (ax, 0, 1.22))
    m.boite("Fer", (0.85, 0.38, 0.22), (ax, 0, 1.45), biseau=0.03)
    m.cylindre("Fer", 0.14, 0.02, 0, None, seg=6, debut=(ax + 0.42, 0, 1.47), fin=(ax + 0.85, 0, 1.49))
    # petit four en pierre, à gauche
    fx = -2.2
    m.boite("Pierre", (0.95, 0.95, 1.3), (fx, 0, 0.65), biseau=0.07)
    m.boite("Pierre", (0.38, 0.38, 0.9), (fx, 0.15, 1.7), biseau=0.04)
    m.boite("Braises", (0.45, 0.06, 0.35), (fx, -0.46, 0.55))
    m.boite("Pierre_sombre", (0.65, 0.1, 0.12), (fx, -0.48, 0.8))
    return m.terminer(OUT, vue="decor")


MODELES = {"pioche": pioche_en_pierre, "epee": epee_en_bois, "arbre": arbre,
           "rocher": rocher, "filon": filon_de_cuivre, "etabli": etabli}

for nom, f in MODELES.items():
    if SEUL is None or SEUL == nom:
        f()
