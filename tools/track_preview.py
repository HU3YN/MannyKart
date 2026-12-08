# Preview the Sunset Lagoon control points as a top-down image (dev tool only).
import math, sys
from PIL import Image, ImageDraw
# x, z, y(height), half-width
P = [
 (0,0,2,9),(0,-90,2,9),(-8,-170,4,9),(-50,-230,8,8.5),(-120,-250,12,8.5),(-190,-225,15,8.5),
 (-225,-165,17,8.5),(-215,-100,18,8),(-170,-70,17,8),(-130,-95,15,8),(-90,-120,13,8.5),
 (-50,-95,12,8.5),(-55,-45,11,8.5),(-110,-10,9,8.5),(-170,20,7,8.5),(-205,80,5,9),
 (-180,150,3,9),(-110,190,2,9),(-30,200,2,9),(50,185,3,9),(110,140,5,8.5),(128,80,6,8.5),(100,38,5,8.5),(55,42,4,8.5),(18,30,2,9),
]
def catmull(p0,p1,p2,p3,t):
    return tuple(0.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3) for a,b,c,d in zip(p0,p1,p2,p3))
pts=[]
n=len(P)
for i in range(n):
    for k in range(20):
        pts.append(catmull(P[i-1],P[i],P[(i+1)%n],P[(i+2)%n],k/20))
L=sum(math.dist((a[0],a[1]),(b[0],b[1])) for a,b in zip(pts,pts[1:]+pts[:1]))
print("length",L)
# min distance between non-adjacent parts
cum=[0]
for a,b in zip(pts,pts[1:]): cum.append(cum[-1]+math.dist((a[0],a[1]),(b[0],b[1])))
mind=1e9
for i in range(0,len(pts),3):
    for j in range(0,len(pts),3):
        d=abs(cum[i]-cum[j]); d=min(d,L-d)
        if d>60:
            dd=math.dist((pts[i][0],pts[i][1]),(pts[j][0],pts[j][1]))
            if dd<mind: mind=dd; best=(i,j)
print("min sep",mind,pts[best[0]][:2],pts[best[1]][:2])
img=Image.new("RGB",(800,800),"white"); d=ImageDraw.Draw(img)
S=1.4; ox=400; oz=380
for a,b in zip(pts,pts[1:]+pts[:1]):
    d.line([(ox+a[0]*S,oz+a[1]*S),(ox+b[0]*S,oz+b[1]*S)],fill=(int(a[2]*12),0,200-int(a[2]*8)),width=int(a[3]*2*S))
for i,p in enumerate(P): d.text((ox+p[0]*S,oz+p[1]*S),str(i),fill="black")
d.ellipse([ox-5,oz-5,ox+5,oz+5],fill="red")
img.save(sys.argv[1])
