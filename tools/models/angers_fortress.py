"""Château d'Angers, état actuel. Relevé en plan sur l'orthophoto IGN.

L'extrait de travail couvre x [-600,-300], z [-3030,-2760] dans le repère
geo.City("angers"), sur une grille de 25 cm orientée nord. Les coordonnées
de numérisation ci-dessous se convertissent donc sans rotation ni ajustement.

Sources visuelles (consultées pour la géométrie, aucune photo redistribuée) :
https://data.geopf.fr/wms-r/wms (ORTHOIMAGERY.ORTHOPHOTOS, IGN)
https://commons.wikimedia.org/wiki/File:Aerial_image_of_Ch%C3%A2teau_d%27Angers_(view_from_the_southeast).jpg
https://commons.wikimedia.org/wiki/File:Angers_Castle_R05.jpg
https://commons.wikimedia.org/wiki/File:Chateau_angers_plan.png
https://fr.wikipedia.org/wiki/Ch%C3%A2teau_d%27Angers#Architecture
Les élévations et ouvertures sont interprétées à partir des vues publiques.
"""
import math
import numpy as np
from shapely.geometry import Polygon
from archkit import Wall, arch_pointed, arch_round, wall_with_openings, hip_roof, rect
from meshkit import UP, norm, v3

RUBBLE = "pierre_taille#716c5b"
ROCK = "pierre_taille#5d584b"
TUFF = "facade_tuffeau#afa084"
LOGIS = "facade_tuffeau#bdb19a"
SLATE = "toiture#445059"
PAVING = "paves_granit#c2af93"
GRASS = "gazon#586745"
HEDGE = "gazon#344934"
IRON = "lm_ferronnerie"
SHADOW = "lm_menuiserie_sombre"
GLASS = "lm_vitrail"

# Seventeen independent towers between the northern and western river corners.
# Measurements are the centres of their terraces rather than the foot of the talus.
TOWERS = [(694,150),(762,226),(836,309),(876,354),(948,429),(1010,506),
          (1082,586),(1027,682),(952,805),(885,797),(754,776),(646,755),
          (533,742),(439,680),(349,618),(250,556),(166,493)]
RADIUS = [6.8,6.0,5.6,5.5,6.0,6.0,6.4,5.8,6.6,6.4,6.25,6.15,5.95,6.0,5.95,6.0,6.15]
CREST = [27.5,18.3,18.9,18.9,18.1,18.0,18.4,18.0,21.3,21.3,18.5,18.1,17.4,16.9,16.3,15.9,15.6]


def survey(p):
    return np.array([-600.0 + p[0]*.25, -3030.0 + p[1]*.25])


def p3(p, y):
    return v3(p[0], y, p[1])


def flat(k, pts, y, mat):
    k.poly([p3(p,y) for p in pts], mat, UP)


def axis_ring(c, along, half_length, half_width):
    t = norm(np.asarray(along,float))
    n = np.array([-t[1],t[0]])
    return [c+t*a+n*b for a,b in [(-half_length,-half_width),(half_length,-half_width),
                                   (half_length,half_width),(-half_length,half_width)]]


def bar(k, a, b, y0, y1, width, material):
    d=b-a
    k.box(p3((a+b)*.5,(y0+y1)*.5),(np.linalg.norm(d),y1-y0,width),material,
          yaw=math.atan2(d[1],d[0]))


def cylinder_skin(k, c, profile, segments, rotation=0):
    """Ring strips retain the batter and material joints at all three LODs."""
    theta=np.arange(segments+1)*math.tau/segments+rotation
    circle=np.column_stack([np.cos(theta),np.sin(theta)])
    for (r0,y0,_),(r1,y1,m) in zip(profile,profile[1:]):
        if abs(y1-y0)<.0001:continue
        pos=[];normals=[];uv=[];idx=[]
        rise=r0-r1
        for radius,y in [(r0,y0),(r1,y1)]:
            for j,d in enumerate(circle):
                pos.append(p3(c+radius*d,y))
                normals.append(norm(v3(d[0],rise/(y1-y0),d[1])))
                uv.append([j/segments*math.tau*radius,y])
        for j in range(segments):
            n=j+segments+1
            idx+= [(j,n,j+1),(j+1,n,n+1)]
        k.mesh(pos,idx,m,normals,uv)


def tower(k, city, i, c, outward):
    r,top=RADIUS[i],CREST[i]
    foot=min(city.ground(*(c+v*r)) for v in [outward,np.array([outward[1],-outward[0]]),-outward])-1.25
    # Gate towers of the Porte des Champs have a larger expanse of limestone.
    lower=top-(12.2 if i in (8,9) else 13.9)
    profile=[(r+1.6,min(foot,lower-1.6),ROCK),(r,lower,ROCK)]
    y=lower
    if i in (8,9):
        y=top-7.9
        profile.append((r,y,TUFF))
    j=0
    while y<top-.28:
        height=(1.68,.44,1.31,.43,1.81,.50)[j%6]
        y=min(top-.28,y+height)
        profile.append((r,y,RUBBLE if j%2==0 else TUFF));j+=1
    profile+=[(r+.065,top-.12,RUBBLE),(r+.09,top+.035,TUFF)]
    for lod,segments in [(0,48),(1,28),(2,16)]:
        k.lod=(lod,lod)
        cylinder_skin(k,c,profile,segments)
        ring=[c+(r+.09)*np.array([math.cos(j*math.tau/segments),math.sin(j*math.tau/segments)]) for j in range(segments)]
        flat(k,ring,top+.04,"paves_granit#968977")
        # A low continuous wall around the artillery platform, with the path inset.
        inset=[c+(point-c)*.91 for point in ring]
        for j,a in enumerate(ring):
            b=ring[(j+1)%segments];aa,bb=inset[j],inset[(j+1)%segments]
            k.quad(p3(a,top),p3(b,top),p3(b,top+.51),p3(a,top+.51),RUBBLE,p3(a-c,0))
            k.quad(p3(aa,top+.51),p3(bb,top+.51),p3(b,top+.51),p3(a,top+.51),TUFF,UP)
            k.quad(p3(aa,top+.04),p3(bb,top+.04),p3(bb,top+.51),p3(aa,top+.51),RUBBLE,p3(c-aa,0))
    k.lod=(0,1)
    angle=math.atan2(outward[1],outward[0])
    for a,h,w in [(0,top-5.3,.28),(-.83,top-8.8,.24),(.89,top-3.1,.38)]:
        n=np.array([math.cos(angle+a),math.sin(angle+a)]);t=np.array([-n[1],n[0]])
        p=c+n*(r+.035)
        bar(k,p-t*(w+.46)*.5,p+t*(w+.46)*.5,h-.24,h+1.75,.12,TUFF)
        p+=n*.071
        bar(k,p-t*w*.5,p+t*w*.5,h,h+1.55,.055,SHADOW)
    k.lod=(0,2)


def curtain(k,a,b,top,interior,city,gate=False):
    """Plain schist curtain and internal walk. Monumental passages remain open."""
    t=norm(b-a);n=np.array([-t[1],t[0]])
    if np.dot(n,interior-(a+b)*.5)<0:n=-n
    a,b=a+n*1.7,b+n*1.7
    low=min(city.ground(*a),city.ground(*b),8.0)-1.4
    front=Wall(a,b,-n)
    details=[]
    if gate:
        gate_y=9.7
        details=[arch_pointed(front.L/2-2.05,front.L/2+2.05,gate_y,gate_y+4.9)]
        # Open the wall all the way through at the entrance. The dark infill is a recessed oak gate.
        wall_with_openings(k,front,low,top,details,RUBBLE,depth=2.9,reveal=TUFF,inner='lm_bois')
    else:
        k.quad(p3(a,low),p3(b,low),p3(b,top),p3(a,top),RUBBLE,p3(-n,0))
    ai,bi=a+n*3.1,b+n*3.1
    k.quad(p3(ai,8),p3(bi,8),p3(bi,top-.62),p3(ai,top-.62),RUBBLE,p3(n,0))
    flat(k,[a,b,bi,ai],top-.61,PAVING)
    bar(k,a,b,top-.63,top,.64,RUBBLE)
    bar(k,a,b,top,top+.13,.72,'pierre_taille#aaa28d')
    if gate:
        k.lod=(0,1)
        p=(a+b)*.5
        for sign in (-1,1):
            q=p+t*sign*2.35
            bar(k,q-t*.27,q+t*.27,gate_y,gate_y+4.15,.86,TUFF)
        k.lod=(0,2)


def gabled(k,ring,eaves,rise,material,base,roofmat=SLATE):
    k.prism(ring,base,eaves,material,top=False)
    a,b,c,d=ring
    q1=(a+d)*.5;q2=(b+c)*.5
    k.quad(p3(a,eaves),p3(b,eaves),p3(q2,eaves+rise),p3(q1,eaves+rise),roofmat,UP)
    k.quad(p3(c,eaves),p3(d,eaves),p3(q1,eaves+rise),p3(q2,eaves+rise),roofmat,UP)
    for x,z,q,opposite in [(a,d,q1,q2),(b,c,q2,q1)]:
        k.tri(p3(x,eaves),p3(z,eaves),p3(q,eaves+rise),material,p3(q-opposite,0))
    bar(k,q1,q2,eaves+rise-.09,eaves+rise+.12,.29,'lm_ardoise_faitage')


def church(k):
    # The unsteepled single-nave chapel adjoins the royal lodgings on the northern end.
    t=norm(survey((660,423))-survey((559,294)));n=np.array([-t[1],t[0]])
    center=survey((621,390))
    nave=axis_ring(center,t,11.43,5.95);a,b,c,d=nave
    eave=24.2; ground=8.9
    gabled(k,nave,eave,7.3,LOGIS,ground)
    for side,(start,end) in enumerate([(a,b),(d,c)]):
        outer=n*(-1 if side==0 else 1);w=Wall(start+outer*.065,end+outer*.065,outer)
        for i in range(3):
            u=(i+.5)*w.L/3
            outline=arch_pointed(u-1.42,u+1.42,ground+3.1,eave-1.45)
            # Pale chamfered reveal and pointed tracery fitted to each tall nave bay.
            k.poly([w.P(x,y,-.02) for x,y in outline],TUFF,w.n)
            glass=arch_pointed(u-1.19,u+1.19,ground+3.43,eave-1.78)
            k.poly([w.P(x,y,-.06) for x,y in glass],GLASS,w.n)
            k.lod=(0,1)
            for dx in [-.42,.42]:
                k.box(w.P(u+dx,(eave+ground+1.6)*.5,-.10),(.10,eave-ground-5.1,.12),TUFF,basis=(w.t,UP,-w.n))
            k.lod=(0,2)
        for i in range(4):
            q=start+(end-start)*(i/3)
            for bottom,top,reach in [(ground,eave-5.1,1.52),(eave-5.1,eave-1.3,1.07)]:
                p=q+outer*reach*.5
                k.box(p3(p,(bottom+top)*.5),(.74,top-bottom,reach),LOGIS,basis=(p3(t,0),UP,p3(outer,0)))
    w=Wall(b+t*.07,c+t*.07,t); u=w.L*.5
    outer=arch_pointed(u-2.17,u+2.17,ground+5.0,eave+.45)
    k.poly([w.P(x,y,-.03) for x,y in outer],TUFF,w.n)
    inner=arch_pointed(u-1.9,u+1.9,ground+5.4,eave+.05)
    k.poly([w.P(x,y,-.07) for x,y in inner],GLASS,w.n)
    k.lod=(0,1)
    for dx in [-.9,0,.9]:
        k.box(w.P(u+dx,ground+9.7,-.11),(.13,8.7,.15),TUFF,basis=(w.t,UP,-w.n))
    k.lod=(0,2)
    royal=axis_ring(survey((574,331)),t,7.7,6.65)
    gabled(k,royal,22.3,6.6,LOGIS,ground)
    from build_monuments import window_grid
    for start,end,outer in [(royal[0],royal[1],-n),(royal[3],royal[2],n)]:
        window_grid(k,start,end,ground+1.3,2,5.0,4.0,1.25,2.4,outer,TUFF)
    # River-facing end of the royal lodge, with recessed cross windows and a cordon.
    wall=Wall(royal[0]-t*.08,royal[3]-t*.08,-t)
    for u in [wall.L*.27,wall.L*.73]:
        for floor in [12.4,17.1]:
            middle=wall.P(u,floor+1.6,-.05)
            k.box(middle,(2.27,3.35,.20),TUFF,basis=(wall.t,UP,-wall.n))
            middle+=wall.n*.13
            k.box(middle,(1.83,2.92,.1),SHADOW,basis=(wall.t,UP,-wall.n))
            k.box(middle+wall.n*.07,(.14,2.93,.11),TUFF,basis=(wall.t,UP,-wall.n))
            k.box(middle+UP*.45+wall.n*.07,(1.84,.13,.11),TUFF,basis=(wall.t,UP,-wall.n))
            k.box(middle-UP*1.72,(2.49,.18,.36),TUFF,basis=(wall.t,UP,-wall.n))
    k.box(wall.P(wall.L/2,24.73,-.04),(1.6,2.22,.14),TUFF,basis=(wall.t,UP,-wall.n))
    k.box(wall.P(wall.L/2,24.73,-.15),(1.22,1.9,.12),SHADOW,basis=(wall.t,UP,-wall.n))
    k.box(wall.P(wall.L/2,16.75,-.10),(wall.L,.17,.34),TUFF,basis=(wall.t,UP,-wall.n))
    k.lod=(0,1)
    for i in [-1,0,1]:
        q=survey((574,331))+t*i*3.9-n*3.7
        ring=axis_ring(q,n,1.45,.94)
        gabled(k,ring,24.5,1.5,LOGIS,22.2)
    # Projecting gables of the Galerie du roi René carry two tiers of mullioned glazing.
    for i in [-1,0,1]:
        q=survey((574,331))+t*i*4.85+n*7.0
        ring=axis_ring(q,n,1.58,2.1)
        gabled(k,ring,22.9,3.8,LOGIS,10.15)
        wall=Wall(ring[1]+n*.04,ring[2]+n*.04,n)
        for floor in [12.4,17.35]:
            p=wall.P(wall.L*.5,floor+1.66,-.05)
            k.box(p,(3.06,3.35,.10),SHADOW,basis=(wall.t,UP,-wall.n))
            for dx in [-.54,.54]:
                k.box(p+wall.t*dx+wall.n*.08,(.15,3.32,.16),TUFF,basis=(wall.t,UP,-wall.n))
            k.box(p+UP*.35+wall.n*.08,(3.04,.15,.15),TUFF,basis=(wall.t,UP,-wall.n))
    k.lod=(0,2)
    for q in [survey((551,307)),survey((591,332))]:
        for h,w,mat in [(2.6,.81,LOGIS),(.28,1.14,TUFF)]:
            y=26.4 if h>1 else 29.0
            k.box(p3(q,y+h*.5),(w,h,w),mat)


def chatelet(k):
    center=survey((599,474));t=norm(survey((652,432))-survey((548,506)))
    n=np.array([-t[1],t[0]])
    ring=axis_ring(center,t,5.9,3.8)
    gabled(k,ring,19.1,4.5,LOGIS,9.0)
    wall=Wall(ring[3]+n*.05,ring[2]+n*.05,n)
    k.poly([wall.P(x,y,-.08) for x,y in arch_pointed(3.35,7.65,9.1,14.4)],SHADOW,wall.n)
    for x,yoff in [(-4.75,3.5),(4.55,3.7),(-3.7,-3.3)]:
        q=center+t*x+n*yoff
        k.cyl(p3(q,11.1),p3(q,20.45),1.41,LOGIS,16)
        k.lathe(p3(q,0),[(1.68,20.42),(1.54,20.8),(.74,23.4),(.05,25.9)],SLATE,16)
        k.cyl(p3(q,25.75),p3(q,26.67),.055,IRON,6)
    return ring


def buildings(k):
    church(k);entry=chatelet(k)
    gallery=[[(278,524),(467,625),(463,660),(275,552)],
             [(465,622),(546,510),(572,507),(480,657)]]
    for wing in gallery:
        ring=[survey(p) for p in wing]
        k.prism(ring,3.1,13.55,RUBBLE,top=False)
        hip_roof(k,ring,13.55,1.18,SLATE)
    # Part of the comital hall is roofless. Its long outward wall has Romanesque arcades.
    a,b=survey((293,489)),survey((430,364));t=norm(b-a);n=np.array([t[1],-t[0]])
    w=Wall(a,b,n);holes=[]
    for i in range(7):
        u=(i+.55)*w.L/7.15
        holes.append(arch_round(u-1.38,u+1.38,8.5,13.6,8))
    # No glass is inserted in these ruined arcade bays: extrude the open outline.
    for depth in [0,.82]:
        k.poly([w.P(u,y,depth) for u,y in [(0,6.1),(w.L,6.1),(w.L,15.3),(0,15.3)]],
              RUBBLE,w.n if depth==0 else -w.n,holes=[[w.P(u,y,depth) for u,y in hole] for hole in holes])
    for h in holes:
        for i,(u,y) in enumerate(h):
            v,z=h[(i+1)%len(h)]
            k.quad(w.P(u,y),w.P(v,z),w.P(v,z,.82),w.P(u,y,.82),TUFF)
    # Governor's residence, low hip roof by the Porte des Champs.
    gov=axis_ring(survey((971,710)),[.50,-.86],11.4,4.5)
    k.prism(gov,8.1,15.4,LOGIS,top=False);hip_roof(k,gov,15.4,4.9,SLATE)
    return [entry,gov]


def relief_strip(k,rows,materials,normal_hint):
    # A single smooth normal field and continuous metric UVs cross each strip.
    # Per-triangle dominant-axis UV projection causes visible seams on steep slopes.
    points=np.asarray(rows)
    along=np.gradient(points,axis=0)
    across=np.gradient(points,axis=1)
    normals=np.cross(along,across)
    flip=np.sum(normals*normal_hint,axis=2)<0
    normals[flip]*=-1
    normals/=np.maximum(np.linalg.norm(normals,axis=2,keepdims=True),1.e-6)
    u=np.r_[0,np.cumsum(np.linalg.norm(np.diff(points[:,0],axis=0),axis=1))]
    v=np.c_[np.zeros(len(rows)),np.cumsum(np.linalg.norm(np.diff(points,axis=1),axis=2),axis=1)]
    for i in range(len(rows)-1):
        for j,mat in enumerate(materials):
            for indices in [[(i,j),(i+1,j),(i+1,j+1)],[(i,j),(i+1,j+1),(i,j+1)]]:
                k.tri(*(points[a,b] for a,b in indices), mat, normal_hint,
                      uvs=[(u[a],v[a,b]) for a,b in indices],normals=[normals[a,b] for a,b in indices])


def scarp(k,city,front):
    # The slate bluff faces the river continuously. Sweep in the direction of
    # the river instead of offsetting each bent terrace edge independently.
    from scipy.ndimage import gaussian_filter1d
    river=norm(np.array([-.65,-.76]))
    sections=[]
    for a,b in zip(front,front[1:]):
        pts=max(4,math.ceil(np.linalg.norm(b-a)/1.20))
        sections.extend(a+(b-a)*i/pts for i in range(pts))
    sections.append(front[-1])
    widths=[next((d for d in np.arange(6,35,.6) if city.ground(*(p+river*d))<-14.3),35.) for p in sections]
    widths=gaussian_filter1d(widths,4.,mode="nearest")
    rows=[]
    for i,(p,toe) in enumerate(zip(sections,widths)):
        drift=.14*math.sin(p[0]*.37+p[1]*.19)+.30*math.sin(p[1]*.18)
        grade=[(0.,7.65),(.045,6.65),(.11,5.08),(.20,3.8),(.24,2.1),
               (.32,-.24),(.48,-3.3),(.64,-6.8),(.77,-9.6),(.88,-12.1),(.98,-14.5),(1.08,-17.5)]
        cross=[]
        for j,(u,level) in enumerate(grade):
            point=p+river*(.28+toe*u)
            base=city.ground(*point)
            # Round off the shoulders of the sparse survey triangles near the foot.
            native=max(city.ground(*(point+np.array(d))) for d in [(0,0),(.9,0),(-.9,0),(0,.9),(0,-.9)])
            y=max(level+drift*math.sin(math.pi*u),native+.55)
            if j==len(grade)-1:y=base-.12
            cross.append(p3(point,y))
        rows.append(cross)
    relief_strip(k,rows,[RUBBLE,ROCK,RUBBLE,RUBBLE,ROCK,RUBBLE,ROCK,RUBBLE,
                        'gazon#586745','gazon#596440','gazon#596440'],p3(river,.8))
    # Coarse vegetation forms broken patches along the lower planted ledges.
    rng=np.random.default_rng(1285)
    k.lod=(0,1)
    for i in range(2,len(rows)-2,3):
        layer=int(rng.integers(7,11))
        c=rows[i][layer]
        rr=rng.uniform(.72,1.5)
        for j in range(3):
            offset=np.array([rng.uniform(-1.3,1.3),0,rng.uniform(-1.0,1.0)])
            profile=[(.15,-.32),(.89*rr,-.03),(rr,.4*rr),(.87*rr,.84*rr),(.45*rr,1.24*rr),(.03,1.30*rr)]
            k.lathe(c+offset,profile,['gazon#4a6041','gazon#536b42','gazon#536543'][j],9,i*.34+j*.97)
    k.lod=(0,2)
    for a,b in zip(front,front[1:]):
        bar(k,a,b,7.65,10.15,.84,RUBBLE)
        bar(k,a,b,10.15,10.32,.91,'pierre_taille#aa9e85')


def riverbank(k,city):
    # Right edge of the surveyed water polygons on the château side. A sloping
    # stone revetment supports the promenade here, upstream of the Basse-Chaîne bridge.
    crest=np.array([[-610.47,-2949.20],[-599.80,-2955.22],[-590.76,-2963.10],[-581.71,-2970.99],
                    [-572.66,-2978.87],[-563.61,-2986.76],[-554.57,-2994.64],[-545.52,-3002.53],
                    [-539.60,-3014.00],[-530.61,-3021.95],[-521.61,-3029.90],[-512.62,-3037.85],
                    [-503.63,-3045.79],[-494.64,-3053.74],[-485.65,-3061.69],[-476.66,-3069.64],
                    [-467.66,-3077.59],[-458.67,-3085.54],[-449.84,-3093.67]])
    grade=[(-8.,-19.35),(-5.3,-19.06),(-2.,-19.02),(.6,-19.10),(1.2,-19.28),
           (2.,-19.7),(4.,-20.2),(7.,-20.95),(10.,-21.7),(14.,-22.7),(18.,-23.7),
           (22.,-24.65),(28.,-25.18),(36.,-25.70)]
    trail=[]
    for a,b in zip(crest,crest[1:]):
        n=max(1,math.ceil(np.linalg.norm(b-a)/1.8))
        trail.extend(a+(b-a)*j/n for j in range(n))
    trail.append(crest[-1])
    rows=[]
    for i,q in enumerate(trail):
        t=norm(trail[min(i+1,len(trail)-1)]-trail[max(i-1,0)])
        n=np.array([t[1],-t[0]])
        fade=min(1.,i/10.,(len(trail)-1-i)/10.)
        section=[]
        for j,(d,y) in enumerate(grade):
            p=q+n*d
            y0=city.ground(*p)
            neighbourhood=max(city.ground(*(p+np.array(d))) for d in [(0,0),(1,0),(-1,0),(0,1),(0,-1)])
            height=max(neighbourhood+.25,y)
            if j==0 or j+1==len(grade):height=y0-.17
            section.append(p3(p,y0-.17+(height-y0+.17)*fade))
        rows.append(section)
    relief_strip(k,rows,['gazon#596440','paves_granit#968977','paves_granit#968977',TUFF,
                          RUBBLE,RUBBLE,RUBBLE,RUBBLE,RUBBLE,RUBBLE,RUBBLE,RUBBLE,RUBBLE],
                 p3(np.array([-.66,-.75]),1.2))


def clipped_lime(k,p,ground,index):
    stem_top=ground+2.35
    k.cyl(p3(p,ground),p3(p,stem_top),.12,'lm_ecorce',8)
    # The tightly pruned allée has high bare trunks and oval crowns.
    tint=['gazon#405c37','gazon#496239','gazon#405934'][index%3]
    r=1.0+.11*math.sin(index*2.39)
    profile=[(.12,stem_top-.45),(.83*r,stem_top-.25),(r,stem_top+.25),
             (.94*r,stem_top+1.06),(.62*r,stem_top+1.47),(.03,stem_top+1.57)]
    k.lathe(p3(p,0),profile,tint,10)


def landscape(k,city,centres):
    # Broad walks and parterres sit on their respective terrace levels, kept inside the enceinte.
    floor=centres+[survey((251,448)),survey((314,450)),survey((405,365)),survey((525,254))]
    k.prism(floor,-13,9.5,RUBBLE,top=PAVING)
    scarp(k,city,[centres[-1]]+floor[len(centres):]+[centres[0]])
    k.lod=(0,1)
    for i in range(11):
        p=survey((560+21*i,521-15.8*i))
        clipped_lime(k,p,9.52,i)
    k.lod=(0,2)
    t=norm(survey((924,476))-survey((680,682)))
    n=np.array([-t[1],t[0]])
    lawn=survey((816,538))
    for ix in [-1,0,1]:
        for iy in [-.5,.5]:
            c=lawn+t*ix*19.4+n*iy*18.6
            ring=axis_ring(c,t,8.70,7.85)
            k.prism(ring,9.5,9.66,GRASS)
            k.lod=(0,1)
            for a,b in zip(ring,ring[1:]+ring[:1]):bar(k,a,b,9.64,9.94,.39,HEDGE)
            # Gravel crosses split each parterre and leave a clipped centre.
            for direction,length in [(t,8.7),(n,7.85)]:
                bar(k,c-direction*length,c+direction*length,9.66,9.73,.64,PAVING)
            k.cyl(p3(c,9.68),p3(c,10.05),.80,HEDGE,12)
            k.lod=(0,2)
    center=survey((443,511));t=norm(survey((511,516))-survey((417,427)));n=np.array([-t[1],t[0]])
    for i in [-1,0,1]:
        for j in [-.5,.5]:
            c=center+t*i*6.3+n*j*6.9
            k.prism(axis_ring(c,t,2.65,2.9),9.51,9.83,HEDGE)


def build(k,city):
    pts=[survey(p) for p in TOWERS];interior=survey((661,465))
    landscape(k,city,pts)
    riverbank(k,city)
    for i,c in enumerate(pts):
        d=norm(c-interior)
        tower(k,city,i,c,d)
        if i+1<len(pts):
            crest=min(CREST[i],CREST[i+1])-.15
            curtain(k,c,pts[i+1],crest,interior,city,i in [2,8])
    buildings(k)
