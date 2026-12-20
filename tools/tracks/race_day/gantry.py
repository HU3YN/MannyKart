"""Blender 4.3. Run blender -b -t 3 -P tools/tracks/race_day/gantry.py
Designed at a 15.2 m half span. Blender -Y faces the starting grid.
"""
import bpy
import math
from math import pi, sin, cos, sqrt
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[3]
out = root / "assets/tracks/race_day/gantry.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
pieces = []
# Material ID is encoded as a first UV. COLOR_0 holds ray-cast occlusion.
NAVY, WHITE, BODY, GOLD, STEEL, LIGHT, INK = range(7)


def mesh(verts, faces, key, radius=0, segments=3):
    data = bpy.data.meshes.new("panel")
    data.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("panel", data)
    bpy.context.collection.objects.link(obj)
    pieces.append((obj, key))
    if radius:
        mod = obj.modifiers.new("Rolled edge", "BEVEL")
        mod.segments = segments
        mod.width = radius
        mod.limit_method = 'ANGLE'
        mod.angle_limit = .4
        for p in data.polygons:
            p.use_smooth = True
        wn = obj.modifiers.new("Panel normals", "WEIGHTED_NORMAL")
        wn.keep_sharp = True
    return obj


def plate(outline, y, depth, key, r=.05, segments=3):
    # Clockwise and counterclockwise outlines are both accepted.
    n = len(outline)
    if sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(outline, outline[1:]+outline[:1])) < 0:
        outline = outline[::-1]
    verts = [(x, y+d, z) for d in (-depth/2,depth/2) for x,z in outline]
    faces = [list(range(n)),list(reversed(range(n,2*n)))]
    faces += [[i,i+n,(i+1)%n+n,(i+1)%n] for i in range(n)]
    return mesh(verts, faces, key, r, segments)


def box(x,y,z,w,d,h,key,r=.06,lean=0):
    return plate([(x+a*w/2+b*lean,z+b*h/2) for a,b in
                  [(-1,-1),(1,-1),(1,1),(-1,1)]], y,d,key,r)


def crown(x):
    return 9.08-.0064*x*x


def arc(w, z, h, y, depth, key, radius):
    xs = [w*(i/16-1) for i in range(33)]
    panel = plate([(x,crown(x)+z-h/2) for x in xs]+
                  [(x,crown(x)+z+h/2) for x in reversed(xs)],y,depth,key,radius)
    return panel


def roundel(x,y,z,rad,depth,key,n=32):
    plate([(x+rad*cos(i*2*pi/n),z+rad*sin(i*2*pi/n)) for i in range(n)],
          y,depth,key,.035,2)


def star(x,y,z,rad,depth,key):
    plate([(x+rad*a,z+rad*b) for a,b in [(0,1),(.29,.32),(.94,0),(.29,-.32),
          (0,-1),(-.29,-.32),(-.94,0),(-.29,.32)]], y,depth,key,.04)


# Back-painted enamel, stepped lips and uninterrupted silhouette.
arc(15.94,0,3.25,0,1.71,WHITE,.28)
arc(15.74,0,2.91,0,1.92,BODY,.19)
arc(14.3,0,2.48,0,2.05,NAVY,.12)
arc(13.7,1.37,.12,0,1.98,LIGHT,.045)
arc(13.7,-1.37,.13,0,1.98,GOLD,.05)
# The lower signal cluster stays visible at low chase-camera angles.
box(0,0,6.97,8.4,1.32,1.61,NAVY,.33)
box(0,0,6.93,8.08,1.42,1.3,INK,.25)
for i in range(-2,3):
    roundel(i*1.5,-.72,6.91,.607,.24,STEEL)
    roundel(i*1.5,-.84,6.91,.532,.22,INK)
    roundel(i*1.5,.73,6.91,.49,.17,BODY,16)

for s in [-1,1]:
    x = s*15.2
    box(x,0,3.14,1.66,2.24,10.2,WHITE,.32)
    box(x,0,.52,2.,2.58,3.65,NAVY,.26)
    box(x,0,2.19,1.92,2.56,.41,GOLD,.12)
    box(x,0,4.23,1.21,2.37,3.74,BODY,.24)
    box(x,0,4.13,.34,2.47,2.96,LIGHT,.15)
    box(s*14.27,0,5.41,.86,1.45,3.27,STEEL,.1,-s*.69)
    box(s*14.2,0,5.64,.49,1.55,2.23,GOLD,.08,-s*.49)
    box(x,0,9.41,.15,.15,3.97,STEEL,.06)
    roundel(x,0,11.46,.17,.25,GOLD,16)
    for side in [-1,1]:
        for j in range(6):
            for k in range(3):
                if (j+k)%2:
                    continue
                p = 9.64 + j*.665 + k*.21
                plate([(s*(p+dx+.105*dz),crown(p+dx+.105*dz)+.64*(k-1)+dz*.32)
                       for dx,dz in [(-.333,-1),(.333,-1),(.333,1),(-.333,1)]],
                      side*1.035,.03,WHITE,0)
        for j in range(2):
            p = 8.26+j*.5
            box(s*p,side*1.05,crown(p),.28,.085,1.83,GOLD if j==0 else BODY,.032,s*.31)
        roundel(x,side*1.01,7.73,1.58,.42,NAVY,40)
        roundel(x,side*1.23,7.73,1.44,.19,GOLD,40)
        roundel(x,side*1.35,7.73,1.254,.16,BODY,40)
        star(x,side*1.48,7.73,1.1,.23,LIGHT)
        for j in range(3):
            p = 16.45+j*.09
            z = 7.24+j*.52
            plate([(s*p,z-.16),(s*(p+1.05+.41*j),z-.05),
                   (s*(p+1.34+.41*j),z+.33),(s*p,z+.18)],side*.82,.3,GOLD)
    for i in range(8):
        p = s*(5.1+i*.93)
        box(p,0,crown(p)-1.68,.56,.83,.19,LIGHT,.07)

# Build a true relief wordmark. Warp every character to follow the arch.
font = bpy.data.fonts.load(str(root/"assets/fonts/LilitaOne-Regular.ttf"))
for side in [-1,1]:
    for word, x, width, key in [("STARLIGHT",-3.19,8.83,LIGHT),("CIRCUIT",4.68,5.99,GOLD)]:
        curve = bpy.data.curves.new(word,'FONT')
        curve.body = word
        curve.font = font
        curve.resolution_u = 3
        curve.shear = .17
        curve.align_x = 'CENTER'
        curve.align_y = 'CENTER'
        curve.extrude = .043
        obj = bpy.data.objects.new(word,curve)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.update()
        data = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(obj,do_unlink=True)
        left,low = [min(v.co[i] for v in data.vertices) for i in range(2)]
        right,high = [max(v.co[i] for v in data.vertices) for i in range(2)]
        for v in data.vertices:
            u,vv,w = v.co
            xx = -side*(x+((u-left)/(right-left)-.5)*width)
            v.co = (xx,side*(1.14+w*2.4),crown(xx)+((vv-low)/(high-low)-.5)*1.52)
        obj = bpy.data.objects.new(word,data)
        bpy.context.collection.objects.link(obj)
        pieces.append((obj,key))

# Keep the bevel normals after batching all trim, metal, signage and lenses.
bpy.context.view_layer.update()
deps = bpy.context.evaluated_depsgraph_get()
verts, normals, faces, ids = [], [], [], []
for obj,key in pieces:
    data = bpy.data.meshes.new_from_object(obj.evaluated_get(deps))
    offset = len(verts)
    verts.extend(v.co.copy() for v in data.vertices)
    data.calc_loop_triangles()
    cn = data.corner_normals
    for tri in data.loop_triangles:
        faces.append([offset+i for i in tri.vertices])
        normals.extend(cn[i].vector.copy() for i in tri.loops)
    ids.extend([key]*len(data.vertices))
    bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.meshes.remove(data)
bvh = BVHTree.FromPolygons(verts,faces,all_triangles=True)
rays = []
for i in range(40):
    z = (i+.5)/40.
    a = 2.399963*i
    r = sqrt(1-z*z)
    rays.append(Vector((r*cos(a),r*sin(a),z)))


def bake(v,n):
    q = n.to_track_quat('Z','Y')
    start = v+n*.012
    shade = 0.
    for ray in rays:
        dist = bvh.ray_cast(start,q@ray,1.25)[3]
        if dist is not None:
            shade += 1.-dist/1.25
    return 1.-.68*shade/len(rays)


obj = mesh(verts,faces,0)
obj.name = "Starbridge"
data = obj.data
data.name = "Starbridge"
for f in data.polygons:
    f.use_smooth = True
data.normals_split_custom_set(normals)
colors = data.color_attributes.new(name="AO",type='BYTE_COLOR',domain='CORNER')
data.uv_layers.new(name="Palette")
uv = data.uv_layers.active.data
cache = {}
for loop,normal in zip(data.loops,normals):
    i = loop.vertex_index
    key = (i,normal.to_tuple(2))
    if key not in cache:
        cache[key] = bake(verts[i],normal)
    ao = cache[key]
    colors.data[loop.index].color = (ao,ao,ao,1)
    uv[loop.index].uv = ((ids[i]+.5)/8,.5)
print("Baked",len(cache)*len(rays),"rays for",len(faces),"triangles")
if "--" in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--")+1])
bpy.ops.export_scene.gltf(filepath=str(out),export_format="GLB",export_vertex_color='ACTIVE',
                          export_all_vertex_colors=True,export_materials='NONE',export_animations=False)
