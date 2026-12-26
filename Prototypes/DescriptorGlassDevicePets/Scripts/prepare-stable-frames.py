#!/usr/bin/env python3
# Creates a continuously visible common RGBA layer and compensating animation frames.
# All math is linear premultiplied channel arithmetic in encoded sRGB (same channel
# arithmetic used for these PNG asset preflight checks), preserving source alpha.
from pathlib import Path
from PIL import Image,ImageDraw
import numpy as np
R=Path(__file__).resolve().parent.parent
P=R/"Resources"/"AnimalFrames"
O=R/"Resources"/"StableAnimalFrames"
O.mkdir(exist_ok=True)
def to_image(a):return Image.fromarray(np.clip(np.round(a*255),0,255).astype('uint8'),'RGBA')
def array(im):return np.asarray(im,dtype='float64')/255
def image2(im):return Image.open(im).convert("RGBA")
def alpha_composite(B,F):
 ba=B[:,:,3:4]; fa=F[:,:,3:4];a=fa+ba*(1-fa)
 rgb=(F[:,:,:3]*fa+B[:,:,:3]*ba*(1-fa))/np.maximum(a,1e-12)
 return np.concatenate((rgb,a),axis=2)
for tag in ("pig","penguin","otter","matrix"):
 orig=np.stack([array(image2(P/f'{tag}-{i:02d}.png')) for i in range(16)])
 a=orig[:,:,:,3:4]; c=orig[:,:,:,:3]; p=a*c
 # Straight RGB median provides a representative pigment for the shared core.
 # Choosing the minimum alpha and then restricting it channel-wise guarantees
 # each original can be reconstructed by adding nonnegative source-over pigment.
 # Select one coherent representative pose, not a blended expression.
 weights=np.min(a,axis=0)
 median=np.median(c,axis=0)
 medoid=int(np.argmin(((np.abs(c-median)*weights).sum(axis=(1,2,3)))))
 cb=c[medoid]
 print(tag,'representative',medoid)
 q1=p; d1=p+(1-a)*cb
 q2=a-p; d2=a-p+(1-a)*(1-cb)
 k1=np.divide(q1,d1,out=np.ones_like(q1),where=d1>1e-12)
 k2=np.divide(q2,d2,out=np.ones_like(q2),where=d2>1e-12)
 upper=np.min(a,axis=0)
 upper=np.minimum(upper,np.min(k1,axis=(0,3))[...,None])
 upper=np.minimum(upper,np.min(k2,axis=(0,3))[...,None])
 # Save the common region under all frames. A conservative round-down ensures
 # alpha compensation remains feasible after 8-bit serialization.
 ba=np.floor(np.minimum(upper,.995)*255)/255
 base=to_image(np.concatenate((cb,ba),axis=2))
 base.save(O/f'{tag}-base.png',optimize=True)
 b=array(base);cb=b[:,:,:3];ba=b[:,:,3:4]
 errors=[]; errors_alpha=[]; max_pm=[]
 for i in range(16):
  ai=a[i];pi=p[i]
  oa=(ai-ba)/(1-ba)
  op=pi-(1-oa)*ba*cb
  oc=np.divide(op,oa,out=np.zeros_like(op),where=oa>1e-12)
  overlay=to_image(np.concatenate((oc,oa),axis=2))
  overlay.save(O/f'{tag}-{i:02d}.png',optimize=True)
  recon=alpha_composite(b,array(overlay))
  pm_err=np.abs(recon[:,:,:3]*recon[:,:,3:4]-pi)*255
  alpha_err=np.abs(recon[:,:,3:4]-ai)*255
  errors.append(pm_err.mean()); errors_alpha.append(alpha_err.mean());max_pm.append(pm_err.max())
 print(tag,'base coverage',round(ba.sum()/a.mean(axis=0).sum(),3),'premult mean error',round(float(np.mean(errors)),4),'alpha mean error',round(float(np.mean(errors_alpha)),4),'premult max error',round(float(max(max_pm)),2))
 assert max(max_pm)<4
 assert max(errors_alpha)<.5
# private preview: row1 exact frame0, row2 permanent fallback, row3 frame0 reconstructed, row4 double window risk:
out=Image.new('RGB',(480,640),'#bacbdd')
for idx,tag in enumerate(("pig","penguin","otter")):
 f=image2(P/f'{tag}-00.png'); bb=image2(O/f'{tag}-base.png')
 r=image2(O/f'{tag}-00.png'); test=Image.alpha_composite(bb,r)
 two=Image.alpha_composite(Image.alpha_composite(bb,r),image2(O/f'{tag}-01.png'))
 for row,img in enumerate((f,bb,test,two)):out.paste(img,(idx*160,row*160),img)
out.save(R/'stable-proof.png')
