"""Bibliothèque commune pour les modèles low-poly du jeu de craft.

Chaque modèle est construit en pièces nommées par couleur, puis exporté
en FBX (une MeshPart par couleur) et rendu en PNG pour validation.
"""
import os
import random
from math import radians, sin, cos, pi

import bpy
import bmesh
from mathutils import Vector, Matrix

from export_roblox import export_par_couleur

# ---------------------------------------------------------------- palette
# Couleurs en espace linéaire (Blender). Une couleur = une pièce dans Roblox.
PALETTE = {
    "Manche":        ((0.34, 0.19, 0.09), 0.0, 0.75),
    "Bande":         ((0.18, 0.10, 0.05), 0.0, 0.85),
    "Bois_clair":    ((0.62, 0.42, 0.22), 0.0, 0.7),
    "Bois_sombre":   ((0.36, 0.22, 0.11), 0.0, 0.75),
    "Pierre":        ((0.38, 0.38, 0.40), 0.0, 0.85),
    "Pierre_sombre": ((0.11, 0.11, 0.13), 0.0, 0.9),
    "Corde":         ((0.72, 0.60, 0.38), 0.0, 0.9),
    "Cuivre":        ((0.90, 0.33, 0.08), 0.4, 0.3),
    "Fer":           ((0.24, 0.28, 0.35), 0.3, 0.5),
    "Feuillage":     ((0.12, 0.40, 0.10), 0.0, 0.8),
    "Feuillage_clair": ((0.30, 0.60, 0.14), 0.0, 0.8),
    "Ecorce":        ((0.28, 0.16, 0.08), 0.0, 0.9),
    "Cuivre_sombre": ((0.42, 0.15, 0.05), 0.35, 0.45),
    "Cuivre_clair":  ((1.0, 0.62, 0.35), 0.45, 0.25),
    "Lingot":        ((0.90, 0.33, 0.08), 0.4, 0.3),
    "Fer_lame":      ((0.36, 0.45, 0.56), 0.3, 0.42),
    "Fer_clair":     ((0.78, 0.85, 0.92), 0.35, 0.28),
    "Laiton":        ((0.80, 0.62, 0.30), 0.5, 0.35),
    "Argent":        ((0.86, 0.88, 0.92), 0.5, 0.25),
    "Argent_sombre": ((0.45, 0.48, 0.56), 0.5, 0.4),
    "Argent_clair":  ((0.97, 0.98, 1.0), 0.5, 0.15),
    "Tissu":         ((0.55, 0.06, 0.05), 0.0, 0.85),
    "Quartz":        ((0.95, 0.40, 0.70), 0.0, 0.12),
    "Braises":       ((1.0, 0.35, 0.05), 0.0, 0.5),
    "Pierre_noire":  ((0.035, 0.035, 0.045), 0.0, 0.55),
    "Turquoise":     ((0.10, 0.85, 0.75), 0.0, 0.3),
    "Bronze":        ((0.40, 0.29, 0.13), 0.5, 0.55),
    "Fer_sombre":    ((0.11, 0.12, 0.15), 0.4, 0.5),
    "Fer_noirci":    ((0.035, 0.04, 0.055), 0.25, 0.5),
    "Coeur":         ((1.0, 0.70, 0.88), 0.0, 0.3),
    "Lueur":         ((0.45, 0.75, 1.0), 0.0, 0.3),
    "Metal_chaud":   ((0.55, 0.12, 0.04), 0.4, 0.45),
    "Emplacements":  ((0.95, 0.75, 0.30), 0.3, 0.4),
    # hub (bâtiments)
    "Enduit":        ((0.80, 0.70, 0.52), 0.0, 0.9),
    "Tuile":         ((0.62, 0.17, 0.06), 0.0, 0.8),
    "Tuile_verte":   ((0.10, 0.45, 0.14), 0.0, 0.8),
    "Tuile_violette": ((0.30, 0.13, 0.62), 0.0, 0.8),
    "Toile_jaune":   ((1.0, 0.55, 0.03), 0.0, 0.85),
    "Vitre":         ((0.35, 0.60, 0.80), 0.1, 0.1),
    "Eau":           ((0.12, 0.50, 0.85), 0.0, 0.05),
    "Or":            ((1.0, 0.55, 0.05), 0.8, 0.25),
    "Ecran":         ((0.025, 0.015, 0.07), 0.0, 0.6),
    "Potion":        ((0.15, 0.85, 0.20), 0.0, 0.1),
    # nature
    "Feuillage_sombre": ((0.06, 0.26, 0.09), 0.0, 0.85),
    "Sapin":         ((0.05, 0.25, 0.16), 0.0, 0.85),
    "Sapin_clair":   ((0.12, 0.38, 0.22), 0.0, 0.85),
    "Sapin_sombre":  ((0.025, 0.15, 0.10), 0.0, 0.85),
    "Bouleau":       ((0.82, 0.79, 0.72), 0.0, 0.8),
    "Bouleau_marque": ((0.08, 0.07, 0.07), 0.0, 0.8),
    "Feuille_or":    ((0.85, 0.52, 0.08), 0.0, 0.8),
    "Feuille_or_clair": ((1.0, 0.72, 0.18), 0.0, 0.8),
    "Mousse":        ((0.20, 0.42, 0.10), 0.0, 0.95),
    "Pierre_claire": ((0.58, 0.58, 0.60), 0.0, 0.85),
    "Roche_ocre":    ((0.19, 0.10, 0.07), 0.0, 0.9),
    "Roche_ocre_claire": ((0.36, 0.20, 0.14), 0.0, 0.9),
    "Entaille":      ((0.88, 0.62, 0.32), 0.0, 0.7),
    "Entaille_1":    ((0.88, 0.62, 0.32), 0.0, 0.7),
    "Entaille_2":    ((0.95, 0.72, 0.42), 0.0, 0.7),
    "Fissure_1":     ((0.02, 0.02, 0.025), 0.0, 0.95),
    "Fissure_2":     ((0.02, 0.02, 0.025), 0.0, 0.95),
    "Fleur_bleue":   ((0.20, 0.30, 0.90), 0.0, 0.8),
    "Fleur_rose":    ((0.95, 0.35, 0.60), 0.0, 0.8),
    "Fleur_blanche": ((0.95, 0.95, 0.92), 0.0, 0.8),
    "Champi_lueur":  ((0.25, 0.65, 1.0), 0.0, 0.4),
    # village et vie
    "Paille":        ((0.80, 0.55, 0.16), 0.0, 0.95),
    "Paille_sombre": ((0.55, 0.35, 0.09), 0.0, 0.95),
    "Terre":         ((0.16, 0.09, 0.05), 0.0, 0.95),
    "Tuile_bleue":   ((0.10, 0.22, 0.48), 0.0, 0.8),
    "Tuile_rouge":   ((0.48, 0.07, 0.06), 0.0, 0.8),
    "Tissu_bleu":    ((0.08, 0.20, 0.60), 0.0, 0.85),
    "Tissu_vert":    ((0.08, 0.35, 0.14), 0.0, 0.85),
    "Lampe":         ((1.0, 0.72, 0.30), 0.0, 0.3),
    "Laine":         ((0.90, 0.88, 0.82), 0.0, 0.95),
    "Plume":         ((0.88, 0.50, 0.22), 0.0, 0.9),
    "Bec":           ((1.0, 0.50, 0.05), 0.0, 0.6),
    "Oeil":          ((0.01, 0.01, 0.01), 0.0, 0.3),
    "Peau_sombre":   ((0.10, 0.08, 0.08), 0.0, 0.8),
    "Aile_gauche":   ((0.95, 0.45, 0.10), 0.0, 0.7),
    "Aile_droite":   ((0.95, 0.45, 0.10), 0.0, 0.7),
    "Legume":        ((0.92, 0.30, 0.03), 0.0, 0.7),
    # Grande Enclume et objets porte-bonheur
    "Coeur_forge":   ((0.10, 0.05, 0.04), 0.0, 0.8),
    "Emeraude":      ((0.02, 0.50, 0.16), 0.1, 0.2),
}

TRANSMISSIONS = {"Quartz": 0.7, "Eau": 0.6, "Vitre": 0.5, "Potion": 0.6}

EMISSIONS_CACHES = {"Turquoise": ((0.15, 1.0, 0.85), 4.0), "Coeur": ((1.0, 0.45, 0.75), 6.0),
                    "Lueur": ((0.35, 0.7, 1.0), 3.0), "Metal_chaud": ((1.0, 0.25, 0.05), 1.2)}

EMISSIONS = {**EMISSIONS_CACHES, "Quartz": ((1.0, 0.30, 0.62), 0.3), "Argent_clair": ((0.9, 0.95, 1.0), 0.25), "Braises": ((1.0, 0.35, 0.05), 4.0), "Lampe": ((1.0, 0.65, 0.25), 3.0), "Champi_lueur": ((0.2, 0.6, 1.0), 3.0), "Emplacements": ((1.0, 0.75, 0.3), 0.6)}


class Modele:
    """Un modèle en cours de construction : une liste d'objets par pièce."""

    def __init__(self, nom):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.nom = nom
        self.scene = bpy.context.scene
        self.objets = []
        self.mats = {}
        random.seed(nom)

    # ---------------------------------------------------------- matériaux
    def mat(self, cle):
        if cle in self.mats:
            return self.mats[cle]
        rgb, metal, rough = PALETTE[cle]
        m = bpy.data.materials.new(cle)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*rgb, 1)
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        if cle in TRANSMISSIONS:
            b.inputs["Transmission Weight"].default_value = TRANSMISSIONS[cle]
            b.inputs["IOR"].default_value = 1.45
        if cle in EMISSIONS:
            col, force = EMISSIONS[cle]
            b.inputs["Emission Color"].default_value = (*col, 1)
            b.inputs["Emission Strength"].default_value = force
        self.mats[cle] = m
        return m

    def ajouter(self, bm, cle):
        me = bpy.data.meshes.new(cle)
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(cle, me)
        self.scene.collection.objects.link(ob)
        me.materials.append(self.mat(cle))
        for p in me.polygons:
            p.use_smooth = False
        self.objets.append(ob)
        return ob

    # ---------------------------------------------------------- formes
    def boite(self, cle, taille, pos, biseau=0.0, rot_z=0.0, rot_x=0.0):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=taille, verts=bm.verts)
        if biseau:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=biseau, segments=1, affect="EDGES")
        m = Matrix.Rotation(radians(rot_z), 4, "Z") @ Matrix.Rotation(radians(rot_x), 4, "X")
        bmesh.ops.transform(bm, matrix=Matrix.Translation(pos) @ m, verts=bm.verts)
        return self.ajouter(bm, cle)

    def cylindre(self, cle, r1, r2, h, pos, seg=8, debut=None, fin=None):
        bm = bmesh.new()
        if debut is not None:
            h = (Vector(fin) - Vector(debut)).length
        bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r1, radius2=r2, depth=h)
        if debut is not None:
            orienter(bm, debut, fin)
        else:
            bmesh.ops.translate(bm, vec=pos, verts=bm.verts)
        return self.ajouter(bm, cle)

    def caillou(self, cle, rayon, pos, echelle=(1, 1, 1), bruit=0.18, subdiv=1, sol=True):
        """Forme de roche facettée irrégulière."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=rayon)
        for v in bm.verts:
            v.co *= 1 + random.uniform(-bruit, bruit)
        bmesh.ops.scale(bm, vec=echelle, verts=bm.verts)
        bmesh.ops.translate(bm, vec=pos, verts=bm.verts)
        if sol:  # base plate posée au sol
            for v in bm.verts:
                v.co.z = max(v.co.z, 0.0)
        return self.ajouter(bm, cle)

    def cristal(self, cle, debut, fin, r, seg=6, base=0.25, aplati=0.75):
        bm = bmesh.new()
        L = (Vector(fin) - Vector(debut)).length
        bas = bm.verts.new((0, 0, -L / 2))
        haut = bm.verts.new((0, 0, L / 2))
        zr = -L / 2 + L * base
        anneau = [bm.verts.new((r * cos(2 * pi * i / seg), r * aplati * sin(2 * pi * i / seg), zr))
                  for i in range(seg)]
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((anneau[i], anneau[j], haut))
            bm.faces.new((anneau[j], anneau[i], bas))
        orienter(bm, debut, fin)
        return self.ajouter(bm, cle)

    def contour_extrude(self, cle, points_xz, epaisseur, y=0.0):
        """Extrude un contour 2D (plan XZ) sur l'axe Y."""
        bm = bmesh.new()
        avant = [bm.verts.new((x, y - epaisseur / 2, z)) for x, z in points_xz]
        arriere = [bm.verts.new((x, y + epaisseur / 2, z)) for x, z in points_xz]
        n = len(points_xz)
        faces = [bm.faces.new(avant), bm.faces.new(list(reversed(arriere)))]
        bmesh.ops.triangulate(bm, faces=faces)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((avant[i], avant[j], arriere[j], arriere[i]))
        return self.ajouter(bm, cle)

    def lame(self, cle, sections, z_pointe, dx_pointe=0.0):
        """Lame à section hexagonale. sections = [(z, demi_largeur, epaisseur, decalage_x)]."""
        bm = bmesh.new()
        anneaux = []
        for z, w, t, dx in sections:
            anneaux.append([bm.verts.new(v) for v in [
                (w + dx, 0, z), (0.35 * w + dx, t, z), (-0.35 * w + dx, t, z),
                (-w + dx, 0, z), (-0.35 * w + dx, -t, z), (0.35 * w + dx, -t, z)]])
        pointe = bm.verts.new((dx_pointe, 0, z_pointe))
        for a, b in zip(anneaux, anneaux[1:]):
            for i in range(6):
                j = (i + 1) % 6
                bm.faces.new((a[i], a[j], b[j], b[i]))
        for i in range(6):
            bm.faces.new((anneaux[-1][i], anneaux[-1][(i + 1) % 6], pointe))
        bm.faces.new(list(reversed(anneaux[0])))
        return self.ajouter(bm, cle)

    def anneau(self, cle, R, r, pos, axe="Z", seg=12, seg_section=4):
        """Tore low-poly (garde en anneau, bord de bouclier)."""
        bm = bmesh.new()
        grille = []
        for i in range(seg):
            a = 2 * pi * i / seg
            c = Vector((R * cos(a), R * sin(a), 0))
            n = c.normalized()
            grille.append([bm.verts.new(c + n * r * cos(2 * pi * k / seg_section + pi / seg_section)
                                        + Vector((0, 0, r * sin(2 * pi * k / seg_section + pi / seg_section))))
                           for k in range(seg_section)])
        for i in range(seg):
            a, b = grille[i], grille[(i + 1) % seg]
            for k in range(seg_section):
                l = (k + 1) % seg_section
                bm.faces.new((a[k], b[k], b[l], a[l]))
        rot = {"Z": Matrix.Identity(4), "Y": Matrix.Rotation(radians(90), 4, "X"),
               "X": Matrix.Rotation(radians(90), 4, "Y")}[axe]
        bmesh.ops.transform(bm, matrix=Matrix.Translation(pos) @ rot, verts=bm.verts)
        return self.ajouter(bm, cle)

    def convexe(self, cle, points):
        bm = bmesh.new()
        verts = [bm.verts.new(p) for p in points]
        bmesh.ops.convex_hull(bm, input=verts)
        return self.ajouter(bm, cle)

    def lame_detaillee(self, cle, cle_tranchant, sections, z_pointe, cle_gouttiere=None,
                       gouttiere=(0.0, 0.0), dx_pointe=None):
        """Lame à 10 facettes : plat central, biseaux, tranchants d'une autre couleur.
        sections = [(z, demi_largeur, epaisseur, decalage_x)]
        gouttiere = (z_debut, z_fin) : bande sombre au centre des deux faces."""
        def anneau(z, w, t, dx):
            return [(w + dx, 0, z), (0.6 * w + dx, 0.55 * t, z), (0.22 * w + dx, t, z),
                    (-0.22 * w + dx, t, z), (-0.6 * w + dx, 0.55 * t, z), (-w + dx, 0, z),
                    (-0.6 * w + dx, -0.55 * t, z), (-0.22 * w + dx, -t, z),
                    (0.22 * w + dx, -t, z), (0.6 * w + dx, -0.55 * t, z)]
        anneaux = [anneau(*s) for s in sections]
        pointe = (sections[-1][3] * 0.5 if dx_pointe is None else dx_pointe, 0, z_pointe)
        corps, tranch = bmesh.new(), bmesh.new()
        caches = {id(corps): {}, id(tranch): {}}

        def v(bm, co):
            c = caches[id(bm)]
            if co not in c:
                c[co] = bm.verts.new(co)
            return c[co]
        TR = {0, 4, 5, 9}
        for a, b in zip(anneaux, anneaux[1:]):
            for i in range(10):
                j = (i + 1) % 10
                bm = tranch if i in TR else corps
                bm.faces.new([v(bm, a[i]), v(bm, a[j]), v(bm, b[j]), v(bm, b[i])])
        der = anneaux[-1]
        for i in range(10):
            j = (i + 1) % 10
            bm = tranch if i in TR else corps
            bm.faces.new([v(bm, der[i]), v(bm, der[j]), v(bm, pointe)])
        corps.faces.new([v(corps, p) for p in reversed(anneaux[0])])
        self.ajouter(corps, cle)
        self.ajouter(tranch, cle_tranchant)
        if cle_gouttiere:
            z0, z1 = gouttiere
            # largeur et épaisseur interpolées le long de la lame
            def interp(z, k):
                for s0, s1 in zip(sections, sections[1:]):
                    if s0[0] <= z <= s1[0]:
                        f = (z - s0[0]) / (s1[0] - s0[0])
                        return s0[k] + (s1[k] - s0[k]) * f
                return sections[-1][k]
            for sy in (-1, 1):
                bm = bmesh.new()
                pts = []
                n = 6
                for i in range(n + 1):
                    z = z0 + (z1 - z0) * i / n
                    w = interp(z, 1) * 0.12 * (1 - 0.6 * (i / n) ** 3)
                    t = interp(z, 2) + 0.004
                    dx = interp(z, 3)
                    pts.append(((dx - w, sy * t, z), (dx + w, sy * t, z)))
                vs = [(bm.verts.new(a), bm.verts.new(b)) for a, b in pts]
                for (a0, b0), (a1, b1) in zip(vs, vs[1:]):
                    bm.faces.new((a0, b0, b1, a1))
                self.ajouter(bm, cle_gouttiere)

    def enroulement(self, cle, z0, z1, r, n=6, inclinaison=0.035):
        """Poignée enroulée de cuir : anneaux légèrement inclinés."""
        pas = (z1 - z0) / n
        for i in range(n):
            z = z0 + pas * (i + 0.5)
            self.cylindre(cle, r, r, 0, None, seg=7,
                          debut=(-inclinaison, 0, z - pas * 0.42), fin=(inclinaison, 0, z + pas * 0.42))

    def rivet(self, cle, pos, normale, r=0.04):
        p, n = Vector(pos), Vector(normale).normalized()
        self.cylindre(cle, r, r * 0.7, 0, None, seg=6, debut=p - n * 0.01, fin=p + n * 0.035)

    def contour_biseau(self, cle, points_xz, ep, y=0.0):
        """Comme contour_extrude, mais l'épaisseur dépend du point : ep(x, z) -> épaisseur."""
        bm = bmesh.new()
        avant = [bm.verts.new((x, y - ep(x, z) / 2, z)) for x, z in points_xz]
        arriere = [bm.verts.new((x, y + ep(x, z) / 2, z)) for x, z in points_xz]
        n = len(points_xz)
        faces = [bm.faces.new(avant), bm.faces.new(list(reversed(arriere)))]
        bmesh.ops.triangulate(bm, faces=faces)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((avant[i], avant[j], arriere[j], arriere[i]))
        return self.ajouter(bm, cle)

    def chaine(self, cle, points, rayons, seg=6):
        """Suite de cylindres le long d'une courbe (gardes courbes, pointes courbées)."""
        for p0, p1, r0, r1 in zip(points, points[1:], rayons, rayons[1:]):
            self.cylindre(cle, r0, r1, 0, None, seg=seg, debut=p0, fin=p1)

    def prisme_cristal(self, cle, base, sommet, r, seg=6, pointe=0.3):
        """Cristal naturel : prisme hexagonal terminé par une pointe."""
        b, s_ = Vector(base), Vector(sommet)
        coupe = b + (s_ - b) * (1 - pointe)
        self.cylindre(cle, r, r, 0, None, seg=seg, debut=b, fin=coupe)
        self.cylindre(cle, r, 0.0001, 0, None, seg=seg, debut=coupe, fin=s_)

    def convexe_biseaute(self, cle, points, biseau=0.03):
        bm = bmesh.new()
        verts = [bm.verts.new(p) for p in points]
        bmesh.ops.convex_hull(bm, input=verts)
        bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts, edges=bm.edges)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=biseau, segments=1, affect="EDGES")
        return self.ajouter(bm, cle)

    # ---------------------------------------------------------- formes organiques
    def par_normale(self, bm, seuils, defaut):
        """Répartit les faces d'une forme en plusieurs couleurs selon leur orientation : dessus éclairé,
        dessous à l'ombre. seuils = [(z_min_de_la_normale, cle)], du plus haut au plus bas."""
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        groupes = {}
        for f in bm.faces:
            cle = next((c for z, c in seuils if f.normal.z >= z), defaut)
            groupes.setdefault(cle, []).append([v.co.copy() for v in f.verts])
        bm.free()
        for cle, faces in groupes.items():
            sous, cache = bmesh.new(), {}
            for pts in faces:
                vs = []
                for co in pts:
                    k = (round(co.x, 5), round(co.y, 5), round(co.z, 5))
                    if k not in cache:
                        cache[k] = sous.verts.new(co)
                    vs.append(cache[k])
                try:
                    sous.faces.new(vs)
                except ValueError:
                    pass
            self.ajouter_tel_quel(sous, cle)

    def ajouter_tel_quel(self, bm, cle):
        """Comme ajouter, sans recalculer les normales (surface ouverte : le sens est déjà bon)."""
        me = bpy.data.meshes.new(cle)
        bm.normal_update()
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(cle, me)
        self.scene.collection.objects.link(ob)
        me.materials.append(self.mat(cle))
        self.objets.append(ob)
        return ob

    def feuillage(self, centre, rayon, echelle=(1, 1, 0.8), bruit=0.13, subdiv=2,
                  cles=("Feuillage_clair", "Feuillage", "Feuillage_sombre")):
        """Boule de feuillage bosselée : dessus clair, flancs, dessous sombre."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=rayon)
        bosses = [(Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized(),
                   random.uniform(0.5, 1)) for _ in range(7)]
        for v in bm.verts:
            n = v.co.normalized()
            b = max(max(0.0, n.dot(d) - 0.55) * f for d, f in bosses)
            v.co *= 1 + b * bruit * 3 + random.uniform(-bruit, bruit) * 0.4
        bmesh.ops.scale(bm, vec=echelle, verts=bm.verts)
        bmesh.ops.translate(bm, vec=centre, verts=bm.verts)
        self.par_normale(bm, [(0.42, cles[0]), (-0.25, cles[1])], cles[2])

    def tube(self, cle, points, rayons, seg=7, bruit=0.0, fermer=True):
        """Tube continu le long d'une courbe (tronc, branche, racine, corde)."""
        bm = bmesh.new()
        pts = [Vector(p) for p in points]
        anneaux = []
        for i, (p, r) in enumerate(zip(pts, rayons)):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            u = d.cross(Vector((0.0, 1.0, 0.0) if abs(d.y) < 0.9 else (1.0, 0.0, 0.0))).normalized()
            w = d.cross(u)
            anneaux.append([bm.verts.new(p + (u * cos(2 * pi * k / seg) + w * sin(2 * pi * k / seg))
                                         * r * (1 + random.uniform(-bruit, bruit))) for k in range(seg)])
        for a, b in zip(anneaux, anneaux[1:]):
            for k in range(seg):
                j = (k + 1) % seg
                bm.faces.new((a[k], a[j], b[j], b[k]))
        if fermer:
            bm.faces.new(anneaux[0])
            bm.faces.new(anneaux[-1])
        return self.ajouter(bm, cle)

    def roche(self, centre, echelle, n=22, biseau=0.05, sol=True,
              cles=("Pierre_claire", "Pierre", "Pierre_sombre"), graine=None):
        """Bloc de roche taillé : enveloppe convexe de points tirés sur un ellipsoïde aplati, arêtes
        biseautées, dessus clair et flancs plus sombres. Renvoie un arbre de rayons (pour `fissures`)."""
        from mathutils.bvhtree import BVHTree
        alea = random.Random(graine) if graine is not None else random
        bm = bmesh.new()
        c, e = Vector(centre), Vector(echelle)
        for _ in range(n):
            d = Vector((alea.gauss(0, 1), alea.gauss(0, 1), alea.gauss(0, 1))).normalized()
            k = alea.uniform(0.86, 1.06)
            # « superellipse » : plus carré qu'une boule
            d = Vector([(abs(x) ** 0.72) * (1 if x >= 0 else -1) for x in d]) * k
            p = c + Vector((d.x * e.x, d.y * e.y, d.z * e.z))
            if sol:
                p.z = max(p.z, 0.0)
            bm.verts.new(p)
        res = bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[g for g in res["geom_interior"] if isinstance(g, bmesh.types.BMVert)],
                         context="VERTS")
        bmesh.ops.dissolve_limit(bm, angle_limit=0.12, verts=bm.verts, edges=bm.edges)
        if biseau:
            # clamp_overlap + soudure : sans cela, les petites facettes produisent des aiguilles
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=biseau, segments=1, affect="EDGES", clamp_overlap=True)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=biseau * 0.4)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bvh = BVHTree.FromBMesh(bm)
        self.par_normale(bm, [(0.62, cles[0]), (-0.2, cles[1])], cles[2])
        return bvh

    def fissures(self, cle, bvh, centre, n=3, largeur=0.05, longueur=1.3, graine=1):
        """Fissures plaquées sur une roche : lignes brisées projetées sur sa surface."""
        alea = random.Random(graine)
        c = Vector(centre)
        bm = bmesh.new()
        for i in range(n):
            az = 2 * pi * i / n + alea.uniform(-0.4, 0.4)
            el = alea.uniform(0.7, 1.1)
            pts = []
            pas = 7
            for k in range(pas + 1):
                d = Vector((cos(az) * cos(el), sin(az) * cos(el), sin(el)))
                loc, nor, _, _ = bvh.ray_cast(c + d * 20, -d)
                if loc is not None:
                    pts.append((loc + nor * 0.012, nor))
                az += alea.uniform(-0.28, 0.28)
                el -= longueur / pas * alea.uniform(0.7, 1.2)
                if el < -0.1:
                    break
            for k in range(len(pts) - 1):
                (p0, n0), (p1, n1) = pts[k], pts[k + 1]
                d = (p1 - p0)
                if d.length < 1e-4:
                    continue
                f0 = 1 - k / max(len(pts) - 1, 1)
                f1 = 1 - (k + 1) / max(len(pts) - 1, 1)
                w0 = d.cross(n0).normalized() * largeur * (0.35 + f0 * 0.65)
                w1 = d.cross(n1).normalized() * largeur * (0.35 + f1 * 0.65) * (0.15 if k == len(pts) - 2 else 1)
                e0, e1 = n0 * 0.02, n1 * 0.02
                bas = [p0 - w0, p1 - w1, p1 + w1, p0 + w0]
                haut = [p0 - w0 * 0.5 + e0, p1 - w1 * 0.5 + e1, p1 + w1 * 0.5 + e1, p0 + w0 * 0.5 + e0]
                vb = [bm.verts.new(v) for v in bas]
                vh = [bm.verts.new(v) for v in haut]
                bm.faces.new(vh)
                bm.faces.new((vb[0], vb[1], vh[1], vh[0]))
                bm.faces.new((vb[2], vb[3], vh[3], vh[2]))
        return self.ajouter(bm, cle)

    def eclats_sur(self, bvh, centre, directions, faire):
        """Appelle faire(point, normale, i) là où chaque direction perce la surface de la roche."""
        c = Vector(centre)
        for i, d in enumerate(directions):
            d = Vector(d).normalized()
            loc, nor, _, _ = bvh.ray_cast(c + d * 20, -d)
            if loc is not None:
                faire(loc, nor, i)

    # ---------------------------------------------------------- sortie
    def terminer(self, dossier, origine=(0, 0, 0), vue="outil"):
        """Regroupe par couleur, place l'origine, exporte et fait le rendu."""
        bpy.ops.object.select_all(action="DESELECT")
        par_cle = {}
        for ob in self.objets:
            par_cle.setdefault(ob.data.materials[0].name, []).append(ob)
        finaux = []
        for cle, obs in par_cle.items():
            bpy.ops.object.select_all(action="DESELECT")
            for ob in obs:
                ob.select_set(True)
            bpy.context.view_layer.objects.active = obs[0]
            if len(obs) > 1:
                bpy.ops.object.join()
            ob = bpy.context.active_object
            ob.name = cle
            ob.data.transform(Matrix.Translation(-Vector(origine)))
            finaux.append(ob)
        tris = sum(len(p.vertices) - 2 for ob in finaux for p in ob.data.polygons)
        pieces = export_par_couleur(finaux, f"{dossier}/{self.nom}.fbx")
        rendu(finaux, f"{dossier}/{self.nom}_rendu.png", vue)
        print(f"MODELE {self.nom} : {tris} triangles, pièces {pieces}")
        return tris, pieces


def orienter(bm, debut, fin):
    """Place une forme construite le long de Z entre deux points."""
    debut, fin = Vector(debut), Vector(fin)
    d = fin - debut
    rot = d.normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation((debut + fin) / 2) @ rot, verts=bm.verts)


def manche_detaille(m, bas, haut, z_cuir, r=0.085, cle="Manche", embout="Cuivre_sombre"):
    """Manche en bois avec veines, poignée enroulée de cuir et embout de métal."""
    m.cylindre(cle, r, r * 0.9, 0, None, seg=7, debut=(0, 0, bas), fin=(0, 0, haut))
    for a, z0, z1 in ((0.3, bas + 0.5, haut - 0.3), (2.4, bas + 0.9, haut - 0.6), (4.3, bas + 0.4, haut - 0.9)):
            m.boite("Bois_sombre", (0.018, 0.018, z1 - z0),
                (cos(a) * r * 0.97, sin(a) * r * 0.97, (z0 + z1) / 2))
    m.enroulement("Bande", z_cuir[0], z_cuir[1], r + 0.022, n=6)
    m.cylindre(embout, r + 0.03, r + 0.02, 0, None, seg=7, debut=(0, 0, bas - 0.07), fin=(0, 0, bas + 0.1))



# -------------------------------------------------------------------- rendu
def rendu(objets, chemin, vue="outil", taille=int(os.environ.get("RENDU_TAILLE", "700"))):
    scene = bpy.context.scene
    racine = bpy.data.objects.new("Racine", None)
    scene.collection.objects.link(racine)
    for ob in objets:
        ob.parent = racine
    if vue == "outil":
        racine.rotation_euler = (radians(12), radians(-42), radians(18))
        elevation = 0
    elif vue == "icone":  # presque de face, un peu au-dessus
        racine.rotation_euler = (0, radians(6), radians(-24))
        elevation = 14
    else:  # décor : vue de trois quarts, un peu au-dessus
        racine.rotation_euler = (0, 0, radians(-30))
        elevation = 22
    bpy.context.view_layer.update()

    monde = bpy.data.worlds.get("W") or bpy.data.worlds.new("W")
    scene.world = monde
    monde.use_nodes = True
    fond = monde.node_tree.nodes["Background"]
    fond.inputs["Color"].default_value = (0.05, 0.06, 0.08, 1)
    fond.inputs["Strength"].default_value = 0.9

    def lumiere(nom, type_, energie, loc, rot, couleur=(1, 1, 1), t=1.0):
        ld = bpy.data.lights.new(nom, type_)
        ld.energy = energie
        ld.color = couleur
        if type_ == "AREA":
            ld.size = t
        lo = bpy.data.objects.new(nom, ld)
        lo.location = loc
        lo.rotation_euler = rot
        scene.collection.objects.link(lo)

    lumiere("Cle", "SUN", 4.5, (4, -4, 6), (radians(50), radians(15), radians(40)), (1.0, 0.96, 0.9))
    lumiere("Contre", "SUN", 1.5, (-3, 3, 3), (radians(-60), radians(-30), 0), (0.6, 0.75, 1.0))

    if vue == "icone":  # les icônes sont vues de face : lumière d'appoint côté caméra
        lumiere("Face", "SUN", 2.2, (0, -6, 2), (radians(70), 0, radians(-8)), (1.0, 0.97, 0.92))

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam = bpy.data.objects.new("Cam", cam_d)
    cam.rotation_euler = (radians(90 - elevation), 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    bpy.context.view_layer.update()
    # cadrage automatique sur la boîte englobante
    pts = [ob.matrix_world @ Vector(c) for ob in objets for c in ob.bound_box]
    centre = sum(pts, Vector()) / len(pts)
    direction = cam.matrix_world.to_3x3() @ Vector((0, 0, 1))
    cam.location = centre + direction * 30
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    loc = [inv @ p for p in pts]
    xs, ys = [p.x for p in loc], [p.y for p in loc]
    largeur = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.15
    cam_d.ortho_scale = largeur
    cam_d.shift_x = (max(xs) + min(xs)) / 2 / largeur
    cam_d.shift_y = (max(ys) + min(ys)) / 2 / largeur

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(os.environ.get("RENDU_SAMPLES", "48"))
    scene.cycles.use_denoising = True
    scene.render.resolution_x = taille
    scene.render.resolution_y = taille
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = os.environ.get("RENDU_TRANSPARENT") == "1"
    scene.render.filepath = chemin
    bpy.ops.render.render(write_still=True)
