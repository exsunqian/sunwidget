#!/usr/bin/env python3
"""Isolated alternate color vector COLR v0 probe, original pig frames with adaptive palette.
Not production: palette approximation and compositor refresh need empirical verification.
"""
from pathlib import Path
from PIL import Image
import numpy as np
import struct
from importlib.machinery import SourceFileLoader
R=Path(__file__).resolve().parent.parent
f=SourceFileLoader("sbix",str(R/"Scripts/make-color-fonts.py")).load_module()
u16=f.u16;u32=f.u32;s16=f.s16
frames=[Image.open(R/'Resources/AnimalFrames'/f'pig-{i*16//10:02d}.png').convert('RGBA') for i in range(10)]
sheet=Image.new('RGBA',(160,1600))
for i,im in enumerate(frames):sheet.alpha_composite(im,(0,160*i))
q=sheet.quantize(colors=256,method=Image.Quantize.FASTOCTREE,dither=Image.Dither.NONE)
# Pillow's converted RGBA records preserve alpha of the chosen adaptive palette.
arr=np.asarray(q);rgba=np.asarray(q.convert('RGBA'))
palette=[]
for i in range(256):
 loc=np.argwhere(arr==i)
 palette.append(tuple(int(v) for v in rgba[tuple(loc[0])]) if len(loc) else (0,0,0,0))
glyphs=[b'']*13;layers=[];records=[]
for index in range(10):
 mask=arr[160*index:160*(index+1)]
 first=len(layers);n=0
 for color in range(256):
  if palette[color][3]<3:continue
  if not (mask==color).any():continue
  rr=[]
  for y,row in enumerate(mask):
   x=0
   while x<160:
    if row[x]!=color:x+=1;continue
    j=x+1
    while j<160 and row[j]==color:j+=1
    rr.append(f.f.rect(x,y,j,y+1));x=j
  glyphs.append(f.f.simple(rr))
  layers.append((len(glyphs)-1,color));n+=1
 records.append((index+3,first,n))
n=len(glyphs);t=f.f.tables();data=b'';locs=[];lsb=[]
for g in glyphs:
 locs.append(len(data));lsb.append(struct.unpack_from('>h',g,2)[0] if g else 0);data+=g
locs.append(len(data))
t[b'loca']=b''.join(u32(x) for x in locs);t[b'glyf']=data
struct.pack_into('>h',t[b'head'],50,1)
# Compute exact glyph limits.
maxcont=max((struct.unpack_from('>h',g)[0] for g in glyphs if g),default=0)
maxpts=maxcont*4
struct.pack_into('>HHH',t[b'maxp'],4,n,maxpts,maxcont)
t[b'hmtx']=u16(1000)+b''.join(s16(x) for x in lsb)
t[b'post']=u32(0x30000)+t[b'post'][4:32]
t[b'name']=f.f.name_table(t[b'name'],'PetVectorPig')
colorOffset=14;layerOffset=14+len(records)*6
t[b'COLR']=struct.pack('>HHIIH',0,len(records),colorOffset,layerOffset,len(layers))+b''.join(struct.pack('>HHH',*r) for r in records)+b''.join(struct.pack('>HH',*r) for r in layers)
t[b'CPAL']=struct.pack('>HHHHIH',0,256,1,256,14,0)+b''.join(struct.pack('BBBB',b,g,r,a) for r,g,b,a in palette)
f.seal(t,R/'Resources/PetVectorPig-Regular.ttf')
q.convert('RGBA').save(R/'color-vector-quantized-proof.png')
print('COLR vector glyphs',n,'palette 256','layers',len(layers),'glyph bytes',len(data))
# Always-full central region plus moving transparent slit in unused top margin;
# this preserves RGB while forcing the dynamic mask itself to change.
f.f.build('PetOpaqueFast',[[f.f.rect(0,10,160,160),f.f.rect(0,0,160-d*10,10)] for d in range(10)])

