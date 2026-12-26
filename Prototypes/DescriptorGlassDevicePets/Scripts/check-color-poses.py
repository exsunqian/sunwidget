from pathlib import Path
from PIL import Image
import numpy as np
R=Path(__file__).resolve().parent.parent
P=R/'ColorGlyphProof';A=R/'Resources/AnimalFrames'
def pm(im):
 a=np.asarray(im.convert('RGBA'),dtype=float)/255
 return np.concatenate((a[:,:,:3]*a[:,:,3:4],a[:,:,3:4]),axis=2)
for name,tag in [('Pig','pig'),('Penguin','penguin'),('Otter','otter-actor')]:
 refs=[];er=[]
 for i in range(20):
  r=Image.open(A/f'{tag}-{i*16//20:02d}.png');c=Image.open(P/f'PetPose{name}-ct-{i}.png')
  assert r.size==c.size==(160,160);x=pm(r);y=pm(c);d=np.abs(x-y)*255;er.append(d.ravel());refs.append(y)
  assert int(np.asarray(c)[...,3].min())==0
 e=np.concatenate(er)
 print(name,'CoreText-v-original premult p95',np.quantile(e,.95),'max',e.max(),'mean',e.mean())
 assert np.quantile(e,.95)<1.0
 # Real SwiftUI formatted last-three-char ligature pure-color glyph vs CoreText glyph:
 errs=[]
 for i in range(20):
  im=Image.open(P/f'PetPose{name}-dynamic-{i}.png');a=pm(im.crop((0,im.height-160,160,im.height)))
  err=min(np.mean(np.abs(ref-a))*255 for ref in refs);errs.append(err)
 print(name,'dynamic p95 mean-error',np.quantile(errs,.95),'max',max(errs))
 assert max(errs)<.2
 # Compare transparent and two contrasting synthetic backgrounds to spot unwanted white halos.
 for bg,name2 in [('#B9D7C9','mint'),('#263D51','dark'),('#F0D9B5','warm')]:
  im=Image.open(P/f'PetPose{name}-ct-4.png').convert('RGBA');back=Image.new('RGB',(160,160),bg);back.paste(im,(0,0),im);back.save(P/f'PetPose{name}-{name2}.png')
print('All source transparency and original chroma passed')

