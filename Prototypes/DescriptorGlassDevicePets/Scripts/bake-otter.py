from pathlib import Path
from PIL import Image,ImageDraw
import math,json,random,zipfile,io,hashlib
from importlib.machinery import SourceFileLoader
b=SourceFileLoader("bake",str(Path(__file__).with_name("bake-pets.py"))).load_module()
z=zipfile.ZipFile(next((b.R/"input").glob("Otter*.swt")))
ls=json.JSONDecoder().raw_decode(z.read('main.jsx').decode().split("const RAIN_LEVELS=")[1])[0]['medium']['layers']
def img(n):return Image.open(io.BytesIO(z.read('image/'+n))).convert("RGBA")
for i in range(b.N):
 t=i/b.N; theta=2*math.pi*t
 c=Image.new('RGBA',(720,320)); rain=ImageDraw.Draw(c)
 # Equal-density transparent rain without carrying across the original opaque river/sky.
 # Stagger births and wrap individual streaks vertically; no frame has a dry background.
 for j in range(34):
  x=320+((j*91+19)%301);h=7+(j*5)%9; per=48+8*(j%3)
  y=((j*11+5*j*j+round(t*per))%per)-per
  while y<318:
   rain.line((x,y,x,y+h),fill=(138,204,234,110+(j*29)%55),width=1+(j%7==0))
   y+=per
 for row in ls:
  n=row["file"];m=row["motion"];typ=m["type"];x,y,w,h=row["box"]
  if typ not in ("static","orbit","blink","railfall"):continue
  a=img(n).resize((round(w),round(h)),Image.Resampling.LANCZOS)
  if typ=='static':
   # The original river occlusion pass deliberately stretched beyond fur. Remove
   # cool blue-gray river only; protect eye/highlights in the face interior.
   px=a.load()
   for sy in range(a.height):
    for sx in range(a.width):
     r,g,bb,al=px[sx,sy]
     if not al or (72<sx<161 and 12<sy<96):continue
     keep=max(0,min(1,(r-bb-2)/17))
     if sx>172 and 20<sy<64 and r>114 and (r-bb)<12:
      # Neutral whisker pigments mixed into dark-blue scenery are isolated
      # as soft warm whiskers, not retained as opaque blocks.
      strength=max(0,min(.8,(r-113)/149))
      px[sx,sy]=(235,225,213,round(al*max(keep,strength)))
     elif keep<1: px[sx,sy]=(r,g,bb,round(al*keep))
  if typ=="orbit": x+=math.sin(theta)*m.get('rx',0);y+=math.cos(theta)*m.get('ry',0)
  if typ=="blink":
   frac=max(0,1-abs(t-.75)/.12)
   if frac==0:continue
   reveal=max(1,round(h*frac))
   if m.get('reveal')=='bottom':a=a.crop((0,h-reveal,w,h));y+=h-reveal
   else:a=a.crop((0,0,w,reveal))
  if typ=="railfall":
   if t>.75:continue
   y+=t*t*30
  c.alpha_composite(a,(round(x),round(y)))
 # Fixed crop preserves every body frame, removes only empty desktop scene around the animal.
 c=c.crop((323,12,610,299))
 b.normalize(c).save(b.F/f'otter-{i:02d}.png',optimize=True)
b.strip()
sheet=Image.new('RGB',(480,160*4),'#ccdae3')
for k,i in enumerate([0,4,8,12]):
 a=Image.open(b.F/f'matrix-{i:02d}.png');sheet.paste(a,(0,k*160),a)
sheet.save(b.R/'matrix-proof.png')
for name in ['pig','penguin','otter','matrix']:
 frames=[Image.open(b.F/f'{name}-{i:02d}.png') for i in range(16)]
 print(name,len({hashlib.sha256(im.tobytes()).hexdigest() for im in frames}),'unique of 16',sum(im.getchannel('A').histogram()[0] for im in frames)/sum(im.width*im.height for im in frames))
 assert all(im.getextrema()[3]==(0,255) for im in frames)

