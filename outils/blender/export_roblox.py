"""Export FBX pour Roblox : une MeshPart par couleur (matériau).

Chaque pièce porte le nom de son matériau (Lame, Garde, Cuir...),
pour qu'un script Roblox puisse la retrouver et la recolorer.
"""
import bpy


def export_par_couleur(objets, chemin):
    scene = bpy.context.scene
    # libère les noms pris par les objets sources
    anciens = {ob: ob.name for ob in objets}
    for ob in objets:
        ob.name = "_src_" + ob.name
    # on travaille sur des copies pour ne pas toucher au modèle de rendu
    copies = []
    for ob in objets:
        c = ob.copy()
        c.data = ob.data.copy()
        c.parent = None
        c.matrix_world = ob.matrix_basis.copy()
        scene.collection.objects.link(c)
        copies.append(c)

    pieces = []
    for c in copies:
        bpy.ops.object.select_all(action="DESELECT")
        c.select_set(True)
        bpy.context.view_layer.objects.active = c
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="MATERIAL")
        bpy.ops.object.mode_set(mode="OBJECT")
        pieces += list(bpy.context.selected_objects)

    for p in pieces:
        # on retire les matériaux non utilisés par la pièce
        utilises = {poly.material_index for poly in p.data.polygons}
        nom = p.data.materials[min(utilises)].name
        for i in reversed(range(len(p.data.materials))):
            if i not in utilises:
                p.data.materials.pop(index=i)
        for poly in p.data.polygons:
            poly.material_index = 0
        p.name = nom
        p.data.name = nom

    bpy.ops.object.select_all(action="DESELECT")
    for p in pieces:
        p.select_set(True)
    bpy.ops.export_scene.fbx(filepath=chemin, use_selection=True,
                             axis_forward="-Z", axis_up="Y", apply_unit_scale=True,
                             mesh_smooth_type="FACE")
    noms = sorted(p.name for p in pieces)
    for p in pieces:
        bpy.data.objects.remove(p, do_unlink=True)
    for ob, nom in anciens.items():
        ob.name = nom
    print("PIECES", noms)
    return noms
