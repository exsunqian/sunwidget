from pathlib import Path
from PIL import Image
import numpy as np
import math,hashlib
R=Path(__file__).resolve().parent.parent
old=R/'revisions/build12/pig-frames';new=R/'Resources/AnimalFrames'
def pm(im):
 a=np.asarray(im.convert("RGBA"),dtype=float)/255
 return np.concatenate((a[:,:,:3]*a[:,:,3:4],a[:,:,3:4]),axis=2)
bounds=[]
for i in range(16):
 a=pm(Image.open(old/f'pig-{i:02d}.png'));b=pm(Image.open(new/f'pig-{i:02d}.png'))
 delta=np.max(np.abs(a-b)*255,axis=2);y,x=np.where(delta>.00001)
 if len(x):
  box=(int(x.min()),int(y.min()),int(x.max()),int(y.max()))
  # The far eye of the normalized 160 image, away from the near eye and coin.
  assert box[0]>=110 and box[2]<=128 and box[1]>=58 and box[3]<=96,(i,box)
 else:box=None
 print(i,'changed visible pixels',len(x),box);bounds.append(box)
# Inspect the actual source-floor raster, without generating unrelated output.
s=(R/'Scripts/bake-pets.py').read_text()
s=s[:s.index('for i in range(N):\n')]
ns={'__file__':str(R/'Scripts/bake-pets.py')};exec(s,ns)
FAR_OPEN=ns['FAR_OPEN'];bb=ns['FAR_BOX'];dark=[]
for i in range(16):
 rise=(1-math.cos(i/16*2*math.pi))/2;y=27-28*rise+14
 x0=bb[0]-60;y0=round(bb[1]+y)-91
 a=np.asarray(ns['pig'](i))
 region=a[y0:y0+FAR_OPEN.shape[0],x0:x0+FAR_OPEN.shape[1]]
 assert np.array_equal(region[...,3],FAR_OPEN[...,3].astype('uint8')),(i,'not fixed contour')
 eye=(ns['FAR_INSIDE']>.1)
 dark.append(int(np.count_nonzero((region[...,:3].mean(axis=-1)<100)&eye)))
assert max(dark)>min(dark)*1.2,(dark)
print('every raw frame exact same natural eye alpha matte; dark iris progression',dark)
for name in ('PetPosePenguin-Regular.ttf','PetPoseOtter-Regular.ttf'):
 prior=R/'build-pets-v12/Build/Products/Debug-iphoneos/DescriptorLab.app/PlugIns/DescriptorLabWidget.appex'/name
 assert hashlib.sha256(prior.read_bytes()).digest()==hashlib.sha256((R/'Resources'/name).read_bytes()).digest()
print('unmodified penguin and otter compiled bitmap fonts match prior package')

