from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
from scipy import ndimage as ndi
import numpy as np, scipy.ndimage as nd, zipfile,io,json,hashlib,math
import argparse
cli=argparse.ArgumentParser(description="Re-render archived independent penguin leaf poses and procedural rain")
cli.add_argument("--source-zip",type=Path,required=True)
cli.add_argument("--output",type=Path,required=True)
args=cli.parse_args();SRC=args.source_zip;BASE=args.output;BASE.mkdir(exist_ok=False)
sz=448; ground=386; N=20
(BODY:=BASE/'body').mkdir(exist_ok=True); (RAIN:=BASE/'rain').mkdir(exist_ok=True); (FRAMES:=BASE/'frames').mkdir(exist_ok=True)
z=zipfile.ZipFile(SRC); images=[]; bounds=[]; canopy=[]
for p in sorted(n for n in z.namelist() if n.startswith('frames/') and n.endswith('.png')):
 a=np.array(Image.open(io.BytesIO(z.read(p))).convert('RGBA')); rgb=a[:,:,:3]; al=a[:,:,3].astype(float)
 l,num=ndi.label(al>100); areas=np.bincount(l.ravel());areas[0]=0; good=np.array([areas.argmax()]); keep=np.isin(l,good)
 dist=ndi.distance_transform_edt(~keep)
 A=np.rint(np.clip((al-4)/247,0,1)*255).astype(np.uint8);A[(dist>6)]=0; a[:,:,3]=A;a[A==0]=0
 yy,xx=np.where(A>128);foot_y=yy.max();foot_x=float(xx[yy>=foot_y-8].mean())
 offx=round(226-foot_x);offy=int(ground-foot_y)
 im=Image.new('RGBA',(sz,sz));im.alpha_composite(Image.fromarray(a),(offx,offy)); images.append(im);im.save(BODY/(Path(p).stem+'.png'))
 arr=np.asarray(im);r,g,b=arr[:,:,:3].astype(float).transpose(2,0,1)
 # Detect the drawn leaf, above penguin's head. Do not classify stem or facial highlights as canopy.
 leaf=(g>r*.94)&(g>b*1.12)&(r>b*1.09)&(arr[:,:,3]>90)&(np.arange(sz)[:,None]<190)
 # Retain canopy column support; for an umbrella, every projected column shelters the area beneath its upper leaf edge.
 cols=np.where(leaf.sum(axis=0)>6)[0]
 # Fill each canopy span starting from the first covered opaque pixel in that column
 if not len(cols): raise RuntimeError('No valid leaf canopy mask '+p)
 ymin=int(np.nonzero(leaf)[0].min()); mask=np.zeros((sz,sz),bool)
 for x in range(max(0,int(cols.min())-4),min(sz,int(cols.max())+5)):
  a0=max(0,x-4);a1=min(sz,x+5); ys=np.where(leaf[:,a0:a1].any(axis=1))[0]; top=int(ys.min()) if len(ys) else ymin
  mask[top:ground+3,x]=True
 mask|=ndi.binary_dilation(arr[:,:,3]>30,iterations=3)
 canopy.append(mask)
 bounds.append({'source_frame':p,'source_resolution':[384,384],'original_source_SHA256':hashlib.sha256(z.read(p)).hexdigest(),'support_before':[round(foot_x,2),int(foot_y)],'applied_integer_translation':[offx,offy],'support_after':ground,'canopy_x':[int(cols.min()),int(cols.max())]})
rng=np.random.default_rng(481729)
yy,xx=np.indices((sz,sz)); y=yy/(sz-1)
def field(sigma):
 n=ndi.gaussian_filter(rng.normal(0,1,(sz,sz)),sigma);return n/(n.std()+1e-8)
fine=field(1.2); mid=field(5); broad=field(20)
def plain(c):return np.array(c,dtype=float)[None,None,:]
bg=plain((126,151,160))*(1-y[:,:,None])+plain((189,194,175))*y[:,:,None]
bg+=(1.3*fine+3.5*mid+5*broad)[:,:,None]
im=Image.fromarray(np.uint8(np.clip(bg,0,255)),'RGB')
for i,(base,amp,col,blur) in enumerate([(152,28,(132,155,146),7),(208,34,(113,143,125),5),(280,22,(126,150,115),3)]):
 edge=base+amp*(.60*np.sin(xx/(72-i*8)+i*1.9)+.30*np.sin(xx/(40+i*10)+i*2.4))
 alpha=np.uint8(np.clip((yy-edge)*255/(blur*2),0,255))
 c=plain(col)+(2*fine+4*mid+6*broad)[:,:,None]
 im=Image.composite(Image.fromarray(np.uint8(np.clip(c,0,255)),'RGB'),im,Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(blur)))
edge=319+7*np.sin(xx/61)+5*broad
mask=np.uint8(np.clip((yy-edge)*4,0,255))
c=plain((142,156,119))+(2.1*fine+4.4*mid+5.5*broad)[:,:,None]
im=Image.composite(Image.fromarray(np.uint8(np.clip(c,0,255)),'RGB'),im,Image.fromarray(mask).filter(ImageFilter.GaussianBlur(5)))
puddles=Image.new('RGBA',(sz,sz)); pd=ImageDraw.Draw(puddles)
for box in [(90,365,330,402),(35,393,142,411),(305,420,415,435)]:
 pd.ellipse(box,fill=(128,154,153,58),outline=(195,211,200,35),width=1)
im=im.convert('RGBA');im.alpha_composite(puddles.filter(ImageFilter.GaussianBlur(3)))
plants=Image.new('RGBA',(sz,sz));d=ImageDraw.Draw(plants)
for k in range(1350):
 X=int(rng.uniform(0,sz));Y=int(rng.uniform(327,sz));
 if rng.random()>(Y-325)/125:continue
 h=int(rng.integers(1,6));tone=int(rng.integers(-17,18));d.line((X,Y,X+int(rng.integers(-2,3)),Y-h),fill=(139+tone,157+tone,113+tone,int(rng.integers(40,115))),width=1)
im.alpha_composite(plants);im.save(BASE/'ordinary-background.png',optimize=True)
shadow=Image.new('RGBA',(sz,sz));sd=ImageDraw.Draw(shadow);sd.ellipse((168,ground-5,280,ground+8),fill=(31,35,39,66));shadow=shadow.filter(ImageFilter.GaussianBlur(4))
tracks=[]
for i in range(105):
 tracks.append((int(rng.integers(3,sz-3)),int(rng.integers(0,480)),int(rng.choice([24,48])),int(rng.integers(10,22)),int(rng.integers(115,193))))
slots=[0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,8]
dark=[];light=[];ordinary=[];raincounts=[];overlap=[]; records=[]; dripY=[]
def rain_at(f,i,palette):
 rr=Image.new('RGBA',(sz,sz));rd=ImageDraw.Draw(rr)
 for X,ph,step,L,a in tracks:
  Y=(ph+f*step)%480-20
  rd.line((X,Y,X,Y+L),fill=(*palette[0],a),width=1)
  rd.line((X+1,Y+1,X+1,Y+L),fill=(*palette[1],max(65,a-25)),width=1)
 q=np.array(rr);q[canopy[i]]=0;q[:2]=0;q[-2:]=0;q[:,:2]=0;q[:,-2:]=0;q[q[:,:,3]==0]=0
 return Image.fromarray(q)
def add_drip(f,i):
 layer=Image.new('RGBA',(sz,sz));d=ImageDraw.Draw(layer);t=f-11
 if 0<=t<=7:
  Y=round(190+11*t+2.4*t*t);Y=min(Y,ground-3)
  d.polygon([(104,Y-7),(101,Y-2),(100,Y+2),(102,Y+5),(106,Y+5),(108,Y+2),(107,Y-2)],fill=(147,194,215,200));d.ellipse((102,Y-1,104,Y+1),fill=(235,248,255,205));
  return layer,Y
 if t==8:
  d.ellipse((98,ground-1,110,ground+3),outline=(155,196,208,105),width=1)
 return layer,None
for f,i in enumerate(slots):
 rg=rain_at(f,i,((116,175,205),(206,235,250)));ro=rain_at(f,i,((61,106,132),(216,239,245)))
 drip,DY=add_drip(f,i);q=np.array(drip);q[ndi.binary_dilation(np.asarray(images[i])[:,:,3]>30,iterations=2)]=0;drip=Image.fromarray(q);dripY.append(DY)
 rg.alpha_composite(drip);ro.alpha_composite(drip)
 rg.save(RAIN/f'{f+1:02}.png',optimize=True)
 q=np.asarray(rg);raincounts.append(int((q[:,:,3]>0).sum()));overlap.append(int(((np.asarray(images[i])[:,:,3]>128)&(q[:,:,3]>0)).sum()))
 frame=Image.new('RGBA',(sz,sz));frame.alpha_composite(rg);frame.alpha_composite(shadow);frame.alpha_composite(images[i]);
 fp=FRAMES/f'{f+1:02}-foreground.png';frame.save(fp,optimize=True)
 for col,ls in [('#263241',dark),('#edebe2',light)]:
  b=Image.new('RGBA',(sz,sz),col);b.alpha_composite(frame);ls.append(b.convert('RGB'))
 o=im.copy();o.alpha_composite(ro);o.alpha_composite(shadow);o.alpha_composite(images[i]);op=FRAMES/f'{f+1:02}-ordinary.png';o.save(op,optimize=True);ordinary.append(o.convert('RGB'))
 a=np.asarray(frame); assert a[:2,:,3].max()==a[-2:,:,3].max()==a[:,:2,3].max()==a[:,-2:,3].max()==0
 for p in (fp,op):
  assert Image.open(p).mode=='RGBA'
  assert p.stat().st_size<=512*1024,(p,p.stat().st_size)
 records.append({'slot':f+1,'source_index':i+1,'durationMS':100,'foregroundSHA256':hashlib.sha256(fp.read_bytes()).hexdigest(),'ordinarySHA256':hashlib.sha256(op.read_bytes()).hexdigest(),'foregroundBytes':fp.stat().st_size,'ordinaryBytes':op.stat().st_size})
for label,frames in [('dark',dark),('light',light),('ordinary',ordinary)]:
 frames[0].save(BASE/(label+'.gif'),save_all=True,append_images=frames[1:],duration=100,loop=0,disposal=2,optimize=False)
 sheet=Image.new('RGB',(5*180,4*180))
 for k,fr in enumerate(frames):sheet.paste(fr.resize((180,180),Image.Resampling.LANCZOS),((k%5)*180,(k//5)*180))
 sheet.save(BASE/(label+'-contact.jpg'),quality=94)
assert len({r['foregroundSHA256'] for r in records})==20 and max(overlap)==0 and min(raincounts)>0
ys=[t for t in dripY if t is not None];assert all(a<b for a,b in zip(ys,ys[1:]))
info={'status':'archive-derived candidate, not newly drawn nor native verified','sourceZipSHA':hashlib.sha256(SRC.read_bytes()).hexdigest(),'sourcePoseCount':9,'displaySlots':20,'durationMS':2000,'slots':slots,'source_dimensions':[384,384],'output_canvas':[448,448],'scale':1.0,'source_frames':bounds,'frames':records,'dripY':dripY,'rain_nonzero_pixels':raincounts,'rain_opaque_body_overlap':overlap,'rain_period':480,'rain_vertical_steps_per100ms':[24,48],'ordinary_scene':'independently drawn misty meadow, not original restoration','glass_preview':'RGBA art on sample background; not native device proof'}
(BASE/'review.json').write_text(json.dumps(info,indent=2,ensure_ascii=False,default=int))
with zipfile.ZipFile(BASE.with_suffix('.zip'),'w',zipfile.ZIP_DEFLATED,compresslevel=6) as zz:
 for p in sorted(BASE.rglob('*')):
  if p.is_file():zz.write(p,p.relative_to(BASE))
assert zipfile.ZipFile(BASE.with_suffix('.zip')).testzip() is None
print(BASE.with_suffix('.zip'), BASE.with_suffix('.zip').stat().st_size, raincounts, dripY)
