"""Mise en page de l'icône et de la miniature de Lucky Anvil (fond, logo, accroche).
Usage : python3 affiche.py
"""
import math
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

DOSSIER = "/home/claude/affiche"
TITRE = "/home/claude/polices/LuckiestGuy-Regular.ttf"
TEXTE = "/home/claude/polices/LilitaOne-Regular.ttf"


def fond(w, h, centre, rayon):
    """Dégradé radial violet sombre -> lueur orange de forge, rayons de lumière, étincelles."""
    img = Image.new("RGB", (w, h))
    px = img.load()
    cx, cy = centre
    bord, milieu, coeur = (20, 12, 40), (88, 32, 78), (255, 150, 60)
    for y in range(h):
        for x in range(w):
            d = min(math.hypot(x - cx, y - cy) / rayon, 1.0)
            if d < 0.35:
                t = d / 0.35
                c = [coeur[i] + (milieu[i] - coeur[i]) * t ** 0.7 for i in range(3)]
            else:
                t = (d - 0.35) / 0.65
                c = [milieu[i] + (bord[i] - milieu[i]) * t ** 0.8 for i in range(3)]
            px[x, y] = tuple(int(v) for v in c)
    # rayons de lumière qui partent de l'enclume
    rayons = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(rayons)
    rnd = random.Random("rayons")
    for i in range(14):
        a = 2 * math.pi * i / 14 + rnd.uniform(-0.1, 0.1)
        l = max(w, h) * 1.2
        ouv = 0.07
        d.polygon([(cx, cy), (cx + l * math.cos(a - ouv), cy + l * math.sin(a - ouv)),
                   (cx + l * math.cos(a + ouv), cy + l * math.sin(a + ouv))], fill=38)
    rayons = rayons.filter(ImageFilter.GaussianBlur(max(w, h) / 90))
    img = Image.composite(Image.new("RGB", (w, h), (255, 200, 140)), img, rayons)
    # étincelles en forme d'étoile
    etoiles = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(etoiles)
    for _ in range(int(w * h / 22000)):
        x, y = rnd.uniform(0, w), rnd.uniform(0, h)
        r = rnd.uniform(2, 7) * w / 1920 * 1.6
        a = rnd.randint(90, 220)
        coul = rnd.choice([(255, 230, 150), (255, 170, 220), (150, 255, 235)])
        d.polygon([(x, y - r * 2.5), (x + r * 0.5, y), (x, y + r * 2.5), (x - r * 0.5, y)], fill=(*coul, a))
        d.polygon([(x - r * 2.5, y), (x, y + r * 0.5), (x + r * 2.5, y), (x, y - r * 0.5)], fill=(*coul, a))
    img = img.convert("RGBA")
    img.alpha_composite(etoiles.filter(ImageFilter.GaussianBlur(0.6)))
    # vignette
    vig = Image.new("L", (w, h), 0)
    ImageDraw.Draw(vig).ellipse((-w * 0.15, -h * 0.15, w * 1.15, h * 1.15), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(max(w, h) / 8))
    noir = Image.new("RGBA", (w, h), (8, 4, 16, 255))
    return Image.composite(img, noir, vig)


def recadrer(scene):
    """Coupe les bords transparents d'un rendu."""
    return scene.crop(scene.getbbox())


def texte_dore(img, pos, txt, taille, contour=None, ombre=True, ancre="la"):
    """Texte avec dégradé doré, gros contour sombre et ombre portée."""
    police = ImageFont.truetype(TITRE, taille)
    contour = contour or max(4, taille // 9)
    calque = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(calque)
    if ombre:
        o = taille // 14
        d.text((pos[0] + o, pos[1] + o * 1.3), txt, font=police, fill=(10, 4, 20, 200),
               stroke_width=contour, stroke_fill=(10, 4, 20, 200), anchor=ancre)
        calque = calque.filter(ImageFilter.GaussianBlur(taille / 40))
        d = ImageDraw.Draw(calque)
    d.text(pos, txt, font=police, fill=(45, 18, 8, 255), stroke_width=contour, stroke_fill=(45, 18, 8, 255),
           anchor=ancre)
    masque = Image.new("L", img.size, 0)
    ImageDraw.Draw(masque).text(pos, txt, font=police, fill=255, anchor=ancre)
    x0, y0, x1, y1 = masque.getbbox()
    degrade = Image.new("RGBA", img.size)
    dd = ImageDraw.Draw(degrade)
    for y in range(y0, y1 + 1):
        t = (y - y0) / max(1, y1 - y0)
        if t < 0.5:
            c = [255, int(250 - 40 * t * 2), int(170 - 110 * t * 2)]
        else:
            c = [int(255 - 25 * (t - 0.5) * 2), int(210 - 80 * (t - 0.5) * 2), int(60 - 40 * (t - 0.5) * 2)]
        dd.line([(x0, y), (x1, y)], fill=(*c, 255))
    # reflet clair en haut des lettres
    calque.paste(degrade, (0, 0), masque)
    img.alpha_composite(calque)
    return (x0, y0, x1, y1)


def texte_simple(img, pos, txt, taille, couleur=(255, 255, 255), contour_coul=(30, 10, 40), ancre="la"):
    police = ImageFont.truetype(TEXTE, taille)
    d = ImageDraw.Draw(img)
    d.text(pos, txt, font=police, fill=couleur, stroke_width=max(3, taille // 10), stroke_fill=contour_coul,
           anchor=ancre)


def trefle(img, centre, taille):
    """Trèfle à quatre feuilles : quatre coeurs pointés vers le centre, contour sombre."""
    cx, cy = centre
    calque = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(calque)

    def coeur(angle, echelle, decalage):
        pts = []
        for i in range(48):
            t = 2 * math.pi * i / 48
            x = 16 * math.sin(t) ** 3
            y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
            # pointe du coeur (y = -17) vers le centre du trèfle
            x, y = x * echelle, (y + 17) * echelle + decalage
            ca, sa = math.cos(angle), math.sin(angle)
            pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
        return pts

    e = taille / 70
    tige = [(cx, cy), (cx + taille * 0.12, cy + taille * 0.35), (cx + taille * 0.22, cy + taille * 0.58)]
    d.line(tige, fill=(20, 45, 12, 255), width=int(taille * 0.13), joint="curve")
    d.line(tige, fill=(60, 170, 60, 255), width=int(taille * 0.07), joint="curve")
    for ang in (45, 135, 225, 315):
        d.polygon(coeur(math.radians(ang + 90), e * 1.12, -1.5 * e), fill=(20, 45, 12, 255))
    for ang in (45, 135, 225, 315):
        d.polygon(coeur(math.radians(ang + 90), e, 0), fill=(80, 210, 80, 255))
        # nervure claire
        a = math.radians(ang + 90)
        x1, y1 = cx - math.sin(a) * 4 * e, cy + math.cos(a) * 4 * e
        x2, y2 = cx - math.sin(a) * 22 * e, cy + math.cos(a) * 22 * e
        d.line([(x1, y1), (x2, y2)], fill=(150, 240, 130, 255), width=max(2, int(e * 2)))
    d.ellipse((cx - 4 * e, cy - 4 * e, cx + 4 * e, cy + 4 * e), fill=(40, 120, 40, 255))
    img.alpha_composite(calque)


def badge(img, centre, txt, taille):
    police = ImageFont.truetype(TITRE, taille)
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = d.textbbox(centre, txt, font=police, anchor="mm")
    m = taille * 0.45
    d.rounded_rectangle((x0 - m, y0 - m * 0.8, x1 + m, y1 + m * 0.7), radius=taille, fill=(30, 8, 20),
                        outline=(255, 60, 90), width=max(4, taille // 8))
    d.text(centre, txt, font=police, fill=(255, 90, 110), anchor="mm")


# =================================================================== icône
def icone():
    w = 1024
    img = fond(w, w, (w * 0.5, w * 0.55), w * 0.75)
    sc = recadrer(Image.open(f"{DOSSIER}/icone_3d.png").convert("RGBA"))
    h = int(w * 0.95)
    sc = sc.resize((int(sc.width * h / sc.height), h), Image.LANCZOS)
    img.alpha_composite(sc, ((w - sc.width) // 2, w - h - int(w * 0.01)))
    trefle(img, (int(w * 0.16), int(w * 0.15)), int(w * 0.17))
    img.convert("RGB").resize((512, 512), Image.LANCZOS).save(f"{DOSSIER}/LuckyAnvil_icone.png")
    # variante avec le titre
    texte_dore(img, (w // 2, int(w * 0.93)), "LUCKY ANVIL", int(w * 0.13), ancre="ms")
    img.convert("RGB").resize((512, 512), Image.LANCZOS).save(f"{DOSSIER}/LuckyAnvil_icone_titre.png")


# =================================================================== miniature
def miniature():
    w, h = 1920, 1080
    sc = recadrer(Image.open(f"{DOSSIER}/miniature_3d.png").convert("RGBA"))
    hs = int(h * 0.94)
    sc = sc.resize((int(sc.width * hs / sc.height), hs), Image.LANCZOS)
    px = w - sc.width - 40
    # lueur centrée sur l'enclume (environ 55 % de la largeur de la scène)
    img = fond(w, h, (px + sc.width * 0.52, h * 0.55), w * 0.6)
    img.alpha_composite(sc, (px, h - hs))
    # logo
    texte_dore(img, (90, 330), "LUCKY", 250, ancre="ls")
    bb = texte_dore(img, (90, 580), "ANVIL", 250, ancre="ls")
    trefle(img, (bb[2] + 85, 215), 150)
    texte_simple(img, (98, 685), "MINE  •  CRAFT  •  GET LUCKY", 62)
    texte_simple(img, (98, 775), "Find the SECRET recipes!", 60, couleur=(150, 255, 230))
    badge(img, (330, 930), "MYTHIC 0.1%", 70)
    img.convert("RGB").save(f"{DOSSIER}/LuckyAnvil_miniature.png", optimize=False)


icone()
miniature()
print("OK")
