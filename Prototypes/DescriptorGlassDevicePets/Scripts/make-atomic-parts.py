#!/usr/bin/env python3
from pathlib import Path
from PIL import Image,ImageDraw
from importlib.machinery import SourceFileLoader
import math,zipfile,io,numpy as np
R=Path(__file__).resolve().parent.parent
b=SourceFileLoader("bake",str(R/"Scripts/bake-pets.py")).load_module()
P=R/'Resources'/'AtomicAnimalParts';P.mkdir(exist_ok=True)
def save(name,img):img.save(P/(name+".png"),optimize=True)
def normalized_crop(c,rect):
 x,y,X,Y=rect;c=c.crop(rect);return b.normalize(c)
# Fixed pig coordinates, preserve exact original head and complete body.
def pig(rise):
 c=b.surface();y=27
 b.gdraw(c,b.pi,b.pg,'pig-rear',dy=y)
 b.gdraw(c,b.pi,b.pg,'fixed-eyes',dy=y)
 for n,d in [('near-upper',-18),('near-lower',17),('far-upper',-12),('far-lower',12)]:
  b.gdraw(c,b.pi,b.pg,n,dy=y+d*rise)
 b.gdraw(c,b.pi,b.pg,'one-piece',dy=y)
 return normalized_crop(c,(60,91,397,450))
pigopen=pig(1);pigclosed=pig(0)
# Retain only changed pigment *inside* opaque body; never a mask-bearing copy of the silhouette.
def localized(base,variant,region=None):
 ba=np.array(base);va=np.array(variant);delta=np.max(np.abs(ba.astype(int)-va.astype(int)),axis=2)
 eligible=(ba[:,:,3]>=253)&(va[:,:,3]>=253)&(delta>0)
 if region:
  ext=np.zeros_like(eligible);x,y,X,Y=region;ext[y:Y,x:X]=True;eligible&=ext
 out=va.copy();out[:,:,3]=np.where(eligible,255,0)
 return Image.fromarray(out)
save('pig-body',pigopen);save('pig-blink',localized(pigopen,pigclosed))
# Pig coin atlas in physically distinct vertical cells. Dynamic font reveals at most one
# cell, and the actual pig is drawn over it at its slot, preventing visible rebound.
atlas=Image.new("RGBA",(160,160))
coin=b.pi['coin'].copy();coin.thumbnail((13,19),Image.Resampling.LANCZOS)
for y in (1,23,45,67):
 atlas.alpha_composite(coin,((67+81-coin.width)//2,y))
save('coin-atlas',atlas)
# Penguin: fixed body and two complete rooted foot images from phase 0. Variants are
# freshly composited from authentic feather, eyelid, wing assets, with the torso and feet fixed.
# The resulting wing / blink corrections are constrained to its stable opaque portrait.
def peng(close=False,wing=.0):
 c=b.surface()
 def pose(route):return (float(b.routes[route][0])*480/164,float(b.routes[route][1])*480/164)
 for n,route in [('ankle-far','far'),('ankle-near','near'),('step-far','far'),('step-near','near')]:
  x,y=pose(route);b.gdraw(c,b.qi,b.qg,n,x,y)
 x,y=pose('body');px,py=b.qg['march-body.png'][:2];factor=480/164
 def l(n,dx=0,dy=0):b.draw(c,b.qi[n],px+x+dx,py+y+dy)
 l('far-root',1.56*factor,16.3*factor)
 l('far-soft',(1.6575+.7346*wing)*factor,(20.5708+1.845*wing)*factor)
 l('day-iris')
 shutter=1 if close else -1
 l('day-lower',0,-9*shutter);l('day-upper',0,10.8*shutter)
 l('march-body')
 import re
 for n,dx,dy,cur in re.findall(r'plume\("flipper-(\d+)\.png",([-\d.]+),([-\d.]+),([-\d.]+)\)',b.qc):
  l('flipper-'+n,float(dx)*wing*factor,(20.5+float(dy)*wing)*factor)
 return normalized_crop(c,(51,201,278,452))
q=peng(False,0);save('penguin-body',q)
save('penguin-blink',localized(q,peng(True,0),(84,22,136,73)))
save('penguin-wing',localized(q,peng(False,1),(12,56,123,142)))
# Otter: original decontaminated steady mascot and original leaf, no pre-existing rain
# in body nor background. Keep whiskers, both eyes, and body contour.
z=zipfile.ZipFile(next((R/'input').glob('Otter*.swt')))
def load(n):return Image.open(io.BytesIO(z.read('image/'+n+'.png'))).convert("RGBA")
ot=load('rain-steady-otter-occluder')
px=ot.load()
for y in range(ot.height):
 for x in range(ot.width):
  r,g,bb,al=px[x,y]
  if not al or (72<x<161 and 12<y<96):continue
  keep=max(0,min(1,(r-bb-2)/17))
  if x>172 and 20<y<64 and r>114 and (r-bb)<12:px[x,y]=(235,225,213,round(al*max(keep,max(0,min(.8,(r-113)/149)))))
  elif keep<1:px[x,y]=(r,g,bb,round(al*keep))
def otter(close=False,glint=False):
 c=Image.new("RGBA",(720,320));c.alpha_composite(ot,(370,81))
 leaf=load('rain-canopy-smooth')
 if glint:
  a=np.array(leaf); rgb=a[:,:,:3].astype(float);h,w=a.shape[:2]
  yy,xx=np.meshgrid(np.arange(h),np.arange(w),indexing='ij')
  gl=(np.exp(-((xx-w*.38)**2+(yy-h*.25)**2)/(2*20**2))*.13)[...,None]
  m=np.clip(rgb+(255-rgb)*gl,0,255).astype('uint8')
  a[:,:,:3]=m;leaf=Image.fromarray(a)
 c.alpha_composite(leaf,(352,30))
 if close:
  for y,n in [(107,'rain-blink-0'),(117,'rain-blink-1')]:c.alpha_composite(load(n),(474,y))
 return normalized_crop(c,(323,12,610,299))
o=otter();save('otter-body',o);save('otter-blink',localized(o,otter(True,False)));save('otter-leaf',localized(o,otter(False,True)))
# A paired-tone texture for every rain column; one atomic glyph mask controls both shades.
rain=Image.new('RGBA',(160,160));d=ImageDraw.Draw(rain)
for x in (8+8*i for i in range(19)):
 d.line((x-1,0,x-1,159),fill=(31,79,97,180),width=1)
 d.line((x,0,x,159),fill=(224,253,253,216),width=1)
 d.line((x+1,0,x+1,159),fill=(224,253,253,145),width=1)
save('rain-tones',rain)
# Sample rendered previews, including maximal simultaneous local correction.
proof=Image.new("RGB",(480,480),'#B9D7C9')
for col,(tag,parts) in enumerate([('pig',['pig-blink']),('penguin',['penguin-blink','penguin-wing']),('otter',['otter-blink','otter-leaf'])]):
 body=Image.open(P/(tag+'-body.png')).convert("RGBA")
 action=body.copy()
 for part in parts:action.alpha_composite(Image.open(P/(part+'.png')).convert("RGBA"))
 for row,im in enumerate([body,action,body]):
  if row==2:im=im.copy()
  proof.paste(im,(col*160,row*160),im)
proof.save(R/'atomic-proof.png')
for f in P.glob('*.png'):
 a=np.asarray(Image.open(f).convert('RGBA'))
 print(f.name,'alpha pixels',(a[:,:,3]>0).sum())

