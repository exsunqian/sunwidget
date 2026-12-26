#!/usr/bin/env python3
from pathlib import Path
from PIL import Image
import hashlib,math,zipfile
r=Path(__file__).resolve().parent.parent
p=r/'Resources'/'AnimalFrames'
sets={'pig':(160,160),'penguin':(160,160),'otter':(160,160),'matrix':(480,160)}
for tag,size in sets.items():
 files=[p/f"{tag}-{i:02d}.png" for i in range(16)]
 seen=set()
 for f in files:
  im=Image.open(f);assert im.mode=='RGBA' and im.size==size and im.getchannel('A').getextrema()==(0,255),f.name
  seen.add(hashlib.sha256(im.tobytes()).digest())
 assert len(seen)>=15
 print(f'{tag}: 16 enrolled frames, {len(seen)} unique, transparent pixels in each')
# Equivalent parity-only mathematical model; physical WidgetKit compositor still needs observation.
def gate(t,i):
 return (math.floor(t-i/8)%2)==0 and (math.floor(t-(i+1)/8-1)%2)==0
idxs=set()
for h in range(4):
 for k in range(1600):
  t=3600*h+100+k/800
  live=[i for i in range(16) if gate(t,i)]
  assert len(live)==1, (t,live)
  idxs.update(live)
assert len(idxs)==16
print('16/16 phases; exactly one foreground per each of 6400 sampled times in ideal timer model; not device evidence.')
assert len(list(p.glob('*.png')))==64
for f in (r/'input').glob('*.swt'):
 with zipfile.ZipFile(f) as z:assert z.testzip() is None
 print(f.name,hashlib.sha256(f.read_bytes()).hexdigest())

