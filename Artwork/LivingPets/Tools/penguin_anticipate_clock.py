from pathlib import Path
import argparse
from zipfile import ZipFile,ZIP_DEFLATED
from PIL import Image,ImageDraw,ImageFilter
from scipy.ndimage import label,distance_transform_edt
import numpy as np,hashlib,json,shutil,math
parser=argparse.ArgumentParser(description="Compose nine independently authored approved penguin poses at a fixed desk and clock")
parser.add_argument("--source",type=Path,required=True)
parser.add_argument("--fixed-evidence",type=Path,required=True)
parser.add_argument("--output",type=Path,required=True)
args=parser.parse_args()
SRC=args.source;FIX=args.fixed_evidence;OUT=args.output;OUT.mkdir(exist_ok=False);(OUT/'frames').mkdir();(OUT/'evidence').mkdir()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def vis(f):return hashlib.sha256(np.asarray(f.convert('RGBA')).tobytes()).hexdigest()
assert sha(SRC)=='521ce21c4eb48696c3876c25cb9098a6372d55cd1e948cde71cc8e9c73cd0ee9'
A=np.array(Image.open(SRC).convert('RGBA'));h,w=A.shape[:2];assert (w,h)==(1261,1247)
N=448;L=Image.Resampling.LANCZOS;scale=.74
assert sha(FIX/'room.png')=='a9f7a0d4850110e08fe9b735065e0e82cebba48bfdce5afd5da4993f47bfda54'
assert sha(FIX/'fixed-desk-clock.png')=='e13db5d255fac1d7e0884698281a8eb10b993b9faa9851acfab05cf50787ffa3'
room=Image.open(FIX/'room.png').convert('RGBA');desk=Image.open(FIX/'fixed-desk-clock.png').convert('RGBA');assert room.size==desk.size==(N,N)
for n in ['room.png','fixed-desk-clock.png']:shutil.copyfile(FIX/n,OUT/'evidence'/n)
shadow=Image.new('RGBA',(N,N));dr=ImageDraw.Draw(shadow);dr.ellipse((83,358,239,380),fill=(67,44,30,22));dr.ellipse((280,361,425,379),fill=(67,44,30,21));room=Image.alpha_composite(room,shadow.filter(ImageFilter.GaussianBlur(5)))
ms=[350,180,160,160,150,160,230,200,410];assert sum(ms)==2000
fgs=[];ords=[];bodies=[];records=[];support=[]
for i in range(9):
 r,c=divmod(i,3);q=A[round(r*h/3):round((r+1)*h/3),round(c*w/3):round((c+1)*w/3)].copy();a=q[:,:,3];R,G,B,_=q.astype(int).transpose(2,0,1);Y,X=np.indices(a.shape)
 foot=(Y>=338)&(a>=180)&(R-G>15)&(G-B>30)&(R>140)&(B<160)
 lab,_=label(foot);ct=np.bincount(lab.ravel());ct[0]=0;order=np.argsort(ct)[-2:];assert ct[order[-1]]>1300 and ct[order[-2]]>200
 fy,fx=np.where(lab==order[-1]);fary,farx=np.where(lab==order[-2]);base=int(fy.max()+1);nearx=float(fx.mean())
 l,_=label(a>=170);counts=np.bincount(l.ravel());counts[0]=0;core=l==counts.argmax();assert int(core.sum())>70000
 yy,xx=np.where(core);assert 1<xx.min()<xx.max()<q.shape[1]-2 and 1<yy.min()<yy.max()<q.shape[0]-2
 dist=distance_transform_edt(~core);matte=np.clip((a.astype(float)-8)/245,0,1)*np.clip((6.5-dist)/3.5,0,1)
 q[:,:,3]=np.uint8(matte*255+.5);q[q[:,:,3]==0,:3]=0
 x=round(154-nearx*scale);y=round(370-base*scale);body=Image.new('RGBA',(N,N));body.alpha_composite(Image.fromarray(q).resize((round(q.shape[1]*scale),round(q.shape[0]*scale)),L),(x,y))
 assert abs(x+nearx*scale-154)<=.51 and abs(y+base*scale-370)<=.51
 body.save(OUT/'evidence'/f'pose{i:02d}.png',optimize=True);bodies.append(body)
 fg=Image.alpha_composite(desk,body);o=Image.alpha_composite(room,fg);fgs.append(fg);ords.append(o)
 support.append({'sourcePose':i+1,'sourceBounds':[int(xx.min()),int(yy.min()),int(xx.max()+1),int(yy.max()+1)],'sourceNearFootX':round(nearx,2),'sourceNearFootY':base,'sourceFarFootX':round(float(farx.mean()),2),'sourceFarFootY':int(fary.max()+1),'stageNearFoot':[round(x+nearx*scale,2),round(y+base*scale,2)],'stageFarFoot':[round(x+farx.mean()*scale,2),round(y+(fary.max()+1)*scale,2)],'offset':[x,y],'uniformScale':scale})
 rec={'poseID':f'pose{i:03d}','durationMS':ms[i]}
 for typ,im in [('foreground',fg),('ordinary',o)]:
  p=OUT/'frames'/f'{i:03d}-{typ}.png';im.save(p,optimize=True);assert p.stat().st_size<=512*1024;rec[typ+'SHA']=sha(p)
 records.append(rec)
assert len({vis(x) for x in bodies})==len({vis(x) for x in fgs})==len({vis(x) for x in ords})==9
for ims in (fgs,ords):
 f=np.asarray(ims[0]);assert all(np.array_equal(np.asarray(im)[:,320:],f[:,320:]) for im in ims)
boxes=[im.getchannel('A').getbbox() for im in fgs];union=[min(b[0] for b in boxes),min(b[1] for b in boxes),max(b[2] for b in boxes),max(b[3] for b in boxes)];assert 2<=union[0]<union[2]<=446 and 2<=union[1]<union[3]<=446
for k,ims in [('ordinary',ords),('dark',[Image.alpha_composite(Image.new('RGBA',(N,N),'#293348'),im) for im in fgs]),('light',[Image.alpha_composite(Image.new('RGBA',(N,N),'#eee9df'),im) for im in fgs])]:
 ims=[im.convert('RGB') for im in ims];board=Image.new('RGB',(672,720),'#293348');d=ImageDraw.Draw(board)
 for i,f in enumerate(ims):
  x,y=i%3*224,i//3*240;board.paste(f.resize((224,224),L),(x,y));d.text((x+5,y+225),f'{i+1:02d}',fill='white')
 board.save(OUT/f'{k}-contact.jpg',quality=92);gs=[im.resize((360,360),L) for im in ims]
 pal=gs[0].quantize(colors=256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE);gs=[g.quantize(palette=pal,dither=Image.Dither.NONE) for g in gs]
 gs[0].save(OUT/f'{k}.gif',save_all=True,append_images=gs[1:],loop=0,duration=ms,disposal=1,optimize=False);ck=Image.open(OUT/f'{k}.gif');assert ck.n_frames==9;dur=0
 for j in range(ck.n_frames):ck.seek(j);dur+=ck.info.get('duration',0)
 assert dur==2000
meta={'status':'recovered independent corrected 9-pose sketch, exact approved empty desk/clock reused; standalone visual candidate only, no native proof','role':'penguin','episode':'anticipateClock','context':'countdown','sourceSHA':sha(SRC),'sourceSheetDimensions':[w,h],'sourcePoseCount':9,'bodyPoseCount':9,'displaySlots':9,'durationMS':2000,'durationsMS':ms,'bodyAction':'subtle attention to clock, tiny far-foot tuck, wing stretch and happy chirp, not a hop; no limb transform','fixedDeskSHA':sha(FIX/'fixed-desk-clock.png'),'fixedRoomSHA':sha(FIX/'room.png'),'decorativeClock':'only a fixed narrative prop, not actual time','eligibility':'working with actual final stop remaining >0 and <=1800 seconds; never reuse for salary/weather/day off/break','supportByPose':support,'foregroundUnion':union,'frames':records,'native':None}
(OUT/'review.json').write_text(json.dumps(meta,indent=2));print({k:v for k,v in meta.items() if k not in ('frames','supportByPose')})
with ZipFile(OUT.with_suffix('.zip'),'w',ZIP_DEFLATED,compresslevel=6) as z:
 for p in sorted(OUT.rglob('*')):
  if p.is_file():z.write(p,p.relative_to(OUT))
assert ZipFile(OUT.with_suffix('.zip')).testzip() is None
