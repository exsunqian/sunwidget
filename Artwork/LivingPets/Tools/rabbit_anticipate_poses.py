from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from PIL import Image,ImageDraw,ImageFilter
from scipy.ndimage import label,distance_transform_edt
import hashlib,json,math,io,numpy as np
import argparse
cli=argparse.ArgumentParser(description="Prepare reviewed independent rabbit poses and original room")
cli.add_argument("--source",type=Path,required=True)
cli.add_argument("--room-zip",type=Path,required=True)
cli.add_argument("--output",type=Path,required=True)
args=cli.parse_args();SRC=args.source;ZIP=args.room_zip
OUT=args.output;OUT.mkdir(exist_ok=False);(OUT/'frames').mkdir();(OUT/'evidence').mkdir()
N=448;K=3;Z=N*K;L=Image.Resampling.LANCZOS
assert hashlib.sha256(SRC.read_bytes()).hexdigest()=='a96f18ce96d024f5a606805ad7750e031127ee6e90211fbe99901d362ac52b99'
S=Image.new('RGBA',(Z,Z));Y,X=np.indices((Z,Z),dtype=np.float32);X/=K;Y/=K
rng=np.random.default_rng(612)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def visual(a):
 a=np.array(a.convert('RGBA'));a[a[:,:,3]==0,:3]=0;return hashlib.sha256(a.tobytes()).hexdigest()
def scaled(v):return tuple(round(t*K) for t in v)
def maskpoly(points):
 m=Image.new('L',(Z,Z));ImageDraw.Draw(m).polygon([scaled(t) for t in points],fill=255);return m
def maskellipse(box):
 m=Image.new('L',(Z,Z));ImageDraw.Draw(m).ellipse(scaled(box),fill=255);return m
def paint(m,c0,c1,light,wood=False):
 f=np.clip(light,0,1);a=np.asarray(m);pix=np.array(c0)[None,None,:]*(1-f[:,:,None])+np.array(c1)[None,None,:]*f[:,:,None]
 if wood:
  bands=1.5*np.sin(Y*3.4+.8*np.sin(X*.16))+.8*np.sin(Y*7.4+X*.009)
  pix+=bands[:,:,None]
 pix+=rng.normal(0,.65,(Z,Z,1));rgb=np.uint8(np.clip(pix,0,255));S.alpha_composite(Image.fromarray(np.dstack((rgb,a))))
def poly(points,dark,light,f,wood=True):paint(maskpoly(points),dark,light,f,wood)
def ell(box,dark,light,f):paint(maskellipse(box),dark,light,f)
for p in [[(323,290),(335,290),(331,350),(325,352),(320,348)],[(413,292),(423,289),(419,356),(412,358),(410,353)]]:
 poly(p,(105,63,36),(178,112,63),(.65+.35*np.cos((X-321)*.4)).clip(0,1))
for p in [[(310,309),(325,309),(321,369),(315,371),(309,367)],[(402,311),(416,309),(416,367),(409,371),(403,367)]]:
 poly(p,(122,74,41),(190,123,75),(.6+.4*np.cos(X*.48)).clip(0,1))
poly([(304,295),(419,301),(417,317),(305,311)],(134,83,48),(212,146,88),1-(Y-294)/33)
poly([(418,301),(429,287),(426,305),(417,317)],(106,62,36),(170,103,58),.72-.025*(X-417))
poly([(304,295),(317,275),(429,284),(419,301)],(164,101,55),(241,182,114),(.84-(Y-279)/69+.13*np.cos((X-325)/45)).clip(0,1))
ell((335,269,390,282),(103,61,38),(195,126,64),.7-.018*(Y-269))
poly([(351,252),(376,252),(380,274),(347,274)],(107,65,39),(199,137,78),.65+.33*np.cos((X-350)*.25),False)
ell((328,204,400,275),(97,55,28),(233,179,85),np.clip(.80-((X-345)/52)**2-((Y-221)/53)**2,.04,1))
ell((333,207,396,271),(122,70,34),(244,192,104),np.clip(.98-((X-347)/47)**2-((Y-216)/45)**2,.1,1))
ell((340,213,389,263),(192,156,113),(255,247,222),np.clip(.93-((X-352)/60)**2-((Y-224)/59)**2,.15,1))
d=ImageDraw.Draw(S,'RGBA');cx,cy=364.5,238
for j in range(12):
 a=2*math.pi*j/12;ux,uy=math.sin(a),-math.cos(a);r1=18.0 if j%3==0 else 19.7;r2=22
 d.line([scaled((cx+ux*r1,cy+uy*r1)),scaled((cx+ux*r2,cy+uy*r2))],fill=(149,104,59,220),width=2*K if j%3==0 else K)
d.ellipse(scaled((362.6,236.1,366.4,239.9)),fill=(165,111,56,220))
d.arc(scaled((334,208,395,270)),205,304,fill=(255,229,155,160),width=K)
furniture=S.resize((N,N),L);furniture.save(OUT/'evidence'/'clock-table.png',optimize=True)
raw=ZipFile(ZIP).read('Room.png'); roomSHA=hashlib.sha256(raw).hexdigest()
room=Image.open(io.BytesIO(raw)).convert('RGB').resize((N,N),L).convert('RGBA')
room.save(OUT/'evidence'/'room.png',optimize=True)
source=np.asarray(Image.open(SRC).convert('RGBA'));assert source.shape==(1254,1254,4)
ms=[230,120,120,120,140,130,180,210,750];assert sum(ms)==2000
frames=[];ords=[];bodies=[];records=[];footprints=[]
scale=.74;dst=round(418*scale);x=12;baseline=370
rowGround=[375,375,377];plant={0,1,2,6,7,8}
for i in range(9):
 r,c=divmod(i,3);q=source[r*418:(r+1)*418,c*418:(c+1)*418].copy();a=q[:,:,3]
 labels,n=label(a>=170);cnt=np.bincount(labels.ravel());cnt[0]=0;core=labels==np.argmax(cnt);yy,xx=np.where(core);assert len(xx)>30000 and xx.min()>1 and xx.max()<415 and yy.min()>1 and yy.max()<415
 dist=distance_transform_edt(~core);matte=np.clip((a.astype(float)-8)/245,0,1)*np.clip((6.5-dist)/3.5,0,1)
 q[:,:,3]=np.uint8(matte*255+.5);q[q[:,:,3]==0,:3]=0
 actualBottom=int(yy.max()+1);anchor=actualBottom if i in plant else rowGround[r];y=round(baseline-scale*anchor)
 animal=Image.fromarray(q).resize((dst,dst),L);body=Image.new('RGBA',(N,N));body.alpha_composite(animal,(x,y));body.save(OUT/'evidence'/f'pose{i:02d}.png',optimize=True)
 fg=Image.alpha_composite(furniture,body);ordinary=Image.alpha_composite(room,fg);bodies.append(body);frames.append(fg);ords.append(ordinary)
 box=body.getchannel('A').getbbox();footprints.append({'pose':i+1,'bottom':round(y+scale*actualBottom,1),'sourceSolidBBox':[int(xx.min()),int(yy.min()),int(xx.max()+1),actualBottom],'renderBBox':list(box),'offset':[x,y]})
 rec={'poseID':f'pose{i:03d}','durationMS':ms[i]}
 for kind,img in [('foreground',fg),('ordinary',ordinary)]:
  p=OUT/'frames'/f'{i:03d}-{kind}.png';img.save(p,optimize=True);rec[kind+'SHA']=sha(p)
 records.append(rec)
assert len({visual(z) for z in bodies})==len({visual(z) for z in frames})==9
assert min(p['renderBBox'][0] for p in footprints)>1 and max(p['renderBBox'][2] for p in footprints)<N-1
for mode,ims in [('ordinary',ords),('dark',[Image.alpha_composite(Image.new('RGBA',(N,N),'#293348'),f) for f in frames]),('light',[Image.alpha_composite(Image.new('RGBA',(N,N),'#eee9df'),f) for f in frames])]:
 ims=[f.convert('RGB') for f in ims];contact=Image.new('RGB',(3*224,3*224),'#283343')
 for i,f in enumerate(ims):contact.paste(f.resize((224,224),L),((i%3)*224,(i//3)*224))
 contact.save(OUT/f'{mode}-contact.jpg',quality=92);gs=[f.resize((360,360),L) for f in ims];gs[0].save(OUT/f'{mode}.gif',save_all=True,append_images=gs[1:],duration=ms,loop=0,disposal=2,optimize=False)
 im=Image.open(OUT/f'{mode}.gif');assert im.n_frames==9
 ds=[]
 for j in range(im.n_frames):im.seek(j);ds.append(im.info['duration'])
 assert sum(ds)==2000
meta={'status':'recovered approved whole-body poses / newly coded static clock-table candidate; independent visual QA pending; not native-qualified','episode':'anticipateRestless','context':'countdown','role':'rabbit','sourceSHA':sha(SRC),'roomSHA':roomSHA,'sourcePoseCount':9,'displaySlots':9,'durationMS':2000,'durationsMS':ms,'support':footprints,'symbolicProp':'clock dial is scene-only, no time hands; no fabricated remaining-time value','eligibility':'working and remaining to true finalScheduledStop in (0,1800]; not salary/weather, no break/day-off/after-end, no unknown schedule','frames':records,'native':None}
(OUT/'review.json').write_text(json.dumps(meta,indent=2));print(json.dumps({k:v for k,v in meta.items() if k!='frames'},indent=2))
with ZipFile(OUT.with_suffix('.zip'),'w',ZIP_DEFLATED,compresslevel=6) as f:
 for p in sorted(OUT.rglob('*')):
  if p.is_file():f.write(p,p.relative_to(OUT))
