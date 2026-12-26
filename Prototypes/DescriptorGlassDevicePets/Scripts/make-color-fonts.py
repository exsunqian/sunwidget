#!/usr/bin/env python3
"""Single atomic color bitmap digit glyph: original transparent full-pose frames."""
from pathlib import Path
import math,struct,io
from PIL import Image
from importlib.machinery import SourceFileLoader
R=Path(__file__).resolve().parent.parent
f=SourceFileLoader("glyphbase",str(R/"Scripts/make-atomic-font.py")).load_module()
def u16(n):return struct.pack(">H",n)
def s16(n):return struct.pack(">h",n)
def u32(n):return struct.pack(">I",n)
def seal(t,filename):
 keys=sorted(t);n=len(keys);s=2**int(math.log2(n));off=12+16*n
 struct.pack_into(">I",t[b'head'],8,0)
 directory=struct.pack(">IHHHH",0x10000,n,s*16,int(math.log2(s)),n*16-s*16);parts=[]
 for k in keys:
  val=bytes(t[k]);pad=val+b'\0'*(-len(val)%4)
  directory+=struct.pack(">4sIII",k,f.sum32(val),off,len(val));parts.append(pad);off+=len(pad)
 out=bytearray(directory+b''.join(parts));head=struct.unpack_from(">4sIII",out,12+16*keys.index(b'head'))[2]
 struct.pack_into('>I',out,head+8,(0xB1B0AFBA-f.sum32(out))&0xffffffff)
 assert f.sum32(out)==0xB1B0AFBA
 filename.write_bytes(out)
def font(name,images):
 # 13 glyph template: notdef, space, colon/dot, ten digits.
 t=f.tables()
 t[b'name']=f.name_table(t[b'name'],name)
 t[b'loca']=b'\0'*28
 t[b'glyf']=b'' # Only color bitmap outline, no extra foreground path.
 struct.pack_into(">HH",t[b'maxp'],6,0,0)
 # sbix offsets relative to the start of one strike. Each glyph bitmap is
 # authored 160x160 transparent RGBA and positioned at x=0, baseline y=0.
 data=b'';offsets=[];base=4+14*4
 for g,img in enumerate([None,None,None]+images):
  offsets.append(base+len(data))
  if img:
   data+=s16(0)+s16(0)+b'png '+img
 offsets.append(base+len(data))
 strike=u16(160)+u16(72)+b''.join(map(u32,offsets))+data
 t[b'sbix']=u16(1)+u16(1)+u32(1)+u32(12)+strike
 seal(t,R/'Resources'/(name+'-Regular.ttf'))
for tag in ['pig','penguin','otter']:
 seq=[]
 # Original high-detail full rendered poses, not newly drawn animal design.
 for d in range(10):
  i=round(d*16/10)%16
  p=R/'Resources/AnimalFrames'/f'{tag}-{i:02d}.png'
  img=Image.open(p).convert('RGBA');assert img.size==(160,160) and img.getchannel('A').getextrema()==(0,255)
  a=io.BytesIO();img.save(a,format='PNG',optimize=True);seq.append(a.getvalue())
 font("PetColor"+tag.title(),seq)
print("single-color-bitmap test fonts created")

