from pathlib import Path
from PIL import Image,ImageDraw
from scipy.ndimage import distance_transform_edt
import numpy as np,math,hashlib,json,shutil
from zipfile import ZipFile,ZIP_DEFLATED
import argparse
cli=argparse.ArgumentParser(description="Re-render approved motion with fixed empty office furniture")
cli.add_argument("--old",type=Path,required=True)
cli.add_argument("--empty-office",type=Path,required=True)
cli.add_argument("--output",type=Path,required=True)
args=cli.parse_args();OLD=args.old;OUT=args.output;OUT.mkdir(exist_ok=False);(OUT/'frames').mkdir();(OUT/'evidence').mkdir()
SRC=args.empty_office
N=448;K=3;Z=N*K;L=Image.Resampling.LANCZOS
q=np.array(Image.open(SRC).convert('RGBA'));assert q.shape==(1254,1254,4);a=q[:,:,3];d=distance_transform_edt(a<110)
alpha=np.clip((a.astype(float)-10)/242,0,1)*np.clip((8-d)/5,0,1)
m=Image.new('L',(2508,2508));dr=ImageDraw.Draw(m)
ps=[(571,835),(666,786),(745,753),(844,716),(845,475),(905,365),(1254,365),(1254,1254),(660,1254),(660,1200),(665,1197),(665,884),(590,884),(579,880),(575,872),(574,849)]
dr.polygon([(x*2,y*2) for x,y in ps],fill=255);m=m.resize((1254,1254),L);q[:,:,3]=np.uint8(alpha*np.asarray(m)+.5);q[q[:,:,3]==0,:3]=0
desk=Image.fromarray(q).crop((565,375,1254,1225));desk=desk.resize((190,234),L);S=Image.new('RGBA',(448,448));S.alpha_composite(desk,(249,137))
P=Image.new('RGBA',(Z,Z));Y,X=np.indices((Z,Z),dtype='float32');X/=K;Y/=K;rng=np.random.default_rng(729)
def scl(t):return tuple(round(v*K) for v in t)
def ellipse(box,lo,hi,f,grain=.45):
 m=Image.new('L',(Z,Z));ImageDraw.Draw(m).ellipse(scl(box),fill=255);alpha=np.asarray(m);f=np.clip(f,0,1);cols=np.array(lo)[None,None,:]*(1-f[:,:,None])+np.array(hi)[None,None,:]*f[:,:,None];cols+=rng.normal(0,grain,(Z,Z,1));P.alpha_composite(Image.fromarray(np.dstack((np.uint8(np.clip(cols,0,255)),alpha))))
ellipse((378.5,288,407.5,293),(88,55,34),(170,117,63),.9-(Y-288)*.10)
ellipse((383,282,389,291),(98,57,34),(220,164,93),.78-.12*abs(X-385))
ellipse((400,282,406,291),(100,56,28),(211,146,71),.76-.12*abs(X-402))
ellipse((378,251,414,289),(92,53,28),(217,155,74),np.clip(.88-((X-388)/26)**2-((Y-263)/25)**2,0,1))
ellipse((374.5,250,410,287),(105,64,36),(238,184,91),np.clip(.95-((X-383)/23)**2-((Y-257)/23)**2,0,1))
ellipse((377.3,253,407,284.8),(108,75,45),(231,177,93),np.clip(.84-.045*(Y-260)+.18*np.cos((X-382)*.25),0,1))
ellipse((378.8,254.4,405.5,283.4),(201,172,131),(255,247,219),np.clip(.93-((X-386)/44)**2-((Y-263)/44)**2,0,1))
dr=ImageDraw.Draw(P,'RGBA');cx,cy=392.2,268.9
for j in range(12):
 ang=j*math.pi/6;dx,dy=math.sin(ang),-math.cos(ang);rr1=.78 if j%3==0 else .87;rr2=.94
 dr.line([scl((cx+dx*11.9*rr1,cy+dy*13.0*rr1)),scl((cx+dx*11.9*rr2,cy+dy*13.0*rr2))],fill=(131,87,44,225),width=K if j%3==0 else 2)
dr.line([scl((392.2,268.9)),scl((386.5,274.1))],fill=(94,67,42,240),width=2*K)
dr.line([scl((392.2,268.9)),scl((389.2,259.1))],fill=(120,83,47,245),width=K+1)
dr.ellipse(scl((391.1,267.8,393.3,270.0)),fill=(203,151,77,250));dr.arc(scl((375.5,251,409,286)),195,292,fill=(255,232,161,205),width=K)
clock=P.resize((N,N),L).crop((372,248,416,295)).resize((58,62),L);S.alpha_composite(clock,(351,210))
S.save(OUT/'evidence'/'fixed-desk-clock.png',optimize=True)
bg=Image.open(OLD/'evidence'/'room.png').convert('RGBA');shutil.copyfile(OLD/'evidence'/'room.png',OUT/'evidence'/'room.png')
meta=json.loads((OLD/'review.json').read_text());ms=meta['durationsMS'];records=[];fgs=[];ords=[]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for i in range(9):
 src=OLD/'evidence'/f'pose{i:02d}.png';dest=OUT/'evidence'/src.name;shutil.copyfile(src,dest);assert sha(src)==sha(dest)
 body=Image.open(src).convert('RGBA');fg=Image.alpha_composite(S,body);ord=Image.alpha_composite(bg,fg);fgs.append(fg);ords.append(ord);rec={'poseID':f'pose{i:03d}','durationMS':ms[i]}
 for typ,im in [('foreground',fg),('ordinary',ord)]:
  p=OUT/'frames'/f'{i:03d}-{typ}.png';im.save(p,optimize=True);rec[typ+'SHA']=sha(p)
 records.append(rec)
for k,ims in [('ordinary',ords),('dark',[Image.alpha_composite(Image.new('RGBA',(N,N),'#293348'),f) for f in fgs]),('light',[Image.alpha_composite(Image.new('RGBA',(N,N),'#eee9df'),f) for f in fgs])]:
 ims=[f.convert('RGB') for f in ims];board=Image.new('RGB',(672,672))
 for i,f in enumerate(ims):board.paste(f.resize((224,224),L),((i%3)*224,(i//3)*224))
 board.save(OUT/f'{k}-contact.jpg',quality=92);gs=[f.resize((360,360),L) for f in ims];gs[0].save(OUT/f'{k}.gif',save_all=True,append_images=gs[1:],duration=ms,loop=0,disposal=2,optimize=False)
 im=Image.open(OUT/f'{k}.gif');assert im.n_frames==9
 ds=[]
 for i in range(im.n_frames):im.seek(i);ds.append(im.info['duration'])
 assert sum(ds)==2000
meta.update({'status':'recovered S02 exact rabbit frames; fixed desk isolated from approved genuinely empty office source; decorative brass clock; preview QA, not native-qualified','fixedDeskSourceSHA':sha(SRC),'fixedDeskClockSHA':sha(OUT/'evidence'/'fixed-desk-clock.png'),'deskRegistration':[249,137,190,234],'symbolicProp':'fixed decorative analog clock (stationary ornamental hands); no claim of current or scheduled time','frames':records})
(OUT/'review.json').write_text(json.dumps(meta,indent=2))
with ZipFile(OUT.with_suffix('.zip'),'w',ZIP_DEFLATED,compresslevel=6) as f:
 for p in sorted(OUT.rglob('*')):
  if p.is_file():f.write(p,p.relative_to(OUT))
print(OUT,OUT.with_suffix('.zip').stat().st_size)
