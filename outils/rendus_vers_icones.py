"""Transforme des rendus de assets/rendus/ (fond gris-bleu uni) en icônes 320x320 sur fond transparent.

Le fond est retiré par remplissage depuis les bords (seules les zones de fond reliées au bord partent,
une ombre sombre au milieu d'un objet reste), puis l'objet est recadré et centré.

Usage (Pillow requis) :
    python outils/rendus_vers_icones.py <dossier_sortie> Nom_rendu[=NomIcone] ...
Exemple :
    python outils/rendus_vers_icones.py assets/icones_ui EpeeEnBois FilonDeCuivre=Minerai_Cuivre
"""

import sys
from collections import deque

from PIL import Image

RENDUS = "assets/rendus"
TAILLE = 320
MARGE = 0.08  # marge autour de l'objet, en fraction de la taille
SEUIL_FOND = 18  # distance de couleur max pour être du fond
SEUIL_BORD = 60  # au-delà : pixel d'objet opaque ; entre les deux : bord adouci


def distance(a, b):
    return max(abs(a[0] - b[0]), abs(a[1] - b[1]), abs(a[2] - b[2]))


def detourer(im):
    w, h = im.size
    px = im.load()
    # Couleur de fond : moyenne des bords
    bords = [px[x, 0] for x in range(w)] + [px[x, h - 1] for x in range(w)]
    fond = tuple(sum(c[i] for c in bords) // len(bords) for i in range(3))

    est_fond = bytearray(w * h)
    file = deque()
    for x in range(w):
        file.extend(((x, 0), (x, h - 1)))
    for y in range(h):
        file.extend(((0, y), (w - 1, y)))
    while file:
        x, y = file.popleft()
        i = y * w + x
        if est_fond[i] or distance(px[x, y], fond) > SEUIL_FOND:
            continue
        est_fond[i] = 1
        if x > 0:
            file.append((x - 1, y))
        if x < w - 1:
            file.append((x + 1, y))
        if y > 0:
            file.append((x, y - 1))
        if y < h - 1:
            file.append((x, y + 1))

    sortie = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    po = sortie.load()
    for y in range(h):
        for x in range(w):
            if est_fond[y * w + x]:
                continue
            r, g, b = px[x, y][:3]
            voisin_fond = any(
                0 <= x + dx < w and 0 <= y + dy < h and est_fond[(y + dy) * w + x + dx]
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
            )
            alpha = 1.0
            if voisin_fond:
                d = distance((r, g, b), fond)
                alpha = min(1.0, max(0.25, (d - SEUIL_FOND) / (SEUIL_BORD - SEUIL_FOND)))
                # Retire la part de fond mélangée dans le pixel d'anticrénelage
                r, g, b = (
                    max(0, min(255, round((c - f * (1 - alpha)) / alpha))) for c, f in zip((r, g, b), fond)
                )
            po[x, y] = (r, g, b, round(alpha * 255))
    return sortie


def cadrer(im, taille=TAILLE):
    boite = im.getbbox()
    objet = im.crop(boite)
    utile = round(taille * (1 - 2 * MARGE))
    echelle = utile / max(objet.size)
    objet = objet.resize((max(1, round(objet.width * echelle)), max(1, round(objet.height * echelle))), Image.LANCZOS)
    icone = Image.new("RGBA", (taille, taille), (0, 0, 0, 0))
    icone.paste(objet, ((taille - objet.width) // 2, (taille - objet.height) // 2), objet)
    return icone


def main():
    dossier = sys.argv[1]
    for entree in sys.argv[2:]:
        rendu, _, nom = entree.partition("=")
        im = Image.open(f"{RENDUS}/{rendu}_rendu.png").convert("RGBA")
        cadrer(detourer(im)).save(f"{dossier}/{nom or rendu}.png")
        print("icône :", nom or rendu)


if __name__ == "__main__":
    main()
