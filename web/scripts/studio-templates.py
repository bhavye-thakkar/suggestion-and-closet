"""The studio templates: the closet's own tops without their print, hanger and colour (see studio.ts).
python scripts/studio-templates.py [out folder]  (from web/; Pillow, numpy, opencv-python and web's own sharp) -> <kind>-<view>.webp
in public/studio and app/assets/studio, or in the out folder: 645 x 764 (from y 112 of the 645 x 1000 pictures),
grey = light on the cloth (128: as is), alpha = cloth. Run once; again only when the hanger's shape changes
(WoodHanger in product-rail-gallery.tsx, ShoulderHanger in garment.dart: HANGER here is the same path).
The files now in both places had that path drawn by Chromium: a rerun differs in about 40 pixels of each neck's rim, so run
check-studio.mts --write after one."""
from PIL import Image
import numpy as np, cv2, glob, io, os, subprocess, sys
W=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
D=W+'/public/'
HANGER='<svg xmlns="http://www.w3.org/2000/svg" width="645" height="1000" viewBox="0 0 200 310">'  '<defs><linearGradient id="w" x1="0" y1="22" x2="0" y2="50" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#E0B184"/><stop offset=".5" stop-color="#DCAB7D"/><stop offset="1" stop-color="#D2A06F"/></linearGradient></defs><path d="M90.2 6 C92 2.6 95 0.9 98.8 0.9 C103.6 0.9 106.9 4.4 106.9 8.4 C106.9 14.6 100 15 100 20 L100 23.5" fill="none" stroke="#3a3a3e" stroke-width="1.3" stroke-linecap="round"/><path d="M90.7 5.6 C92.3 2.8 95.2 1.2 98.8 1.2 C103 1.2 106.2 4.6 106.2 8.4" fill="none" stroke="#b9b9c0" stroke-width=".35"/><path d="M100 22.3 C92.4 22.3 88.6 25.8 85.6 31.4 C82.4 37.4 79.6 40 75.2 42 L74.2 49.2 L100 35.4 L125.8 49.2 L124.8 42 C120.4 40 117.6 37.4 114.4 31.4 C111.4 25.8 107.6 22.3 100 22.3 Z" fill="url(#w)"/>'  '</svg>'
def hanger():
    png=subprocess.run(['node','-e','require("sharp")(Buffer.from(process.argv[1])).png().toBuffer().then((b)=>process.stdout.write(b))',HANGER],cwd=W,check=True,capture_output=True).stdout
    return np.asarray(Image.open(io.BytesIO(png)).convert('RGBA'))[...,3].astype(np.float32)/255
P=lambda d,h: np.asarray(Image.open(glob.glob(D+d+'/'+h+'*')[0]).convert('RGBA')).copy()
Y0,Y1=112,876
SHIFT={'tee':-3,'henley':-6,'sweatshirt':-2,'hoodie':23,'shirt':11}
KINDS={'tee':('1485','6993','8384'),'polo':('19fe','e095','005a'),'henley':('84aa','01c2','9ca3'),'sweatshirt':('8e38','b921','5918'),'hoodie':('5175','e75c','a2eb'),'shirt':('470a','9be1','5984')}
INK={'tee':(400,300,480,328),'polo':(380,312,480,348),'shirt':(385,318,475,348)}
CLONE={'sweatshirt':(195,292,455,392,110),'hoodie':(180,312,460,408,96)}
def wood(a):
    r,g,b,al=[a[...,i].astype(int) for i in range(4)]
    m=((r-b>40)&(g*100>r*62)&(r>120)&(al>20)); m[210:]=False; m[:, :130]=False; m[:,515:]=False
    return m
HB=P('garments','0960'); HW=P('worn','0960'); SHAPE=((np.abs(HB[...,:3].astype(int)-HW[...,:3]).max(2)>12)|(np.abs(HB[...,3].astype(int)-HW[...,3])>30)); SHAPE[182:]=False
SHAPE=cv2.morphologyEx((SHAPE*255).astype(np.uint8),cv2.MORPH_OPEN,np.ones((5,5)))>0
_n,_l,_s,_=cv2.connectedComponentsWithStats(SHAPE.astype(np.uint8)); SHAPE=_l==(1+np.argmax(_s[1:,4])); SHAPE[168:,400:]=False; SHAPE[176:]=False; SHAPE[:,:238]=False; SHAPE[:,404:]=False
def light(L,al,kind):
    L=cv2.bilateralFilter(L,9,14 if kind=='polo' else 9,7)
    med=np.median(L[320:700,220:430][al[320:700,220:430]>250]) if (al[320:700,220:430]>250).any() else np.median(L[al>250])
    return np.clip((L/med)**(.6 if kind=='polo' else .8)*128,0,255)
def bake(kind,view):
    h=KINDS[kind][('front','back','side').index(view)]
    a=P('garments',h); L=cv2.cvtColor(a[...,:3],cv2.COLOR_RGB2GRAY)
    if view=='front':
        w=P('worn',h); d=(np.abs(a[...,:3].astype(int)-w[...,:3]).max(2)>12)|(np.abs(a[...,3].astype(int)-w[...,3])>30); d[190:]=False
        hole=(cv2.morphologyEx((d*255).astype(np.uint8),cv2.MORPH_OPEN,np.ones((4,4)))>0)&cv2.dilate(SHAPE.astype(np.uint8),np.ones((3,3))).astype(bool)
        if kind in INK:
            x0,y0,x1,y1=INK[kind]; m=np.zeros_like(L); m[y0:y1,x0:x1]=(np.abs(L.astype(int)-cv2.medianBlur(L,61))[y0:y1,x0:x1]>5)*255
            L=cv2.inpaint(L,cv2.dilate(m,np.ones((7,7))),5,cv2.INPAINT_TELEA)
        if kind in CLONE:
            x0,y0,x1,y1,dy=CLONE[kind]; s=cv2.cvtColor(L[y0+dy:y1+dy,x0:x1],cv2.COLOR_GRAY2BGR); L3=cv2.cvtColor(L,cv2.COLOR_GRAY2BGR)
            L=cv2.seamlessClone(s,L3,np.full(s.shape[:2],255,np.uint8),((x0+x1)//2,(y0+y1)//2),cv2.NORMAL_CLONE)[...,0]
    else: hole=cv2.dilate(wood(a).astype(np.uint8),np.ones((3,3)))>0
    al=a[...,3].copy()
    if view=='front':
        # the wood stands before the inner back of the neck: what is under it is filled in, then the hanger's own shape
        # (hangerShape, drawn as the closet draws it) is cut out between the two sides of the collar
        under=cv2.morphologyEx(hole.astype(np.uint8),cv2.MORPH_CLOSE,np.ones((9,9))); fill=cv2.dilate(under,np.ones((7,7)))
        fill[:100]=0; al[(fill>0)&(np.arange(1000)[:,None]<118)]=0
        low=fill.copy(); low[:118]=0
        L=cv2.inpaint(L,low,5,cv2.INPAINT_TELEA); al=cv2.inpaint(al,low,3,cv2.INPAINT_TELEA); al=np.where(low>0,np.where(al>127,255,0),al).astype(np.uint8)
        xs=[x for x in range(292,354) if not low[118:200,x].any() or (al[:,x]>127)[118:].argmax()>0]; top=[118+int((al[118:,x]>127).argmax()) for x in xs] # the back of the neck: one curve through what shows of it
        mid=[(x,t) for x,t in zip(xs,top) if not low[t,x]]
        if len(mid)>12:
            q=np.polyfit([x-322 for x,_ in mid],[t for _,t in mid],2); q[0]=min(q[0],0)
            for x in range(238,406):
                y=int(np.polyval(q,x-322)); m=low[100:y,x]>0; al[100:y,x][m]=0
        al=np.where(low>0,cv2.GaussianBlur(al,(0,0),.8),al)
        S=cv2.GaussianBlur((cv2.dilate(under,np.ones((3,3)))*255).astype(np.float32),(0,0),1.0)/255
        V=hanger(); V[:74]=1
        al=(al*(1-V*S)).astype(np.uint8)
    else: al[hole]=0
    al[:100]=0
    # one whole piece with a smooth rim: no crumbs of the hanger, no pinholes but the neck
    solid=cv2.morphologyEx((al>0).astype(np.uint8),cv2.MORPH_CLOSE,np.ones((5,5)) if view!='front' else np.ones((1,1)))
    n,lab,st,_=cv2.connectedComponentsWithStats(cv2.morphologyEx(solid,cv2.MORPH_OPEN,np.ones((5,5)))); big=(lab==(1+np.argmax(st[1:,4]))).astype(np.uint8)
    keep=cv2.dilate(big,np.ones((3,3)))>0; al[~keep]=0
    nh,lh,sh,_=cv2.connectedComponentsWithStats((al<128).astype(np.uint8))
    for i in range(1,nh):
        if sh[i,4]<400 and not(view=='front' and sh[i,1]<175): L[lh==i]=np.median(L[al>200]); al[lh==i]=255
    if view!='front' and kind=='henley':
        for y in range(100,215): # its brick reads as wood at the rim
            xs=np.nonzero(big[y])[0]
            if len(xs): al[y,xs[0]:xs[-1]+1]=np.maximum(al[y,xs[0]:xs[-1]+1],a[y,xs[0]:xs[-1]+1,3])
    s=light(L,al,kind)
    return s.astype(np.uint8),al
if __name__=='__main__':
    OUT=sys.argv[1:] or [W+'/public/studio',W+'/../app/assets/studio']
    def save(im,name):
        for o in OUT: os.makedirs(o,exist_ok=True); im.save(f'{o}/{name}.webp',quality=88,alpha_quality=100,method=4)
    for k in KINDS:
        for v in ('front','back','side'):
            s,al=bake(k,v); s,al=s[Y0:Y1],al[Y0:Y1]
            if v=='side': s,al=np.roll(s,SHIFT.get(k,0),1),np.roll(al,SHIFT.get(k,0),1) # the hook's line in the middle
            save(Image.fromarray(np.dstack([s,s,s,al])),f'{k}-{v}')
            if k in('shirt','henley') and v!='side': # the same with the sleeves cut above the elbow; from the side it is the polo's or the tee's
                S,A=s.copy(),al.copy(); seam=np.interp(np.arange(764),[0,95,105,145,180,300,500,764],[0,60,105,127,137,134,124,112])
                for y in range(764):
                    for x in list(range(0,int(seam[y])))+list(range(645-int(seam[y]),645)):
                        X=min(x,644-x); cut=285+(X-40)*.42
                        if y>cut: A[y,x]=0
                        elif cut-y<14 and 12.4<=cut-y: S[y,x]=int(S[y,x]*.86)
                        elif cut-y<1.5: S[y,x]=int(S[y,x]*.9)
                save(Image.fromarray(np.dstack([S,S,S,A])),f'{k}-short-{v}')
            if v=='side' and k in('polo','tee'): save(Image.fromarray(np.dstack([s,s,s,al])),('shirt' if k=='polo' else 'henley')+'-short-side')
            print(k,v)
