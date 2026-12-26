from pathlib import Path
from PIL import Image,ImageDraw
import numpy as np
import io,json,math,zipfile,re,hashlib
R=Path(__file__).resolve().parent.parent
F=R/'Resources'/'AnimalFrames'
F.mkdir(parents=True,exist_ok=True)
N=16
def sources(pattern,geom):
 z=zipfile.ZipFile(next((R/'input').glob(pattern)))
 code=z.read('main.jsx').decode()
 geometry=json.loads(re.search(geom,code).group(1))
 imgs={Path(n).stem:Image.open(io.BytesIO(z.read(n))).convert("RGBA") for n in z.namelist() if n.startswith("image/") and n.endswith(".png")}
 return geometry,imgs,code
pg,pi,pc=sources('Piggy*.swt',r'const geom=(\{[^\n]*?\}), dim')
qg,qi,qc=sources('Penguin*.swt',r'const GEO=(\{[^\n]*?\});')
routes=json.loads(re.search(r'const STEPROUTES=(\{[^\n]+?\});',qc).group(1))
def surface(): return Image.new('RGBA',(480,480))
def draw(c,im,x,y): c.alpha_composite(im,(round(x),round(y)))
def gdraw(c,ims,geo,name,dx=0,dy=0):
 x,y,xx,yy=geo[name+'.png']; wh=(round(xx-x),round(yy-y)); im=ims[name]
 if im.size!=wh: im=im.resize(wh,Image.Resampling.LANCZOS)
 draw(c,im,x+dx,y+dy)
# Far eye (pig's anatomical LEFT, screen right) uses an anatomically fixed socket.
# Its original far-upper skin patch includes the *outer head silhouette*, so
# translating it upward to open the eyelid caused an obvious detached fur flap.
# Use the original static closed-eye skin as stable color+alpha, and reveal the
# original iris only within the fixed aperture. No free-moving eyelid crop.
FAR_BOX=(292,222,337,280)
def far_eye_paint():
 def layers(names):
  c=surface()
  for n in names:gdraw(c,pi,pg,n)
  return c.crop(FAR_BOX)
 closed=np.array(layers(['fixed-eyes','far-upper','far-lower','one-piece']),dtype=np.float64)
 opened=np.array(layers(['fixed-eyes','one-piece']),dtype=np.float64)
 eye=np.array(layers(['fixed-eyes']),dtype=np.float64)
 body=np.array(layers(['one-piece']),dtype=np.float64)
 # Protect the stable head contour/skin and reveal only native iris pixels
 # not obscured by the original one-piece head. The opened reference may
 # have transparent fringe beyond its eyelid aperture; never expose it.
 stable=(closed[...,3]>=250)&(opened[...,3]>=250)
 inside=np.clip((eye[...,3]-12)/243,0,1)*np.clip((opened[...,3]-12)/243,0,1)*(1-body[...,3]/255)*stable
 yy,xx=np.indices(inside.shape)
 support=(eye[...,3]>128)&stable
 mid=(yy[support].min()+yy[support].max())/2
 radius=max(abs(yy[support]-mid))+1
 return closed,opened,inside,yy,mid,radius
FAR_CLOSED,FAR_OPEN,FAR_INSIDE,FAR_YY,FAR_MID,FAR_RAD=far_eye_paint()
def fixed_far_eye(c,y,rise):
 
 # Smooth aperture opening across the fixed iris. Eyelid texture is stationary
 # while the revealed height grows and shrinks. Preserve the natural open head alpha exactly, including when closed.
 amt=min(1,max(0,rise))
 extent=amt*(FAR_RAD+1.2)
 gate=np.clip((extent-np.abs(FAR_YY-FAR_MID)+0.6)/1.2,0,1) if amt>0 else np.zeros_like(FAR_YY,dtype=float)
 if amt>=.995:gate=np.ones_like(gate)
 w=(FAR_INSIDE*gate)[...,None]
 arr=FAR_CLOSED.copy()
 arr[...,:3]=FAR_CLOSED[...,:3]*(1-w)+FAR_OPEN[...,:3]*w
 # The intact natural open head outline is the fixed alpha envelope for
 # every openness: the old closed crop contains an unnecessarily broad fur flap.
 arr[...,3]=FAR_OPEN[...,3]
 arr=np.rint(arr).clip(0,255).astype('uint8')
 # Both references contain the fixed head/eye in body-local coordinates.
 # Paste only this far-eye region, keeping the rest of the actual pose identical.
 c.paste(Image.fromarray(arr,'RGBA'),(FAR_BOX[0],round(FAR_BOX[1]+y)))
def pig(i):
 t=i/N; a=2*math.pi*t
 rise=(1-math.cos(a))/2; y=27-14*rise*2+14
 c=surface()
 gdraw(c,pi,pg,'pig-rear',dy=y)
 if t<=.5:
  # Straight down and behind the source artwork's slot opening. No visible return stroke.
  draw(c,pi['coin'],205,94+105*(t/.5)**1.5+y)
 gdraw(c,pi,pg,'fixed-eyes',dy=y)
 for n,dy in [('near-upper',-18),('near-lower',17),('far-upper',0),('far-lower',0)]:
  gdraw(c,pi,pg,n,dy=y+dy*rise)
 gdraw(c,pi,pg,'one-piece',dy=y)
 fixed_far_eye(c,y,rise)
 return c.crop((60,91,397,450))
def peng(i):
 t=i/N; angle=2*math.pi*t; c=surface()
 def pose(route):
  x,y,h=routes[route]; sc=480/164
  for k,dx,dy in h:
   # Fourier route: each translated point rotates about the path's fixed centre.
   b=k*angle; x+=dx*math.cos(b)-dy*math.sin(b);y+=dx*math.sin(b)+dy*math.cos(b)
  return x*sc,y*sc
 for name,route in [('ankle-far','far'),('ankle-near','near'),('step-far','far'),('step-near','near')]:
  x,y=pose(route);gdraw(c,qi,qg,name,x,y)
 x,y=pose('body'); px,py=qg['march-body.png'][:2]; factor=480/164
 def local(n,dx=0,dy=0):draw(c,qi[n],px+x+dx,py+y+dy)
 # Source-defined wing-body-depth, same pupil / eyelid mattes, feet and wing tapered offsets.
 local('far-root',1.56*factor,16.3*factor)
 w=math.sin(2*angle);local('far-soft',(1.6575+.7346*w+.092*math.sin(4*angle))*factor,(20.5708+1.845*w)*factor)
 local('day-iris')
 shutter=.6*math.sin(angle)-.4*math.sin(3*angle)
 local('day-lower',0,-9*shutter);local('day-upper',0,10.8*shutter)
 local('march-body')
 for n,dx,dy,cur in re.findall(r'plume\("flipper-(\d+)\.png",([-\d.]+),([-\d.]+),([-\d.]+)\)',qc):
  local('flipper-'+n,(float(dx)*w+float(cur)*math.sin(4*angle))*factor,(20.5+float(dy)*w)*factor)
 return c.crop((51,201,278,452))
def normalize(im,size=160):
 out=Image.new('RGBA',(size,size))
 im.thumbnail((size-4,size-4),Image.Resampling.LANCZOS)
 out.alpha_composite(im,((size-im.width)//2,size-im.height-2))
 return out
for i in range(N):
 for name,fn in [('pig',pig),('penguin',peng)]:
  normalize(fn(i)).save(F/(name+f'-{i:02d}.png'),optimize=True)
def strip():
 for i in range(N):
  out=Image.new('RGBA',(480,160))
  for x,tag in enumerate(('pig','penguin','otter')):
   out.alpha_composite(Image.open(F/(tag+f'-{i:02d}.png')).convert('RGBA'),(x*160,0))
  out.save(F/f'matrix-{i:02d}.png',optimize=True)
if all((F/f'otter-{i:02d}.png').exists() for i in range(N)):strip()

