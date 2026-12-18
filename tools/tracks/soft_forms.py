"""Rebuild the shared scenery library with Blender 4.3 in background mode.
Run from the project root with blender -b -P tools/tracks/soft_forms.py
The GLB is the source of the reusable meshes. Export the workshop separately
by passing an absolute .blend file path after --.
"""
import bpy
from math import sin, cos, pi, tau, radians
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[2]
out = root/'assets/tracks/soft'
out.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
library = bpy.data.collections.new('Instanced profiles')
tram = bpy.data.collections.new('Frostlight gondola')
bpy.context.scene.collection.children.link(library)
bpy.context.scene.collection.children.link(tram)
mats = {}
def finish(obj, name, color=None, gloss=.36, weight=False):
    obj.name = obj.data.name = name
    for group in list(obj.users_collection):
        group.objects.unlink(obj)
    (tram if color else library).objects.link(obj)
    for face in obj.data.polygons:
        face.use_smooth = True
    if weight:
        wn = obj.modifiers.new('Keep panels planar','WEIGHTED_NORMAL')
        wn.weight = 55
        wn.keep_sharp = True
    if color:
        if color not in mats:
            m = bpy.data.materials.new(color)
            m.use_nodes = True
            shader = m.node_tree.nodes.get('Principled BSDF')
            rgb = tuple((int(color[i:i+2],16)/255.)**2.2 for i in (0,2,4))
            m.diffuse_color = (*rgb,1.)
            shader.inputs['Base Color'].default_value = m.diffuse_color
            shader.inputs['Roughness'].default_value = gloss
            mats[color] = m
        obj.data.materials.append(mats[color])
    return obj

def block(name, dims, radius, steps, pos=(0,0,0), color=None, angle=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    ob = bpy.context.object
    ob.dimensions = dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.rotation_euler.z = radians(angle)
    mod = ob.modifiers.new('Quarter-round','BEVEL')
    mod.width = radius
    mod.segments = steps
    mod.harden_normals = True
    return finish(ob,name,color,weight=True)

def shell(name, rows, color=None, gloss=.36):
    n = len(rows[0])
    faces = [(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j)
             for i in range(len(rows)-1) for j in range(n)]
    faces += [tuple(reversed(range(n))),tuple(range((len(rows)-1)*n,len(rows)*n))]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([v for row in rows for v in row],[],faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    finish(ob,name,color,gloss)
    for poly in list(mesh.polygons)[-2:]:
        poly.use_smooth = False
    return ob

def turn(name,n,profile):
    return shell(name,[[(r*cos(tau*i/n),r*sin(tau*i/n),z) for i in range(n)] for z,r in profile])

# Unit-size and origin match BoxMesh, SphereMesh and CylinderMesh in Godot.
block('Chamfer',(1,1,1),.115,2)
block('Cushion',(1,1,1),.16,4)
for name,n,rings in [('Crown',16,9),('Orb',28,15),('Globe',48,24)]:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=n,ring_count=rings)
    finish(bpy.context.object,name)
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2)
finish(bpy.context.object,'Bud')
turn('Drum',24,[(-.5,.916),(-.478,.978),(-.42,1),(.42,1),(.478,.978),(.5,.916)])
turn('Spire',20,[(-.5,.935),(-.48,.99),(-.432,1),(-.34,.943),(.39,.34),(.475,.24),(.5,.17)])
turn('Fir',16,[(-.5,.884),(-.457,.99),(-.375,1),(.405,.313),(.5,.20)])
turn('Peak',28,[(-.5,1),(-.08,.732),(.24,.51),(.397,.367),(.47,.27),(.495,.19),(.5,.104)])

# Each belt follows the same rounded footprint. Independent profile sections
# allow a rolled sill and a curved windscreen with different finishes.
def belt(name,profile,color,gloss=.36,steps=5):
    rings=[]
    for z,x,y,r in profile:
        row=[]
        for j,(dx,dy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
            for i in range(steps+1):
                a=(j+i/steps)*pi/2
                row.append((dx*(x-r)+r*cos(a),dy*(y-r)+r*sin(a),z))
        rings.append(row)
    shell(name,rings,color,gloss)
navy,blue,milk,gold,glass = '122044','2685e9','fff6dc','ffb731','193858'
belt('Keel',[(-12.05,2.8,4.1,1.25),(-11.87,3.33,4.62,1.48),(-11.37,3.85,5.1,1.53)],navy)
belt('Paint',[(-11.67,3.4,4.65,1.46),(-11.54,3.87,5.23,1.66),(-11.07,4.25,5.66,1.87),(-10.4,4.45,5.93,2.1),(-8.55,4.54,6.02,2.16),(-8.3,4.47,5.96,2.1)],blue,.23)
belt('Pinstripe',[(-10.98,4.31,5.74,1.95),(-10.79,4.38,5.84,2.04)],milk)
belt('Sill',[(-8.98,4.5,6.0,2.12),(-8.88,4.62,6.1,2.2),(-8.56,4.63,6.12,2.22),(-8.41,4.52,6,2.16)],milk)
belt('Visor',[(-8.55,4.49,5.95,2.11),(-7.92,4.55,6,2.2),(-6.05,4.42,5.89,2.15),(-4.52,4.,5.44,1.84)],glass,.19)
belt('Roof',[(-4.84,4.,5.45,1.88),(-4.67,4.42,5.81,2.2),(-4.41,4.44,5.85,2.22),(-4.03,4.2,5.56,2.13),(-3.63,3.55,4.91,1.91),(-3.42,2.52,3.82,1.52)],milk)
belt('RoofBand',[(-4.68,4.43,5.85,2.22),(-4.5,4.49,5.9,2.24)],gold)
for d in (-1,1):
    for i in (-1,1):
        block('Vista',(2.12,.58,3.17),.235,3,(1.2*i,5.84*d,-6.64),'ffe4a2')
        block('Lamp',(.92,.41,.49),.2,3,(2.15*i,5.97*d,-9.86),'fff4b7')
    for i in (-1,0,1):
        block('Panorama',(.62,2.09,3.16),.257,3,(4.36*d,2.39*i,-6.64),'ffcf76')
    for i in (-1,1):
        block('Door trim',(.21,.13,3.55),.058,2,(4.52*d,i*1.2,-6.7),milk)
    block('Mark',(.4,1.35,1.35),.19,3,(4.49*d,0,-9.84),milk).rotation_euler.x=pi/4
    block('Suspension',(.57,1.,3.12),.26,3,(.8*d,0,-1.99),navy)
    block('Rail',(.28,6.92,.23),.1,2,(2.3*d,0,-3.44),gold)
block('Shoe',(2.74,3.8,1.18),.47,3,(0,0,-.32),navy)
block('Cap',(2.86,2.72,.6),.27,3,(0,0,.15),gold)

bpy.ops.export_scene.gltf(filepath=str(out/'profiles.glb'),export_format='GLB',
    export_apply=True,export_yup=True,export_texcoords=False,export_animations=False)
# Spread the profile swatches out in the workshop file only.
for i,obj in enumerate(library.objects):
    obj.location = (14+(i%4)*5,(i//4)*5,-7)
    obj.scale = (1.8,1.8,1.8)
if '--' in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index('--')+1])
