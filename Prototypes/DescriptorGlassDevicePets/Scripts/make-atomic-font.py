#!/usr/bin/env python3
"""Create atomic, single-clock glyph masks from the previously tested original RainBlink font."""
from pathlib import Path
import math,struct
R=Path(__file__).resolve().parent.parent
F=R/'Resources'
template=(F/'RainBlink-Regular.ttf').read_bytes()
def u16(x):return struct.pack('>H',x)
def s16(x):return struct.pack('>h',x)
def u32(x):return struct.pack('>I',x)
def unpack(fmt,b,offset=0):return struct.unpack_from(fmt,b,offset)
def sum32(b):
 b+=b'\0'*(-len(b)%4)
 return sum(unpack('>'+str(len(b)//4)+'I',b))&0xffffffff
def rect(x0,y0,x1,y1,dim=160):
 # top-down pixel coordinates to font's 1000 em Cartesian coords
 a,b,c,d=map(lambda x:round(x*1000/dim),(x0,dim-y1,x1,dim-y0))
 return [(a,b),(a,d),(c,d),(c,b)]
def simple(contours):
 if not contours:return b''
 points=sum(contours,[]);xs=[x for x,y in points];ys=[y for x,y in points];total=0;ends=b''
 for contour in contours:
  total+=len(contour);ends+=u16(total-1)
 out=struct.pack('>hhhhh',len(contours),min(xs),min(ys),max(xs),max(ys))+ends+u16(0)+b'\1'*len(points)
 for arr in (xs,ys):
  prev=0
  for x in arr:out+=s16(x-prev);prev=x
 return out+b'\0'*(-len(out)%2)
def tables():
 return {tag:bytearray(template[o:o+n]) for tag,c,o,n in [unpack('>4sIII',template,12+i*16) for i in range(unpack(">H",template,4)[0])]}
def name_table(old,family):
 # Keep the original synthetic-font copyright; distinguish family/unique/full/PS IDs.
 fmt,n,start=unpack('>HHH',old); recs=[]; strings=b''
 for i in range(n):
  platform,enc,lang,nid,length,offset=unpack('>6H',old,6+12*i)
  raw=bytes(old[start+offset:start+offset+length])
  v={1:family,3:family+"-Regular-2026-v8",4:family+" Regular",6:family+"-Regular"}.get(nid)
  if v:raw=v.encode('utf-16be' if platform==3 else 'mac_roman')
  recs.append(struct.pack('>6H',platform,enc,lang,nid,len(raw),len(strings)));strings+=raw
 return struct.pack('>HHH',fmt,n,6+12*n)+b''.join(recs)+strings
def build(family,shapes):
 t=tables(); glyphs=[b'']*13
 for d in range(10):glyphs[d+3]=simple(shapes[d])
 locs=[];data=b''
 for g in glyphs:locs.append(len(data)//2);data+=g
 locs.append(len(data)//2)
 t[b'loca']=b''.join(u16(v) for v in locs);t[b'glyf']=data
 # CoreText honors the actual left-side-bearing; preserve glyph-space absolute x.
 t[b'hmtx']=u16(1000)+b''.join(s16(unpack('>h',g,2)[0] if g else 0) for g in glyphs)
 t[b'name']=name_table(t[b'name'],family)
 # Update limits, preserve original hmtx, cmap mapping 0..9->3..12, glyph metrics.
 maxpts=max((sum(map(len,ch)) for ch in shapes),default=0);maxcts=max(map(len,shapes))
 struct.pack_into('>HH',t[b'maxp'],6,maxpts,maxcts)
 struct.pack_into('>I',t[b'head'],8,0)
 keys=sorted(t);n=len(keys);s=2**int(math.log2(n));start=12+n*16
 out=struct.pack('>IHHHH',0x10000,n,s*16,int(math.log2(s)),n*16-s*16);parts=[]
 for k in keys:
  val=bytes(t[k]);padded=val+b'\0'*(-len(val)%4)
  out+=struct.pack('>4sIII',k,sum32(val),start,len(val));parts.append(padded);start+=len(padded)
 out=bytearray(out+b''.join(parts))
 headidx=keys.index(b'head');head=unpack('>4sIII',out,12+16*headidx)[2]
 struct.pack_into('>I',out,head+8,(0xB1B0AFBA-sum32(out))&0xffffffff)
 assert sum32(out)==0xB1B0AFBA
 (F/(family+'-Regular.ttf')).write_bytes(out)
# digit 0/1/2/3 each expose distinct sprite rectangle; coin occluded naturally below body.
coinRects=[(67,1,81,21),(67,23,81,43),(67,45,81,65),(67,67,81,87)]
dmap=[0,1,2,3,-1,0,1,2,3,-1]
build("PetCoin",[[rect(*coinRects[d])] if d>=0 else [] for d in dmap])
# Atomic rain masks: every glyph has the same number of strokes. Each group (fixed columns)
# changes at different subsecond offsets. Glyph pixels contain one shape per falling streak;
# dark and light sides are supplied by a static paired-tone stripe texture.
columns=[8+8*i for i in range(19)]
for group in range(4):
 xs=[x for i,x in enumerate(columns) if i%4==group]
 all=[]
 for d in range(10):
  rr=[]
  for i,x in enumerate(xs):
   # 4 time-independent drops per column; each digit advances 8px downward,
   # period divides 80px so the decimal rollover is phase-continuous.
   period=40; phase=(group*9+i*13+d*8)%period
   for y in range(phase-period,160,period):
    y0=max(0,y);y1=min(160,y+7+(i%3)*2)
    if y1>y0:rr.append(rect(x-.9,y0,x+.9,y1))
  all.append(rr)
 build("PetRain"+str(group),all)
# Two / ten steps: actual local overlays, blink once per five seconds.
build("PetBlink",[[rect(0,0,160,160)] if d in (3,8) else [] for d in range(10)])
build("PetPulse",[[rect(0,0,160,160)] if d in (2,3,7,8) else [] for d in range(10)])
print("Atomic font assets created")

