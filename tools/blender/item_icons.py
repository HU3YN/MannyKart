"""Build and photograph the Manny Kart power-ups in Blender 4.3.
blender -b -t 4 --factory-startup --python-exit-code 1 -P tools/blender/item_icons.py
Use -- track-models to export the lightweight rocket and goo for racing.
Pass item keys after -- to render a subset. Set ITEM_STUDIO to save editable .blend files.
"""
import math
import os
import sys
from math import cos, sin, pi, tau
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "assets/ui/items"
OUT.mkdir(exist_ok=True, parents=True)
TRACK = "--" in sys.argv and "track-models" in sys.argv[sys.argv.index("--")+1:]
STUDIO = os.getenv("ITEM_STUDIO")
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 144
scene.cycles.max_bounces = 5
scene.cycles.use_denoising = False
scene.cycles.seed = 17
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 256
scene.render.resolution_percentage = 100
scene.render.image_settings.color_mode = 'RGBA'
scene.render.image_settings.file_format = 'PNG'
scene.view_settings.view_transform = 'Khronos PBR Neutral'
scene.world.use_nodes = True
scene.world.node_tree.nodes['Background'].inputs['Color'].default_value = (.43,.52,.77,1)
scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value = .68
materials = {}


def finish(obj, color, smooth=True):
    if color not in materials:
        metal, rough = {'gold':(.65,.24), 'chrome':(.74,.19), 'ink':(.08,.19),
                        'glass':(.24,.16), 'lemon':(.32,.22)}.get(color, (.11,.25))
        code = {'chrome':'d1e4ff', 'gold':'ffad16','ink':'100f32','glass':'123bb5',
                'lemon':'ffe421','milk':'fff7ee'}.get(color,color)
        mat = bpy.data.materials.new(color)
        mat.use_nodes = True
        shader = mat.node_tree.nodes.get("Principled BSDF")
        rgb = [int(code[i:i+2],16)/255 for i in (0,2,4)]
        shader.inputs["Base Color"].default_value = [v**2.2 for v in rgb] + [1]
        shader.inputs["Metallic"].default_value = metal
        shader.inputs["Roughness"].default_value = rough
        shader.inputs["Coat Weight"].default_value = .36
        shader.inputs["Coat Roughness"].default_value = .13
        materials[color] = mat
    obj.data.materials.append(materials[color])
    if smooth and obj.type == 'MESH':
        obj.data.polygons.foreach_set("use_smooth", [True]*len(obj.data.polygons))
    obj.parent = root
    return obj


def ball(p, scale, col):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16 if TRACK else 64, ring_count=9 if TRACK else 36, location=p)
    o = bpy.context.object
    o.scale = (scale,)*3 if isinstance(scale,(float,int)) else scale
    return finish(o,col)


def ring(p, r, thickness, col, rot=(0,0,0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thickness, major_segments=28 if TRACK else 96,
                                    minor_segments=8 if TRACK else 20, location=p, rotation=rot)
    return finish(bpy.context.object,col)


def mesh(name, vertices, faces, col, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices,[],faces)
    data.update()
    obj = bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    if bevel:
        mod = obj.modifiers.new('Rolled edge','BEVEL')
        mod.width = bevel
        mod.segments = 3 if TRACK else 6
        mod.harden_normals = True
        obj.modifiers.new('Polished faces','WEIGHTED_NORMAL')
    return finish(obj,col,not bevel)


def lathe(profile, col, flutes=0, bend=0):
    # Cross sections bottom to top, optional scalloped dessert mould.
    n = 32 if TRACK else 96
    vertices, faces = [], []
    for j,(z,r) in enumerate(profile):
        for i in range(n):
            a = i*tau/n
            radius = r*(1+flutes*cos(a*10))
            vertices.append((radius*cos(a)+bend*max(0,z)**2,radius*sin(a),z))
            if j:
                x = (j-1)*n+i
                y = (j-1)*n+(i+1)%n
                faces.append((x,y,y+n,x+n))
    return mesh('Shell',vertices,faces,col)


def badge(poly, y, depth, bevel, col):
    # A solid badge in the XZ plane, facing the camera.
    if sum(a*d-b*c for (a,b),(c,d) in zip(poly,poly[1:]+poly[:1])) < 0:
        poly = poly[::-1]
    pts = [(x,j,z) for j in (y-depth/2,y+depth/2) for x,z in poly]
    n = len(poly)
    faces = [tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j = (i+1)%n
        faces.append((i,i+n,j+n,j))
    return mesh("Enamel",pts,faces,col,bevel)


def tube(pts,r,col):
    curve = bpy.data.curves.new('Bend','CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = r
    curve.bevel_resolution = 8
    curve.use_fill_caps = True
    spline = curve.splines.new('POLY')
    spline.points.add(len(pts)-1)
    for point,p in zip(spline.points,pts):
        point.co = (*p,1.)
    obj = bpy.data.objects.new('Bend',curve)
    scene.collection.objects.link(obj)
    finish(obj,col)


def spark(x,y,z,r,col):
    badge([(x+r*(1 if i%2==0 else .37)*cos(i*pi/4),
            z+r*(1 if i%2==0 else .37)*sin(i*pi/4)) for i in range(8)],
          y, .45*r, .11*r,col)


def rocket():
    lathe([(-.67,0),(-.66,.26),(-.56,.37),(-.20,.48),(.18,.48),(.49,.41),(.58,.37),(.58,0)],'08c6f5')
    lathe([(.50,0),(.50,.41),(.65,.345),(.85,.21),(1.01,.053),(1.02,0)],'milk')
    ring((0,0,.52),.387,.047,'gold')
    ring((0,0,-.59),.329,.05,'chrome')
    lathe([(-.83,0),(-.83,.34),(-.79,.37),(-.64,.29),(-.63,0)],'ink')
    ring((0,0,-.80),.34,.047,'gold')
    for s in (-1,1):
        badge([(s*x,z) for x,z in [(.27,-.09),(.47,-.10),(.75,-.42),(.78,-.86),(.44,-.62),(.25,-.57)]],0,.23,.08,'f72b42')
    ring((0,-.466,.065),.224,.061,'gold',(pi/2,0,0))
    ball((0,-.478,.065),(.202,.09,.202),'glass')
    ball((-.069,-.564,.135),(.052,.016,.048),'milk')
    if TRACK:
        return  # The live trail and exhaust animate separately.
    lathe([(-1.36,0),(-1.13,.132),(-.99,.225),(-.79,.255),(-.76,0)],'ff6215')
    ball((0,-.145,-.975),(.148,.093,.237),'lemon')
    root.rotation_euler = (-.02,.68,-.19)


def goo():
    lathe([(-.56,0),(-.56,.42),(-.48,.66),(-.29,.81),(-.08,.83),(.17,.77),
           (.4,.61),(.59,.39),(.71,.22),(.78,.12),(.90,.025),(.91,0)],'8b37e9',bend=.38)
    for p,s in [((-.72,-.13,-.37),(.42,.38,.285)),((.72,.06,-.4),(.37,.43,.267)),
                ((.31,-.51,-.44),(.48,.38,.24)),((-.44,-.45,-.45),(.43,.365,.22))]:
        ball(p,s,'8b37e9')
    for sign in [-1,1]:
        x = sign*.265
        ball((x,-.71,.082),(.258,.152,.298),'milk')
        ball((x+.026,-.842,.086),(.135,.083,.19),'ink')
        ball((x-.014,-.922,.175),.043,'milk')
        ball((sign*.54,-.615,-.13),(.086,.045,.046),'fe77bd')
    ball((-.79,0,.67),.144,'b867ff')
    ball((-.98,0,.34),.072,'9754ff')
    root.rotation_euler = (.12,-.14,.075)


def jelly(mega=False):
    color = 'ff8809' if mega else '08e994'
    lathe([(-.6,0),(-.6,.74),(-.58,.84),(-.52,.89),(-.4,.90),(.29,.756),
           (.445,.68),(.51,.58),(.532,.34),(.54,0)],color,.046)
    lathe([(-.45,0),(-.45,.87),(-.404,.91),(-.32,.893),(-.307,.85),(-.32,0)],
          'ffe428' if mega else '94ffd1', .046)
    ring((0,0,-.57),.86,.079,'gold' if mega else '03a693')
    if mega:
        plus = [(-.12,.39),(.12,.39),(.12,.12),(.38,.12),(.38,-.12),(.12,-.12),
                (.12,-.39),(-.12,-.39),(-.12,-.12),(-.38,-.12),(-.38,.12),(-.12,.12)]
        badge(plus,-.838,.215,.047,'milk')
        badge([(-.405,.49),(-.54,.99),(-.23,.805),(0,1.17),(.23,.805),(.54,.99),(.405,.49)],0,.47,.055,'gold')
        for x in [-.52,0,.52]:
            ball((x,0,.99 if x else 1.16),.085,'lemon')
        ball((0,-.24,.758),(.122,.077,.135),'ff2351')
    else:
        for x in (-.285,.285):
            arrow = [(x+u,z) for u,z in [(-.21,.32),(.045,.32),(.255,0),(.045,-.32),(-.21,-.32),(0,0)]]
            badge(arrow,-.838,.204,.044,'milk')
    root.rotation_euler = (.13,-.16,.13)


def shield():
    ball((0,0,0),1.,'087ccd')
    for r,thick,col in [(.955,.06,'69fbff'),(.822,.034,'c4fbff')]:
        ring((0,-math.sqrt(1-r*r),0),r,thick,col,(pi/2,0,0))
    shape = [(-.613,.415),(0,.64),(.613,.415),(.55,-.18),(.33,-.495),
             (0,-.743),(-.33,-.495),(-.55,-.18)]
    badge(shape,-.856,.34,.072,'milk')
    badge([(x*.78,z*.78) for x,z in shape],-1.047,.086,.032,'159fff')
    spark(0,-1.14,0,.358,'milk')
    spark(.78,-.67,.706,.23,'lemon')
    root.rotation_euler = (.34,.03,.20)


def pulse():
    ball((0,0,0),.685,'ed1658')
    ring((0,-.439,0),.496,.07,'ff9f36',(pi/2,0,0))
    ball((0,-.575,0),(.452,.137,.452),'a30451')
    spark(0,-.735,0,.417,'milk')
    for s in (-1,1):
        for r in (.88,1.215):
            path = [(s*r*cos(a),0,r*sin(a)) for a in [i*.72/24 for i in range(-24,25)]]
            tube(path,.115,'ff4481')
            for p in [path[0],path[-1]]:
                ball(p,.115,'ff4481')
    root.rotation_euler = (.12,-.205,-.2)


def magnet():
    path = [(.699,0,.46)] + [(.699*cos(a),0,-.699*sin(a)-.15)
            for a in [pi*i/64 for i in range(65)]] + [(-.699,0,.46)]
    tube(path,.304,'08dcb6')
    for x in [-.699,.699]:
        for z,r,h,col in [(.65,.316,.45,'chrome'),(.454,.324,.108,'ink')]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=64,location=(x,0,z),radius=r,depth=h)
            o = finish(bpy.context.object,col)
            bevel = o.modifiers.new("Bevel",'BEVEL')
            bevel.width,bevel.segments = .035,5
            o.modifiers.new("Normals",'WEIGHTED_NORMAL')
    badge([(.326,1.29),(-.414,.333),(-.098,.33),(-.264,-.485),(.399,.587),(.111,.587)],-.39,.21,.047,'lemon')
    root.rotation_euler = (.015,.255,-.115)


def twin():
    for i in range(2):
        points = [(-.92,-.134),(0,.435),(.92,-.134),(.92,-.651),(0,-.11),(-.92,-.651)]
        z = .875*i-.308
        badge([(x,z+y) for x,y in points],0,.42,.085,'f34011' if i==0 else 'ff9b07')
        badge([(x*.904,z+y*.90) for x,y in points],-.195,.177,.062,'ff880c' if i==0 else 'ffe51c')
        badge([(x*.808,z+.085+y*.80) for x,y in points[:3]+[(.92,-.344),(0,.205),(-.92,-.344)]],-.278,.044,.02,'fff7c8')
    root.rotation_euler = (.05,.27,.27)


def mystery():
    path = [(.49*cos(a),0,.479+.45*sin(a)) for a in [pi-i*1.24*pi/46 for i in range(47)]]
    path += [(-.035,0,-.122),(-.035,0,-.233)]
    tube(path,.225,'gold')
    for p in [path[0],path[-1]]:
        ball(p,.225,'gold')
    ball((-.035,0,-.886),.275,'gold')
    root.rotation_euler = (.12,.135,.25)


def light(pos, power, color, size, height):
    bpy.ops.object.light_add(type='AREA',location=pos)
    obj = bpy.context.object
    obj.rotation_euler = (-Vector(pos)).to_track_quat('-Z','Y').to_euler()
    obj.data.shape = 'RECTANGLE'
    obj.data.size = size
    obj.data.size_y = height
    obj.data.energy = power
    obj.data.color = color


def export_track_model(key):
    # Convert materials to vertex colours and merge into a single draw surface.
    # Blender +Y becomes Godot -Z. The goo looks back at approaching traffic.
    root.rotation_euler = (-pi/2,0,0) if key == "rocket" else (0,0,0)
    if key == "rocket":
        root.scale = (.76,)*3
    else:
        root.scale = (1.,1.,.74)
        root.location.z = .47
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    vertices, triangles, colors, normals = [], [], [], []
    for obj in root.children:
        ev = obj.evaluated_get(graph)
        data = ev.to_mesh()
        transform = ev.matrix_world
        basis = transform.to_3x3().inverted().transposed()
        origin = len(vertices)
        vertices.extend(transform @ v.co for v in data.vertices)
        shader = data.materials[0].node_tree.nodes.get("Principled BSDF")
        colors.extend([tuple(shader.inputs["Base Color"].default_value)]*len(data.vertices))
        for tri in data.loop_triangles:
            if tri.area < 1e-9:
                continue
            triangles.append(tuple(origin+i for i in tri.vertices))
            normals.extend((basis @ data.corner_normals[i].vector).normalized() for i in tri.loops)
        ev.to_mesh_clear()
    geom = bpy.data.meshes.new(key)
    geom.from_pydata(vertices,[],triangles)
    geom.update()
    geom.polygons.foreach_set("use_smooth", [True]*len(triangles))
    geom.normals_split_custom_set(normals)
    attr = geom.color_attributes.new(name="Paint", type='FLOAT_COLOR', domain='POINT')
    for c,rgba in zip(attr.data, colors):
        c.color = rgba
    model = bpy.data.objects.new(key,geom)
    scene.collection.objects.link(model)
    bpy.ops.object.select_all(action='DESELECT')
    model.select_set(True)
    bpy.context.view_layer.objects.active = model
    folder = OUT.parents[1] / "models/items"
    folder.mkdir(parents=True, exist_ok=True)
    print(key, len(triangles), "triangles")
    bpy.ops.export_scene.gltf(filepath=str(folder/(key+".glb")),use_selection=True,
                              export_materials='NONE', export_vertex_color='ACTIVE',
                              export_active_vertex_color_when_no_material=True,
                              export_texcoords=False, export_animations=False)


def render(key, build):
    global root
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    root = bpy.data.objects.new(key,None)
    scene.collection.objects.link(root)
    build()
    if TRACK:
        export_track_model(key)
        return
    light((-3,-4,5),455,(1.,.934,.88),4,2)
    light((4,-3,2),240,(.72,.88,1),1.35,4)
    light((-1,2,3.5),585,(.85,.96,1),3,2)
    light((2,1,-2),132,(1,.463,.311),1,3)
    bpy.ops.object.camera_add(location=(0,-12,3))
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = (-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type = 'ORTHO'
    bpy.context.view_layer.update()
    # Measure the actual silhouette in camera space, not rotated bounding boxes.
    graph = bpy.context.evaluated_depsgraph_get()
    points = []
    for obj in root.children:
        evaluated = obj.evaluated_get(graph)
        transform = cam.matrix_world.inverted() @ evaluated.matrix_world
        points.extend(transform @ v.co for v in evaluated.to_mesh().vertices)
        evaluated.to_mesh_clear()
    low = Vector([min(p[i] for p in points) for i in range(2)])
    high = Vector([max(p[i] for p in points) for i in range(2)])
    cam.location += cam.rotation_euler.to_matrix() @ ((low+high)*.5).to_3d()
    cam.data.ortho_scale = max(high-low)/.91
    scene.render.filepath = str(OUT / (key+".png"))
    if STUDIO:
        bpy.ops.wm.save_as_mainfile(filepath=str(Path(STUDIO)/(key+".blend")),compress=True)
    bpy.ops.render.render(write_still=True)


builders = dict(rocket=rocket, goo=goo, jelly=jelly, shield=shield, mega=lambda: jelly(True),
                pulse=pulse, magnet=magnet, twin=twin, mystery=mystery)
selection = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else builders
for name in ('rocket', 'goo') if TRACK else selection:
    render(name, builders[name])
