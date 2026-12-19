"""Icônes d'objets sur fond transparent, pour l'interface du jeu."""
import sys
sys.path.insert(0, "/home/claude")
import bpy
import lowpoly
from lowpoly import Modele

sortie = sys.argv[sys.argv.index("--") + 1]
noms = sys.argv[sys.argv.index("--") + 2:]
for entree in noms:
    nom, _, couleur = entree.partition(":")
    m = Modele(nom)
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=f"/home/claude/livraison/modeles/{nom}.fbx")
    objs = [o for o in bpy.data.objects if o not in avant and o.type == "MESH"]
    for o in objs:
        for i, mt in enumerate(o.data.materials):
            cle = mt.name.split(".")[0]
            if couleur and cle == "Lingot":
                cle = couleur
            o.data.materials[i] = m.mat(cle)
    bpy.context.scene.render.film_transparent = True
    vue = "decor" if nom in ("Lingot", "QuartzTaille", "EclatAncien", "AcierLeger", "Debris", "TalismanDeChance") else "outil"
    lowpoly.rendu(objs, f"{sortie}/{nom}{('_' + couleur) if couleur else ''}.png", vue, taille=320)
    print("ICONE", nom, couleur)
