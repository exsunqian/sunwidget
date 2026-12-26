#!/usr/bin/env python3
from pathlib import Path
import numpy as np
from PIL import Image
R=Path(__file__).resolve().parent.parent
P=R/'Resources/AnimalFrames'; S=R/'Resources/StableAnimalFrames'
def read(p):return np.array(Image.open(p).convert("RGBA")).astype(np.float64)/255
def over(b,f):
 a=b[...,3:4]; c=f[...,3:4]
 outA=c+a*(1-c);outP=f[...,:3]*c+b[...,:3]*a*(1-c)
 return np.concatenate([outP,outA],axis=-1)
def premult(x):return np.concatenate([x[...,:3]*x[...,3:4],x[...,3:4]],axis=-1)
for tag in ("pig","penguin","otter","matrix"):
 base=read(S/f"{tag}-base.png");errors=[]
 assert base[...,3].max()>.9 and base[...,3].min()==0
 assert base[...,3].sum()>0
 for i in range(16):
  f=read(P/f"{tag}-{i:02d}.png")
  o=read(S/f"{tag}-{i:02d}.png")
  assert base.shape==f.shape==o.shape
  err=np.abs(over(base,o)-premult(f))*255
  errors.append(err.reshape(-1))
 errors=np.concatenate(errors)
 print(tag,'RGBA premult p95',np.quantile(errors,.95),'p99',np.quantile(errors,.99),'max',errors.max())
 assert errors.max()<1.0
 assert np.quantile(errors,.95)<.5
 # Adjacent phase composites preserve one whole current pose but may leave
 # a narrow extra edge from previous phase during our bounded overlap.
 base_img=Image.open(S/f"{tag}-base.png").convert("RGBA");added=[]
 for i in range(16):
  j=(i+1)%16;l=min(i,j);u=max(i,j)
  a=Image.alpha_composite(base_img,Image.open(S/f"{tag}-{l:02d}.png").convert("RGBA"))
  a=Image.alpha_composite(a,Image.open(S/f"{tag}-{u:02d}.png").convert("RGBA"))
  original=read(P/f"{tag}-{u:02d}.png")
  pic=np.array(a)/255
  r=((pic[...,3]>.5)&(original[...,3]<.5)).sum()/max(1,(original[...,3]>.5).sum())
  added.append(r)
 print(tag,'adjacent overlap extra 50%-alpha silhouette fraction max',max(added))
# Deterministic jitter test: independent offsets uniformly sampled 0-33ms;
# this only checks the ideal timer-wave model, not the iPhone view serializer.
rng=np.random.default_rng(7)
for lag in (0,.016,.033,.05,.08):
 time=rng.random((100000,1))*2+120
 d=np.arange(16).reshape(1,-1)/8
 one=rng.random((100000,16))*lag;two=rng.random((100000,16))*lag
 mask=(np.floor(time-one-d)%2==0)&(np.floor(time-two-d-.125-1-.040)%2==0)
 n=mask.sum(axis=1);print('lag',lag,'no-correction fraction',np.mean(n==0),'overlap fraction',np.mean(n>1))
 if lag<=.033:assert n.min()>=1 and n.max()<=2
print('Stable transparent core renders even if every correction is disabled; physical fidelity remains a device check.')

