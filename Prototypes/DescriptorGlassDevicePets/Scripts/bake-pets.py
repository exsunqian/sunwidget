from pathlib import Path
from PIL import Image,ImageDraw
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
def pig(i):
 t=i/N; a=2*math.pi*t
 rise=(1-math.cos(a))/2; y=27-14*rise*2+14
 c=surface()
 gdraw(c,pi,pg,'pig-rear',dy=y)
 if t<=.5:
  # Straight down and behind the source artwork's slot opening. No visible return stroke.
  draw(c,pi['coin'],205,94+105*(t/.5)**1.5+y)
 gdraw(c,pi,pg,'fixed-eyes',dy=y)
 for n,dy in [('near-upper',-18),('near-lower',17),('far-upper',-12),('far-lower',12)]:
  gdraw(c,pi,pg,n,dy=y+dy*rise)
 gdraw(c,pi,pg,'one-piece',dy=y)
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

