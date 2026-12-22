"""Briques de construction communes aux bâtiments et au décor : poutres, toits, portes, fenêtres, tonneaux..."""
from math import pi, cos, sin, atan2, degrees, sqrt


def poutre(m, cle, a, b, ep=0.22):
    """Poutre de section carrée entre deux points (colombages, contreventements)."""
    m.cylindre(cle, ep * 0.7, ep * 0.7, 0, None, seg=4, debut=a, fin=b)


SECONDE_TUILE = {"Tuile": "Tuile_rouge", "Tuile_rouge": "Tuile", "Tuile_bleue": "Pierre_sombre", "Tuile_verte": "Mousse",
                 "Tuile_violette": "Tuile_bleue", "Pierre_sombre": "Tuile_bleue", "Paille": "Paille_sombre"}


def toit_deux_pans(m, cle, longueur, profondeur, z_bas, hauteur, debord=0.35, ep=0.16, y0=0.0, x0=0.0):
    """Toit à deux pans en rangs de tuiles qui se chevauchent (faîtage le long de X), planche de rive en bois.
    Quelques tuiles d'une seconde couleur cassent l'aplat. « Paille » : rangs de chaume épais."""
    import random
    alea = random.Random(f"{cle}{longueur}{profondeur}")
    chaume = cle == "Paille"
    demi = profondeur / 2 + debord
    k = hauteur / (profondeur / 2)
    pente = degrees(atan2(hauteur, profondeur / 2))
    z_faite = z_bas + hauteur
    L = longueur + 2 * debord
    long_pan = sqrt(demi ** 2 + (demi * k) ** 2)
    rangs = max(3, round(long_pan / (0.95 if chaume else 0.62)))
    pas = demi / rangs
    if chaume:
        ep = 0.34
    for s in (-1, 1):
        # sous-toiture en bois
        m.boite("Bois_sombre", (L - 0.12, long_pan, 0.08), (x0, y0 + s * demi / 2, z_faite - demi * k / 2), rot_x=-s * pente)
        for r in range(rangs):
            yc = (r + 0.5) * pas
            zc = z_faite - yc * k + ep * 0.75
            large = long_pan / rangs * 1.22
            if chaume:
                m.boite(cle if r % 2 else "Paille_sombre", (L + 0.1 * (r % 2), large, ep), (x0, y0 + s * yc, zc), biseau=0.08,
                        rot_x=-s * (pente - 5))
                continue
            n = max(4, round(L / 0.72))
            pl = L / n
            decal = pl / 2 if r % 2 else 0
            for i in range(n + (1 if decal else 0)):
                a = max(-L / 2, -L / 2 + i * pl - decal)
                b = min(L / 2, -L / 2 + (i + 1) * pl - decal)
                if b - a < 0.05:
                    continue
                c = SECONDE_TUILE.get(cle, cle) if alea.random() < 0.16 else cle
                m.boite(c, (b - a - 0.03, large, ep * 0.6), (x0 + (a + b) / 2, y0 + s * yc, zc + alea.uniform(-0.012, 0.02)),
                        rot_x=-s * (pente - 7))
    # planches de rive et faîtage
    for x in (-L / 2 - 0.02, L / 2 + 0.02):
        for s in (-1, 1):
            m.boite("Bois_sombre", (0.12, long_pan + 0.1, 0.26), (x0 + x, y0 + s * demi / 2, z_faite - demi * k / 2 + 0.05), rot_x=-s * pente)
    if chaume:
        m.boite("Paille_sombre", (L + 0.15, 0.7, 0.34), (x0, y0, z_faite + ep * 0.9), biseau=0.1)
    else:
        nf = max(3, round(L / 0.9))
        for i in range(nf):
            m.boite(cle, (L / nf - 0.03, 0.36, 0.2), (x0 - L / 2 + (i + 0.5) * L / nf, y0, z_faite + ep * 1.05), biseau=0.05)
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


def tourne(m, angle, faire, pos=(0, 0, 0)):
    """Construit une partie avec `faire()` puis la fait pivoter autour de Z et la déplace (façades latérales)."""
    from mathutils import Matrix
    n = len(m.objets)
    faire()
    mat = Matrix.Translation(pos) @ Matrix.Rotation(angle * pi / 180, 4, "Z")
    for ob in m.objets[n:]:
        ob.data.transform(mat)


def lanterne(m, x, y, z, k=1.0):
    """Lanterne suspendue : cage de fer et lampe (pièce « Lampe » allumée la nuit)."""
    m.boite("Lampe", (0.2 * k, 0.2 * k, 0.28 * k), (x, y, z))
    for dx in (-0.12, 0.12):
        for dy in (-0.12, 0.12):
            m.boite("Fer_noirci", (0.035 * k, 0.035 * k, 0.34 * k), (x + dx * k, y + dy * k, z))
    m.boite("Fer_noirci", (0.32 * k, 0.32 * k, 0.05 * k), (x, y, z - 0.18 * k))
    m.cylindre("Fer_noirci", 0.24 * k, 0.05 * k, 0.16 * k, (x, y, z + 0.25 * k), seg=4)


def cheminee(m, x, y, z0, z1, t=0.75):
    import random
    alea = random.Random(int(x * 100 + z1 * 10))
    m.boite("Pierre", (t, t, z1 - z0), (x, y, (z0 + z1) / 2), biseau=0.04)
    for i in range(int((z1 - z0) * 4)):
        a = i % 4
        d = t / 2 + 0.01
        px, py = ((0, -d), (d, 0), (0, d), (-d, 0))[a]
        o = alea.uniform(-0.15, 0.15)
        m.boite("Pierre_sombre" if i % 3 else "Pierre_claire", (0.28 if a % 2 == 0 else 0.05, 0.05 if a % 2 == 0 else 0.28, 0.16),
                (x + px + (o if a % 2 == 0 else 0), y + py + (0 if a % 2 == 0 else o), z0 + 0.2 + i * 0.25), biseau=0.01)
    m.boite("Pierre_sombre", (t + 0.2, t + 0.2, 0.18), (x, y, z1), biseau=0.04)
    for dx in (-t * 0.2, t * 0.2):
        m.cylindre("Tuile_rouge", 0.13, 0.1, 0.3, (x + dx, y, z1 + 0.22), seg=7)


def soubassement(m, L, P, h):
    """Base en pierre avec moellons apparents."""
    import random
    alea = random.Random(int(L * 100 + P * 10))
    m.boite("Pierre", (L + 0.3, P + 0.3, h), (0, 0, h / 2), biseau=0.05)
    for i in range(int((L + P) * 2.2)):
        c = ("Pierre_sombre", "Pierre_claire")[i % 2]
        z = alea.uniform(0.12, h - 0.1)
        if i % 3:
            s = 1 if i % 2 else -1
            m.boite(c, (alea.uniform(0.3, 0.55), 0.06, 0.2), (alea.uniform(-L / 2, L / 2), s * (P / 2 + 0.16), z), biseau=0.02)
        else:
            s = 1 if i % 2 else -1
            m.boite(c, (0.06, alea.uniform(0.3, 0.55), 0.2), (s * (L / 2 + 0.16), alea.uniform(-P / 2, P / 2), z), biseau=0.02)


def volets(m, x, y, z, l, h, cle):
    for s in (-1, 1):
        m.boite(cle, (l * 0.42, 0.07, h + 0.1), (x + s * (l / 2 + l * 0.21 + 0.1), y - 0.03, z), biseau=0.015)
        for dz in (-h * 0.3, h * 0.3):
            m.boite("Bois_sombre", (l * 0.4, 0.1, 0.06), (x + s * (l / 2 + l * 0.21 + 0.1), y - 0.03, z + dz))
