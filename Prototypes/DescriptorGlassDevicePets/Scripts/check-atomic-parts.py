from PIL import Image,ImageChops,ImageDraw
from pathlib import Path
import numpy as np
R=Path(__file__).resolve().parent.parent
D=R/"Resources/AtomicAnimalParts"; G=R/"AtomicMaskProof"
def part(s):return Image.open(D/(s+".png")).convert('RGBA')
def mask(name,i):return Image.open(G/(name+'-'+str(i)+'.png')).convert("RGBA").getchannel('A')
def layer(partname,font,phase):
 p=part(partname);p.putalpha(ImageChops.multiply(p.getchannel('A'),mask(font,phase)))
 return p
def render(tag,t):
 i=int(t)%10;im=Image.new('RGBA',(160,160))
 if tag=='pig':
  im.alpha_composite(layer("coin-atlas","PetCoin",i))
 if tag=='otter':
  for q in range(4):
   g=int(t-q*.25)%10
   im.alpha_composite(layer("rain-tones","PetRain"+str(q),g))
 im.alpha_composite(part(tag+"-body"))
 im.alpha_composite(layer(tag+"-blink","PetBlink",i))
 if tag=='penguin':im.alpha_composite(layer("penguin-wing","PetPulse",i))
 if tag=='otter':im.alpha_composite(layer("otter-leaf","PetPulse",i))
 return im
for tag in ["pig","penguin","otter"]:
 body=part(tag+'-body')
 for n in [tag+'-blink']+(['penguin-wing'] if tag=='penguin' else ['otter-leaf'] if tag=='otter' else []):
  a=np.array(part(n).getchannel("A"));b=np.array(body.getchannel("A"))
  assert not ((a>0)&(b<253)).any()
 print(tag,'complete unmasked body; every movement patch inside full opacity')
for i in range(10):
 m=mask("PetCoin",i);c=layer("coin-atlas","PetCoin",i)
 b=c.getbbox()
 print('coin',i,b)
 if i%5<4:
  assert b and b[3]-b[1]<=20 and b[2]-b[0]<=14
 else:assert not b
for group in range(4):
 counts=[]
 for i in range(10):
  a=np.array(mask("PetRain"+str(group),i))
  counts.append(np.count_nonzero(a))
 assert min(counts)>0; assert max(counts)/min(counts)<1.4
 print('rain',group,'nonzero min/max',min(counts),max(counts))
sheet=Image.new('RGB',(480,160*5),'#B9D7C9')
for row,t in enumerate((0.,1.25,2.5,3.75,4.)):
 for col,tag in enumerate(["pig","penguin","otter"]):
  im=render(tag,t);sheet.paste(im,(col*160,row*160),im)
sheet.save(R/"atomic-final-proof.png")

