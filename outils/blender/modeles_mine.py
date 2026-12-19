"""Outils, armes, filons et intermédiaires de la Mine profonde.
Usage : python3 modeles_mine.py -- <dossier_sortie> [nom_du_modele]
"""
import sys
from math import pi, cos, sin, sqrt
sys.path.insert(0, "/home/claude")
from lowpoly import Modele, manche_detaille
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else "/home/claude/out"
SEUL = args[1] if len(args) > 1 else None


# ------------------------------------------------------------------ outils
def pioche_en_fer():
    """Tête longue et symétrique, pointes fines, renfort à la jonction."""
    m = Modele("PiocheEnFer")
    manche_detaille(m, -1.5, 1.55, (-1.3, -0.6), embout="Fer")
    zt = 1.32
    m.boite("Fer", (0.32, 0.3, 0.52), (0, 0, zt), biseau=0.05)
    # renfort : plaques qui descendent le long du manche
    for y in (-1, 1):
        m.boite("Fer", (0.16, 0.03, 0.5), (0, y * 0.1, zt - 0.38), biseau=0.01)
        m.rivet("Laiton", (0, y * 0.115, zt - 0.5), (0, y, 0), r=0.03)
        m.rivet("Laiton", (0, y * 0.155, zt), (0, y, 0), r=0.04)
    for s in (-1, 1):
        pts = [(s * 0.14, 0, zt + 0.03), (s * 0.5, 0, zt + 0.01), (s * 0.85, 0, zt - 0.07),
               (s * 1.08, 0, zt - 0.17)]
        m.chaine("Fer_lame", pts, [0.17, 0.13, 0.09, 0.055], seg=6)
        m.cylindre("Fer_clair", 0.055, 0.003, 0, None, seg=6,
                   debut=(s * 1.08, 0, zt - 0.17), fin=(s * 1.25, 0, zt - 0.25))
    return m.terminer(OUT, origine=(0, 0, -0.95))


def pioche_en_argent():
    """Tête effilée courbée vers le bas, fines gravures, manche sombre."""
    m = Modele("PiocheEnArgent")
    manche_detaille(m, -1.5, 1.55, (-1.3, -0.6), cle="Bois_sombre", embout="Argent")
    zt = 1.32
    m.boite("Argent", (0.3, 0.28, 0.48), (0, 0, zt), biseau=0.06)
    for z in (zt - 0.19, zt + 0.19):
        m.boite("Argent_sombre", (0.33, 0.31, 0.05), (0, 0, z), biseau=0.015)
    for s in (-1, 1):
        pts = [(s * 0.13, 0, zt + 0.04), (s * 0.45, 0, zt + 0.06), (s * 0.75, 0, zt - 0.02),
               (s * 1.0, 0, zt - 0.2), (s * 1.15, 0, zt - 0.42)]
        m.chaine("Argent", pts, [0.15, 0.12, 0.09, 0.06, 0.035], seg=6)
        m.cylindre("Argent_clair", 0.035, 0.003, 0, None, seg=6,
                   debut=(s * 1.15, 0, zt - 0.42), fin=(s * 1.21, 0, zt - 0.58))
        # gravures : fines lignes sombres sur les deux faces
        for y in (-1, 1):
            m.chaine("Argent_sombre", [(s * 0.2, y * 0.115, zt + 0.04), (s * 0.45, y * 0.095, zt + 0.06),
                                       (s * 0.72, y * 0.07, zt - 0.01)], [0.015, 0.013, 0.01], seg=4)
    m.caillou("Argent_clair", 0.06, (0, -0.15, zt), bruit=0.0, subdiv=0, sol=False)
    m.caillou("Argent_clair", 0.06, (0, 0.15, zt), bruit=0.0, subdiv=0, sol=False)
    return m.terminer(OUT, origine=(0, 0, -0.95))


# ------------------------------------------------------------------ armes
def epee_en_fer():
    """Lame longue et droite, garde en croix avec rivets, pommeau rond."""
    m = Modele("EpeeEnFer")
    m.lame_detaillee("Fer_lame", "Fer_clair",
                     [(0.36, 0.29, 0.07, 0), (1.5, 0.275, 0.065, 0), (2.6, 0.25, 0.06, 0)], 3.3,
                     cle_gouttiere="Fer", gouttiere=(0.45, 2.4))
    gz = 0.27
    m.boite("Fer", (1.15, 0.22, 0.16), (0, 0, gz), biseau=0.035)
    for s in (-1, 1):
        m.boite("Fer", (0.13, 0.28, 0.25), (s * 0.6, 0, gz + 0.03), biseau=0.04)
        for y in (-1, 1):
            m.rivet("Laiton", (s * 0.34, y * 0.11, gz), (0, y, 0), r=0.045)
    m.boite("Fer", (0.36, 0.27, 0.26), (0, 0, gz + 0.03), biseau=0.05)
    m.cylindre("Manche", 0.075, 0.075, 0, None, seg=6, debut=(0, 0, -0.75), fin=(0, 0, 0.2))
    m.enroulement("Bande", -0.7, 0.16, 0.095, n=8)
    m.cylindre("Fer", 0.1, 0.07, 0.1, (0, 0, -0.75), seg=7)
    m.caillou("Fer", 0.16, (0, 0, -0.9), bruit=0.0, subdiv=1, sol=False)
    m.caillou("Laiton", 0.05, (0, -0.15, -0.9), bruit=0.0, subdiv=0, sol=False)
    m.caillou("Laiton", 0.05, (0, 0.15, -0.9), bruit=0.0, subdiv=0, sol=False)
    return m.terminer(OUT, origine=(0, 0, -0.28))


def lance_en_fer():
    """Long manche, pointe en losange, petit fanion rouge sous la pointe."""
    m = Modele("LanceEnFer")
    manche_detaille(m, -2.4, 2.2, (-0.6, 0.3), r=0.075, embout="Fer")
    m.lame_detaillee("Fer_lame", "Fer_clair",
                     [(2.3, 0.1, 0.05, 0), (2.6, 0.22, 0.06, 0), (2.95, 0.12, 0.045, 0)], 3.4)
    m.cylindre("Fer", 0.09, 0.11, 0, None, seg=7, debut=(0, 0, 2.0), fin=(0, 0, 2.32))
    for z in (2.05, 2.25):
        m.cylindre("Laiton", 0.12, 0.12, 0.04, (0, 0, z), seg=7)
    # fanion en tissu, légèrement ondulé
    fanion = [(0.08, 2.15), (0.55, 2.05), (0.42, 1.9), (0.6, 1.72), (0.08, 1.75)]
    m.contour_extrude("Tissu", fanion, 0.02)
    m.boite("Bande", (0.17, 0.17, 0.05), (0, 0, 2.17))
    m.boite("Bande", (0.17, 0.17, 0.05), (0, 0, 1.73))
    return m.terminer(OUT, origine=(0, 0, -0.15))


def hache_de_guerre_en_fer():
    """Double lame en papillon, pointe sur le dessus."""
    m = Modele("HacheDeGuerreEnFer")
    manche_detaille(m, -1.6, 1.65, (-1.4, -0.7), r=0.09, embout="Fer")
    zt = 1.3
    for s in (-1, 1):
        lame = [(s * 0.14, zt - 0.2), (s * 0.45, zt - 0.38), (s * 0.7, zt - 0.7), (s * 0.95, zt - 0.62),
                (s * 1.05, zt - 0.3), (s * 1.08, zt), (s * 1.05, zt + 0.3), (s * 0.95, zt + 0.62),
                (s * 0.7, zt + 0.7), (s * 0.45, zt + 0.38), (s * 0.14, zt + 0.2)]
        if s < 0:
            lame = list(reversed(lame))
        m.contour_biseau("Fer_lame", lame, lambda x, z: 0.18 - 0.12 * min(max((abs(x) - 0.14) / 0.9, 0), 1))
        ext = [p for p in (lame if s > 0 else list(reversed(lame)))[3:9]]
        inte = [(x - (x - s * 0.6) * 0.22, z - (z - zt) * 0.22) for x, z in ext]
        bande = ext + list(reversed(inte))
        if s < 0:
            bande = list(reversed(bande))
        m.contour_extrude("Fer_clair", bande, 0.1)
        m.rivet("Laiton", (s * 0.32, -0.1, zt), (0, -1, 0), r=0.04)
        m.rivet("Laiton", (s * 0.32, 0.1, zt), (0, 1, 0), r=0.04)
    m.boite("Fer", (0.3, 0.27, 0.56), (0, 0, zt), biseau=0.05)
    m.cristal("Fer_lame", (0, 0, zt + 0.25), (0, 0, zt + 0.75), 0.1, seg=6, base=0.15)
    return m.terminer(OUT, origine=(0, 0, -1.0))


def bouclier_en_fer():
    """Bouclier en écusson, bosse centrale en relief, dos en bois."""
    m = Modele("BouclierEnFer")
    # contour en écusson (haut droit, bas en pointe arrondie)
    ecu = [(-0.85, 1.0), (0.85, 1.0), (0.88, 0.35)]
    for i in range(1, 8):
        a = i / 8
        ecu.append((0.88 * (1 - a) ** 0.8 * cos(a * pi / 2.6), 0.35 - 1.6 * sin(a * pi / 2)))
    ecu.append((0, -1.25))
    ecu += [(-x, z) for x, z in reversed(ecu[2:-1])]
    # plaque bombée : plus épaisse au centre
    m.contour_biseau("Fer_lame", ecu, lambda x, z: 0.14 - 0.06 * min(sqrt(x * x + z * z), 1.0), y=0.0)
    # bordure épaisse
    centre = (0, -0.05)
    inte = [(x + (centre[0] - x) * 0.1, z + (centre[1] - z) * 0.1) for x, z in ecu]
    for i in range(len(ecu)):
        j = (i + 1) % len(ecu)
        m.contour_extrude("Fer", [ecu[i], ecu[j], inte[j], inte[i]], 0.17)
    # bosse centrale et rivets
    m.caillou("Fer_clair", 0.24, (0, -0.06, 0.02), echelle=(1, 0.6, 1), bruit=0.0, subdiv=1, sol=False)
    m.anneau("Fer", 0.25, 0.04, (0, -0.06, 0.02), axe="Y", seg=12)
    for x, z in ((-0.62, 0.78), (0.62, 0.78), (-0.66, 0.1), (0.66, 0.1), (-0.4, -0.65), (0.4, -0.65), (0, 0.85)):
        m.rivet("Laiton", (x, -0.085, z), (0, -1, 0), r=0.045)
    # dos en bois et poignée
    dos = [(x * 0.9, z * 0.9 - 0.02) for x, z in ecu]
    m.contour_extrude("Bois_sombre", dos, 0.05, y=0.09)
    m.boite("Manche", (0.14, 0.14, 0.6), (0, 0.27, 0), biseau=0.03)
    for z in (-0.25, 0.25):
        m.boite("Bande", (0.16, 0.18, 0.08), (0, 0.18, z))
    return m.terminer(OUT, origine=(0, 0.27, 0))


def epee_en_argent():
    """Lame fine et élégante, évasée au bout, garde courbée vers le haut, gravures."""
    m = Modele("EpeeEnArgent")
    m.lame_detaillee("Argent", "Argent_clair",
                     [(0.36, 0.2, 0.055, 0), (1.4, 0.19, 0.05, 0), (2.4, 0.225, 0.05, 0),
                      (2.9, 0.2, 0.045, 0)], 3.45, cle_gouttiere="Argent_sombre", gouttiere=(0.45, 2.2))
    # gravures : petits losanges sur la lame
    for y in (-1, 1):
        for z in (0.62, 0.9, 1.18):
            m.cristal("Argent_sombre", (0, y * 0.06, z - 0.07), (0, y * 0.06, z + 0.07), 0.035,
                      seg=4, base=0.5, aplati=0.3)
    # garde courbée vers le haut
    gz = 0.27
    for s in (-1, 1):
        pts = [(0, 0, gz), (s * 0.25, 0, gz), (s * 0.45, 0, gz + 0.06), (s * 0.58, 0, gz + 0.2),
               (s * 0.62, 0, gz + 0.36)]
        m.chaine("Argent", pts, [0.08, 0.075, 0.065, 0.055, 0.04], seg=6)
        m.caillou("Argent_clair", 0.06, (s * 0.62, 0, gz + 0.4), bruit=0.0, subdiv=1, sol=False)
    m.caillou("Argent_sombre", 0.13, (0, 0, gz + 0.02), echelle=(1.1, 0.9, 1), bruit=0.0, subdiv=1, sol=False)
    m.cylindre("Bois_sombre", 0.07, 0.07, 0, None, seg=6, debut=(0, 0, -0.75), fin=(0, 0, 0.2))
    m.enroulement("Bande", -0.7, 0.14, 0.088, n=8)
    m.cristal("Argent", (0, 0, -0.75), (0, 0, -1.08), 0.11, seg=6, base=0.3)
    return m.terminer(OUT, origine=(0, 0, -0.28))


# ------------------------------------------------------------------ filons
def roche_de_base(m, centre, echelle=(1.25, 1.05, 0.85)):
    m.caillou("Pierre_sombre", 1.0, centre, echelle=echelle, bruit=0.13)
    m.caillou("Pierre_sombre", 0.35, (1.3, 0.5, 0.15), echelle=(1.1, 1, 0.7), bruit=0.15)


def filon_de_fer():
    """Rocher sombre avec des cristaux gris bleuté."""
    m = Modele("FilonDeFer")
    c = Vector((0, 0, 0.62))
    roche_de_base(m, c)
    for d, t in (((0.55, -0.6, 0.6), 1.0), ((0.35, -0.75, 0.45), 0.7), ((-0.5, -0.65, 0.5), 0.9),
                 ((-0.1, -0.2, 1.0), 1.1), ((0.75, 0.25, 0.55), 0.8), ((-0.85, 0.3, 0.35), 0.75),
                 ((0.15, -0.9, 0.2), 0.6)):
        v = Vector(d).normalized()
        base = c + Vector((v.x * 1.05, v.y * 0.9, v.z * 0.72))
        m.prisme_cristal("Fer_lame", base - v * 0.15, base + v * 0.7 * t, 0.13 * t, seg=6, pointe=0.35)
    return m.terminer(OUT, vue="decor")


def filon_d_argent():
    """Roche fendue en deux par une grosse veine d'argent brillante."""
    m = Modele("FilonDArgent")
    import random
    random.seed("argent")
    # la veine : une plaque d'argent dentelée, qui dépasse des deux moitiés
    veine = []
    for i in range(18):
        a = pi * i / 17
        r = 1.0 + random.uniform(-0.08, 0.1)
        veine.append((1.22 * r * cos(a), max(0.0, 0.05 + 1.28 * r * sin(a))))
    m.contour_biseau("Argent_clair", veine, lambda x, z: 0.55 - 0.2 * min(abs(x), 1.0))
    # les deux moitiés de roche, écartées par la veine
    m.caillou("Pierre_sombre", 0.9, (0.1, -0.68, 0.45), echelle=(1.15, 0.6, 0.8), bruit=0.12)
    m.caillou("Pierre_sombre", 0.95, (-0.05, 0.68, 0.55), echelle=(1.2, 0.62, 0.92), bruit=0.12)
    # billes d'argent le long de la fente
    for x, y, z in ((-0.55, -0.3, 0.95), (0.15, -0.32, 1.05), (0.7, -0.3, 0.8), (-0.95, -0.25, 0.45),
                    (0.4, 0.3, 1.15), (-0.3, 0.3, 1.2)):
        m.caillou("Argent", 0.13, (x, y, z), bruit=0.05, subdiv=1, sol=False)
    m.caillou("Pierre_sombre", 0.3, (1.45, -0.4, 0.12), echelle=(1.1, 1, 0.7), bruit=0.15)
    return m.terminer(OUT, vue="decor")


def cristaux_de_quartz():
    """Grappe de cristaux roses qui sortent du sol."""
    m = Modele("CristauxDeQuartz")
    m.caillou("Pierre_sombre", 0.8, (0, 0, 0.15), echelle=(1.3, 1.1, 0.45), bruit=0.15)
    for (x, y), (dx, dy), h, r in (((0, 0), (0.05, 0.0), 2.2, 0.28), ((0.45, -0.2), (0.5, -0.2), 1.5, 0.2),
                                   ((-0.4, -0.25), (-0.45, -0.25), 1.6, 0.21),
                                   ((0.25, 0.4), (0.25, 0.45), 1.2, 0.17), ((-0.3, 0.35), (-0.4, 0.4), 1.0, 0.15),
                                   ((0.7, 0.25), (0.55, 0.15), 0.8, 0.13), ((-0.75, 0.05), (-0.5, 0.0), 0.75, 0.12)):
        base = Vector((x, y, 0.1))
        haut = base + Vector((dx * 0.6, dy * 0.6, h))
        m.prisme_cristal("Quartz", base, haut, r, seg=6, pointe=0.3)
    return m.terminer(OUT, vue="decor")


def quartz_taille():
    """Prisme de quartz poli à deux pointes, posé sur un support en pierre taillée."""
    m = Modele("QuartzTaille")
    # prisme hexagonal couché, pointes de longueurs différentes
    base, sommet = Vector((-0.42, 0, 0.42)), Vector((0.42, 0, 0.42))
    r = 0.17
    m.cylindre("Quartz", r, r, 0, None, seg=6, debut=base, fin=sommet)
    m.cylindre("Quartz", r, 0.0001, 0, None, seg=6, debut=sommet, fin=sommet + Vector((0.36, 0, 0)))
    m.cylindre("Quartz", r, 0.0001, 0, None, seg=6, debut=base, fin=base - Vector((0.24, 0, 0)))
    # support en pierre taillée, avec un creux en V
    m.boite("Pierre", (0.72, 0.42, 0.18), (0, 0, 0.09), biseau=0.03)
    for y in (-1, 1):
        m.boite("Pierre", (0.6, 0.12, 0.24), (0, y * 0.16, 0.26), biseau=0.025, rot_x=y * 25)
    return m.terminer(OUT, vue="decor")


MODELES = {"pioche_fer": pioche_en_fer, "pioche_argent": pioche_en_argent, "epee_fer": epee_en_fer,
           "lance": lance_en_fer, "hache_guerre": hache_de_guerre_en_fer, "bouclier_fer": bouclier_en_fer,
           "epee_argent": epee_en_argent, "filon_fer": filon_de_fer, "filon_argent": filon_d_argent,
           "quartz": cristaux_de_quartz, "quartz_taille": quartz_taille}

for nom, f in MODELES.items():
    if SEUL is None or SEUL == nom:
        f()
