#!/usr/bin/env python3
"""Atomic fractional-digit masks and gold fill. No duplicated full-pose layers."""
from pathlib import Path
import io,zipfile,math
from PIL import Image,ImageDraw
import numpy as np
from importlib.machinery import SourceFileLoader
R=Path(__file__).resolve().parent.parent
f=SourceFileLoader("glyphbase",str(R/"Scripts/make-atomic-font.py")).load_module()
P=R/"Resources"/"AtomicAnimalParts"
z=zipfile.ZipFile(next((R/"input").glob("Piggy*.swt")))
coin=Image.open(io.BytesIO(z.read("image/coin.png"))).convert('RGBA')
coin.thumbnail((13,19),Image.Resampling.LANCZOS)
a=np.array(coin);h,w=a.shape[:2];x0=round(74-w/2)
# Draw actual original coin alpha silhouette as run-length outline.
# Every digit contains that one connected outline at its own vertical location.
# The source colors below are carried in one static gold pigment ramp.
sh=[];origins=[]
for d in range(10):
 if d==9:sh.append([]);origins.append(-1);continue
 y0=round(d*8.2);row=[];origins.append(y0)
 for yy in range(h):
  inside=(a[yy,:,3]>=92);x=0
  while x<w:
   if not inside[x]:x+=1;continue
   k=x+1
   while k<w and inside[k]:k+=1
   row.append(f.rect(x0+x,y0+yy,x0+k,y0+yy+1));x=k
 sh.append(row)
f.build("PetCoinFast",sh)
# Preserve horizontal relief colors from the real coin pixels. The stationary
# color field is intentionally not presented as exact original coin print.
# Gold highlights move relative to falling outline, as a small optical glint.
alpha=a[:,:,3:4].astype(float)/255
column=(a[:,:,:3]*alpha).sum(axis=0)/np.maximum(alpha.sum(axis=0),1e-9)
gold=np.zeros((160,160,4),dtype=np.uint8)
for y in range(160):
 for x in range(w):
  rgb=column[x]*(.95+.15*(.5+.5*math.sin(y*.18+x*.35)))+3*(.5+.5*math.cos(y*.45-x*.45))
  gold[y,x0+x,:3]=np.uint8(np.clip(rgb,0,255));gold[y,x0+x,3]=255
Image.fromarray(gold).save(P/'coin-fast-texture.png',optimize=True)
# Single full-field moving rain glyph. At 10 Hz 4 px/phase, period40
# gives uniform downward movement through the decimal rollover.
sh=[]
for d in range(10):
 rr=[]
 for i,x in enumerate(8+8*k for k in range(19)):
  period=40;phase=(i*9+i*i*7+d*4)%period
  for y in range(phase-period,160,period):
   a=max(0,y);b=min(160,y+7+(i%3)*2)
   if b>a:rr.append(f.rect(x-.9,a,x+.9,b))
 sh.append(rr)
f.build("PetRainFast",sh)
# Brief blink, gated by an existing coarse five-second cycle. One layer only:
# no part of alpha changes (all eye corrections stay inside opaque base).
f.build("PetBlinkFast",[[f.rect(0,0,160,160)] if d in (7,8) else [] for d in range(10)])
print("fractional coin y",origins,"new fonts PetCoinFast, PetRainFast, PetBlinkFast")

