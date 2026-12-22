"""Nature : arbres, rochers et filons à récolter (plusieurs variantes de chaque) et décor (buissons, fleurs,
souches, champignons...).

Usage (Blender en arrière-plan) :
  blender -b --python modeles_nature.py -- <dossier_sortie> [nom_du_modele ...]

Conventions : sol à z = 0. Chaque nœud de récolte porte deux pièces d'usure, invisibles au départ
(transparence 1 dans Config/PartMaterials) et révélées par le client quand les PV baissent :
  Fissure_1 / Fissure_2 sur les roches, Entaille_1 / Entaille_2 sur les troncs.
"""
import os
import random
import sys
from math import pi, cos, sin

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
from lowpoly import Modele

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(__file__), "out")
SEULS = args[1:]


# ------------------------------------------------------------------ arbres
def racines(m, cle, n, r, longueur):
    for i in range(n):
        a = 2 * pi * i / n + random.uniform(-0.3, 0.3)
        d = Vector((cos(a), sin(a), 0))
        l = longueur * random.uniform(0.8, 1.2)
        m.tube(cle, [d * r * 0.35 + Vector((0, 0, 0.75)), d * r * 0.95 + Vector((0, 0, 0.26)), d * l + Vector((0, 0, -0.06))],
               [r * 0.42, r * 0.34, 0.05], seg=5)


def entailles(m, r, z=1.15, decalage=(0, 0)):
    """Entaille de hache qui s'élargit : anneaux de bois clair, dentelés, à hauteur de frappe."""
    for cle, h, dr in (("Entaille_1", 0.2, 0.02), ("Entaille_2", 0.42, 0.035)):
        seg = 11
        import bmesh
        bm = bmesh.new()
        bas, haut, bas_i, haut_i = [], [], [], []
        for i in range(seg):
            a = 2 * pi * i / seg
            j = h * (0.6 + 0.4 * (i % 2)) * random.uniform(0.8, 1.15)
            p = Vector((decalage[0] + cos(a) * (r + dr), decalage[1] + sin(a) * (r + dr), z))
            q = Vector((decalage[0] + cos(a) * (r - 0.12), decalage[1] + sin(a) * (r - 0.12), z))
            bas.append(bm.verts.new(p - Vector((0, 0, j))))
            haut.append(bm.verts.new(p + Vector((0, 0, j))))
            bas_i.append(bm.verts.new(q - Vector((0, 0, j + 0.04))))
            haut_i.append(bm.verts.new(q + Vector((0, 0, j + 0.04))))
        for i in range(seg):
            k = (i + 1) % seg
            bm.faces.new((bas[i], bas[k], haut[k], haut[i]))
            bm.faces.new((haut[i], haut[k], haut_i[k], haut_i[i]))
            bm.faces.new((bas_i[i], bas_i[k], bas[k], bas[i]))
            bm.faces.new((haut_i[i], haut_i[k], bas_i[k], bas_i[i]))
        m.ajouter(bm, cle)


def chene(nom, hauteur, boules, penche=0.0):
    """Chêne : tronc trapu et courbe, racines, branches et houppier en boules ombrées."""
    m = Modele(nom)
    h = hauteur
    m.tube("Ecorce", [(0, 0, 0), (0.02, 0, 0.7), (0.0, 0.03, 1.7), (penche * 0.5, 0.05, h * 0.6), (penche, 0, h)],
           [0.72, 0.52, 0.46, 0.4, 0.28], seg=9, bruit=0.05)
    racines(m, "Ecorce", 6, 0.62, 1.25)
    # veines sombres de l'écorce
    for i in range(6):
        a = 2 * pi * i / 6 + 0.35
        z0, z1 = random.uniform(0.6, 0.9), random.uniform(1.9, 2.7)
        m.tube("Bois_sombre", [(cos(a) * 0.53, sin(a) * 0.53, z0), (cos(a) * 0.47, sin(a) * 0.47, (z0 + z1) / 2),
                               (cos(a) * 0.42, sin(a) * 0.42, z1)], [0.03, 0.055, 0.02], seg=4)
    entailles(m, 0.5)
    for x, y, z, r in boules:
        if z < h + 0.8 and (x or y):  # branche qui porte la boule
            b = Vector((penche * 0.45, 0.04, h * 0.58))
            f = Vector((x, y, z))
            m.tube("Ecorce", [b, b.lerp(f, 0.55) + Vector((0, 0, -0.12)), f], [0.22, 0.15, 0.08], seg=6)
    for x, y, z, r in boules:
        m.feuillage((x, y, z), r, echelle=(1, 1, 0.82), subdiv=3 if r > 1.4 else 2)
    return m.terminer(OUT, vue="decor")


def sapin(nom, etages, base, r0, hauteur, cles=("Sapin_clair", "Sapin", "Sapin_sombre")):
    """Sapin : jupes de branches superposées, bords dentelés et tombants."""
    import bmesh
    m = Modele(nom)
    m.tube("Ecorce", [(0, 0, 0), (0, 0, base + 0.3), (0, 0, hauteur * 0.85)], [0.48, 0.36, 0.1], seg=7, bruit=0.05)
    racines(m, "Ecorce", 5, 0.42, 0.85)
    entailles(m, 0.4)
    for e in range(etages):
        f = e / max(etages - 1, 1)
        z = base + (hauteur - base) * (e / etages)
        r = r0 * (1 - f * 0.78)
        h = (hauteur - base) / etages * 1.75
        n = 16 if f < 0.5 else 12
        tour = random.uniform(0, 1)
        bm = bmesh.new()
        sommet = bm.verts.new((random.uniform(-0.04, 0.04), random.uniform(-0.04, 0.04), z + h))
        milieu, bord, dessous = [], [], bm.verts.new((0, 0, z + h * 0.18))
        for i in range(n):
            a = 2 * pi * (i + tour) / n
            pointe = i % 2 == 0
            rr = r * (1.0 if pointe else 0.76) * random.uniform(0.93, 1.07)
            zz = z - (0.22 if pointe else 0.02) * r0 * 0.6
            milieu.append(bm.verts.new((cos(a) * r * 0.52, sin(a) * r * 0.52, z + h * 0.42)))
            bord.append(bm.verts.new((cos(a) * rr, sin(a) * rr, zz)))
        for i in range(n):
            k = (i + 1) % n
            bm.faces.new((milieu[i], milieu[k], sommet))
            bm.faces.new((bord[i], bord[k], milieu[k], milieu[i]))
            bm.faces.new((bord[k], bord[i], dessous))
        bmesh.ops.triangulate(bm, faces=bm.faces)
        m.par_normale(bm, [(0.5, cles[0]), (0.0, cles[1])], cles[2])
    return m.terminer(OUT, vue="decor")


def bouleau(nom):
    """Bouleau : trois troncs fins blancs à marques noires, feuillage doré léger."""
    m = Modele(nom)
    troncs = [((0, 0), (0.25, 0.1), 5.6, 0.3), ((0.35, 0.3), (1.3, 0.9), 4.6, 0.2), ((-0.35, 0.2), (-1.25, 0.3), 4.9, 0.21)]
    for (x, y), (dx, dy), h, r in troncs:
        pts = [Vector((x, y, 0)), Vector((x + dx * 0.15, y + dy * 0.15, h * 0.35)),
               Vector((x + dx * 0.5, y + dy * 0.5, h * 0.7)), Vector((x + dx, y + dy, h))]
        m.tube("Bouleau", pts, [r * 1.25, r, r * 0.8, r * 0.4], seg=7)
        for i in range(7):  # marques de l'écorce
            t = 0.08 + i * 0.12
            k = min(int(t * 3), 2)
            p = pts[k].lerp(pts[k + 1], t * 3 - k)
            a = i * 2.3
            rr = r * (1.12 - 0.42 * t)
            m.boite("Bouleau_marque", (0.2 * (1 if i % 2 else 1.5) * r * 3, 0.05, 0.05),
                    (p.x + cos(a) * rr, p.y + sin(a) * rr, p.z), rot_z=a * 57.3 + 90)
    racines(m, "Bouleau", 5, 0.4, 0.75)
    entailles(m, 0.36)
    cles = ("Feuille_or_clair", "Feuille_or", "Feuillage")
    for x, y, z, r in ((0.3, 0.1, 5.9, 1.25), (1.4, 0.9, 4.9, 0.95), (-1.4, 0.35, 5.15, 1.0), (0.1, -0.7, 4.7, 0.8),
                       (0.6, 0.7, 6.6, 0.75)):
        m.feuillage((x, y, z), r, echelle=(1, 1, 0.78), subdiv=2, cles=cles)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ roches et filons
GRIS = ("Pierre_claire", "Pierre", "Pierre_sombre")
SOMBRE = ("Pierre", "Pierre_sombre", "Pierre_noire")
OCRE = ("Roche_ocre_claire", "Roche_ocre", "Pierre_sombre")


def cailloux_autour(m, n, r, cles, graine):
    alea = random.Random(graine)
    for i in range(n):
        a = 2 * pi * i / n + alea.uniform(-0.4, 0.4)
        t = alea.uniform(0.13, 0.27)
        d = r * alea.uniform(0.95, 1.2)
        m.roche((cos(a) * d, sin(a) * d, t * 0.45), (t * 1.2, t, t * 0.8), n=10, biseau=0.0, cles=cles, graine=graine + i + 50)


def rocher(nom, blocs, graine, mousse=True):
    """Amas de blocs taillés, fissurable, avec un peu de mousse."""
    m = Modele(nom)
    premiers = None
    for i, (c, e) in enumerate(blocs):
        bvh = m.roche(c, e, n=24, biseau=0.06, cles=GRIS, graine=graine + i)
        if premiers is None:
            premiers = (bvh, c)
        if i < 2:
            m.fissures("Fissure_1", bvh, c, n=3 if i == 0 else 2, largeur=0.055, graine=graine + i)
            m.fissures("Fissure_2", bvh, c, n=5 if i == 0 else 3, largeur=0.085, longueur=1.6, graine=graine + 20 + i)
    if mousse:
        def plaque(p, n, i):
            m.caillou("Mousse", 0.24 + 0.07 * (i % 2), p - n * 0.05, echelle=(1.2, 1.0, 0.3), bruit=0.15, sol=False)
        m.eclats_sur(*premiers, [(0.3, 0.4, 1.2), (-0.5, 0.1, 1.0), (0.05, 0.7, 0.9)], plaque)
    cailloux_autour(m, 5, 1.45, GRIS, graine)
    return m.terminer(OUT, vue="decor")


DIRS = [(0.6, -0.6, 0.6), (-0.55, -0.7, 0.5), (0.05, -0.9, 0.25), (0.9, 0.15, 0.45), (-0.9, 0.2, 0.4), (-0.2, 0.15, 1.0),
        (0.4, 0.5, 0.8), (-0.4, 0.75, 0.45), (0.45, 0.85, 0.3)]


def filon(nom, graine, cles, pose, blocs):
    m = Modele(nom)
    alea = random.Random(graine)
    for i, (c, e) in enumerate(blocs):
        bvh = m.roche(c, e, n=26, biseau=0.06, cles=cles, graine=graine + i)
        if i == 0:
            m.fissures("Fissure_1", bvh, c, n=3, largeur=0.055, graine=graine)
            m.fissures("Fissure_2", bvh, c, n=5, largeur=0.085, longueur=1.6, graine=graine + 9)
        dirs = DIRS if i == 0 else DIRS[:3]
        m.eclats_sur(bvh, c, [tuple(v + alea.uniform(-0.2, 0.2) for v in d) for d in dirs],
                     lambda p, n, k: pose(m, alea, p, n, k))
    cailloux_autour(m, 4, 1.5, cles, graine)
    return m.terminer(OUT, vue="decor")


def pepites(cle, clair):
    """Grappes de grosses pépites à facettes, la plus grosse plus claire."""
    def pose(m, alea, p, n, k):
        t = 0.2 + 0.09 * (k % 3)
        u = n.orthogonal().normalized()
        w = n.cross(u)
        m.roche(p + n * t * 0.25, (t, t, t), n=12, biseau=0.0, sol=False, cles=(clair, cle, cle), graine=k * 7 + 3)
        for j in range(2):
            q = p + (u * cos(j * 2.6 + k) + w * sin(j * 2.6 + k)) * t * 1.15
            s = t * alea.uniform(0.45, 0.65)
            m.roche(q + n * s * 0.2, (s, s, s), n=9, biseau=0.0, sol=False, cles=(clair, cle, cle), graine=k * 11 + j)
    return pose


def aiguilles(cle, clair):
    """Faisceaux de cristaux de fer, un grand et deux petits."""
    def pose(m, alea, p, n, k):
        u = n.orthogonal().normalized()
        w = n.cross(u)
        for j, (h, r) in enumerate(((0.62, 0.13), (0.4, 0.09), (0.32, 0.08))):
            if k % 3 == 2 and j == 0:
                h *= 0.7
            d = (n + (u * cos(j * 2.1 + k) + w * sin(j * 2.1 + k)) * (0.15 + 0.35 * j)).normalized()
            m.prisme_cristal(clair if j == 1 else cle, p - n * 0.1 + u * 0.05 * j, p + d * h, r, seg=6, pointe=0.4)
    return pose


def veines(m, alea, p, n, k):
    """Coulées d'argent en relief et billes brillantes."""
    u = Vector((alea.uniform(-1, 1), alea.uniform(-1, 1), alea.uniform(-1, 1)))
    u = (u - n * u.dot(n)).normalized()
    m.tube("Argent_clair" if k % 2 else "Argent", [p - u * 0.42 - n * 0.06, p - u * 0.15 + n * 0.07, p + u * 0.15 + n * 0.05, p + u * 0.45 - n * 0.06],
           [0.05, 0.13, 0.11, 0.04], seg=6)
    m.roche(p + n * 0.1, (0.15, 0.15, 0.15), n=12, biseau=0.0, sol=False, cles=("Argent_clair", "Argent", "Argent"), graine=k)


def quartz(nom, graine, cristaux):
    m = Modele(nom)
    c, e = (0, 0, 0.18), (1.25, 1.1, 0.5)
    bvh = m.roche(c, e, n=24, biseau=0.05, cles=SOMBRE, graine=graine)
    m.fissures("Fissure_1", bvh, c, n=3, largeur=0.05, longueur=0.9, graine=graine)
    m.fissures("Fissure_2", bvh, c, n=5, largeur=0.075, longueur=1.0, graine=graine + 9)
    for (x, y), (dx, dy), h, r in cristaux:
        b = Vector((x, y, 0.2))
        m.prisme_cristal("Quartz", b, b + Vector((dx, dy, h)), r, seg=6, pointe=0.28)
        if h > 1.2:  # cœur lumineux visible à travers le cristal
            m.prisme_cristal("Coeur", b, b + Vector((dx, dy, h)) * 0.62, r * 0.38, seg=5, pointe=0.5)
    cailloux_autour(m, 4, 1.35, SOMBRE, graine)
    return m.terminer(OUT, vue="decor")


# ------------------------------------------------------------------ décor
def buisson(nom, baies):
    m = Modele(nom)
    for x, y, z, r in ((0, 0, 0.55, 0.75), (0.7, 0.15, 0.42, 0.55), (-0.62, -0.1, 0.4, 0.55), (0.1, -0.6, 0.35, 0.48)):
        m.feuillage((x, y, z), r, echelle=(1, 1, 0.85), subdiv=2, bruit=0.2)
    if baies:
        for i in range(12):
            a, e = i * 2.4, 0.3 + (i % 4) * 0.25
            m.caillou(baies, 0.08, (cos(a) * 0.85 * cos(e), sin(a) * 0.8 * cos(e), 0.45 + 0.65 * sin(e)), bruit=0.05, subdiv=1, sol=False)
    return m.terminer(OUT, vue="decor")


def fleurs(nom, cles):
    """Touffe de fleurs à cinq pétales."""
    m = Modele(nom)
    for i in range(9):
        a, d = i * 2.4, 0.18 + 0.27 * (i ** 0.5) * 0.8
        x, y, h = cos(a) * d, sin(a) * d, 0.42 + (i * 37 % 10) * 0.035
        m.cylindre("Feuillage", 0.022, 0.018, 0, None, seg=4, debut=(x * 0.85, y * 0.85, 0), fin=(x, y, h))
        cle = cles[i % len(cles)]
        for k in range(5):
            b = 2 * pi * k / 5 + i
            m.caillou(cle, 0.075, (x + cos(b) * 0.085, y + sin(b) * 0.085, h), echelle=(1, 1, 0.4), bruit=0.0, subdiv=0, sol=False)
        m.caillou("Toile_jaune", 0.05, (x, y, h + 0.025), bruit=0.0, subdiv=0, sol=False)
    for i in range(10):
        a = i * 0.63
        m.cristal("Feuillage_clair", (cos(a) * 0.2, sin(a) * 0.2, 0), (cos(a) * 0.62, sin(a) * 0.62, 0.3), 0.05, seg=4, base=0.4, aplati=0.35)
    return m.terminer(OUT, vue="decor")


def champignon(m, x, y, h, r, chapeau, taches="Fleur_blanche"):
    m.tube("Fleur_blanche", [(x, y, 0), (x + 0.02, y, h * 0.5), (x, y, h)], [r * 0.36, r * 0.26, r * 0.24], seg=7)
    m.cylindre(chapeau, r, r * 0.62, h * 0.22, (x, y, h + h * 0.05), seg=10)
    m.cylindre(chapeau, r * 0.62, r * 0.12, h * 0.16, (x, y, h + h * 0.24), seg=10)
    if taches:
        for k in range(5):
            a = 2 * pi * k / 5 + x
            m.caillou(taches, r * 0.13, (x + cos(a) * r * 0.68, y + sin(a) * r * 0.68, h + h * 0.15), echelle=(1, 1, 0.6), bruit=0, subdiv=1, sol=False)


def champignons(nom, chapeau, taches):
    m = Modele(nom)
    for x, y, h, r in ((0, 0, 0.62, 0.42), (0.5, 0.2, 0.38, 0.27), (-0.4, 0.3, 0.3, 0.22), (0.15, -0.45, 0.26, 0.19)):
        champignon(m, x, y, h, r, chapeau, taches)
    return m.terminer(OUT, vue="decor")


def souche():
    m = Modele("Souche")
    m.tube("Ecorce", [(0, 0, 0), (0, 0, 0.45), (0.02, 0, 0.95)], [0.78, 0.62, 0.58], seg=10, bruit=0.05)
    racines(m, "Ecorce", 6, 0.62, 1.15)
    m.cylindre("Entaille", 0.52, 0.52, 0.05, (0.02, 0, 0.96), seg=10)
    for r in (0.38, 0.22):
        m.anneau("Bois_sombre", r, 0.022, (0.02, 0, 0.985), seg=10)
    m.cylindre("Manche", 0.045, 0.045, 0, None, seg=6, debut=(0.05, 0.02, 1.08), fin=(0.62, -0.25, 1.75))
    m.boite("Fer", (0.42, 0.1, 0.3), (0.02, 0.03, 1.08), biseau=0.03, rot_z=-25)
    m.caillou("Mousse", 0.24, (-0.5, -0.35, 0.42), echelle=(1, 1, 1.4), bruit=0.15, sol=False)
    return m.terminer(OUT, vue="decor")


def tronc_couche():
    m = Modele("TroncCouche")
    m.tube("Ecorce", [(-2.1, 0, 0.48), (-0.7, 0.06, 0.46), (0.8, -0.04, 0.44), (2.1, 0.05, 0.42)], [0.5, 0.46, 0.44, 0.4], seg=9, bruit=0.05)
    for x, r in ((-2.12, 0.43), (2.12, 0.34)):
        m.cylindre("Entaille", r, r, 0, None, seg=9, debut=(x - 0.02, 0.02, 0.45), fin=(x + 0.02, 0.02, 0.45))
    m.tube("Ecorce", [(0.5, 0.2, 0.7), (0.7, 0.55, 1.15), (0.65, 0.7, 1.5)], [0.15, 0.1, 0.05], seg=6)
    for x, y in ((-1.2, 0.1), (0.1, -0.12), (1.3, 0.12)):
        m.caillou("Mousse", 0.34, (x, y, 0.86), echelle=(1.6, 0.9, 0.35), bruit=0.15, sol=False)
    for x, h in ((-0.5, 0.3), (-0.25, 0.22)):
        m.cylindre("Fleur_blanche", 0.05, 0.05, h, (x, -0.2, 0.85 + h / 2), seg=6)
        m.cylindre("Tissu", 0.17, 0.03, 0.14, (x, -0.2, 0.88 + h), seg=8)
    return m.terminer(OUT, vue="decor")


def falaise(nom, graine, cles):
    """Gros bloc de falaise en strates, pour les bords de carrière et de canyon."""
    m = Modele(nom)
    alea = random.Random(graine)
    z, e = 0.0, 2.3
    for i in range(4):
        h = alea.uniform(0.75, 1.15)
        c = (alea.uniform(-0.5, 0.5), alea.uniform(-0.05, 0.35), z + h * 0.45)
        m.roche(c, (e, e * 0.7, h * 0.8), n=26, biseau=0.07, sol=i == 0, cles=cles, graine=graine + i)
        z += h * 0.95
        e *= alea.uniform(0.84, 0.96)
    cailloux_autour(m, 6, 2.4, cles, graine)
    return m.terminer(OUT, vue="decor")


def roseaux():
    m = Modele("Roseaux")
    for i in range(11):
        a, d = i * 2.4, 0.16 * i ** 0.5
        x, y = cos(a) * d * 1.3, sin(a) * d
        h = 1.3 + (i * 31 % 10) * 0.07
        f = Vector((x * 1.35, y * 1.35, h))
        m.cylindre("Feuillage", 0.03, 0.022, 0, None, seg=4, debut=(x, y, 0), fin=f)
        if i % 2 == 0:
            m.cylindre("Ecorce", 0.065, 0.06, 0, None, seg=6, debut=f - Vector((0, 0, 0.1)), fin=f + Vector((0, 0, 0.26)))
        else:
            m.cristal("Feuillage_clair", (x, y, 0), f * 0.85, 0.06, seg=4, base=0.4, aplati=0.3)
    return m.terminer(OUT, vue="decor")


def nenuphars():
    m = Modele("Nenuphars")
    for i, (x, y, r) in enumerate(((0, 0, 0.6), (1.0, 0.35, 0.45), (-0.75, 0.6, 0.4), (0.35, -0.85, 0.38))):
        n = 10
        pts = [(x, y)] + [(x + cos(2 * pi * k / n + i + 0.3) * r, y + sin(2 * pi * k / n + i + 0.3) * r) for k in range(n)]
        import bmesh
        bm = bmesh.new()
        h = [bm.verts.new((px, py, 0.06)) for px, py in pts]
        b = [bm.verts.new((px, py, 0.0)) for px, py in pts]
        for k in range(1, n):
            bm.faces.new((h[0], h[k], h[k + 1]))
            bm.faces.new((b[k], h[k], h[k + 1], b[k + 1]))
        m.ajouter(bm, "Feuillage" if i % 2 else "Feuillage_clair")
    for k in range(7):
        a = 2 * pi * k / 7
        m.cristal("Fleur_rose", (0, 0, 0.08), (cos(a) * 0.3, sin(a) * 0.3, 0.3), 0.08, seg=4, base=0.5, aplati=0.4)
    m.caillou("Toile_jaune", 0.08, (0, 0, 0.16), bruit=0, subdiv=1, sol=False)
    return m.terminer(OUT, vue="decor")


MODELES = {
    "Chene1": lambda: chene("Chene1", 3.6, [(0, 0, 5.1, 1.65), (1.45, 0.3, 4.2, 1.15), (-1.4, -0.35, 4.35, 1.2),
                                           (0.15, 1.35, 4.3, 1.05), (0.2, -1.3, 4.15, 1.05), (0.35, 0.2, 6.3, 1.1)], 0.1),
    "Chene2": lambda: chene("Chene2", 4.3, [(0.55, 0, 5.8, 1.5), (1.75, 0.5, 5.0, 1.1), (-1.0, 0.45, 5.0, 1.15),
                                           (-1.75, -0.3, 3.9, 0.85), (0.5, -1.25, 5.0, 1.0), (0.3, 0.3, 6.95, 0.95)], 0.5),
    "Sapin1": lambda: sapin("Sapin1", 5, 1.7, 2.0, 7.4),
    "Sapin2": lambda: sapin("Sapin2", 4, 1.5, 1.65, 5.6),
    "Bouleau": lambda: bouleau("Bouleau"),
    "Rocher1": lambda: rocher("Rocher1", [((0, 0, 0.6), (1.25, 1.05, 0.95)), ((1.05, 0.5, 0.3), (0.62, 0.55, 0.5))], 11),
    "Rocher2": lambda: rocher("Rocher2", [((-0.25, 0, 0.85), (0.85, 0.8, 1.25)), ((0.75, -0.2, 0.5), (0.8, 0.7, 0.75)),
                                         ((0.15, 0.85, 0.3), (0.6, 0.5, 0.45))], 23),
    "Rocher3": lambda: rocher("Rocher3", [((0, 0, 0.42), (1.55, 1.1, 0.62)), ((-0.4, 0.15, 1.05), (0.75, 0.65, 0.42))], 37),
    "FilonCuivre1": lambda: filon("FilonCuivre1", 41, OCRE, pepites("Cuivre", "Cuivre_clair"),
                                  [((0, 0, 0.65), (1.25, 1.1, 1.0)), ((1.1, 0.5, 0.35), (0.6, 0.55, 0.5))]),
    "FilonCuivre2": lambda: filon("FilonCuivre2", 53, OCRE, pepites("Cuivre", "Cuivre_clair"),
                                  [((-0.2, 0, 0.9), (0.95, 0.9, 1.3)), ((0.8, -0.25, 0.45), (0.75, 0.7, 0.65))]),
    "FilonFer1": lambda: filon("FilonFer1", 61, SOMBRE, aiguilles("Fer_lame", "Fer_clair"),
                               [((0, 0, 0.65), (1.25, 1.1, 0.98)), ((-1.05, 0.5, 0.35), (0.6, 0.55, 0.5))]),
    "FilonFer2": lambda: filon("FilonFer2", 73, SOMBRE, aiguilles("Fer_lame", "Fer_clair"),
                               [((0.1, 0, 0.88), (0.95, 0.95, 1.25)), ((-0.85, -0.2, 0.42), (0.7, 0.65, 0.6))]),
    "FilonArgent1": lambda: filon("FilonArgent1", 83, SOMBRE, veines,
                                  [((0, 0, 0.7), (1.3, 1.1, 1.05)), ((1.1, -0.4, 0.35), (0.6, 0.55, 0.5))]),
    "FilonArgent2": lambda: filon("FilonArgent2", 97, SOMBRE, veines,
                                  [((-0.1, 0, 0.92), (0.95, 0.9, 1.3)), ((0.85, 0.3, 0.45), (0.75, 0.7, 0.62))]),
    "Quartz1": lambda: quartz("Quartz1", 101, [((0, 0), (0.05, 0.0), 2.3, 0.3), ((0.5, -0.2), (0.45, -0.15), 1.55, 0.21),
                                              ((-0.45, -0.25), (-0.4, -0.2), 1.7, 0.22), ((0.25, 0.45), (0.2, 0.35), 1.25, 0.17),
                                              ((-0.35, 0.4), (-0.3, 0.35), 0.95, 0.15), ((0.8, 0.25), (0.4, 0.1), 0.75, 0.13),
                                              ((-0.85, 0.1), (-0.4, 0.0), 0.7, 0.12)]),
    "Quartz2": lambda: quartz("Quartz2", 113, [((-0.3, 0), (-0.35, 0.05), 2.0, 0.27), ((0.35, 0.05), (0.5, 0.1), 2.15, 0.26),
                                              ((0, -0.5), (0.0, -0.4), 1.3, 0.19), ((0.05, 0.5), (0.05, 0.4), 1.4, 0.18),
                                              ((0.85, -0.2), (0.45, -0.15), 0.9, 0.14), ((-0.85, 0.2), (-0.5, 0.15), 0.85, 0.14)]),
    "Buisson1": lambda: buisson("Buisson1", None),
    "Buisson2": lambda: buisson("Buisson2", "Tissu"),
    "Fleurs1": lambda: fleurs("Fleurs1", ("Tissu", "Fleur_blanche")),
    "Fleurs2": lambda: fleurs("Fleurs2", ("Fleur_bleue", "Fleur_rose")),
    "Champignons": lambda: champignons("Champignons", "Tissu", "Fleur_blanche"),
    "ChampignonsLueur": lambda: champignons("ChampignonsLueur", "Champi_lueur", None),
    "Souche": souche,
    "TroncCouche": tronc_couche,
    "Falaise1": lambda: falaise("Falaise1", 7, GRIS),
    "Falaise2": lambda: falaise("Falaise2", 19, OCRE),
    "Roseaux": roseaux,
    "Nenuphars": nenuphars,
}

for nom, f in MODELES.items():
    if not SEULS or nom in SEULS:
        f()
