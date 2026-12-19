"""Outils, armes et intermédiaires de la Prairie.
Usage : python3 modeles_prairie.py -- <dossier_sortie> [nom_du_modele]
"""
import sys
from math import sqrt, pi, cos, sin
sys.path.insert(0, "/home/claude")
from lowpoly import Modele, manche_detaille

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else "/home/claude/out"
SEUL = args[1] if len(args) > 1 else None


def manche_standard(m, bas, haut, bandes, r=0.085, cle="Manche"):
    m.cylindre(cle, r, r * 0.92, 0, None, seg=6, debut=(0, 0, bas), fin=(0, 0, haut))
    for z, h in bandes:
        m.cylindre("Bande", r + 0.025, r + 0.025, h, (0, 0, z), seg=6)


def pioche_en_cuivre():
    """Tête courte et épaisse, pointes émoussées, rivets sur la douille."""
    m = Modele("PiocheEnCuivre")
    manche_detaille(m, -1.45, 1.5, (-1.25, -0.6))
    zt = 1.3
    # douille renforcée : bloc + deux bagues + rivets
    m.boite("Cuivre", (0.34, 0.32, 0.5), (0, 0, zt), biseau=0.05)
    for z in (zt - 0.2, zt + 0.2):
        m.boite("Cuivre_sombre", (0.38, 0.36, 0.07), (0, 0, z), biseau=0.02)
    for y in (-1, 1):
        for x in (-0.09, 0.09):
            m.rivet("Fer", (x, y * 0.165, zt), (0, y, 0), r=0.035)
    # pointes courbées en trois segments, bout plus clair (métal usé)
    for s in (-1, 1):
        pts = [(s * 0.15, zt + 0.02), (s * 0.45, zt + 0.0), (s * 0.7, zt - 0.1), (s * 0.88, zt - 0.26)]
        rayons = [0.2, 0.17, 0.13, 0.09]
        for (x0, z0), (x1, z1), r0, r1 in zip(pts, pts[1:], rayons, rayons[1:]):
            m.cylindre("Cuivre", r0, r1, 0, None, seg=6, debut=(x0, 0, z0), fin=(x1, 0, z1))
        m.cylindre("Cuivre_clair", 0.09, 0.05, 0, None, seg=6,
                   debut=(s * 0.88, 0, zt - 0.26), fin=(s * 0.95, 0, zt - 0.36))
    # coin de serrage au-dessus de la douille
    m.boite("Bois_sombre", (0.1, 0.2, 0.06), (0, 0, zt + 0.27))
    return m.terminer(OUT, origine=(0, 0, -0.95))


def hache_en_cuivre():
    """Lame en demi-lune large, petite encoche au dos de la lame."""
    m = Modele("HacheEnCuivre")
    manche_detaille(m, -1.3, 1.62, (-1.1, -0.5), cle="Bois_clair")
    zt = 1.3
    lame = [(0.12, zt - 0.16), (0.42, zt - 0.3), (0.66, zt - 0.55), (0.86, zt - 0.62),
            (0.98, zt - 0.36), (1.03, zt), (0.98, zt + 0.36), (0.86, zt + 0.62),
            (0.66, zt + 0.55), (0.42, zt + 0.3), (0.12, zt + 0.16)]
    # lame en biseau : épaisse près de la douille, fine au tranchant
    m.contour_biseau("Cuivre", lame, lambda x, z: 0.16 - 0.11 * min(max((x - 0.12) / 0.9, 0), 1))
    # bande claire le long du tranchant
    centre = (0.55, zt)
    ext = lame[3:9]
    inte = [(x - (x - centre[0]) * 0.2, z - (z - centre[1]) * 0.2) for x, z in ext]
    m.contour_extrude("Cuivre_clair", ext + list(reversed(inte)), 0.095)
    # dos avec encoche, douille et rivets
    dos = [(-0.12, zt - 0.14), (-0.4, zt - 0.17), (-0.33, zt), (-0.4, zt + 0.17), (-0.12, zt + 0.14)]
    m.contour_extrude("Cuivre", dos, 0.17)
    m.boite("Cuivre_sombre", (0.3, 0.24, 0.44), (0, 0, zt), biseau=0.04)
    for z in (zt - 0.12, zt + 0.12):
        m.rivet("Fer", (0.3, -0.07, z), (0, -1, 0), r=0.035)
        m.rivet("Fer", (0.3, 0.07, z), (0, 1, 0), r=0.035)
    return m.terminer(OUT, origine=(0, 0, -0.85))


def epee_en_cuivre():
    """Lame large et courte, un peu grossière, garde en barre droite."""
    m = Modele("EpeeEnCuivre")
    m.lame_detaillee("Cuivre", "Cuivre_clair",
                     [(0.3, 0.30, 0.075, 0.0), (0.9, 0.315, 0.072, 0.012), (1.5, 0.3, 0.068, -0.008),
                      (2.05, 0.26, 0.062, 0.0)], 2.6,
                     cle_gouttiere="Cuivre_sombre", gouttiere=(0.38, 1.75))
    # garde en barre avec embouts et pièce centrale
    m.boite("Cuivre_sombre", (0.95, 0.19, 0.15), (0, 0, 0.24), biseau=0.03)
    for s in (-1, 1):
        m.boite("Cuivre_sombre", (0.12, 0.24, 0.22), (s * 0.5, 0, 0.24), biseau=0.035)
    m.boite("Cuivre", (0.3, 0.24, 0.24), (0, 0, 0.26), biseau=0.05)
    for y in (-1, 1):
        m.rivet("Fer", (0, y * 0.12, 0.26), (0, y, 0), r=0.045)
    # poignée enroulée et pommeau à facettes
    m.cylindre("Manche", 0.07, 0.07, 0, None, seg=6, debut=(0, 0, -0.72), fin=(0, 0, 0.16))
    m.enroulement("Bande", -0.66, 0.12, 0.09, n=7)
    m.caillou("Cuivre_sombre", 0.14, (0, 0, -0.83), echelle=(1, 1, 0.85), bruit=0.0, subdiv=1, sol=False)
    m.cylindre("Cuivre", 0.1, 0.08, 0.08, (0, 0, -0.7), seg=7)
    return m.terminer(OUT, origine=(0, 0, -0.26))


def dague_en_cuivre():
    """Lame courte en forme de feuille, garde en anneau."""
    m = Modele("DagueEnCuivre")
    m.lame_detaillee("Cuivre", "Cuivre_clair",
                     [(0.22, 0.10, 0.05, 0.0), (0.5, 0.19, 0.055, 0.0), (0.85, 0.18, 0.05, 0.0),
                      (1.15, 0.1, 0.04, 0.0)], 1.45)
    m.anneau("Cuivre_sombre", 0.15, 0.04, (0, 0, 0.12), axe="Y", seg=10)
    m.boite("Cuivre_sombre", (0.42, 0.13, 0.09), (0, 0, 0.17), biseau=0.02)
    for s in (-1, 1):
        m.caillou("Cuivre", 0.05, (s * 0.22, 0, 0.17), bruit=0.0, subdiv=0, sol=False)
    m.cylindre("Manche", 0.06, 0.06, 0, None, seg=6, debut=(0, 0, -0.5), fin=(0, 0, 0.12))
    m.enroulement("Bande", -0.45, 0.08, 0.075, n=5)
    # pommeau en anneau
    m.anneau("Cuivre_sombre", 0.09, 0.03, (0, 0, -0.6), axe="Y", seg=8)
    m.cylindre("Cuivre_sombre", 0.08, 0.06, 0.07, (0, 0, -0.5), seg=6)
    return m.terminer(OUT, origine=(0, 0, -0.19))


def masse_en_pierre():
    """Gros bloc de pierre irrégulier au bout d'un manche court."""
    m = Modele("MasseEnPierre")
    manche_detaille(m, -0.95, 1.05, (-0.85, -0.3), r=0.095, embout="Pierre_sombre")
    m.caillou("Pierre", 0.5, (0, 0, 1.22), echelle=(1.05, 0.9, 1.15), bruit=0.16, sol=False)
    # éclats plus sombres sur la pierre
    for p in ((0.35, -0.3, 1.4), (-0.3, -0.32, 1.05), (0.15, 0.35, 1.55)):
        m.caillou("Pierre_sombre", 0.12, p, bruit=0.2, subdiv=0, sol=False)
    # liens en corde croisés et tours sous la tête
    # lanières de cuir qui remontent sur la pierre
    for x in (-0.16, 0.16):
        m.cylindre("Bande", 0.04, 0.04, 0, None, seg=5, debut=(x * 0.6, -0.12, 0.72), fin=(x, -0.36, 0.98))
        m.cylindre("Bande", 0.04, 0.04, 0, None, seg=5, debut=(x * 0.6, 0.12, 0.72), fin=(x, 0.36, 0.98))
    for z in (0.7, 0.78, 0.86):
        m.cylindre("Corde", 0.13, 0.13, 0.07, (0, 0, z), seg=6)
    return m.terminer(OUT, origine=(0, 0, -0.6))


def bouclier_en_bois():
    """Rond en planches, bande de cuivre cloutée sur le bord."""
    m = Modele("BouclierEnBois")
    R = 1.0
    largeur, jeu = 0.38, 0.03
    x = -R
    while x < R - 0.01:
        x0, x1 = x + jeu / 2, min(x + largeur, R) - jeu / 2
        pts_bas, pts_haut = [], []
        for k in range(4):
            xi = x0 + (x1 - x0) * k / 3
            h = sqrt(max(R * R - xi * xi, 0.0)) * 0.98
            pts_bas.append((xi, -h))
            pts_haut.append((xi, h))
        contour = pts_bas + list(reversed(pts_haut))
        m.contour_extrude("Bois_clair", contour, 0.1, y=-0.05)
        x += largeur
    # fond sombre derrière les planches (visible dans les jointures)
    fond = [(R * 0.97 * cos(2 * pi * i / 16), R * 0.97 * sin(2 * pi * i / 16)) for i in range(16)]
    m.contour_extrude("Bois_sombre", fond, 0.06, y=0.04)
    m.anneau("Cuivre", R, 0.075, (0, -0.02, 0), axe="Y", seg=16)
    for i in range(8):
        a = 2 * pi * i / 8 + pi / 8
        m.cylindre("Fer", 0.05, 0.04, 0, None, seg=6,
                   debut=(R * cos(a), -0.06, R * sin(a)), fin=(R * cos(a), -0.12, R * sin(a)))
    # poignée à l'arrière
    m.boite("Manche", (0.14, 0.14, 0.6), (0, 0.22, 0), biseau=0.03)
    for z in (-0.25, 0.25):
        m.boite("Bande", (0.16, 0.18, 0.08), (0, 0.13, z))
    return m.terminer(OUT, origine=(0, 0.22, 0))


def manche_en_bois():
    """Bâton droit avec veines du bois, enroulement de cuir et embouts."""
    m = Modele("MancheEnBois")
    m.cylindre("Manche", 0.09, 0.085, 0, None, seg=7, debut=(0, 0, -0.75), fin=(0, 0, 0.75))
    from math import cos, sin
    for a, z0, z1 in ((0.3, -0.6, 0.55), (2.4, -0.3, 0.65), (4.3, -0.65, 0.2)):
        m.boite("Bois_sombre", (0.018, 0.018, z1 - z0), (cos(a) * 0.088, sin(a) * 0.088, (z0 + z1) / 2))
    m.enroulement("Bande", -0.25, 0.25, 0.11, n=4)
    for z in (-0.78, 0.78):
        m.cylindre("Bois_sombre", 0.1, 0.1, 0.07, (0, 0, z), seg=7)
    return m.terminer(OUT)


def lingot():
    """Lingot trapézoïdal biseauté, avec un poinçon en relief sur le dessus."""
    m = Modele("Lingot")
    bas, haut, h = (0.5, 0.24), (0.4, 0.16), 0.26
    pts = [(sx * bas[0], sy * bas[1], 0) for sx in (-1, 1) for sy in (-1, 1)]
    pts += [(sx * haut[0], sy * haut[1], h) for sx in (-1, 1) for sy in (-1, 1)]
    m.convexe_biseaute("Lingot", pts, biseau=0.035)
    # poinçon : un marteau stylisé en relief
    m.boite("Lingot", (0.2, 0.05, 0.02), (0, 0, h + 0.005), biseau=0.008)
    m.boite("Lingot", (0.05, 0.12, 0.02), (0.08, 0, h + 0.005), biseau=0.008)
    return m.terminer(OUT, vue="decor")


MODELES = {"pioche": pioche_en_cuivre, "hache": hache_en_cuivre, "epee": epee_en_cuivre,
           "dague": dague_en_cuivre, "masse": masse_en_pierre, "bouclier": bouclier_en_bois,
           "manche": manche_en_bois, "lingot": lingot}

for nom, f in MODELES.items():
    if SEUL is None or SEUL == nom:
        f()
