#!/usr/bin/env python3
from pathlib import Path
import struct,math,io,sys
from PIL import Image
from importlib.machinery import SourceFileLoader
R=Path(__file__).resolve().parent.parent
f=SourceFileLoader("sbix",str(R/"Scripts/make-color-fonts.py")).load_module()
u16=f.u16;u32=f.u32;s16=f.s16
# Make a distinct cmap glyph for decimal point to avoid ligating minute colon.
def cmap():
 segs=[(32,32,1-32),(46,46,13-46),(48,57,3-48),(58,58,2-58),(65535,65535,1)]
 n=len(segs);power=2**int(math.log2(n))
 sub=struct.pack(">HHHHHHH",4,16+8*n,0,n*2,power*2,int(math.log2(power)),2*n-2*power)
 sub+=b''.join(u16(e) for a,e,d in segs)+u16(0)+b''.join(u16(a) for a,e,d in segs)+b''.join(u16(d%65536) for a,e,d in segs)+b'\0'*(2*n)
 return struct.pack(">HHHHIHHI",0,2,0,3,20,3,1,20)+sub
def lookup():
 sets=[]
 for second in range(10):
  ls=[]
  for fraction in range(10):
   # one glyph for three characters [last second digit, decimal, tenth]
   id=14+(second%2)*10+fraction
   ls.append(u16(id)+u16(3)+u16(13)+u16(fraction+3))
  n=len(ls);off=2+2*n;table=u16(n)
  for v in ls:table+=u16(off);off+=len(v)
  sets.append(table+b''.join(ls))
 n=len(sets);cover=u16(1)+u16(n)+b''.join(u16(d+3) for d in range(n))
 off=6+2*n;sub=u16(1)+u16(off+sum(map(len,sets)))+u16(n)
 for s in sets:sub+=u16(off);off+=len(s)
 sub+=b''.join(sets)+cover
 look=u16(4)+u16(0)+u16(1)+u16(8)+sub
 return u16(1)+u16(4)+look
def gsub():
 lang=u16(0)+u16(0xFFFF)+u16(1)+u16(0)
 script=u16(4)+u16(0)+lang
 sl=u16(1)+b'DFLT'+u16(8)+script
 feat=u16(0)+u16(1)+u16(0)
 fl=u16(1)+b'liga'+u16(8)+feat
 ll=lookup()
 return u32(0x10000)+u16(10)+u16(10+len(sl))+u16(10+len(sl)+len(fl))+sl+fl+ll
# Existing original otter body frames exclude independently added old background rain
# only; body, leaf, eyes and leaf-tip droplet geometry unchanged.
PIG_ONLY="--pig-only" in sys.argv
if not PIG_ONLY:
 p=R/"Scripts"/"bake-otter.py";s=p.read_text()
 i=s.index(' # Equal-density transparent rain');j=s.index(' for row in ls:',i)
 s=s[:i]+s[j:]
 s=s[:s.index('b.strip()')].replace("f'otter-{i:02d}.png'","f'otter-actor-{i:02d}.png'")
 g=R/"Scripts"/"bake-otter-actor.py";g.write_text(s)
 SourceFileLoader("otteractor",str(g)).load_module()
def image(tag,i):
 p=R/'Resources/AnimalFrames'/f'{tag}-{i:02d}.png'
 img=Image.open(p).convert('RGBA');a=io.BytesIO();img.save(a,format='PNG',optimize=True);return a.getvalue()
def make(name,tag):
 # 20 temporal positions over two seconds. Every original 16-frame pose is
 # selected once or twice; sequence order and two-second cycle retained.
 seq=[image(tag,(i*16//20)%16) for i in range(20)]
 # Keep standalone digits valid fallbacks if the dynamic formatter splits ligatures.
 glyphs=[None,None,None]+seq[:10]+[None]+seq
 n=len(glyphs);t=f.f.tables();t[b'name']=f.f.name_table(t[b'name'],name)
 t[b'cmap']=cmap();t[b'GSUB']=gsub()
 t[b'loca']=b'\0'*(2*(n+1));t[b'glyf']=b''
 struct.pack_into(">HHH",t[b'maxp'],4,n,0,0)
 t[b'hmtx']=u16(1000)+b'\0'*(2*n)
 t[b'post']=u32(0x30000)+t[b'post'][4:32]
 base=4+4*(n+1);data=b'';offsets=[]
 for im in glyphs:
  offsets.append(base+len(data))
  if im:data+=s16(0)+s16(0)+b'png '+im
 offsets.append(base+len(data))
 strike=u16(160)+u16(72)+b''.join(map(u32,offsets))+data
 t[b'sbix']=u16(1)+u16(1)+u32(1)+u32(12)+strike
 f.seal(t,R/'Resources'/(name+'-Regular.ttf'))
for n,tag in [('Pig','pig'),('Penguin','penguin'),('Otter','otter-actor')]:
 if not PIG_ONLY or tag=="pig":make("PetPose"+n,tag)
print("20 atomic full body positions generated over two seconds")

