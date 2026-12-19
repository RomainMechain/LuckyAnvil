"""Scènes de présentation pour l'icône et la miniature de Lucky Anvil.
Usage : python3 vitrine.py -- <icone|miniature> <sortie.png>
Rendu sur fond transparent ; le fond et le texte sont ajoutés ensuite (affiche.py).
"""
import sys
import random
from math import radians, pi, cos, sin
sys.path.insert(0, "/home/claude")
import bpy
from mathutils import Vector
from lowpoly import Modele

args = sys.argv[sys.argv.index("--") + 1:]
SCENE, SORTIE = args[0], args[1]
MODELES = "/home/claude/livraison/modeles"

m = Modele("Vitrine")
scene = bpy.context.scene


# ------------------------------------------------------------------ enclume héroïque
def enclume(m):
    m.cylindre("Ecorce", 0.95, 1.05, 1.2, (0, 0, 0.6), seg=9)
    m.cylindre("Bois_clair", 0.9, 0.9, 0.05, (0, 0, 1.22), seg=9)
    for a in range(0, 360, 72):
        x, y = cos(radians(a)), sin(radians(a))
        m.boite("Ecorce", (0.55, 0.32, 0.3), (x * 0.95, y * 0.95, 0.12), biseau=0.06, rot_z=a)
    m.boite("Fer_sombre", (1.45, 0.95, 0.3), (0, 0, 1.4), biseau=0.06)
    m.boite("Fer_sombre", (0.8, 0.6, 0.42), (0, 0, 1.76), biseau=0.04)
    m.boite("Fer_sombre", (2.0, 0.88, 0.42), (0, 0, 2.18), biseau=0.06)
    m.boite("Fer_clair", (1.9, 0.8, 0.04), (0, 0, 2.4), biseau=0.015)
    m.cylindre("Fer_sombre", 0.32, 0.02, 0, None, seg=8, debut=(0.98, 0, 2.24), fin=(1.95, 0, 2.32))
    m.boite("Fer_sombre", (0.32, 0.72, 0.34), (-1.12, 0, 2.2), biseau=0.05)
    # trèfle à quatre feuilles doré sur la face avant : la chance
    for dx, dz in ((0.09, 0.09), (-0.09, 0.09), (0.09, -0.09), (-0.09, -0.09)):
        m.caillou("Laiton", 0.1, (dx, -0.455, 2.18 + dz), echelle=(1, 0.25, 1), bruit=0.0, subdiv=1, sol=False)
    m.cylindre("Laiton", 0.02, 0.015, 0, None, seg=4, debut=(0, -0.455, 2.15), fin=(0.05, -0.455, 1.98))
    # étincelles au-dessus de l'enclume
    rnd = random.Random("etincelles")
    for _ in range(26):
        p = (rnd.uniform(-1.1, 1.1), rnd.uniform(-0.6, 0.6), 2.5 + rnd.uniform(0, 1.6))
        m.caillou("Braises", rnd.uniform(0.02, 0.05), p, bruit=0.0, subdiv=0, sol=False)


# ------------------------------------------------------------------ import des modèles
def importer(nom, loc, rot=(0, 0, 0), echelle=1.0, recolor=None):
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=f"{MODELES}/{nom}.fbx")
    nouveaux = [o for o in bpy.data.objects if o not in avant]
    racine = bpy.data.objects.new(f"R_{nom}", None)
    scene.collection.objects.link(racine)
    for o in nouveaux:
        if o.parent is None:
            o.parent = racine
        if o.type == "MESH":
            # remet les matières du jeu (émissions, transparences)
            for i, mt in enumerate(o.data.materials):
                cle = mt.name.split(".")[0]
                if recolor and cle in recolor:
                    cle = recolor[cle]
                o.data.materials[i] = m.mat(cle)
    racine.location = loc
    racine.rotation_euler = tuple(radians(a) for a in rot)
    racine.scale = (echelle,) * 3
    return racine


enclume(m)
# les deux armes cachées croisées au-dessus de l'enclume
importer("EpeeDeQuartz", (-0.12, -0.1, 3.3), rot=(0, 30, 0), echelle=0.95)
importer("LameAncienne", (0.12, 0.1, 3.3), rot=(0, -30, 0), echelle=0.95)

if SCENE == "miniature":
    importer("CristauxDeQuartz", (-3.3, 1.6, 0), rot=(0, 0, 20), echelle=1.1)
    importer("FilonDArgent", (-2.9, -0.6, 0), rot=(0, 0, -25), echelle=0.9)
    importer("FilonDeCuivre", (2.9, 1.5, 0), rot=(0, 0, 30), echelle=0.8)
    for i, (c, x) in enumerate((("Cuivre", 1.55), ("Fer_lame", 2.15), ("Argent", 1.85))):
        importer("Lingot", (x, -1.2 - 0.15 * (i % 2), 0.0 if i < 2 else 0.27), rot=(0, 0, 15 + i * 8),
                 echelle=1.0, recolor={"Lingot": c})
    importer("MarteauDuForgeron", (1.3, -0.4, 0.35), rot=(0, 28, -15), echelle=1.0)
    importer("PiocheAncienne", (-1.55, 0.35, 1.05), rot=(0, -30, 10), echelle=1.0)

# sol sombre qui reçoit les ombres
sol = bpy.data.meshes.new("Sol")
bpy.ops.mesh.primitive_circle_add(vertices=48, radius=9, fill_type="NGON", location=(0, 0, 0))
bpy.context.active_object.data.materials.append(m.mat("Pierre_sombre"))
bpy.context.active_object.is_shadow_catcher = True

# ------------------------------------------------------------------ lumière et caméra
monde = bpy.data.worlds.new("W")
scene.world = monde
monde.use_nodes = True
monde.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.05, 0.12, 1)
monde.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6


def lumiere(nom, type_, energie, loc, cible, couleur, taille=1.0):
    ld = bpy.data.lights.new(nom, type_)
    ld.energy = energie
    ld.color = couleur
    if type_ == "AREA":
        ld.size = taille
    lo = bpy.data.objects.new(nom, ld)
    lo.location = loc
    scene.collection.objects.link(lo)
    direction = Vector(cible) - Vector(loc)
    lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


lumiere("Cle", "AREA", 1100, (-4, -5, 6), (0, 0, 2), (1.0, 0.78, 0.55), 4)
lumiere("Contre_rose", "AREA", 700, (4, 3, 4), (0, 0, 2.5), (1.0, 0.45, 0.75), 3)
lumiere("Contre_turquoise", "AREA", 700, (-4, 3, 3.5), (0, 0, 2.5), (0.3, 0.9, 1.0), 3)
lumiere("Forge", "POINT", 350, (0, -0.4, 2.9), (0, 0, 0), (1.0, 0.45, 0.12))

cam_d = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam
if SCENE == "icone":
    cam_d.lens = 50
    cam.location = (0, -10.5, 3.9)
    cible = Vector((0, 0, 2.85))
    scene.render.resolution_x = scene.render.resolution_y = 1024
else:
    cam_d.lens = 35
    cam.location = (0.2, -15.5, 5.0)
    cible = Vector((0.2, 0, 2.45))
    cam_d.shift_x = -0.2
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1080
cam.rotation_euler = (cible - cam.location).to_track_quat("-Z", "Y").to_euler()

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.cycles.transmission_bounces = 8
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.render.filepath = SORTIE
bpy.ops.render.render(write_still=True)
print("RENDU", SORTIE)
