"""Textures blanches de l'interface (assets/icones_ui/), teintées ensuite dans le jeu par ImageColor3 :
Rayons (soleil qui tourne derrière un objet), Halo (lueur ronde), Scintille (éclat à quatre branches).

Usage (Pillow requis), depuis la racine du projet : python outils/textures_ui.py
"""

from math import atan2, cos, hypot, pi

from PIL import Image

SORTIE = "assets/icones_ui"


def texture(nom, taille, alpha):
    """alpha(x, y) : opacité 0..1, avec x et y entre -1 et 1. Calculée en double puis réduite (bords lisses)."""
    n = taille * 2
    im = Image.new("L", (n, n))
    im.putdata([round(255 * max(0.0, min(1.0, alpha((i + 0.5) / n * 2 - 1, (j + 0.5) / n * 2 - 1))))
                for j in range(n) for i in range(n)])
    im = im.resize((taille, taille), Image.LANCZOS)
    sortie = Image.new("RGBA", (taille, taille), (255, 255, 255, 0))
    sortie.putalpha(im)
    sortie.save(f"{SORTIE}/{nom}.png", optimize=True)
    print("texture :", nom)


def rayons(x, y):
    r = hypot(x, y)
    bord = (cos(atan2(y, x) * 12) * 6 * max(r, 0.05) * 6 + 0.5)  # 12 rayons aux bords nets
    return max(0.0, min(1.0, bord)) * max(0.0, 1 - r) ** 0.6


def halo(x, y):
    return max(0.0, 1 - hypot(x, y)) ** 1.8


def scintille(x, y):
    # astroïde : fine au bout des branches, pleine au centre
    d = abs(x) ** 0.5 + abs(y) ** 0.5
    return (1 - d) * 14


if __name__ == "__main__":
    texture("Rayons", 768, rayons)
    texture("Halo", 256, halo)
    texture("Scintille", 128, scintille)
