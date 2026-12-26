"""Recadre et centre des rendus à fond transparent (outils/blender/icones_ui.py) en icônes 320x320
(ICONE_TAILLE=640 pour les grandes images de la boutique).

Usage (Pillow requis) : python outils/recadrer_icones.py <dossier_rendus> <dossier_sortie> Nom[=NomIcone] ...
"""

import os
import sys

from PIL import Image

from rendus_vers_icones import cadrer


def main():
    rendus, sortie = sys.argv[1:3]
    taille = int(os.environ.get("ICONE_TAILLE", "320"))
    for entree in sys.argv[3:]:
        rendu, _, nom = entree.partition("=")
        cadrer(Image.open(f"{rendus}/{rendu}_rendu.png").convert("RGBA"), taille).save(f"{sortie}/{nom or rendu}.png")
        print("icône :", nom or rendu)


if __name__ == "__main__":
    main()
