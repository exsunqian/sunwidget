from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from PIL import Image,ImageDraw,ImageFilter
from scipy.ndimage import gaussian_filter,label,binary_fill_holes,binary_dilation
import numpy as np,hashlib,io,json,math
import argparse
cli=argparse.ArgumentParser(description="Re-render reviewed eye-only micro-motion from approved static source")
cli.add_argument("--source",type=Path,required=True)
cli.add_argument("--room-zip",type=Path,required=True)
cli.add_argument("--output",type=Path,required=True)
args=cli.parse_args();SRC=args.source;ROOMZIP=args.room_zip;OUT=args.output
OUT.mkdir(exist_ok=False);(OUT/'frames').mkdir();(OUT/'evidence').mkdir()
SOURCE_SHA='47fe31dfd0d4f49cdda69df4af0abfe963e4b021fd4b036e7881511ae0db9d73';assert hashlib.sha256(SRC.read_bytes()).hexdigest()==SOURCE_SHA
orig=Image.open(SRC).convert('RGBA');a=np.array(orig);h,w=a.shape[:2];assert (w,h)==(384,384)
RGB=a[:,:,:3].astype(float);Y,X=np.indices((h,w));lum=(RGB*np.array([.3,.59,.11])).sum(2)
S=[dict(roi=(228,138,265,176),threshold=191,c=(246,156.5),rx=14.4,theta=math.radians(9),up=(0,-18.7,-18.7,0),low=(0,18.5,18.5,0),closed=(0,4.5,5.4,0),tex=(219,114,244,137),line=(111,60,49)),dict(roi=(310,118,334,146),threshold=180,c=(322,133.1),rx=13.0,theta=math.radians(49),up=(0,-10.6,-10.0,0),low=(0,9.5,8.5,0),closed=(0,3.1,3.5,0),tex=(287,108,310,132),line=(125,69,55))]
def cubic(u,v):return (1-u)**3*v[0]+3*u*(1-u)**2*v[1]+3*u*u*(1-u)*v[2]+u**3*v[3]
def eyeMask(s):
 x0,y0,x1,y1=s['roi'];q=(lum[y0:y1,x0:x1]<s['threshold'])&(a[y0:y1,x0:x1,3]>220);lab,_=label(q);counts=np.bincount(lab.ravel());counts[0]=0;core=binary_dilation(binary_fill_holes(lab==counts.argmax()),iterations=2);m=np.zeros((h,w),bool);m[y0:y1,x0:x1]=core;return m
masks=[eyeMask(s) for s in S];valid=~(masks[0]|masks[1])&(a[:,:,3]>230);den=gaussian_filter(valid.astype(float),4.7)
tone=np.stack([gaussian_filter(RGB[:,:,k]*valid,4.7)/np.maximum(den,1e-6) for k in range(3)],2)
def filled(s):
 x0,y0,x1,y1=s['tex'];p=RGB[y0:y1,x0:x1];p=p-gaussian_filter(p,(1.05,1.05,0));p=np.concatenate([p,p[:,::-1]],1);p=np.concatenate([p,p[::-1]],0)
 return np.clip(tone+np.tile(p,(math.ceil(h/p.shape[0]),math.ceil(w/p.shape[1]),1))[:h,:w]*.88,0,255)
fills=[filled(s) for s in S]
def frame(b):
 if b==0:return a.copy()
 out=a.copy().astype(float);ease=min(1,b/.14)
 for i,(s,m) in enumerate(zip(S,masks)):
  cx,cy=s['c'];rx=s['rx'];th=s['theta'];x=X-cx;y=Y-cy;U=x*np.cos(th)+y*np.sin(th);V=-x*np.sin(th)+y*np.cos(th);u=np.clip((U+rx)/(2*rx),0,1)
  up=cubic(u,np.array(s['up'])*(1-b)+np.array(s['closed'])*b);lo=cubic(u,np.array(s['low'])*(1-b)+np.array(s['closed'])*b)
  cover=np.ones(m.shape) if b>=.995 else np.maximum(np.clip((up-V+.4)*1.15,0,1),np.clip((V-lo+.4)*1.15,0,1))
  cov=gaussian_filter(m.astype(float),.56)*cover*ease;fill=fills[i]*(1-np.exp(-((V-up)/1.35)**2)[:,:,None]*.07)
  out[:,:,:3]=(1-cov[:,:,None])*out[:,:,:3]+cov[:,:,None]*fill
  thick=(.75 if i==0 else .60)+.22*(1-b);width=thick*np.sin(np.pi*u)**.60+.10
  stroke=np.clip(width+.45-np.abs(V-up),0,1)*(np.abs(U)<=rx)*(0.85 if b>=.995 else .69)*ease
  out[:,:,:3]=out[:,:,:3]*(1-stroke[:,:,None])+np.array(s['line'])*stroke[:,:,None]
 out=np.clip(out,0,255).astype(np.uint8);out[:,:,3]=a[:,:,3];out[a[:,:,3]==0]=a[a[:,:,3]==0];return out
levels=[0,.06,.18,.38,.58,.78,1,.69,.43,.14];ms=[2440,70,40,40,40,40,70,40,70,150];assert sum(ms)==3000
full=[frame(b) for b in levels];assert len({hashlib.sha256(fr.tobytes()).hexdigest() for fr in full})==10
ROIS=[(225,135,269,180),(307,114,338,150)];allowed=np.zeros((h,w),bool)
for x0,y0,x1,y1 in ROIS:allowed[y0:y1,x0:x1]=True
details=[]
for i,(b,ar) in enumerate(zip(levels,full)):
 diff=np.any(ar!=a,axis=2);assert np.array_equal(ar[:,:,3],a[:,:,3]) and not np.any(diff&~allowed)
 near=int((diff&(X<290)).sum());far=int((diff&(X>=290)).sum());assert i==0 or (near>0 and far>0)
 Image.fromarray(ar).save(OUT/'evidence'/f'whole-source-{i:03d}.png',optimize=True);details.append({'eyelidProgressPermille':round(b*1000),'changedPixels':int(diff.sum()),'nearPixels':near,'farPixels':far,'alphaUnchanged':True})
N=448;L=Image.Resampling.LANCZOS;raw=ZipFile(ROOMZIP).read('Room.png');roomsha=hashlib.sha256(raw).hexdigest();bg=Image.open(io.BytesIO(raw)).convert('RGBA').resize((N,N),L)
shadow=Image.new('RGBA',(N,N));ImageDraw.Draw(shadow).ellipse((87,360,367,382),fill=(67,47,35,35));shadow=shadow.filter(ImageFilter.GaussianBlur(5))
scale=.88;size=(round(w*scale),round(h*scale));off=((N-size[0])//2,370-round(348*scale));fgs=[];ords=[];records=[]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def vis(im):return hashlib.sha256(np.asarray(im.convert('RGBA')).tobytes()).hexdigest()
for i,ar in enumerate(full):
 fg=Image.new('RGBA',(N,N));fg.alpha_composite(Image.fromarray(ar).resize(size,L),off);o=Image.alpha_composite(Image.alpha_composite(bg,shadow),fg);fgs.append(fg);ords.append(o);r={'poseID':f'pose{i:03d}','durationMS':ms[i]}
 for surf,im in [('foreground',fg),('ordinary',o)]:
  p=OUT/'frames'/f'{i:03d}-{surf}.png';im.save(p,optimize=True);assert p.stat().st_size<=512*1024;r[surf+'SHA']=sha(p)
 records.append(r)
assert len({vis(f) for f in fgs})==len({vis(f) for f in ords})==10
projected=[]
for x0,y0,x1,y1 in ROIS:projected.append([math.floor(off[0]+x0*scale)-5,math.floor(off[1]+y0*scale)-5,math.ceil(off[0]+x1*scale)+5,math.ceil(off[1]+y1*scale)+5])
allowedScene=np.zeros((N,N),bool)
for x0,y0,x1,y1 in projected:allowedScene[y0:y1,x0:x1]=True
for ims in [fgs,ords]:
 base=np.asarray(ims[0]);assert all(np.array_equal(np.asarray(im)[:,:,3],base[:,:,3]) and not np.any(np.any(np.asarray(im)!=base,axis=2)&~allowedScene) for im in ims)
boxes=[im.getchannel('A').getbbox() for im in fgs];union=[min(b[0] for b in boxes),min(b[1] for b in boxes),max(b[2] for b in boxes),max(b[3] for b in boxes)];assert 2<=union[0]<union[2]<=446 and 2<=union[1]<union[3]<=446
board=Image.new('RGB',(3*N,N+234),'#e7e1d7')
for j,i in enumerate([0,4,6]):
 b=Image.alpha_composite(Image.new('RGBA',(N,N),'#e7e1d7'),fgs[i]);board.paste(b.convert('RGB'),(j*N,0));crop=Image.fromarray(full[i]).crop((215,107,343,185)).resize((384,234),Image.Resampling.NEAREST);board.paste(crop,(j*N+32,N),crop)
board.save(OUT/'representative-three.jpg',quality=94)
board=Image.new('RGB',(5*240,2*165),'#e7e1d7');draw=ImageDraw.Draw(board)
for i,(v,ar) in enumerate(zip(levels,full)):
 r,c=divmod(i,5);im=Image.fromarray(ar).crop((215,107,343,185)).resize((230,140),Image.Resampling.NEAREST);board.paste(im,(c*240+5,r*165),im);draw.text((c*240+5,r*165+142),str(v),fill='black')
board.save(OUT/'ten-eyelid-shapes.jpg',quality=94)
for k,ims in [('ordinary',ords),('dark',[Image.alpha_composite(Image.new('RGBA',(N,N),'#293348'),im) for im in fgs]),('light',[Image.alpha_composite(Image.new('RGBA',(N,N),'#eee9df'),im) for im in fgs])]:
 gs=[im.convert('RGB').resize((360,360),L) for im in ims];pal=gs[0].quantize(colors=256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE);gs=[g.quantize(palette=pal,dither=Image.Dither.NONE) for g in gs];gs[0].save(OUT/f'{k}.gif',save_all=True,append_images=gs[1:],loop=0,duration=ms,disposal=1,optimize=False);ck=Image.open(OUT/f'{k}.gif');assert ck.n_frames==10;dur=0
 for j in range(ck.n_frames):ck.seek(j);dur+=ck.info.get('duration',0)
 assert dur==3000
meta={'status':'pure-code eyelid preview candidate; not independent whole-body movement or native proof','role':'pig','episode':'idleLook','context':'neutralFallback','sourceStaticSHA':SOURCE_SHA,'originalRoomSHA':roomsha,'bodyPoseCount':1,'eyeShapeCount':10,'displaySlots':10,'durationMS':3000,'eyelidProgressPermille':[round(v*1000) for v in levels],'sourceEyeROI':ROIS,'projectedEyeROI':projected,'sourceEvidence':details,'foregroundUnion':union,'support':[224,370],'frames':records,'native':None}
(OUT/'review.json').write_text(json.dumps(meta,indent=2));print({k:v for k,v in meta.items() if k not in ['frames','sourceEvidence']})
z=OUT.with_suffix('.zip')
with ZipFile(z,'w',ZIP_DEFLATED,compresslevel=6) as zz:
 for p in sorted(OUT.rglob('*')):
  if p.is_file():zz.write(p,p.relative_to(OUT))
assert ZipFile(z).testzip() is None;print(z,z.stat().st_size)
