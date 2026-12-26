from PIL import Image,ImageChops
from pathlib import Path
import numpy as np
R=Path(__file__).resolve().parent.parent;P=R/'Resources/AtomicAnimalParts';F=R/'AtomicMaskProof'
def source(s):return Image.open(P/(s+'.png')).convert('RGBA')
def clip(n,m,d):
 a=source(n);b=Image.open(F/(m+'-'+str(d)+'.png')).convert('RGBA').getchannel('A')
 a.putalpha(ImageChops.multiply(a.getchannel('A'),b));return a
sheet=Image.new('RGB',(1600,320),'#B9D7C9')
rain=[];coin=[];seen=set()
for d in range(10):
 c=clip("coin-fast-texture","PetCoinFast",d)
 assert bool(c.getbbox())==(d<9)
 if d<9:
  x,y,X,Y=c.getbbox();assert X-x<=13 and Y-y<=19,(d,c.getbbox());coin.append((x,y,X,Y))
 c.alpha_composite(source("pig-body"));sheet.paste(c,(160*d,0),c)
 r=clip("rain-tones","PetRainFast",d);rain.append(np.asarray(r)[...,3].sum());seen.add(r.tobytes());r.alpha_composite(source("otter-body"));sheet.paste(r,(160*d,160),r)
assert len(seen)==10
assert max(rain)/min(rain)<1.08
assert all(coin[i+1][1]>coin[i][1] for i in range(len(coin)-1))
print("coin positions",coin,"only ninth hidden")
print("rain all 10 unique, relative alpha coverage min,max",min(rain),max(rain),max(rain)/min(rain))
sheet.save(R/'fractional-composed-proof.png')

