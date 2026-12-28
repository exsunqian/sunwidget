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
SOURCE_SHA='d90a255366344e5f5a595806b5607c246008bf7224ab4fc3d8db35834c43fd41';assert hashlib.sha256(SRC.read_bytes()).hexdigest()==SOURCE_SHA
orig=Image.open(SRC).convert('RGBA');a=np.array(orig);h,w=a.shape[:2];assert (w,h)==(384,384)
RGB=a[:,:,:3].astype(float);Y,X=np.indices((h,w));lum=(RGB*np.array([.3,.59,.11])).sum(2)
S=[dict(roi=(218,126,249,157),threshold=171,x=(222.5,244.5),up=(142,126.5,127,142),low=(142,155.8,156,142),closed=(142,148,148.5,142),tex=(198,119,217,140),line=(93,55,39)),dict(roi=(290,116,311,143),threshold=156,x=(295,308),up=(124,114.6,129,137.5),low=(124,132,143,137.5),closed=(124,130.5,137,137.5),tex=(282,107,294,122),line=(111,71,51))]
def cy(u,v):return (1-u)**3*v[0]+3*u*(1-u)**2*v[1]+3*u*u*(1-u)*v[2]+u**3*v[3]
def eyeMask(s):
 x0,y0,x1,y1=s['roi'];lab,_=label(lum[y0:y1,x0:x1]<s['threshold']);cnt=np.bincount(lab.ravel());cnt[0]=0
 core=binary_dilation(binary_fill_holes(lab==np.argmax(cnt)),iterations=2);m=np.zeros((h,w),bool);m[y0:y1,x0:x1]=core;return m
masks=[eyeMask(s) for s in S];valid=~(masks[0]|masks[1])&(a[:,:,3]>230);den=gaussian_filter(valid.astype(float),4.6)
tone=np.stack([gaussian_filter(RGB[:,:,i]*valid,4.6)/np.maximum(den,1e-6) for i in range(3)],2)
def filled(s):
 x0,y0,x1,y1=s['tex'];p=RGB[y0:y1,x0:x1];p=p-gaussian_filter(p,(1.1,1.1,0));p=np.concatenate([p,p[:,::-1]],1);p=np.concatenate([p,p[::-1]],0)
 return np.clip(tone+np.tile(p,(math.ceil(h/p.shape[0]),math.ceil(w/p.shape[1]),1))[:h,:w]*.9,0,255)
fills=[filled(s) for s in S]
def frame(b):
 if b==0:return a.copy()
 out=a.copy().astype(float);ease=min(1,b/.16)
 for idx,(s,m) in enumerate(zip(S,masks)):
  x0,x1=s['x'];u=np.clip((X-x0)/(x1-x0),0,1)
  upper=cy(u,tuple(np.array(s['up'])*(1-b)+np.array(s['closed'])*b));lower=cy(u,tuple(np.array(s['low'])*(1-b)+np.array(s['closed'])*b))
  cover=np.ones(m.shape) if b>=.995 else np.maximum(np.clip((upper-Y+.5)*1.2,0,1),np.clip((Y-lower+.5)*1.2,0,1))
  mask=gaussian_filter(m.astype(float),.65)*cover*ease;fill=fills[idx]*(1-np.exp(-((Y-upper)/1.75)**2)[:,:,None]*.055)
  out[:,:,:3]=(1-mask[:,:,None])*out[:,:,:3]+mask[:,:,None]*fill
  span=(X>=x0)&(X<=x1);thick=((.65 if idx==0 else .5)+.25*(1-b))*np.sin(np.pi*u)**.52+.12
  stroke=np.clip(thick+.5-np.abs(Y-upper),0,1)*span*(.87 if b>=.995 else .79)*ease
  out[:,:,:3]=out[:,:,:3]*(1-stroke[:,:,None])+np.array(s['line'])*stroke[:,:,None]
 out=np.clip(out,0,255).astype(np.uint8);out[:,:,3]=a[:,:,3];return out
levels=[0,.06,.18,.38,.58,.78,1,.69,.43,.14];ms=[1500,1200,30,30,30,30,60,30,40,50];assert sum(ms)==3000
full=[frame(b) for b in levels];assert len({hashlib.sha256(x.tobytes()).hexdigest() for x in full})==10
allowed=((X>=215)&(X<252)&(Y>=123)&(Y<160))|((X>=287)&(X<314)&(Y>=113)&(Y<146));details=[]
for i,(b,x) in enumerate(zip(levels,full)):
 diff=np.any(x!=a,axis=2);assert np.array_equal(x[:,:,3],a[:,:,3]) and not np.any(diff&~allowed) and np.array_equal(x[160:],a[160:]);Image.fromarray(x).save(OUT/'evidence'/f'whole-source-{i:03d}.png',optimize=True)
 details.append({'eyelidProgress':int(round(b*1000)),'changedPixels':int(diff.sum()),'nearPixels':int((diff&(X<270)).sum()),'farPixels':int((diff&(X>=270)).sum()),'alphaUnchanged':True})
N=448;L=Image.Resampling.LANCZOS;raw=ZipFile(ROOMZIP).read('Room.png');roomsha=hashlib.sha256(raw).hexdigest();assert roomsha=='3781f54c459ff9fd1c2aae69ae814fad135f282ef77c99e3b9edc7b9530da75d';bg=Image.open(io.BytesIO(raw)).convert('RGBA').resize((N,N),L)
shadow=Image.new('RGBA',(N,N));ImageDraw.Draw(shadow).ellipse((75,378,335,399),fill=(67,47,35,35));shadow=shadow.filter(ImageFilter.GaussianBlur(5));scale=.93;size=(round(w*scale),round(h*scale));off=((N-size[0])//2,392-round(349*scale))
fgs=[];ords=[];records=[]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def vis(im):return hashlib.sha256(np.asarray(im.convert('RGBA')).tobytes()).hexdigest()
for i,x in enumerate(full):
 fg=shadow.copy();fg.alpha_composite(Image.fromarray(x).resize(size,L),off);o=Image.alpha_composite(bg,fg);fgs.append(fg);ords.append(o);r={'poseID':f'pose{i:03d}','durationMS':ms[i]}
 for surf,im in [('foreground',fg),('ordinary',o)]:
  p=OUT/'frames'/f'{i:03d}-{surf}.png';im.save(p,optimize=True);assert p.stat().st_size<=512*1024;r[surf+'SHA']=sha(p)
 records.append(r)
assert len({vis(x) for x in fgs})==len({vis(x) for x in ords})==10
projected=[]
for x0,y0,x1,y1 in [(215,123,252,160),(287,113,314,146)]:projected.append([math.floor(off[0]+x0*scale)-4,math.floor(off[1]+y0*scale)-4,math.ceil(off[0]+x1*scale)+4,math.ceil(off[1]+y1*scale)+4])
yy,xx=np.indices((N,N));allowedScene=np.zeros((N,N),bool)
for x0,y0,x1,y1 in projected:allowedScene|=(xx>=x0)&(xx<x1)&(yy>=y0)&(yy<y1)
for ims in [fgs,ords]:
 base=np.asarray(ims[0]);assert all(np.array_equal(np.asarray(im)[:,:,3],base[:,:,3]) and not np.any(np.any(np.asarray(im)!=base,axis=2)&~allowedScene) for im in ims)
boxes=[im.getchannel('A').getbbox() for im in fgs];union=[min(b[0] for b in boxes),min(b[1] for b in boxes),max(b[2] for b in boxes),max(b[3] for b in boxes)];assert 2<=union[0]<union[2]<=446 and 2<=union[1]<union[3]<=446
board=Image.new('RGB',(3*N,N+210),'#efe4d4')
for j,i in enumerate([0,4,6]):
 b=Image.alpha_composite(Image.new('RGBA',(N,N),'#efe4d4'),fgs[i]);board.paste(b.convert('RGB'),(j*N,0));crop=Image.fromarray(full[i]).crop((205,112,316,167)).resize((N,202),Image.Resampling.NEAREST);board.paste(crop.convert('RGB'),(j*N,N))
board.save(OUT/'representative-three.jpg',quality=94)
board=Image.new('RGB',(5*240,2*145),'#efe4d4');draw=ImageDraw.Draw(board)
for i,(v,ar) in enumerate(zip(levels,full)):
 r,c=divmod(i,5);im=Image.fromarray(ar).crop((205,112,316,167)).resize((230,120),Image.Resampling.NEAREST);board.paste(im.convert('RGB'),(c*240+5,r*145));draw.text((c*240+5,r*145+121),str(v),fill='black')
board.save(OUT/'ten-eyelid-shapes.jpg',quality=94)
for k,ims in [('ordinary',ords),('dark',[Image.alpha_composite(Image.new('RGBA',(N,N),'#293348'),im) for im in fgs]),('light',[Image.alpha_composite(Image.new('RGBA',(N,N),'#eee9df'),im) for im in fgs])]:
 gs=[im.convert('RGB').resize((360,360),L) for im in ims];pal=gs[0].quantize(colors=256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE);gs=[g.quantize(palette=pal,dither=Image.Dither.NONE) for g in gs];gs[0].save(OUT/f'{k}.gif',save_all=True,append_images=gs[1:],loop=0,duration=ms,disposal=1,optimize=False);ck=Image.open(OUT/f'{k}.gif');assert ck.n_frames==10;dur=0
 for j in range(ck.n_frames):ck.seek(j);dur+=ck.info.get('duration',0)
 assert dur==3000
meta={'status':'pure-code eyelid candidate only; no independent full-body animation or native proof','role':'rabbit','episode':'idleLook','context':'neutralFallback','sourceStaticSHA':SOURCE_SHA,'originalRoomSHA':roomsha,'bodyPoseCount':1,'eyeShapeCount':10,'displaySlots':10,'durationMS':3000,'eyelidProgressPermille':[round(v*1000) for v in levels],'sourceEyeROI':[[215,123,252,160],[287,113,314,146]],'projectedEyeROI':projected,'sourceEvidence':details,'foregroundUnion':union,'support':[224,392],'frames':records,'native':None}
(OUT/'review.json').write_text(json.dumps(meta,indent=2));print({k:v for k,v in meta.items() if k not in ['frames','sourceEvidence']})
z=OUT.with_suffix('.zip')
with ZipFile(z,'w',ZIP_DEFLATED,compresslevel=6) as zz:
 for p in sorted(OUT.rglob('*')):
  if p.is_file():zz.write(p,p.relative_to(OUT))
assert ZipFile(z).testzip() is None;print(z,z.stat().st_size)
