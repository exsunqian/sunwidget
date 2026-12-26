#!/usr/bin/env python3
"""Bake intact transparent full poses from the user's original approved SWT art.
No new AI images or motion by moving an opaque rectangular crop. Source SWT
archives are supplied locally; never committed, uploaded, or silently substituted.
"""
import argparse,hashlib,io,math,pathlib,struct,zipfile
from PIL import Image,ImageDraw,ImageFilter
import numpy as np

p=argparse.ArgumentParser();p.add_argument('source',type=pathlib.Path,help='directory with the three original approved SWT archives');p.add_argument('proof',type=pathlib.Path,help='local output of source poses/visual QA, outside repo');p.add_argument('--resources',type=pathlib.Path,default=pathlib.Path(__file__).resolve().parent.parent/'Resources/NativePetMotion');p.add_argument('--only',choices=['PigNap','PigSleep','PenguinSleep','OtterSun','OtterCloud','OtterSnow','OtterWind','OtterNight']);args=p.parse_args()
R=args.resources;Q=args.proof;Q.mkdir(parents=True,exist_ok=True)
N=16;TAU=2*math.pi
names={'Piggy-Cozy-Footline.swt':'e4dd41e61aa38b2d5d25381bf0992ff49c6c260808eae819659035ff2c5fd095','Penguin-Home-Aligned.swt':'e262c0c67a83cc87fb4750133e99eb0d91cb320fa812d2fb69b0d75acb9ad8ec','Otter-Weather-Living-RainLevels.swt':'b2db04eb7edf655276cd0bd3e529eec5ee889302b7618401fce0a26d11e55037'}
zs=[]
for name,expected in names.items():
 f=args.source/name
 if hashlib.sha256(f.read_bytes()).hexdigest()!=expected:raise RuntimeError('Unexpected original asset '+name)
 zs.append(zipfile.ZipFile(f))
pig,penguin,otter=zs

def source(z,n):return Image.open(io.BytesIO(z.read('image/'+n+'.png'))).convert('RGBA')
def rgba(size):return Image.new('RGBA',size,(0,0,0,0))
def draw(c,im,x,y):c.alpha_composite(im,(round(x),round(y)))
def cubic(points):
 """Closed Catmull-Rom path. Control points trace only the visible original silhouette."""
 out=[];m=len(points)
 for i in range(m):
  a,b,c,d=[np.asarray(points[k%m],dtype=float) for k in [i-1,i,i+1,i+2]]
  for t in np.linspace(0,1,14,endpoint=False):
   pt=.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t);out.append(tuple(pt))
 return out

def matte(im,paths,feather=1.0):
 m=Image.new('L',im.size,0);d=ImageDraw.Draw(m)
 for pts in paths:d.polygon(cubic(pts),fill=255)
 if feather:m=m.filter(ImageFilter.GaussianBlur(feather))
 alpha=np.asarray(im.getchannel('A'),dtype=float)*np.asarray(m,dtype=float)/255
 out=im.copy();out.putalpha(Image.fromarray(np.rint(alpha).astype(np.uint8),'L'));return out

def warm_edge(im,threshold=2,scale=18):
    a=np.asarray(im).copy();rgb=a[:,:,:3].astype(float)
    alpha=a[:,:,3].astype(float)/255
    # Preserve original colorful pixels inside the silhouette; independently
    # dematte any residual cool scenery near edges. No hue/keying of the face.
    warm=np.clip((rgb[:,:,0]-rgb[:,:,2]-threshold)/scale,0,1)
    interior=np.asarray(im.getchannel('A').filter(ImageFilter.MinFilter(15)),dtype=float)/255
    w=np.maximum(warm,interior)
    a[:,:,3]=np.rint(alpha*w*255).astype(np.uint8)
    return Image.fromarray(a,'RGBA')

def recover_whiskers(actor,original,box):
    crop=original.crop(box).convert('RGBA');a=np.asarray(crop).copy();rgb=a[:,:,:3].astype(float)
    lum=rgb.min(axis=2);smooth=np.asarray(Image.fromarray(lum.astype(np.uint8),'L').filter(ImageFilter.GaussianBlur(2.2)),dtype=float)
    alpha=np.clip((lum-smooth-7)/27,0,1)*np.clip((lum-115)/85,0,1)*np.clip((38-abs(rgb[:,:,0]-rgb[:,:,2]))/28,0,1)
    existing=np.asarray(actor.crop(box).getchannel('A'),dtype=float)/255
    a[:,:,3]=np.rint(alpha*(1-existing)*210).astype(np.uint8);a[:,:,:3]=(235,225,216)
    draw(actor,Image.fromarray(a,'RGBA'),box[0],box[1]);return actor

def normalized(im,cut,canvas=(160,160),pad=2):
 # Same fixed canvas for every pose: do not center/re-crop between frames.
 a=im.crop(cut);a.thumbnail((canvas[0]-pad*2,canvas[1]-pad*2),Image.Resampling.LANCZOS)
 c=rgba(canvas);draw(c,a,(canvas[0]-a.width)//2,canvas[1]-pad-a.height);return c

def brightness(im,mult):
 a=np.asarray(im).copy();a[:,:,3]=np.rint(a[:,:,3].astype(float)*max(0,min(1,mult))).astype(np.uint8);return Image.fromarray(a,'RGBA')

def wave_region(im,amp,center,radius):
 """Redistribute pixels continuously inside the full fixed geometry; no drifting
 cut rectangle. Breathe only on the belly/blanket, never on head/eyes/root.
 At radius boundary displacement and its derivative smoothly approach zero.
 Alpha is warped with color because these are fully rendered poses."""
 x0,y0=center;rx,ry=radius;w,h=im.size
 # Use an inverse, smooth displacement map in 3px quads; source is intact whole image.
 mesh=[]
 def q(x,y):
  u=(x-x0)/rx;v=(y-y0)/ry;r=u*u+v*v
  f=max(0,1-r)**2
  return (x,y-amp*f*(0.55+0.45*max(-1,min(1,v))))
 for y in range(0,h,6):
  for x in range(0,w,6):
   x1=min(w,x+6);y1=min(h,y+6)
   mesh.append(((x,y,x1,y1),sum((q(*z) for z in ((x,y),(x,y1),(x1,y1),(x1,y))),())))
 return im.transform(im.size,Image.Transform.MESH,mesh,Image.Resampling.BICUBIC)

def local_flex(im,amplitude,root_x):
 # Smooth scarf/sprout distortion anchored at its physical root. Padded alpha
 # source; no moving head, cut matte, duplicate fringe or disconnected root.
 w,h=im.size;mesh=[]
 def q(x,y):
  u=max(0,min(1,(x-root_x)/max(1,w-root_x-8)))
  return x,y-amplitude*u*u*math.cos(u*2.1)
 for y in range(0,h,4):
  for x in range(0,w,4):
   x1=min(w,x+4);y1=min(h,y+4)
   mesh.append(((x,y,x1,y1),sum((q(*z) for z in ((x,y),(x,y1),(x1,y1),(x1,y))),())))
 return im.transform(im.size,Image.Transform.MESH,mesh,Image.Resampling.BICUBIC)

def rooted_leaf(im,amp,root_y=37):
    w,h=im.size;mesh=[]
    def q(x,y):
        u=max(0,min(1,(root_y-y)/root_y));return x-amp*u*u,y
    for y in range(0,h,4):
        for x in range(0,w,4):
            x1=min(w,x+4);y1=min(h,y+4);mesh.append(((x,y,x1,y1),sum((q(*z) for z in ((x,y),(x,y1),(x1,y1),(x1,y))),())))
    return im.transform(im.size,Image.Transform.MESH,mesh,Image.Resampling.BICUBIC)

def gold_glint(im,i):
    # Highlight on original coin face within a fixed elliptical aperture only.
    a=np.asarray(im).copy();xx,yy=np.meshgrid(np.arange(im.width),np.arange(im.height))
    oval=((xx-391)/20)**2+((yy-490)/22)**2
    q=i/N;band=(xx-391)-.52*(yy-490)-(q-.5)*52
    factor=np.exp(-band*band/9)*np.clip((1-oval)*4,0,1)*math.sin(math.pi*q)**2*.64
    factor*=a[:,:,3]/255
    a[:,:,:3]=np.rint(a[:,:,:3]*(1-factor[:,:,None])+np.array([255,245,171])[None,None,:]*factor[:,:,None]).astype(np.uint8)
    return Image.fromarray(a,'RGBA')

def blink_rgba(base,z,rows,amount):
 # Original eyelid textures are revealed within their fixed eyelid coordinate
 # window; the whole animal geometry and eye centers stay put.
 for name,x,y,upper in rows:
  if amount<=0:continue
  a=source(z,name);w,h=a.size
  yy=np.arange(h)[:,None]
  # Original face-colored lids: reveal gradually toward the fixed crease.
  reveal=np.clip(amount*h-(yy if upper else h-1-yy)+.3,0,1)
  arr=np.asarray(a).copy();arr[:,:,3]=np.rint(arr[:,:,3]*reveal).astype(np.uint8)
  draw(base,Image.fromarray(arr,'RGBA'),x,y)

def easeblink(i):
 # One short natural blink in a 2-second cycle, same closed geometry both eyes.
 return [0,0,0,0,0,0,0,0,0,0,.25,.78,1,.52,0,0][i]

# Pig nap: exact former nap scene's sleeping pig+knit bed+blanket; tea table
# is intentionally excluded to maximize the visible animal, not animate props.
nap=source(pig,'nap-still')
napPath=[(94,445),(101,413),(116,395),(143,377),(169,363),(170,340),(181,323),(199,315),(214,321),(231,307),(256,300),(282,298),(303,301),(321,312),(330,303),(344,297),(360,298),(374,311),(385,330),(389,352),(398,375),(410,394),(426,405),(445,438),(449,455),(443,485),(425,504),(397,515),(362,522),(325,529),(274,532),(224,532),(188,530),(149,525),(126,514),(111,499),(97,480),(88,462)]
# Correct body/bed contour by tracing actual designated file (640x640) rather than moving source rooms.
napCut=matte(nap,[napPath],1.2)
# Home: rebuild its stationary original scene layers in their true coordinates.
homeRoom=source(pig,'home-room');home=rgba(homeRoom.size)
draw(home,source(pig,'night-windows'),234+80,190+80);draw(home,homeRoom,0,0)
homePath=[(107, 386), (112, 375), (125, 369), (136, 370), (149, 355), (170, 340), (192, 329), (217, 320), (243, 320), (253, 321), (255, 306), (265, 299), (282, 298), (298, 305), (308, 316), (310, 326), (304, 334), (320, 345), (333, 359), (340, 376), (347, 396), (350, 420), (344, 438), (335, 449), (327, 462), (329, 477), (322, 490), (310, 497), (297, 498), (284, 495), (276, 500), (262, 502), (250, 496), (228, 499), (208, 498), (190, 500), (173, 500), (160, 496), (148, 486), (139, 472), (132, 451), (125, 429), (125, 408), (110, 405)]
coinsPath=[(323, 472), (324, 459), (334, 454), (345, 452), (345, 427), (351, 422), (365, 420), (382, 420), (394, 422), (398, 427), (398, 450), (397, 462), (413, 468), (428, 470), (437, 475), (437, 491), (432, 501), (414, 503), (406, 509), (391, 510), (377, 505), (366, 502), (348, 505), (334, 502), (323, 494)]
# Existing original coin scene and pig already composited. A second contour
# includes only its attached ground-level coin stack, not lantern/chest/wall.
# Pig pink fur and gold coins have distinct pigments; isolate the real
# foreground rather than retain the purple wall/brown chest at matte edges.
pink=matte(home,[homePath],.9);ar=np.asarray(pink).copy();rgb=ar[:,:,:3].astype(float)
a=ar[:,:,3]/255;inner=np.asarray(pink.getchannel('A').filter(ImageFilter.MinFilter(27)))/255
purity=np.clip((rgb[:,:,0]-rgb[:,:,2]-15)/27,0,1)
ar[:,:,3]=np.rint(a*np.maximum(purity,inner)*255).astype(np.uint8);pink=Image.fromarray(ar,'RGBA')
gold=matte(home,[coinsPath],.65);ar=np.asarray(gold).copy();rgb=ar[:,:,:3].astype(float)
# Coin gold is high green-blue separation, unlike residual wooden table trim.
g=np.clip((rgb[:,:,1]-rgb[:,:,2]-19)/22,0,1);ar[:,:,3]=np.rint(ar[:,:,3]*g).astype(np.uint8)
gold=Image.fromarray(ar,'RGBA')
# Preserve the original thin rims; matte only the original real coin silhouette.
homeCut=rgba(home.size);draw(homeCut,pink,0,0);draw(homeCut,gold,0,0)
# Original sleeping penguin bundle already RGBA (no cutout from room).
sleep=source(penguin,'sleep-bundle')

# Weather source art: actual 720x320 scene images and exact original overlays.
sunSrc=source(otter,'sun-grip-reconstructed')
sunPath=[(361, 247), (363, 230), (375, 218), (389, 214), (401, 216), (410, 224), (415, 217), (420, 199), (425, 176), (415, 165), (406, 153), (400, 141), (401, 131), (409, 119), (415, 106), (429, 88), (446, 78), (463, 71), (480, 72), (497, 80), (512, 91), (525, 106), (531, 120), (531, 141), (526, 159), (520, 176), (517, 189), (530, 208), (533, 218), (545, 232), (555, 248), (557, 260), (552, 268), (533, 271), (516, 269), (492, 272), (469, 272), (449, 269), (425, 271), (406, 270), (390, 269), (375, 264), (364, 258)]
sunBase=recover_whiskers(warm_edge(matte(sunSrc,[sunPath],1.0)),sunSrc,(525,86,557,145))
cloudSrc=source(otter,'cloud-neck-reconstructed')
cloudBody=[(352, 247), (355, 234), (369, 222), (383, 217), (401, 216), (414, 222), (422, 206), (431, 190), (435, 172), (434, 158), (439, 149), (455, 146), (473, 139), (489, 145), (504, 150), (513, 159), (515, 173), (524, 195), (531, 218), (538, 242), (545, 254), (546, 264), (538, 270), (519, 274), (495, 274), (476, 273), (456, 274), (435, 273), (420, 271), (404, 272), (385, 273), (367, 269), (355, 260)]
cloudBase=warm_edge(matte(cloudSrc,[cloudBody],1.0));draw(cloudBase,warm_edge(source(otter,'cloud-head-rig'),2,18),398,73)
mask=np.asarray(cloudBase.getchannel('A')).copy();mask[250:,544:]=0;cloudBase.putalpha(Image.fromarray(mask,'L'))
snowSrc=source(otter,'snow-base-smooth')
snowPath=[(349, 243), (351, 227), (364, 217), (379, 213), (389, 212), (399, 200), (402, 188), (397, 179), (397, 169), (401, 161), (397, 152), (389, 143), (382, 133), (379, 123), (381, 110), (390, 96), (401, 81), (418, 69), (438, 62), (458, 58), (478, 59), (496, 68), (512, 82), (522, 96), (529, 110), (531, 132), (527, 148), (521, 159), (530, 174), (535, 195), (535, 217), (545, 233), (550, 248), (553, 259), (550, 265), (533, 268), (512, 271), (494, 274), (472, 273), (450, 275), (430, 274), (403, 272), (382, 270), (362, 263), (351, 254)]
snowBase=recover_whiskers(warm_edge(matte(snowSrc,[snowPath],1.0),-1,14),snowSrc,(522,91,550,150));draw(snowBase,source(otter,'snow-held-ball-smooth'),462,154)
windSrc=source(otter,'wind-smooth-base')
windPath=[(347, 243), (352, 231), (364, 220), (379, 216), (392, 215), (401, 220), (406, 202), (411, 184), (414, 174), (403, 166), (398, 156), (394, 145), (386, 136), (383, 125), (384, 112), (391, 100), (401, 87), (415, 72), (435, 63), (453, 61), (474, 67), (492, 78), (506, 93), (516, 112), (518, 132), (517, 145), (516, 153), (521, 166), (526, 180), (529, 198), (535, 216), (540, 235), (547, 248), (553, 260), (544, 267), (525, 271), (505, 272), (485, 272), (463, 273), (443, 273), (423, 271), (405, 269), (386, 265), (365, 265), (351, 257)]
windBase=recover_whiskers(warm_edge(matte(windSrc,[windPath],1.0)),windSrc,(512,78,551,125))
# Preserve the original golden scarf overlap around the fixed neck joint.
root=matte(windSrc,[[(500,151),(518,145),(525,149),(532,155),(532,172),(527,183),(517,184),(505,173)]],.65)
ar=np.asarray(root).copy();rgb=ar[:,:,:3].astype(float);ar[:,:,3]=np.rint(ar[:,:,3]*np.clip((rgb[:,:,1]-rgb[:,:,2]-8)/30,0,1)).astype(np.uint8);draw(windBase,Image.fromarray(ar,'RGBA'),0,0)
nightSrc=source(otter,'night-smooth-base')
nightPath=[(382, 230), (376, 221), (378, 205), (384, 188), (392, 174), (405, 158), (423, 145), (444, 136), (460, 136), (478, 141), (493, 149), (507, 144), (522, 140), (544, 142), (562, 145), (580, 153), (599, 166), (612, 181), (623, 201), (625, 218), (623, 235), (616, 246), (605, 251), (588, 255), (565, 257), (543, 258), (521, 259), (506, 256), (491, 253), (474, 255), (453, 257), (433, 255), (414, 250), (398, 244), (385, 238)]
nightBase=warm_edge(matte(nightSrc,[nightPath],1.0))

# Keep the rest actions and species precise. Each action outputs whole image
# frames; fixed matte only filters actual original art. Effects are rendered
# per sample, no alternating opacity masks toggling complete bodies.
def pigment(im,point,bright=1):
 return tuple(int(x) for x in im.getpixel(point)[:3])

def dream(c,i,center):
 # A genuine small Z-shaped sleeping bubble redrawn every phase, grows and
 # fades only above the head; it never moves the sleeping animal or eyes.
 t=i/N
 for j in range(2):
  q=(t+j*.5)%1
  # fades at wrap so no hard popping
  opacity=math.sin(math.pi*q)**1.6;size=9+q*8
  x,y=center[0]+j*12+q*6,center[1]-q*14-j*5
  d=ImageDraw.Draw(c);a=round(165*opacity)
  d.ellipse((x-size/2,y-size/2,x+size/2,y+size/2),outline=(235,208,239,a),width=1)
  d.line([(x-size*.24,y-size*.19),(x+size*.23,y-size*.19),(x-size*.17,y+size*.16),(x+size*.23,y+size*.16)],fill=(246,231,247,a),width=1)

def normalized_weather(im,cut,i,kind):
 # Render the actor from the full original image onto a fixed canvas; ambient
 # effects (no rectangular background) are genuinely synthesized each phase.
 a=normalized(im,cut)
 c=rgba((160,160));d=ImageDraw.Draw(c);t=i/N
 if kind=='sun':
  for j,(x,y) in enumerate([(13,45),(139,50),(131,88),(24,88)]):
   q=(t+j*.19)%1;rr=1.5+.6*math.sin(TAU*q);alpha=round(130*math.sin(math.pi*q)**2)
   d.ellipse((x-rr,y-rr,x+rr,y+rr),fill=(247,196,94,alpha))
 elif kind=='cloud':
  # Original wispy textures transformed continuously in the full pose (no
  # padded sky plate); low alpha, changes curvature/opacity not crop translation.
  for j,(x,y) in enumerate([(8,20),(103,24)]):
   q=(t+j*.3)%1;src=source(otter,'cloud-vapor'+str(j));src=src.resize((49,17),Image.Resampling.LANCZOS)
   tex=brightness(local_flex(src,2*math.sin(TAU*q),2),.52+.28*math.sin(TAU*q));draw(c,tex,x,y)
 elif kind=='snow':
  # Every column has a period of 48px, and 16 × 3px exactly wraps.
  # The looping full-frame field therefore never flashes off or jumps.
  for j in range(8):
   x=7+(j*23)%147;phase=(j*11+j*j*7+i*3)%48;rr=.75+.3*(j%3)
   for yy in range(phase-48,160,48):
    if yy+rr<0:continue
    edge=min(max((yy-3)/5,0),max((157-yy)/5,0),1)
    d.ellipse((x-rr,yy-rr,x+rr,yy+rr),fill=(218,241,255,round((115+22*(j%4))*edge)))
 elif kind=='wind':
  for j,(x0,y0) in enumerate([(11,38),(22,81),(132,52),(132,90)]):
   q=(t+j*.23)%1;x=x0+q*15;y=y0-6*math.sin(math.pi*q);alpha=round(135*math.sin(math.pi*q)**2)
   # tiny actual leaf-shaped stroke, orientation evolves rather than pulling a block
   th=-.7+1.1*q;dx,dy=4*math.cos(th),4*math.sin(th)
   d.polygon([(x-dx,y-dy),(x-1,y-3),(x+dx,y+dy),(x+2,y+3)],fill=(191,153,82,alpha))
 elif kind=='night':
  for j,(x,y) in enumerate([(22,47),(45,31),(92,34),(130,55)]):
   q=(t+j*.27)%1;alpha=round(160*(.25+.75*math.sin(math.pi*q)**2));d.line((x-2,y,x+2,y),fill=(255,227,167,alpha),width=1);d.line((x,y-2,x,y+2),fill=(255,227,167,alpha),width=1)
 draw(c,a,0,0);return c

# We'll QA every source cutout visually and remove any bad bounding path rather
# than let a background plate or damaged anatomy become a delivered animation.
def pigNap(i):
 phase=math.sin(TAU*i/N)
 c=normalized(wave_region(napCut,2.0*phase,(285,447),(105,83)),(85,285,455,537));dream(c,i,(102,50));return c
def pig_sleep_edge_cleanup(c):
    """Edit alpha only in two source-confirmed residual regions: a trace of
    the purple/wood backdrop above the pig's curved back, and wooden trim
    above the rear/right coin stacks. The 160px positions are fixed across
    every pose; RGB and all true body/coin interior pixels stay unchanged.
    """
    ar=np.asarray(c).copy();alpha=ar[:,:,3].copy();r=ar[:,:,0].astype(float);g=ar[:,:,1].astype(float);b=ar[:,:,2].astype(float)
    for x in range(18,75):
        pink=(r[:,x]>=222)&(g[:,x]>=158)&(r[:,x]-b[:,x]>=23)&(alpha[:,x]>24)
        valid=np.where(pink & (np.arange(160)>50) & (np.arange(160)<98))[0]
        if len(valid)==0:continue
        y=int(valid[0])
        # The pre-fur pixels are backdrop. Retain only a dim, genuinely pink
        # antialias on the immediately adjacent edge; no separated islands.
        lo=50;hi=max(lo,y-1);alpha[lo:hi,x]=0
        if y>lo:
            keep=1 if r[y-1,x]>=207 and r[y-1,x]-b[y-1,x]>=25 else 0
            alpha[y-1,x]=round(alpha[y-1,x]*.32*keep)
    yy,xx=np.indices(alpha.shape)
    # The rear stack's actual gold rim starts at y117. Darker wood is outside.
    rear=(xx>=116)&(xx<=139)&(yy>=108)&(yy<=117)
    trueRim=(yy==117)&(r>=210)&(g>=170)&(g-b>=24)
    alpha[rear & ~trueRim]=0
    right=(xx>=143)&(xx<=159)&(yy>=131)&(yy<=139)
    trueRim2=(yy==139)&(r>=230)&(g>=175)&(g-b>=25)
    alpha[right & ~trueRim2]=0
    # Narrow inter-object gap; keep inner pink cheek and genuine coin columns.
    gap=(xx>=109)&(xx<116)&(yy>=120)&(yy<134)
    contamination=(r-b<37)&(g<185)
    alpha[gap & contamination]=0
    return Image.fromarray(np.dstack((ar[:,:,:3],alpha)).astype(np.uint8),'RGBA')

def pigSleep(i):
 c=normalized(gold_glint(wave_region(homeCut,1.8*math.sin(TAU*i/N),(245,443),(96,64)),i),(103,286,445,518))
 c=pig_sleep_edge_cleanup(c)
 # Source is already eyes closed; small dreamy bubbles and coin shimmer only.
 dream(c,i,(67,54))
 return c

def penguinSleep(i):
 c=normalized(wave_region(sleep,1.5*math.sin(TAU*i/N),(162,157),(130,69)),(0,0,*sleep.size));dream(c,i,(62,53));return c

def otterSun(i):
 im=sunBase.copy();plant=rgba((104,93));draw(plant,source(otter,'sun-grip-rig'),7,7);draw(im,rooted_leaf(plant,5*math.sin(TAU*i/N),44),458,142);blink_rgba(im,otter,[('sun-blink-0',454,99,True),('sun-blink-1',454,110,False)],easeblink(i))
 return normalized_weather(im,(354,61,568,276),i,'sun')
def otterCloud(i):
 im=wave_region(cloudBase,1.4*math.sin(TAU*i/N),(470,223),(59,43));blink_rgba(im,otter,[('cloud-blink-0',452,96,True),('cloud-blink-1',452,109,False)],easeblink(i))
 return normalized_weather(im,(346,64,566,279),i,'cloud')
def otterSnow(i):
 im=wave_region(snowBase,3.0*math.sin(TAU*i/N),(505,187),(47,46));blink_rgba(im,otter,[('snow-blink-0',451,111,True),('snow-blink-1',451,121,False),('snow-blink-2',503,91,True),('snow-blink-3',503,102,False)],easeblink(i))
 return normalized_weather(im,(340,50,565,279),i,'snow')
def otterWind(i):
 im=rgba(windBase.size);a=rgba((136,116));draw(a,source(otter,'wind-smooth-scarf'),3,8)
 a=local_flex(a,12.0*math.sin(TAU*i/N),4);draw(im,a,513,108);draw(im,windBase,0,0);draw(im,source(otter,'wind-smooth-scarf-root'),516,116)
 return normalized_weather(im,(338,52,650,278),i,'wind')
def otterNight(i):
 im=wave_region(nightBase,1.6*math.sin(TAU*i/N),(565,182),(65,41));return normalized_weather(im,(369,122,633,264),i,'night')

ACTIONS={'PigNap':pigNap,'PigSleep':pigSleep,'PenguinSleep':penguinSleep,'OtterSun':otterSun,'OtterCloud':otterCloud,'OtterSnow':otterSnow,'OtterWind':otterWind,'OtterNight':otterNight}

# The verified native font uses 20 GSUB ligatures (seconds parity and tenths).
# Only the bitmap payload and the unique sfnt names differ; no font program or
# arbitrary external fonts. The original first pose fallback is transparent.
def checksum(b):
 b=bytes(b);b+=b'\0'*(-len(b)%4);return sum(struct.unpack('>'+str(len(b)//4)+'I',b))&0xffffffff

def tables(source):return {k:bytearray(source[o:o+l]) for k,_,o,l in [struct.unpack_from('>4sIII',source,12+i*16) for i in range(struct.unpack_from('>H',source,4)[0])]}
def names_table(raw,name):
 fmt,n,start=struct.unpack_from('>HHH',raw);recs=[];ss=b''
 for i in range(n):
  p,e,lang,id,length,off=struct.unpack_from('>6H',raw,6+12*i);s=bytes(raw[start+off:start+off+length])
  a={1:name,3:name+'-Regular-2026-state',4:name+' Regular',6:name+'-Regular'}.get(id)
  if a:s=a.encode('utf-16be' if p==3 else 'mac_roman')
  recs.append(struct.pack('>6H',p,e,lang,id,len(s),len(ss)));ss+=s
 return struct.pack('>HHH',fmt,n,6+n*12)+b''.join(recs)+ss

def seal(t,path):
 struct.pack_into('>I',t[b'head'],8,0);keys=sorted(t);n=len(keys);search=2**int(math.log2(n));offset=12+16*n
 h=struct.pack('>IHHHH',0x10000,n,search*16,int(math.log2(search)),n*16-search*16);body=b''
 for key in keys:
  val=bytes(t[key]);pad=val+b'\0'*(-len(val)%4);h+=struct.pack('>4sIII',key,checksum(val),offset,len(val));body+=pad;offset+=len(pad)
 out=bytearray(h+body);head=struct.unpack_from('>4sIII',out,12+16*keys.index(b'head'))[2];struct.pack_into('>I',out,head+8,(0xB1B0AFBA-checksum(out))&0xffffffff)
 assert checksum(out)==0xB1B0AFBA;path.write_bytes(out)

def encode(im):
 a=io.BytesIO();im.save(a,format='PNG',optimize=True);return a.getvalue()

def build_action(name,frames):
 assert len(frames)==16 and all(im.size==(160,160) and im.getchannel('A').getextrema()==(0,255) for im in frames)
 p=[encode(im) for im in frames];assert len(set(p))>=8,(name,len(set(p)))
 t=tables((R/'PetPosePenguinRest-Regular.ttf').read_bytes());nm='PetPose'+name;t[b'name']=names_table(t[b'name'],nm)
 seq=[p[i*16//20] for i in range(20)];glyphs=[None,None,None]+seq[:10]+[None]+seq;assert len(glyphs)==34
 offsets=[];body=b'';base=4+4*(len(glyphs)+1)
 for im in glyphs:
  offsets.append(base+len(body))
  if im:body+=struct.pack('>hh',0,0)+b'png '+im
 offsets.append(base+len(body));strike=struct.pack('>HH',160,72)+b''.join(struct.pack('>I',x) for x in offsets)+body
 t[b'sbix']=struct.pack('>HHII',1,1,1,12)+strike
 file=R/(nm+'-Regular.ttf');seal(t,file);(R/('PetStill'+name+'.png')).write_bytes(p[0])
 return file

def proof(frames,name):
 union=np.maximum.reduce([np.asarray(i.getchannel('A')) for i in frames]);ys,xs=np.where(union>0);bounds=(int(xs.min()),int(ys.min()),int(xs.max())+1,int(ys.max())+1)
 body=Image.new('RGB',(4*162,4*182),'#f5f1e9');d=ImageDraw.Draw(body)
 for i,im in enumerate(frames):
  x=(i%4)*162;y=(i//4)*182;bg=Image.new('RGBA',(160,160),'#93b3ac' if i%2==0 else '#26343d');draw(bg,im,0,0);body.paste(bg.convert('RGB'),(x,y+18));d.text((x+6,y+3),str(i),fill='black')
  im.save(Q/(name+'-%02d.png'%i),optimize=True)
 body.save(Q/(name+'-proof.png'))
 print(name,'alpha union',bounds,'frames',len(set(encode(f) for f in frames)))
 return bounds

# Only render to review directory first. Explicit --resources can target scratch;
# copy into the product after visual approval. Caller supplies verified files.
for name,fn in ACTIONS.items():
 if args.only and name!=args.only:continue
 frames=[fn(i) for i in range(N)];proof(frames,name);file=build_action(name,frames)
 print(file.name,file.stat().st_size,hashlib.sha256(file.read_bytes()).hexdigest())

if args.only:raise SystemExit(0)

# A neutral unknown-weather still must not show rain or a false sun/cloud icon.
unknown=normalized(cloudBase,(346,64,566,279));(R/'PetStillOtterUnknown.png').write_bytes(encode(unknown))
unknown.save(Q/'OtterUnknown.png')
print('OtterUnknown alpha',unknown.getchannel('A').getbbox())

# Keep the independently proven medium rain data byte-for-byte. Light/heavy
# use the same single native decimal glyph as atomic cover; original paired
# tone stripes are shared so only rainfall density changes, never whole-body
# opacity or weather-card size. Ten ×4px =40px, exact phase rollover.
def u16(x):return struct.pack('>H',x)
def s16(x):return struct.pack('>h',x)
def rect(x0,y0,x1,y1):
 a,b,c,d=[round(x*1000/160) for x in (x0,160-y1,x1,160-y0)]
 return [(a,b),(a,d),(c,d),(c,b)]
def simple(contours):
 if not contours:return b''
 points=sum(contours,[]);xs=[x for x,y in points];ys=[y for x,y in points]
 ends=b'';total=0
 for contour in contours:total+=len(contour);ends+=u16(total-1)
 out=struct.pack('>hhhhh',len(contours),min(xs),min(ys),max(xs),max(ys))+ends+u16(0)+b'\1'*len(points)
 for arr in (xs,ys):
  prev=0
  for x in arr:out+=s16(x-prev);prev=x
 return out+b'\0'*(-len(out)%2)
def build_rain(name,columns,period,lengths):
 t=tables((R/'PetRainFast-Regular.ttf').read_bytes());glyphs=[b'']*13;shapes=[]
 for d in range(10):
  rr=[]
  for i,x in enumerate(columns):
   phase=(i*9+i*i*7+d*4)%period
   for y in range(phase-period,160,period):
    a=max(0,y);b=min(160,y+lengths[i%len(lengths)])
    if b>a:rr.append(rect(x-.9,a,x+.9,b))
  shapes.append(rr);glyphs[d+3]=simple(rr)
 locs=[];data=b''
 for g in glyphs:locs.append(len(data)//2);data+=g
 locs.append(len(data)//2);t[b'loca']=b''.join(u16(v) for v in locs);t[b'glyf']=data
 t[b'hmtx']=u16(1000)+b''.join(s16(struct.unpack_from('>h',g,2)[0] if g else 0) for g in glyphs)
 t[b'name']=names_table(t[b'name'],name)
 maxpts=max(sum(map(len,ch)) for ch in shapes);maxcts=max(map(len,shapes));struct.pack_into('>HH',t[b'maxp'],6,maxpts,maxcts)
 f=R/(name+'-Regular.ttf');seal(t,f);print(f.name,f.stat().st_size,hashlib.sha256(f.read_bytes()).hexdigest(),'strokes per frame',min(map(len,shapes)),max(map(len,shapes)))
cols=[8+8*k for k in range(19)]
build_rain('PetRainLight',cols[::2],40,[5,6,7])
build_rain('PetRainHeavy',cols,20,[9,11,13])
