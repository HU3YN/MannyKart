"""Run blender -b -P tools/drivers/tailor.py from the project root (Blender 4.3).
Re-cut the eight original suits into jointed models. Source assets are read only.
"""
from pathlib import Path
from math import cos, sin, tau
import bpy
from mathutils import Vector

# Shoulder offset and height, sleeve radius, piping, secondary trim, head scale.
PROFILES = {
    "juke":   (.162,.399,.062,"fff0ce","232941",1.10),
    "vela":   (.134,.356,.056,"7be8cb","ffd07a",1.07),
    "brick":  (.220,.433,.088,"ffbf35","542795",1.10),
    "riva":   (.148,.356,.058,"fff4db","1488a8",1.075),
    "sorrel": (.168,.394,.062,"fff2d1","15385c",1.09),
    "pella":  (.129,.392,.055,"f3485b","fff5df",1.08),
    "marlo":  (.178,.384,.063,"ffcb3a","fff2d1",1.10),
    "cedar":  (.219,.436,.078,"fff4da","ffc963",1.11),
}


def reparent(obj, parent):
    world = obj.matrix_world.copy()
    obj.parent = parent
    obj.matrix_world = world


def pivot(label, at, parent):
    node = bpy.data.objects.new(label, None)
    bpy.context.collection.objects.link(node)
    node.parent = parent
    node.location = at
    bpy.context.view_layer.update()
    return node


def tint(m, rgb):
    rgba = [pow(int(rgb[i:i+2],16) / 255., 2.2) for i in (0,2,4)] + [1]
    m.diffuse_color = rgba
    m.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = rgba


def paint(rgb):
    mat = bpy.data.materials.new("fabric_" + rgb)
    mat.use_nodes = True
    tint(mat, rgb)
    return mat


def sleeve(parent, profile, cloth):
    # One continuous surface with rounded overlap at the elbow and raised racing stripes.
    n = 14
    verts = [(r*cos(tau*j/n), y, r*sin(tau*j/n)) for y,r,_ in profile for j in range(n)]
    faces = []
    for i in range(len(profile)-1):
        for k in range(n):
            a, b = i*n+k, i*n+(k+1)%n
            faces.append((a,a+n,b+n,b))
    mesh = bpy.data.meshes.new("Knit")
    mesh.from_pydata(verts, [], faces)
    for m in cloth:
        mesh.materials.append(m)
    for poly in mesh.polygons:
        poly.material_index = profile[poly.index//n][2]
        poly.use_smooth = True
    obj = bpy.data.objects.new("Panel", mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent


def patch(surface, x, z, radius, mat):
    start = surface.matrix_world.inverted() @ Vector((x, .7, z))
    ok, p, normal, _ = surface.ray_cast(start, Vector((0,-1,0)))
    if not ok:
        return
    center = surface.matrix_world @ (p + normal*.001)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=5, location=center)
    obj = bpy.context.object
    obj.name = "Freckle"
    obj.rotation_euler = normal.to_track_quat('Y','Z').to_euler()
    obj.scale = (radius, .0028, radius*.78)
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    bpy.context.view_layer.update()
    reparent(obj, surface.parent)


def seam(hat, parent, material, x, width):
    # Project narrow ribbon edges onto the crown, including the back of the cap.
    points = []
    for i in range(33):
        angle = (i/32-.5)*3.02
        direction = Vector((0,sin(angle),cos(angle)))
        row = []
        for edge in (-1,1):
            start = Vector((x+edge*width,0,0)) + direction
            ok, p, normal, _ = hat.ray_cast(start, -direction)
            if ok:
                row.append(hat.matrix_world @ (p + normal*.0026))
        if len(row)==2:
            points.extend(row)
    mesh = bpy.data.meshes.new("Inlay")
    mesh.from_pydata(points, [], [(i,i+1,i+3,i+2) for i in range(0,len(points)-2,2)])
    mesh.materials.append(material)
    obj = bpy.data.objects.new("Inlay", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.update()
    reparent(obj,parent)


def build(key, params):
    x, height, r, bright, trim, size = params
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(Path("assets/models/racers",key+".glb").resolve()))
    nodes = bpy.data.objects
    root, head = nodes["Racer"], nodes["Head"]
    cloth = [nodes["Sleeves"].active_material,paint(bright),paint(trim)]
    if key == "vela":
        for name, rgb in [("skin_fur_lilac","434985"),("glow_lime","ffd76e"),
                          ("fabric_lime","6ce2cb"),("fabric_indigo","29466e")]:
            tint(bpy.data.materials[name],rgb)
        tint(bpy.data.materials["eye_iris_f2b544"], "c27830")
    if key == "juke":
        tint(bpy.data.materials["eye_iris_6fcf4a"], "359474")
    if key in ("juke","brick","pella"):
        hat = nodes[{"juke":"CapCrown","brick":"Cap","pella":"Beanie"}[key]]
        seam(hat, head, cloth[1], -.075, .012)
        seam(hat, head, cloth[1], -.045, .005)
    # The jacket can rotate at the waist without shifting the seat or the boots.
    jacket = pivot("Wob_Jacket",(0,0,.12),root)
    for obj in list(nodes["Body"].children):
        if obj.name=="Sleeves" or (key=="juke" and obj.name.startswith("tor")):
            nodes.remove(obj, do_unlink=True)
        elif not obj.name.startswith(("Legs","Boot","Pelvis","Glove","Wob_Tail")):
            reparent(obj,jacket)
    reparent(head,jacket)
    for side, d in [('L',-1),('R',1)]:
        hand = pivot("Wob_Palm"+side,(.13*d,.50,.46),root)
        for suffix in ["","_cuff"]:
            reparent(nodes["Glove_"+side+suffix],hand)
        shoulder = pivot("Wob_Upper"+side,(x*d,.01,height),root)
        elbow = pivot("Wob_Lower"+side,(x*d,.30,height),root)
        sleeve(shoulder,[(-r,.001,0),(-r*.78,r*.78,0),(-r*.42,r*1.12,0),(0,r*1.22,0),
                         (.063,r*1.18,1),(.082,r*1.18,0),(.094,r*1.17,1),(.102,r*1.17,0),
                         (.19,r*.99,0),(.285,r*.9,0),(.31,r*.65,0),(.33,.001,0)],cloth)
        sleeve(elbow,[(-.052,.001,0),(-.038,r*.71,0),(-.017,r*.95,0),(0,r,0),
                      (.065,r*1.02,0),(.136,r*.92,2),(.165,r*.92,1),(.175,r*.91,0),
                      (.218,r*.81,0),(.26,.001,0)],cloth)
        eye = nodes["Eye_"+side]
        eye.scale *= 1.035
        pupils = {v for poly in eye.data.polygons
                  if eye.data.materials[poly.material_index].name.startswith("eye_pupil")
                  for v in poly.vertices}
        if pupils:
            center = sum((eye.data.vertices[i].co for i in pupils),Vector()) / len(pupils)
            for index in pupils:
                v = eye.data.vertices[index]
                v.co = center + (v.co-center)*1.14
        # Soften the upper eyelid and give the cheeks a warm, off-white spot pattern.
        nodes["Brow_"+side].location.z += .008
        if key in ("juke","vela","sorrel","cedar","marlo","pella"):
            ink = paint("f39e87" if key in ("pella","vela") else "ffe1bc")
            for u,v,rad in [(0,0,.012),(.023,.016,.008),(.03,-.009,.006)]:
                patch(nodes["Face"],d*(abs(eye.location.x)+.035+u),eye.matrix_world.translation.z-.083+v,rad,ink)
    head.scale = (size,size,size*1.018)
    head.location.z += .012
    # Preserve face topology. Spend fewer triangles on boots and cuff interiors.
    for obj in list(bpy.context.scene.objects):
        if obj.type!='MESH' or len(obj.data.polygons)<100 or obj.name.startswith('Panel'):
            continue
        ratio = .76
        if obj.name.startswith(("Eye","Face","Mouth","Muzzle","Brow")):
            ratio = .97
        elif obj.name.startswith(("Boot","Glove","Pelvis","Legs")):
            ratio = .47
        elif obj.name.startswith(("Wob_Gill","Wob_Tail","Wob_Wings")):
            ratio = .62
        obj.modifiers.new("Budget", "DECIMATE").ratio = ratio
    out = Path('assets/drivers',key)
    out.mkdir(parents=True,exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str((out/'pit.glb').resolve()), export_format="GLB",
                              export_apply=True,export_texcoords=False,export_animations=False)


for name, profile in PROFILES.items():
    build(name,profile)
