from pathlib import Path
import argparse
from zipfile import ZipFile,ZIP_DEFLATED
from PIL import Image,ImageDraw,ImageFilter
from scipy.ndimage import label,distance_transform_edt
import io,numpy as np,hashlib,json
N=448;L=Image.Resampling.LANCZOS;Y,X=np.indices((N,N));stage_scale=.94;size=round(384*stage_scale);off=(-2,45)
parser=argparse.ArgumentParser(description='Recover previously authored full-body salary poses with independent coin and dish continuity')
parser.add_argument('--source-dir',type=Path,required=True)
parser.add_argument('--output-dir',type=Path,required=True)
args=parser.parse_args();ROOT=args.source_dir;DEST=args.output_dir;DEST.mkdir(parents=True,exist_ok=True)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def readrgba(z,n):return Image.open(io.BytesIO(z.read(n))).convert('RGBA')
def vis(im):return hashlib.sha256(np.asarray(im.convert('RGBA')).tobytes()).hexdigest()
def only_component(arr,core,pad=2.7):
 d=distance_transform_edt(~core);out=arr.copy();out[:,:,3]=np.where(d<=pad,out[:,:,3],0);out[out[:,:,3]==0]=0;return out
with ZipFile(ROOT/'pig-salary-png-poses.zip') as z:
 raw=z.read('p02.png');a=np.array(Image.open(io.BytesIO(raw)).convert('RGBA'));tray_source_sha=hashlib.sha256(raw).hexdigest()
lab,_=label(a[:,:,3]>=128);core=lab==lab[372,363];assert core.sum()>3000
tray=Image.fromarray(only_component(a,core)).crop((307,345,417,401));assert tray.size==(110,56)
bowl=Image.new('RGBA',(N,N));bowl.alpha_composite(tray,(286,325))
ar=np.array(bowl);rimY=347+10*np.sqrt(np.clip(1-((X-339)/49)**2,0,1));ar[:,:,3]=np.where(Y>=rimY,ar[:,:,3],0);ar[ar[:,:,3]==0,:3]=0;rim=Image.fromarray(ar)
with ZipFile(ROOT/'SunWidget-Pig-Depth-Layers.zip') as z:raw=z.read('Room.png')
roomsha=hashlib.sha256(raw).hexdigest();bg=Image.open(io.BytesIO(raw)).convert('RGBA').resize((N,N),L)
sh=Image.new('RGBA',(N,N));d=ImageDraw.Draw(sh);d.ellipse((73,357,278,380),fill=(78,47,27,28));d.ellipse((300,366,383,381),fill=(78,47,27,25));bg=Image.alpha_composite(bg,sh.filter(ImageFilter.GaussianBlur(5)))
CASES=[
 dict(role='rabbit',zfile='rabbit_payday_frames.zip',prefix='rabbit_payday/F{:02d}.png',manifest='rabbit_payday/manifest.json',count=11,positions={7:(250,197,'held'),8:(301,239,'release'),9:(329,280,'fall'),10:(356,324,'entry'),11:(356,343,'settled')},sequence=[(i,None) for i in range(1,12)]+[(11,'terminal')],ms=[240,100,100,100,110,110,130,110,110,100,240,550]),
 dict(role='penguin',zfile='Penguin-salary-plush-frames.zip',prefix='frames/{:02d}.png',manifest='motion.json',count=10,positions={7:(244,196,'held'),8:(318,222,'release'),9:(342,282,'fall'),10:(356,343,'settled')},sequence=[(i,None) for i in range(1,10)]+[(9,'entry'),(10,None),(10,'terminal')],ms=[200,110,90,100,110,100,130,110,110,90,250,600])]
for C in CASES:
 role=C['role'];OUT=DEST/f'{role}-collect-coin-recovered';OUT.mkdir(exist_ok=False);(OUT/'frames').mkdir();(OUT/'evidence').mkdir();z=ZipFile(ROOT/C['zfile']);assert z.testzip() is None
 manifest=json.loads(z.read(C['manifest']));src=[];sourceSHA=[]
 for i in range(1,C['count']+1):
  name=C['prefix'].format(i);raw=z.read(name);fd=hashlib.sha256(raw).hexdigest();assert fd==manifest['frames'][i-1]['sha256'];sourceSHA.append(fd)
  im=Image.open(io.BytesIO(raw)).convert('RGBA');assert im.size==(384,384);src.append(im);(OUT/'evidence'/f'original-{i:02d}.png').write_bytes(raw)
 q=np.array(src[1]);ll,_=label(q[:,:,3]>=128);ct=np.bincount(ll.flatten());ct[0]=0;ids=np.argsort(ct)[-2:];core=ll==ids[0];assert 500<core.sum()<3000
 ys,xs=np.where(core);coin=Image.fromarray(only_component(q,core,2.5)).crop((xs.min()-3,ys.min()-3,xs.max()+4,ys.max()+4));coin.save(OUT/'evidence'/'original-isolated-coin.png')
 poses=list(src);sparks=None;glitterAudit=[]
 for i in [6,7]:
  q=np.array(src[i]);ll,_=label(q[:,:,3]>=64);ct=np.bincount(ll.flatten());ct[0]=0;body=ll==ct.argmax();glitter=(ll>0)&~body&(np.indices((384,384))[0]<80);assert glitter.sum()>0
  m=distance_transform_edt(~glitter)<=2.7;assert not np.any(m&body)
  sp=q.copy();sp[~m]=0
  if i==6:sparks=Image.fromarray(sp)
  q[m]=0;assert np.array_equal(q[body],np.asarray(src[i])[body]);poses[i]=Image.fromarray(q)
  glitterAudit.append({'sourcePose':i+1,'detachedPropPixels':int(m.sum()),'bodyOverlap':0})
 assert sparks is not None;assert len({vis(x) for x in src})==C['count']
 bowl.save(OUT/'evidence'/'fixed-bowl.png');rim.save(OUT/'evidence'/'fixed-front-rim.png');sparks.save(OUT/'evidence'/'original-detached-sparkles.png');records=[];fgs=[];ords=[];motionPlan=[];assert sum(C['ms'])==2000 and len(C['sequence'])==len(C['ms'])==12
 for j,((i,alt),dt) in enumerate(zip(C['sequence'],C['ms'])):
  animal=poses[i-1].resize((size,size),L);fg=bowl.copy();prop=Image.new('RGBA',(N,N));ev=C['positions'].get(i)
  if alt=='entry':ev=(356,324,'entry')
  mode=ev[2] if ev else None
  if ev:
   xx,yy,mode=ev;cx=round(xx*stage_scale+off[0]);cy=round(yy*stage_scale+off[1])
   if mode=='settled':c=coin.resize((39,15),L);cx=339;cy=350
   else:c=coin.resize((round(coin.width*.88),round(coin.height*.88)),L)
   if mode=='held':
    aa=np.asarray(c.getchannel('A')).copy();rho=np.arange(c.height)[:,None];aa=np.uint8(aa*np.clip((int(c.height*.32)+1-rho)/1.5,0,1));c.putalpha(Image.fromarray(aa));px=cx-c.width//2;py=cy-c.height//3
   else:px=cx-c.width//2;py=cy-c.height//2
   prop.alpha_composite(c,(px,py))
  if mode=='release':fg.alpha_composite(prop)
  fg.alpha_composite(animal,off)
  if mode!='release':fg.alpha_composite(prop)
  if mode in ('entry','settled'):fg.alpha_composite(rim)
  if mode=='settled' and alt!='terminal':fg.alpha_composite(sparks.resize((size,size),L),off)
  o=Image.alpha_composite(bg,fg);fgs.append(fg);ords.append(o);pid=f'pose{j:03d}'
  rec={'poseID':pid,'sourcePoseID':f'pose{i-1:03d}','sourcePoseNumber':i,'durationMS':dt,'propEvent':mode or 'original-source'}
  if alt:rec['extraSlot']=alt
  for k,im in [('foreground',fg),('ordinary',o)]:
   p=OUT/'frames'/f'{j:03d}-{k}.png';im.save(p,optimize=True);assert p.stat().st_size<=512*1024;rec[k+'SHA']=sha(p)
  records.append(rec)
  if ev:motionPlan.append({'slot':j,'sourcePose':i,'event':mode,'coinAnchor':[cx,cy],'decorativeTerminalHold':alt=='terminal'})
 assert len({vis(im) for im in fgs})==12 and len({vis(im) for im in ords})==12
 drops=[x['coinAnchor'][1] for x in motionPlan];assert drops==sorted(drops),drops
 for mode,ims in [('ordinary',ords),('dark',[Image.alpha_composite(Image.new('RGBA',(N,N),'#293348'),f) for f in fgs]),('light',[Image.alpha_composite(Image.new('RGBA',(N,N),'#eee9df'),f) for f in fgs])]:
  ims=[im.convert('RGB') for im in ims];board=Image.new('RGB',(4*224,3*244),'#293348');d=ImageDraw.Draw(board)
  for j,im in enumerate(ims):
   x,y=(j%4)*224,(j//4)*244;board.paste(im.resize((224,224),L),(x,y));d.text((x+3,y+226),f'{j+1:02d}  original pose {C["sequence"][j][0]:02d}',fill='white')
  board.save(OUT/f'{mode}-contact.jpg',quality=92);gs=[im.resize((360,360),L) for im in ims]
  pal=gs[0].quantize(colors=256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE);gs=[g.quantize(palette=pal,dither=Image.Dither.NONE) for g in gs]
  gs[0].save(OUT/f'{mode}.gif',save_all=True,append_images=gs[1:],duration=C['ms'],disposal=1,optimize=False);ck=Image.open(OUT/f'{mode}.gif');assert ck.n_frames==12 and 'loop' not in ck.info;dur=0
  for j in range(12):ck.seek(j);dur+=ck.info.get('duration',0)
  assert dur==2000
 meta={'status':'recovered previously drawn raw RGBA poses plus external bowl/coin continuity fix; internal preview, not native-qualified','role':role,'episode':'collectCoin','context':'salary','sourceArchiveSHA':sha(ROOT/C['zfile']),'sourcePixelSize':[384,384],'sourcePoseCount':C['count'],'bodyPoseCount':C['count'],'displaySlots':12,'durationMS':2000,'oneShotOnly':True,'terminalFrame':'coin deposited visibly; no sparks; no looping/reset','durationsMS':C['ms'],'sourceFrameSHAs':sourceSHA,'originalRoomSHA':roomsha,'traySourceSHA':tray_source_sha,'glitterAudit':glitterAudit,'propMotionPlan':motionPlan,'extraSlots':('one terminal hold' if role=='rabbit' else 'one coin-only entry in bowl and one terminal hold; NOT additional body drawings'),'frames':records,'native':None}
 (OUT/'review.json').write_text(json.dumps(meta,indent=2));print(role,C['count'],'real source poses',len(records),'composite slots',drops)
 with ZipFile(OUT.with_suffix('.zip'),'w',ZIP_DEFLATED,compresslevel=6) as out:
  for p in sorted(OUT.rglob('*')):
   if p.is_file():out.write(p,p.relative_to(OUT))
 assert ZipFile(OUT.with_suffix('.zip')).testzip() is None
