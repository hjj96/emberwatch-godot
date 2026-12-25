"""Rebake the stylized meadow's map masks & seamless brush texture (optional offline tool).
Python: numpy, scipy, Pillow. No build-time or runtime dependency.
"""
from pathlib import Path
import struct,json,math,random
import numpy as np
from PIL import Image,ImageDraw
from scipy.spatial import cKDTree
from scipy.interpolate import LinearNDInterpolator
from scipy.ndimage import gaussian_filter
from bake_camp_grass import fill_camp
root=Path(__file__).resolve().parents[1]
out=root/'assets/meadow'
out.mkdir(exist_ok=True)
surfaces={}
for name in ['compact','frontier']:
    path=next(p for p in (root/'assets').glob(name+'-live.*') if p.suffix in ('.glb','.gltf'))
    x=path.read_bytes()
    if path.suffix=='.glb':
        l=struct.unpack_from('<I',x,12)[0];g=json.loads(x[20:20+l]);buffers=[x[28+l:]]
    else:
        g=json.loads(x);buffers=[(path.parent/b['uri']).read_bytes() for b in g['buffers']]
    prim=g['meshes'][next(n['mesh'] for n in g['nodes'] if n.get('name')=='Stoneborn worn earth')]['primitives'][0]
    def data(k):
        a=g['accessors'][prim['attributes'][k]];b=g['bufferViews'][a['bufferView']];n={'VEC3':3,'SCALAR':1}[a['type']]
        return np.frombuffer(buffers[b['buffer']],dtype='<f4',count=a['count']*n,offset=b.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
    positions=data('POSITION')
    pts=positions[:,[0,2]]
    surfaces[name]=LinearNDInterpolator(pts,positions[:,1])
    road=np.array([prim['extras']['groundRouteDistance'][str(i)] for i in range(len(pts))])
    wet=data('_SUBMERGED')[:,0] if '_SUBMERGED' in prim['attributes'] else 0*road
    grid=json.loads((root/f'data/{name}-live.json').read_text())
    limit=grid['meta']['limit']
    px=(np.arange(512)+.5)/512*2*limit-limit
    x,z=np.meshgrid(px,px);d,idx=cKDTree(pts).query(np.stack([x,z],-1),k=5)
    w=1/(.045+d)**3;w/=w.sum(-1,keepdims=True)
    mask=np.stack([data('_MEADOWMASK')[:,0],np.minimum(road/9,1),wet],1)
    img=(mask[idx]*w[...,None]).sum(2)
    wet_grid=np.asarray(grid['wet']).reshape(2*limit+1,-1)
    iw=np.clip(np.round(px+limit).astype(int),0,2*limit)
    img[:,:,2]=np.maximum(img[:,:,2],np.minimum(1,wet_grid[np.ix_(iw,iw)]))
    Image.fromarray((img.clip(0,1)*255).astype('uint8')).save(out/f'{name}-coverage.png',optimize=True)

# Single repeatable, mip-filtered field painting: pigment pools in R, close brush tips in G.
rng=np.random.default_rng(864)
def noise(sigma):
    n=gaussian_filter(rng.normal(size=(512,512)),sigma,mode='wrap')
    return n/(n.std()*3)
tone=.55 +.21*np.tanh(noise(39)*3)+.10*np.tanh(noise(13)*2)+.04*np.tanh(noise(5)*2)
marks=Image.new('L',(512,512),128);draw=ImageDraw.Draw(marks);r=random.Random(652)
for i in range(310):
    cx,cz=r.uniform(0,512),r.uniform(0,512)
    for j in range(r.randint(2,5)):
        px,pz=cx+r.uniform(-11,11),cz+r.uniform(-6,6)
        a=.3+r.uniform(-.48,.46)+.45*math.sin(cx/35+.4*math.cos(cz/38))
        ln=r.uniform(3.2,9);wd=r.uniform(1,2.4);d=(math.cos(a),math.sin(a))
        pts=[(px-ln*d[0],pz-ln*d[1]),(px+.2*ln*d[0]-wd*d[1],pz+.2*ln*d[1]+wd*d[0]),(px+.6*ln*d[0],pz+.6*ln*d[1]),(px-.3*ln*d[0]+wd*.5*d[1],pz-.3*ln*d[1]-wd*.5*d[0])]
        c=r.choice([78,89,101,149,158,174,182])
        for offx in (-512,0,512):
            for offz in (-512,0,512):draw.polygon([(x+offx,z+offz) for x,z in pts],c)
im=np.stack([np.uint8(255*np.clip(tone,0,1)),np.asarray(marks),np.uint8(np.clip(128+noise(24)*81,0,255))],2)
Image.fromarray(im).save(out/'brush-field.png',optimize=True)

# Root the rendered geometry on the actual terrain. Keep the .resbin schema
# (five little-endian floats) compatible with older PC export tools.
# These caps keep grass geometry and tile draws within the old meadow.
budget={"compact":(1568,23),"frontier":(17500,196)}
for name in ["compact","frontier"]:
    data=json.loads((root/f"data/{name}-live.json").read_text())
    lim=data["meta"]["limit"]
    field=np.asarray(Image.open(out/f"{name}-coverage.png"))/255
    h=np.asarray(data["ground"]).reshape(2*lim+1,-1)
    wet_height=np.asarray(data["wet"]).reshape(2*lim+1,-1)
    portals=[(float(p["x"]),float(p["z"])) for p in data["meta"]["portals"]]
    rng=np.random.default_rng(954 if name=="frontier" else 611)
    candidates={}
    def interp(grid,x,z):
        xx=x+lim;zz=z+lim;ix=int(xx);iz=int(zz);a=xx-ix;b=zz-iz
        return (1-b)*((1-a)*grid[iz,ix]+a*grid[iz,ix+1])+b*((1-a)*grid[iz+1,ix]+a*grid[iz+1,ix+1])
    def habitat(x,z):
        edge=max(abs(x),abs(z))
        if edge<14.95 or edge>lim-1.10: return None
        m,road,wet=field[int((z+lim)*512/(2*lim)),int((x+lim)*512/(2*lim))]
        # No roadside thickets, no water tufts, no blocked portal landing.
        if m<.245 or road<.354 or wet>.03 or interp(wet_height,x,z)>.06: return None
        if any((x-px)**2+(z-pz)**2<4.2**2 for px,pz in portals): return None
        return edge,m,road
    def add(x,z,seed,orientation):
        land=habitat(x,z)
        if land is None: return
        edge,m,road=land
        # Coherent broad ribbons under staggered crowns, not random single blades.
        scale=rng.uniform(.78,1.10)*(.86+.14*min(1.0,(road-.30)*3.1))
        halo=.22*math.exp(-((edge-21)/12)**2)
        score=rng.random()+seed*.46+m*.18+halo
        tile=(math.floor(x/16),math.floor(z/16))
        point=(x,z,orientation,scale,score)
        candidates.setdefault(tile,[]).append(point)
    for row,z in enumerate(np.arange(-lim+1.25,lim-1.25,1.28)):
        for x in np.arange(-lim+1.25,lim-1.25,1.28):
            cx=x+(row%2)*.61+rng.uniform(-.34,.34)
            cz=z+rng.uniform(-.32,.32)
            land=habitat(cx,cz)
            if land is None: continue
            edge,m,_=land
            patch=.49+.19*math.sin(cx*.21+cz*.12)+.15*math.cos(cz*.39-cx*.13)+.14*math.sin(cx*.09-cz*.16)
            close=1-.33*np.clip((edge-37)/15,0,1)
            if rng.random()>(.68+.26*patch)*close: continue
            orient=.43*math.sin(cz*.11)+.34*math.sin(cx*.2)+rng.uniform(-1.25,1.25)
            add(cx,cz,patch,orient)
            if patch>.51 and rng.random()<.66*close:
                add(cx+rng.uniform(-.63,.65),cz+rng.uniform(-.46,.46),patch,orient+rng.uniform(-.32,.32))
    maximum,batches=budget[name]
    def relevance(tile):
        x,z=(np.array(tile)+.5)*16
        distance=max(abs(x),abs(z))
        return len(candidates[tile])*(1.0+.45*math.exp(-((distance-23)/17)**2))
    chosen=sorted(candidates,key=relevance,reverse=True)[:batches]
    points=sorted((p for group in chosen for p in candidates[group]),key=lambda p:p[4],reverse=True)[:maximum]
    output=[]
    visual=surfaces[name](np.array(points)[:,:2])
    for (x,z,orientation,scale,_),mesh_y in zip(points,visual):
        ground=interp(h,x,z)
        foot=ground + float(np.clip(mesh_y-ground,-.20,.20)) if np.isfinite(mesh_y) else ground
        output.append([x,foot,z,orientation,scale])
    placements=np.array(output,dtype="<f4")
    if name=="frontier":
        placements=fill_camp(placements,field,data)
    (out/f"{name}-tufts.resbin").write_bytes(placements.tobytes())
    print(name,len(placements),"tufts in",len(set((math.floor(p[0]/16),math.floor(p[2]/16)) for p in placements)),"tiles")
