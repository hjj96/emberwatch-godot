"""Rebake the stylized meadow's map masks & seamless brush texture (optional offline tool).
Python: numpy, scipy, Pillow. No build-time or runtime dependency.
"""
from pathlib import Path
import struct,json,math,random
import numpy as np
from PIL import Image,ImageDraw
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter
root=Path(__file__).resolve().parents[1]
out=root/'assets/meadow'
out.mkdir(exist_ok=True)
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
    pts=data('POSITION')[:,[0,2]]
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

# Bake dry, set-back placements. Short groups grow together at the margin, never down the road or on the build yard.
for name in ['compact','frontier']:
    d=json.loads((root/f'data/{name}-live.json').read_text())
    lim=d['meta']['limit']; field=np.asarray(Image.open(out/f'{name}-coverage.png'))/255
    h=np.asarray(d['ground']).reshape(2*lim+1,-1)
    wet_height=np.asarray(d['wet']).reshape(2*lim+1,-1)
    rng=np.random.default_rng(954 if name=='frontier' else 611);result=[]
    def eligibility(x,z):
        if max(abs(x),abs(z))<14 or max(abs(x),abs(z))>lim-1:return False
        m,road,wet=field[int((z+lim)*512/(2*lim)),int((x+lim)*512/(2*lim))]
        return m>.40 and road>.32 and wet<.035 and interp(wet_height,x,z)<.06
    def interp(grid,x,z):
        xx=x+lim;zz=z+lim;ix=int(xx);iz=int(zz);a=xx-ix;b=zz-iz
        return (1-b)*((1-a)*grid[iz,ix]+a*grid[iz,ix+1])+b*((1-a)*grid[iz+1,ix]+a*grid[iz+1,ix+1])
    for z in np.arange(-lim+2,lim-1,2.26):
        for x in np.arange(-lim+2,lim-1,2.26):
            cx,cz=np.array([x,z])+rng.uniform(-1.05,1.05,2)
            if not eligibility(cx,cz):continue
            fav=.5+.19*math.sin(cx*.20+cz*.09)+.15*math.sin(cz*.48-cx*.17)+.13*math.cos(cx*.06-cz*.14)
            if rng.random()>.25+.58*fav:continue
            orient=.43*math.sin(cz*.11)+.34*math.sin(cx*.2)
            for _ in range(rng.integers(4,9)):
                xx,zz=np.array([cx,cz])+rng.uniform([-1.15,-.68],[1.15,.68])
                if eligibility(xx,zz):
                    scale=rng.uniform(.56,1.04)
                    result.extend([xx,interp(h,xx,zz),zz,orient+rng.uniform(-1.05,1.05),scale])
    (out/f'{name}-tufts.resbin').write_bytes(np.array(result,dtype='<f4').tobytes())
    print(name,len(result)//5,'tufts')
