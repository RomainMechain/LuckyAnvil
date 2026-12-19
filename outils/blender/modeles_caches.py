"""Objets des recettes cachées, intermédiaires spéciaux et Épée de quartz v2.
Les objets cachés ont plus de détail et des éléments lumineux propres à chacun.
Usage : python3 modeles_caches.py -- <dossier_sortie> [nom_du_modele]
"""
import sys
import random
from math import pi, cos, sin
sys.path.insert(0, "/home/claude")
from lowpoly import Modele, manche_detaille
from mathutils import Vector
import bmesh

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else "/home/claude/out"
SEUL = args[1] if len(args) > 1 else None


def eclat(m, cle, centre, taille, allonge=(1, 1, 1), n=9, graine=None):
    """Fragment irrégulier (enveloppe convexe de points aléatoires)."""
    rnd = random.Random(graine or str(centre))
    c = Vector(centre)
    pts = [c + Vector((rnd.uniform(-1, 1) * taille * allonge[0], rnd.uniform(-1, 1) * taille * allonge[1],
                       rnd.uniform(-1, 1) * taille * allonge[2])) for _ in range(n)]
    return m.convexe(cle, pts)


# ================================================================== outils
def marteau_du_forgeron():
    """Tête massive, braises incrustées qui rougeoient sur les faces de frappe."""
    m = Modele("MarteauDuForgeron")
    manche_detaille(m, -1.4, 1.15, (-1.25, -0.45), r=0.1, cle="Bois_sombre", embout="Fer_sombre")
    zt = 1.38
    # plaques de renfort le long du manche
    for y in (-1, 1):
        m.boite("Fer_sombre", (0.17, 0.03, 0.62), (0, y * 0.115, zt - 0.6), biseau=0.01)
        for z in (zt - 0.78, zt - 0.5):
            m.rivet("Laiton", (0, y * 0.13, z), (0, y, 0), r=0.03)
    # tête un peu trop grosse, cerclée de deux bandes
    m.boite("Fer_sombre", (1.2, 0.62, 0.62), (0, 0, zt), biseau=0.08)
    for x in (-0.33, 0.33):
        m.boite("Fer", (0.1, 0.68, 0.68), (x, 0, zt), biseau=0.02)
    for s in (-1, 1):
        # faces de frappe chauffées au rouge, fissurées de braises
        m.boite("Metal_chaud", (0.1, 0.56, 0.56), (s * 0.63, 0, zt), biseau=0.04)
        fx = s * 0.685
        m.boite("Braises", (0.02, 0.15, 0.15), (fx, 0, zt), rot_x=45)
        for dy, dz, ang, l in ((0.12, 0.1, 35, 0.24), (-0.13, 0.08, -40, 0.22), (0.05, -0.15, 70, 0.2),
                               (-0.08, -0.13, -65, 0.18), (0.18, -0.02, 10, 0.12)):
            m.boite("Braises", (0.02, 0.025, l), (fx, dy, zt + dz), rot_x=ang)
    # évents de braises sur le dessus
    for x in (-0.16, 0, 0.16):
        m.boite("Braises", (0.05, 0.36, 0.02), (x, 0, zt + 0.31))
    # emblème d'enclume en laiton sur les deux côtés
    for y in (-1, 1):
        yy = y * 0.32
        m.boite("Laiton", (0.38, 0.03, 0.07), (0, yy, zt + 0.1), biseau=0.01)
        m.boite("Laiton", (0.14, 0.03, 0.11), (0, yy, zt), biseau=0.01)
        m.boite("Laiton", (0.28, 0.03, 0.06), (0, yy, zt - 0.1), biseau=0.01)
        m.cylindre("Laiton", 0.035, 0.005, 0, None, seg=5, debut=(0.18, yy, zt + 0.1), fin=(0.3, yy, zt + 0.1))
    return m.terminer(OUT, origine=(0, 0, -0.85))


def pioche_du_prospecteur():
    """Pioche en cuivre avec une lentille de quartz montée sur le dessus."""
    m = Modele("PiocheDuProspecteur")
    manche_detaille(m, -1.45, 1.5, (-1.3, -0.6), embout="Cuivre_sombre")
    zt = 1.3
    m.boite("Cuivre", (0.34, 0.32, 0.5), (0, 0, zt), biseau=0.05)
    for z in (zt - 0.2, zt + 0.2):
        m.boite("Cuivre_sombre", (0.38, 0.36, 0.07), (0, 0, z), biseau=0.02)
    for s in (-1, 1):
        pts = [(s * 0.15, 0, zt + 0.02), (s * 0.45, 0, zt), (s * 0.72, 0, zt - 0.1), (s * 0.92, 0, zt - 0.28)]
        m.chaine("Cuivre", pts, [0.19, 0.16, 0.12, 0.08], seg=6)
        m.cylindre("Cuivre_clair", 0.08, 0.004, 0, None, seg=6,
                   debut=(s * 0.92, 0, zt - 0.28), fin=(s * 1.02, 0, zt - 0.42))
        # petits quartz sertis à la racine des pointes
        for y in (-1, 1):
            m.cristal("Quartz", (s * 0.3, y * 0.16, zt + 0.02), (s * 0.3, y * 0.24, zt + 0.02), 0.06, seg=6, base=0.5)
    # lentille de quartz dans un cerclage en laiton, sur deux bras
    lz = zt + 0.62
    for s in (-1, 1):
        m.cylindre("Laiton", 0.035, 0.03, 0, None, seg=6, debut=(s * 0.11, 0, zt + 0.24), fin=(s * 0.17, 0, lz - 0.25))
    m.anneau("Laiton", 0.27, 0.045, (0, 0, lz), axe="Y", seg=16)
    m.cylindre("Quartz", 0.25, 0.25, 0, None, seg=16, debut=(0, -0.035, lz), fin=(0, 0.035, lz))
    for y in (-1, 1):
        m.caillou("Coeur", 0.2, (0, y * 0.035, lz), echelle=(1, 0.18, 1), bruit=0.0, subdiv=1, sol=False)
    for a in (0, 120, 240):
        r = 0.27
        m.rivet("Cuivre_sombre", (r * cos(radians_(a)), -0.05, lz + r * sin(radians_(a))), (0, -1, 0), r=0.03)
    return m.terminer(OUT, origine=(0, 0, -0.95))


def radians_(a):
    return a * pi / 180


def pioche_ancienne():
    """Tête asymétrique en forme de croc, runes turquoise le long du manche."""
    m = Modele("PiocheAncienne")
    m.cylindre("Pierre_noire", 0.09, 0.085, 0, None, seg=6, debut=(0, 0, -1.5), fin=(0, 0, 1.45))
    m.enroulement("Bande", -1.35, -0.7, 0.11, n=5)
    for z in (-0.6, 0.15, 0.85):
        m.cylindre("Bronze", 0.115, 0.115, 0.06, (0, 0, z), seg=6)
    m.cylindre("Bronze", 0.12, 0.09, 0, None, seg=6, debut=(0, 0, -1.6), fin=(0, 0, -1.45))
    # runes lumineuses gravées sur l'avant et l'arrière du manche
    for y in (-0.088, 0.088):
        for i, z in enumerate((-0.45, -0.25, -0.05, 0.32, 0.52, 0.7, 1.05, 1.22)):
            if i % 2 == 0:
                m.boite("Turquoise", (0.025, 0.012, 0.13), (0, y, z))
                m.boite("Turquoise", (0.09, 0.012, 0.022), (0, y, z + 0.04))
            else:
                m.boite("Turquoise", (0.07, 0.012, 0.022), (0.01, y, z), rot_x=0)
                m.boite("Turquoise", (0.022, 0.012, 0.09), (-0.02, y, z - 0.03))
    zt = 1.38
    eclat(m, "Pierre_noire", (0, 0, zt), 0.3, allonge=(1.1, 0.85, 1.3), n=14, graine="coeur")
    # le croc : long, courbé vers le bas, avec des épines sur le dos
    croc = [(0.12, 0, zt), (0.5, 0, zt + 0.1), (0.9, 0, zt), (1.2, 0, zt - 0.3), (1.34, 0, zt - 0.72)]
    m.chaine("Pierre_noire", croc, [0.27, 0.23, 0.17, 0.1, 0.025], seg=6)
    for (x, z), h in (((0.42, zt + 0.3), 0.3), ((0.75, zt + 0.22), 0.24), ((1.04, zt - 0.02), 0.17)):
        m.cristal("Pierre_noire", (x, 0, z - 0.08), (x + 0.1, 0, z + h), 0.07, seg=4, base=0.2)
    for y in (-0.2, 0.2):
        m.chaine("Turquoise", [(0.2, y, zt + 0.02), (0.5, y * 0.95, zt + 0.1), (0.88, y * 0.75, zt + 0.0),
                               (1.12, y * 0.5, zt - 0.25)], [0.035, 0.032, 0.026, 0.016], seg=4)
    # l'autre côté : une griffe courte qui remonte
    m.chaine("Pierre_noire", [(-0.12, 0, zt), (-0.45, 0, zt + 0.08), (-0.6, 0, zt + 0.32), (-0.6, 0, zt + 0.5)],
             [0.25, 0.18, 0.1, 0.025], seg=6)
    # Éclat ancien serti sur le dessus, et deux éclats qui flottent
    m.cristal("Turquoise", (0, 0, zt + 0.15), (0, 0, zt + 0.8), 0.14, seg=6, base=0.3)
    for p, h in (((0.3, -0.05, zt + 0.55), 0.18), ((-0.28, 0.05, zt + 0.7), 0.14)):
        b = Vector(p)
        m.cristal("Pierre_noire", b, b + Vector((0.03, 0, h)), 0.05, seg=4, base=0.4)
        m.caillou("Turquoise", 0.025, b + Vector((0.015, 0, h * 0.4)), bruit=0.0, subdiv=0, sol=False)
    return m.terminer(OUT, origine=(0, 0, -1.0))


# ================================================================== armes
def lame_d_acier():
    """Sabre légèrement courbe : coeur de fer, tranchants de cuivre, motif ondulé."""
    m = Modele("LameDAcier")
    sections = [(0.38, 0.2, 0.06, 0.0), (1.2, 0.21, 0.056, 0.05), (2.0, 0.2, 0.052, 0.16),
                (2.7, 0.17, 0.046, 0.33)]
    m.lame_detaillee("Fer_lame", "Cuivre_clair", sections, 3.15, dx_pointe=0.52)
    # motif ondulé : une ligne de cuivre qui serpente au centre des deux faces
    for sy in (-1, 1):
        pts = []
        n = 16
        for i in range(n + 1):
            f = i / n
            z = 0.5 + 2.1 * f
            for s0, s1 in zip(sections, sections[1:]):
                if s0[0] <= z <= s1[0]:
                    k = (z - s0[0]) / (s1[0] - s0[0])
                    dx = s0[3] + (s1[3] - s0[3]) * k
                    t = s0[2] + (s1[2] - s0[2]) * k
                    w = s0[1] + (s1[1] - s0[1]) * k
            pts.append((dx + 0.16 * w * sin(f * pi * 7), sy * (t + 0.004), z))
        m.chaine("Cuivre_clair", pts, [0.014] * len(pts), seg=4)
    # garde ovale façon tsuba, cerclée de cuivre
    m.cylindre("Fer_sombre", 0.3, 0.3, 0.07, (0, 0, 0.3), seg=12)
    m.anneau("Cuivre", 0.3, 0.035, (0, 0, 0.3), axe="Z", seg=16)
    for a in (45, 135, 225, 315):
        m.rivet("Cuivre_clair", (0.2 * cos(radians_(a)), 0.2 * sin(radians_(a)), 0.34), (0, 0, 1), r=0.03)
    m.boite("Cuivre", (0.3, 0.14, 0.1), (0, 0, 0.39), biseau=0.02)
    # longue poignée enroulée et calotte
    m.cylindre("Manche", 0.075, 0.075, 0, None, seg=6, debut=(0, 0, -1.05), fin=(0, 0, 0.27))
    m.enroulement("Bande", -1.0, 0.24, 0.095, n=11)
    m.cylindre("Fer_sombre", 0.1, 0.08, 0, None, seg=8, debut=(0, 0, -1.15), fin=(0, 0, -1.02))
    m.cylindre("Cuivre", 0.06, 0.06, 0.03, (0, 0, -1.17), seg=8)
    return m.terminer(OUT, origine=(0, 0, -0.4))


def dague_de_debris():
    """Lame faite de morceaux de métal assemblés, tenus par du fil de fer."""
    m = Modele("DagueDeDebris")
    couleurs = ["Cuivre", "Fer_lame", "Pierre", "Laiton", "Fer_lame", "Cuivre", "Fer_lame"]
    rnd = random.Random("debris")
    z = 0.22
    for i, cle in enumerate(couleurs):
        h = 0.26
        w = 0.21 * (1 - i / 9)
        c = Vector((rnd.uniform(-0.03, 0.03), 0, z + h / 2))
        pts = [c + Vector((rnd.uniform(-w, w), rnd.uniform(-0.05, 0.05), rnd.uniform(-h * 0.65, h * 0.65)))
               for _ in range(10)]
        pts += [c + Vector((sx * w, 0, sz * h * 0.4)) for sx in (-1, 1) for sz in (-1, 1)]
        m.convexe(cle, pts)
        z += h * 0.78
    m.cristal("Fer_lame", (0, 0, z - 0.1), (0.02, 0, z + 0.32), 0.07, seg=4, base=0.2, aplati=0.5)
    # fil de fer enroulé et ligatures croisées
    for zz, r in ((0.45, 0.22), (0.82, 0.2), (1.18, 0.16), (1.5, 0.11)):
        m.anneau("Fer", r, 0.014, (0, 0, zz), axe="Z", seg=10, seg_section=3)
    for sy in (-1, 1):
        m.chaine("Fer", [(-0.17, sy * 0.06, 0.48), (0.15, sy * 0.06, 0.8), (-0.13, sy * 0.06, 1.15)],
                 [0.012] * 3, seg=3)
    # garde : plaque tordue et deux écrous
    m.boite("Fer_sombre", (0.55, 0.12, 0.08), (0, 0, 0.17), biseau=0.015, rot_z=8)
    for s in (-1, 1):
        m.cylindre("Laiton", 0.07, 0.07, 0, None, seg=6, debut=(s * 0.3, -0.06, 0.17), fin=(s * 0.3, 0.06, 0.17))
    # poignée en corde et pommeau en écrou
    m.cylindre("Manche", 0.06, 0.06, 0, None, seg=6, debut=(0, 0, -0.55), fin=(0, 0, 0.13))
    m.enroulement("Corde", -0.5, 0.1, 0.077, n=6, inclinaison=0.05)
    m.cylindre("Fer", 0.1, 0.1, 0.09, (0, 0, -0.6), seg=6)
    m.cylindre("Fer_sombre", 0.05, 0.05, 0.1, (0, 0, -0.6), seg=6)
    return m.terminer(OUT, origine=(0, 0, -0.2))


def epee_bimetal():
    """Lame coupée en deux dans la longueur : moitié fer, moitié argent, ligne de lumière au centre."""
    m = Modele("EpeeBimetal")
    sections = [(0.36, 0.27, 0.07), (1.6, 0.26, 0.065), (2.7, 0.22, 0.055)]
    z_pointe = 3.35
    for s, cle in ((1, "Argent"), (-1, "Fer_noirci")):
        bm = bmesh.new()
        anneaux = []
        for z, w, t in sections:
            prof = [(0, t), (0.3 * w, 0.9 * t), (0.75 * w, 0.45 * t), (w, 0),
                    (0.75 * w, -0.45 * t), (0.3 * w, -0.9 * t), (0, -t)]
            anneaux.append([bm.verts.new((s * x, y, z)) for x, y in prof])
        pointe = bm.verts.new((0, 0, z_pointe))
        for a, b in zip(anneaux, anneaux[1:]):
            for i in range(6):
                bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
            bm.faces.new((a[6], a[0], b[0], b[6]))
        for i in range(6):
            bm.faces.new((anneaux[-1][i], anneaux[-1][i + 1], pointe))
        bm.faces.new((anneaux[-1][6], anneaux[-1][0], pointe))
        bm.faces.new(list(reversed(anneaux[0])))
        m.ajouter(bm, cle)
    # la ligne de lumière, sur les deux faces et le long du tranchant de la pointe
    for sy in (-1, 1):
        pts = [(0, sy * (t + 0.008), z) for z, w, t in sections] + [(0, sy * 0.012, z_pointe - 0.05)]
        m.chaine("Lueur", pts, [0.042, 0.04, 0.034, 0.016], seg=4)
    # garde asymétrique : quillon droit en fer, quillon courbe en argent
    gz = 0.27
    m.boite("Fer_noirci", (0.5, 0.2, 0.16), (-0.3, 0, gz), biseau=0.03)
    m.boite("Fer_noirci", (0.14, 0.26, 0.26), (-0.6, 0, gz), biseau=0.04)
    m.chaine("Argent", [(0.05, 0, gz), (0.3, 0, gz), (0.5, 0, gz + 0.08), (0.6, 0, gz + 0.25), (0.6, 0, gz + 0.4)],
             [0.09, 0.08, 0.065, 0.05, 0.03], seg=6)
    m.caillou("Argent_clair", 0.06, (0.6, 0, gz + 0.43), bruit=0.0, subdiv=1, sol=False)
    m.boite("Fer_sombre", (0.32, 0.26, 0.24), (0, 0, gz + 0.02), biseau=0.05)
    for y in (-1, 1):
        m.caillou("Lueur", 0.07, (0, y * 0.13, gz + 0.02), echelle=(1, 0.5, 1), bruit=0.0, subdiv=1, sol=False)
    m.cylindre("Manche", 0.075, 0.075, 0, None, seg=6, debut=(0, 0, -0.75), fin=(0, 0, 0.18))
    m.enroulement("Bande", -0.7, 0.15, 0.095, n=8)
    m.caillou("Fer_noirci", 0.12, (-0.05, 0, -0.85), echelle=(0.8, 1, 1), bruit=0.0, subdiv=1, sol=False)
    m.caillou("Argent", 0.12, (0.05, 0, -0.85), echelle=(0.8, 1, 1), bruit=0.0, subdiv=1, sol=False)
    return m.terminer(OUT, origine=(0, 0, -0.28))


def lame_ancienne():
    """Relique ébréchée et asymétrique : pierre noire, runes turquoise, Éclat ancien dans la garde."""
    m = Modele("LameAncienne")
    contour = [(0.2, 0.35), (0.27, 0.8), (0.2, 1.0), (0.29, 1.22), (0.31, 1.7), (0.2, 1.84), (0.25, 2.1),
               (0.19, 2.5), (0.11, 2.82), (0.03, 3.12), (-0.1, 2.86), (-0.22, 2.4), (-0.3, 1.92),
               (-0.33, 1.42), (-0.25, 1.16), (-0.31, 0.9), (-0.24, 0.35)]
    m.contour_biseau("Pierre_noire", contour, lambda x, z: 0.13 - 0.07 * min(abs(x) / 0.31, 1))
    # runes lumineuses au centre des deux faces
    for y in (-0.068, 0.068):
        for i, z in enumerate((0.6, 0.85, 1.1, 1.35, 1.62, 1.88, 2.15, 2.42)):
            x = 0.02 * ((i % 3) - 1)
            if i % 2 == 0:
                m.boite("Turquoise", (0.028, 0.012, 0.16), (x, y, z))
                m.boite("Turquoise", (0.1, 0.012, 0.025), (x + 0.02, y, z + 0.05))
            else:
                m.boite("Turquoise", (0.09, 0.012, 0.025), (x, y, z - 0.04))
                m.boite("Turquoise", (0.025, 0.012, 0.1), (x - 0.03, y, z + 0.01))
    # éclats détachés qui flottent près des brèches
    for p, h in (((0.46, 0, 1.08), 0.16), ((0.42, 0, 1.9), 0.13), ((-0.47, 0, 1.25), 0.15)):
        b = Vector(p)
        m.cristal("Pierre_noire", b, b + Vector((0.02, 0, h)), 0.06, seg=4, base=0.4, aplati=0.5)
    # garde en bronze terni, asymétrique, avec l'Éclat ancien serti au centre
    gz = 0.28
    m.chaine("Bronze", [(0, 0, gz), (-0.35, 0, gz), (-0.55, 0, gz - 0.12), (-0.62, 0, gz - 0.3)],
             [0.1, 0.09, 0.07, 0.03], seg=6)
    m.chaine("Bronze", [(0, 0, gz), (0.3, 0, gz + 0.02), (0.42, 0, gz + 0.1)], [0.1, 0.085, 0.06], seg=6)
    eclat(m, "Bronze", (0.46, 0, gz + 0.12), 0.06, n=7, graine="brisure")
    m.anneau("Bronze", 0.16, 0.04, (0, 0, gz), axe="Y", seg=12)
    m.cristal("Turquoise", (0, -0.17, gz), (0, 0.17, gz), 0.12, seg=6, base=0.5)
    m.cylindre("Bronze", 0.075, 0.075, 0, None, seg=6, debut=(0, 0, -0.72), fin=(0, 0, 0.16))
    m.enroulement("Bande", -0.66, 0.1, 0.095, n=7)
    m.cylindre("Bronze", 0.07, 0.13, 0.1, (0, 0, -0.75), seg=6)
    m.cristal("Turquoise", (0, 0, -0.78), (0, 0, -1.05), 0.08, seg=6, base=0.3)
    return m.terminer(OUT, origine=(0, 0, -0.28))


def talisman_de_chance():
    """Médaillon en argent, gravé de rayons, quartz rose au centre, avec sa chaîne."""
    m = Modele("TalismanDeChance")
    m.cylindre("Argent", 0.5, 0.5, 0, None, seg=16, debut=(0, -0.04, 0), fin=(0, 0.04, 0))
    m.anneau("Argent_sombre", 0.5, 0.05, (0, 0, 0), axe="Y", seg=16)
    for i in range(8):
        a = 2 * pi * i / 8
        for y in (-0.045, 0.045):
            m.cristal("Argent_sombre", (0.2 * cos(a), y, 0.2 * sin(a)), (0.42 * cos(a), y, 0.42 * sin(a)),
                      0.035, seg=4, base=0.3, aplati=0.3)
        b = 2 * pi * (i + 0.5) / 8
        m.caillou("Laiton", 0.025, (0.36 * cos(b), -0.05, 0.36 * sin(b)), bruit=0.0, subdiv=0, sol=False)
    # quartz taillé au centre, dans un sertissage
    m.anneau("Argent", 0.17, 0.035, (0, -0.06, 0), axe="Y", seg=12)
    pts = [(0, 0.02, 0)] + [(0.15 * cos(2 * pi * i / 8), -0.05, 0.15 * sin(2 * pi * i / 8)) for i in range(8)]
    pts += [(0.1 * cos(2 * pi * i / 8 + pi / 8), -0.13, 0.1 * sin(2 * pi * i / 8 + pi / 8)) for i in range(8)]
    m.convexe("Quartz", pts)
    m.caillou("Coeur", 0.05, (0, -0.07, 0), bruit=0.0, subdiv=0, sol=False)
    # bélière et chaîne
    m.anneau("Argent", 0.08, 0.025, (0, 0, 0.6), axe="X", seg=10)
    for i, z in enumerate((0.74, 0.86, 0.98, 1.1)):
        m.anneau("Argent_sombre", 0.06, 0.014, (0, 0, z), axe="Y" if i % 2 == 0 else "X", seg=8, seg_section=3)
    return m.terminer(OUT, vue="decor")


def epee_de_quartz():
    """Lame de cristal translucide à facettes, coeur lumineux, monture en argent."""
    m = Modele("EpeeDeQuartz")
    m.lame("Quartz", [(0.3, 0.2, 0.1, 0.0), (0.85, 0.33, 0.12, 0.02), (1.85, 0.3, 0.11, -0.02),
                      (2.75, 0.24, 0.09, 0.01)], 3.5, dx_pointe=0.03)
    m.cristal("Coeur", (0, 0, 0.45), (0.02, 0, 3.0), 0.05, seg=4, base=0.15)
    for s in (-1, 1):
        m.cristal("Quartz", (s * 0.16, 0, 0.28), (s * 0.5, 0, 0.85), 0.07, seg=6)
        m.cristal("Quartz", (s * 0.12, 0, 0.3), (s * 0.3, 0, 0.75), 0.05, seg=6)
    # garde en croissant d'argent qui remonte vers la lame
    gz = 0.16
    for s in (-1, 1):
        m.chaine("Argent", [(0, 0, gz), (s * 0.3, 0, gz + 0.02), (s * 0.52, 0, gz + 0.14),
                            (s * 0.64, 0, gz + 0.36), (s * 0.66, 0, gz + 0.56)],
                 [0.1, 0.09, 0.075, 0.055, 0.035], seg=6)
        m.caillou("Argent_clair", 0.075, (s * 0.66, 0, gz + 0.6), bruit=0.0, subdiv=1, sol=False)
        for y in (-1, 1):
            m.cylindre("Argent", 0.04, 0.012, 0, None, seg=4,
                       debut=(s * 0.15, y * 0.09, gz + 0.1), fin=(s * 0.27, y * 0.1, gz + 0.6))
    m.cylindre("Argent_sombre", 0.2, 0.26, 0.16, (0, 0, gz + 0.06), seg=6)
    m.cylindre("Manche", 0.075, 0.075, 0, None, seg=6, debut=(0, 0, -0.72), fin=(0, 0, 0.1))
    m.enroulement("Bande", -0.66, 0.06, 0.095, n=7)
    for z in (-0.7, 0.08):
        m.cylindre("Argent", 0.1, 0.1, 0.05, (0, 0, z), seg=7)
    m.cylindre("Argent", 0.06, 0.14, 0.1, (0, 0, -0.78), seg=6)
    m.cristal("Quartz", (0, 0, -0.82), (0, 0, -1.18), 0.11, seg=6, base=0.35)
    return m.terminer(OUT, origine=(0, 0, -0.3))


# ================================================================== intermédiaires
def acier_leger():
    """Lingot de fer parcouru de veines de cuivre ondulées."""
    m = Modele("AcierLeger")
    bas, haut, h = (0.5, 0.24), (0.4, 0.16), 0.26
    pts = [(sx * bas[0], sy * bas[1], 0) for sx in (-1, 1) for sy in (-1, 1)]
    pts += [(sx * haut[0], sy * haut[1], h) for sx in (-1, 1) for sy in (-1, 1)]
    m.convexe_biseaute("Fer_lame", pts, biseau=0.035)
    for y0, ph in ((-0.08, 0.0), (0.0, 1.5), (0.08, 3.0)):
        ligne = [(-0.36 + 0.72 * i / 10, y0 + 0.025 * sin(i * 1.4 + ph), h + 0.004) for i in range(11)]
        m.chaine("Cuivre_clair", ligne, [0.013] * 11, seg=4)
    for sy in (-1, 1):
        ligne = []
        for i in range(11):
            x = -0.42 + 0.84 * i / 10
            z = 0.13 + 0.04 * sin(i * 1.3)
            y = sy * (0.24 - 0.08 * z / h + 0.006)
            ligne.append((x, y, z))
        m.chaine("Cuivre_clair", ligne, [0.014] * 11, seg=4)
    return m.terminer(OUT, vue="decor")


def eclat_ancien():
    """Fragment de pierre noire traversé d'une veine turquoise lumineuse."""
    m = Modele("EclatAncien")
    eclat(m, "Pierre_noire", (0, 0, 0.32), 0.24, allonge=(0.9, 0.6, 1.4), n=16, graine="eclat")
    eclat(m, "Pierre_noire", (0.12, 0.02, 0.72), 0.14, allonge=(0.8, 0.6, 1.2), n=10, graine="pointe")
    m.prisme_cristal("Turquoise", (-0.03, 0, -0.02), (0.1, 0, 1.0), 0.075, seg=6, pointe=0.2)
    for p, d in (((0.12, -0.08, 0.3), (0.34, -0.14, 0.45)), ((-0.12, 0.05, 0.45), (-0.33, 0.08, 0.62)),
                 ((0.0, -0.12, 0.15), (-0.1, -0.3, 0.22))):
        m.prisme_cristal("Turquoise", p, d, 0.04, seg=6, pointe=0.4)
    for p in ((0.3, 0, 0.88), (-0.24, 0.05, 0.86), (0.05, 0.12, 1.08)):
        eclat(m, "Pierre_noire", p, 0.045, n=6, graine=str(p))
    return m.terminer(OUT, vue="decor")


def debris():
    """Petit tas de morceaux de métal tordus."""
    m = Modele("Debris")
    rnd = random.Random("tas")
    cles = ["Cuivre", "Fer_lame", "Laiton", "Fer_sombre", "Cuivre", "Fer_lame", "Pierre", "Laiton",
            "Fer", "Cuivre_sombre", "Fer_lame", "Cuivre"]
    for i, cle in enumerate(cles):
        a = 2 * pi * i / 7 + rnd.uniform(-0.3, 0.3)
        couche = i // 7
        r = rnd.uniform(0.05, 0.28) * (0.6 if couche else 1)
        c = (r * cos(a), r * sin(a), 0.07 + 0.13 * couche + rnd.uniform(0, 0.05))
        eclat(m, cle, c, 0.12, allonge=(1.3, 0.9, 0.4), n=8, graine=f"d{i}")
    m.chaine("Fer", [(-0.32, 0.12, 0.08), (-0.08, 0.16, 0.22), (0.1, 0.32, 0.12)], [0.03, 0.03, 0.03], seg=5)
    m.cylindre("Laiton", 0.07, 0.07, 0.05, (0.28, -0.16, 0.03), seg=6)
    m.cylindre("Fer_sombre", 0.035, 0.035, 0.06, (0.28, -0.16, 0.035), seg=6)
    m.cylindre("Fer", 0.025, 0.025, 0, None, seg=6, debut=(-0.1, -0.25, 0.05), fin=(0.12, -0.3, 0.18))
    return m.terminer(OUT, vue="decor")


MODELES = {"marteau": marteau_du_forgeron, "prospecteur": pioche_du_prospecteur,
           "pioche_ancienne": pioche_ancienne, "lame_acier": lame_d_acier, "dague_debris": dague_de_debris,
           "bimetal": epee_bimetal, "lame_ancienne": lame_ancienne, "talisman": talisman_de_chance,
           "quartz": epee_de_quartz, "acier": acier_leger, "eclat": eclat_ancien, "debris": debris}

for nom, f in MODELES.items():
    if SEUL is None or SEUL == nom:
        f()
