"""Images des badges (assets/badges/) et des articles de la boutique (assets/boutique/) pour le Creator Hub, en 512x512,
à partir des icônes de assets/icones_ui/.

Roblox recadre l'image en cercle : tout l'important tient dans l'anneau. Les noms de fichiers sont les ids de
src/shared/Config/Badges.luau. Aucune recette cachée ne doit apparaître ici : les badges sont publics.

Usage (Pillow requis), depuis la racine du projet : python outils/badges_icones.py [Id ...]
"""

import sys
from math import cos, pi, sin

from PIL import Image, ImageChops, ImageDraw, ImageFilter

TAILLE = 512
K = 2  # suréchantillonnage, pour des bords lisses
NUIT = (26, 15, 46)

# id : (icône, couleur claire du centre, couleur du bord, taille de l'objet, inclinaison)
BADGES = {
    "FirstForge": ("PiocheEnPierre", "#ffd08a", "#f0761f", 330, 0),
    "LostPage": ("Parchemin", "#d9b3ff", "#7a35d6", 320, -8),
    "DeepMine": ("QuartzBrut", "#a9c4e8", "#33507f", 310, 0),
    "DepthsFive": ("LanterneMineur", "#ffc46b", "#241a4d", 330, 0),
    "Mythic": ("EpeeEnFer", "#ff9db0", "#a30d3a", 345, 0),
    "Legendary": ("HacheDeGuerreEnFer", "#ffe38a", "#c96a00", 335, 0),
    "Loyal": ("Cadeau", "#c6ffb0", "#2fa83f", 315, 0),
    "GreatAnvil": ("Enclume", "#c9fff6", "#12a99b", 335, 0),
}

# Articles en Robux, aux couleurs de leur carte (src/shared/Config/LuckyShop.luau)
ARTICLES = {
    "BigBag": ("GrandSac", "#ffc46b", "#e0601a", 335, 0),
    "ServerLuck": ("ChanceServeur", "#ffb3e6", "#7a22b8", 335, 0),
    "OilFlask": ("Huile", "#9aa6f0", "#1f1a4d", 325, 0),
}

# Métal teinté de la couleur de rareté, comme les objets forgés en jeu
TEINTES = {"Mythic": "#ff6f9c", "Legendary": "#ffd23c"}


def rvb(hexa):
    return tuple(int(hexa[i:i + 2], 16) for i in (1, 3, 5))


def melange(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def fond(clair, bord):
    """Dégradé rond et rayons, comme sur l'icône du jeu."""
    n = TAILLE * K
    c = n / 2
    im = Image.new("RGB", (n, n), bord)
    d = ImageDraw.Draw(im)
    for i in range(80):
        t = i / 79
        r = c * 1.05 * (1 - t)
        d.ellipse((c - r, c - r, c + r, c + r), fill=melange(bord, clair, t ** 1.3))
    rayons = Image.new("L", (n, n), 0)
    dr = ImageDraw.Draw(rayons)
    for k in range(14):
        a = k * 2 * pi / 14
        e = pi / 28
        dr.polygon([(c, c), (c + n * cos(a - e), c + n * sin(a - e)), (c + n * cos(a + e), c + n * sin(a + e))], fill=70)
    im.paste(Image.new("RGB", (n, n), (255, 255, 255)), mask=rayons)
    return im


def etoile(d, x, y, r):
    pts = []
    for k in range(8):
        q = r if k % 2 == 0 else r * 0.26
        pts.append((x + q * sin(k * pi / 4), y - q * cos(k * pi / 4)))
    d.polygon(pts, fill=(255, 255, 255))


def elargir(alpha, rayon):
    """Silhouette agrandie de quelques pixels, pour les contours."""
    flou = alpha.filter(ImageFilter.GaussianBlur(rayon / 1.6))
    return ImageChops.lighter(alpha, flou.point(lambda v: min(255, max(0, (v - 18) * 9))))


def teinter(objet, couleur):
    """Colore les pixels gris (le métal) et laisse le bois et le cuir."""
    px = objet.load()
    for y in range(objet.height):
        for x in range(objet.width):
            r, g, b, a = px[x, y]
            gris = max(0.0, 1 - (max(r, g, b) - min(r, g, b)) / 45)
            if a and gris > 0:
                lumiere = min(1.25, (r + g + b) / 3 / 150)
                cible = tuple(min(255, round(v * lumiere + 255 * max(0, lumiere - 1))) for v in couleur)
                px[x, y] = (*melange((r, g, b), cible, gris), a)
    return objet


def badge(nom):
    dossier = "badges" if nom in BADGES else "boutique"
    icone, clair, bord, taille, angle = (BADGES | ARTICLES)[nom]
    n = TAILLE * K
    c = n // 2
    im = fond(rvb(clair), rvb(bord))
    d = ImageDraw.Draw(im)
    for x, y, r in ((0.23, 0.27, 26), (0.79, 0.3, 20), (0.25, 0.74, 17), (0.77, 0.75, 24)):
        etoile(d, x * n, y * n, r * K)

    objet = Image.open(f"assets/icones_ui/{icone}.png").convert("RGBA")
    objet = objet.crop(objet.getbbox())
    if nom in TEINTES:
        objet = teinter(objet, rvb(TEINTES[nom]))
    if angle:
        objet = objet.rotate(angle, Image.BICUBIC, expand=True)
    k = taille * K / max(objet.size)
    objet = objet.resize((round(objet.width * k), round(objet.height * k)), Image.LANCZOS)
    calque = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    calque.paste(objet, (c - objet.width // 2, c - objet.height // 2))
    alpha = calque.getchannel("A")
    blanc = elargir(alpha, 9 * K)
    sombre = elargir(blanc, 6 * K)
    im.paste(Image.new("RGB", (n, n), NUIT), (0, 5 * K), sombre)
    im.paste(Image.new("RGB", (n, n), NUIT), (0, 0), sombre)
    im.paste(Image.new("RGB", (n, n), (255, 255, 255)), (0, 0), blanc)
    im.paste(calque.convert("RGB"), (0, 0), alpha)

    # anneau, juste à l'intérieur du cercle gardé par Roblox
    d.ellipse((-K, -K, n + K, n + K), outline=NUIT, width=20 * K)
    r = c - 18 * K
    d.ellipse((c - r, c - r, c + r, c + r), outline=rvb(clair), width=7 * K)
    im.resize((TAILLE, TAILLE), Image.LANCZOS).save(f"assets/{dossier}/{nom}.png", optimize=True)
    print(dossier, ":", nom)


if __name__ == "__main__":
    for nom in sys.argv[1:] or BADGES | ARTICLES:
        badge(nom)
