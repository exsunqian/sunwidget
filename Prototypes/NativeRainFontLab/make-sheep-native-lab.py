import argparse,hashlib,io,json,struct,runpy
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image,ImageFont,ImageDraw,features
P=argparse.ArgumentParser();P.add_argument('--repo',type=Path,required=True);P.add_argument('--out',type=Path,required=True);args=P.parse_args()
R=args.repo.resolve();Q=args.out.resolve();assert not Q.is_relative_to(R) and not Q.exists();Q.mkdir(parents=True)
assert features.check_feature('raqm'),'need real HarfBuzz/FreeType RAQM raster test'
sha=lambda b:hashlib.sha256(b).hexdigest()
helper=runpy.run_path(str(R/'Scripts/check-native-pet-motion.py')); seal=helper['seal']; tables=helper['tables']
oldpath=R/'Resources/NativePetMotion/PetPosePig-Regular.ttf'; original=oldpath.read_bytes();T=tables(original)
catpath=R/'App/Resources/LivingPets/Episodes/catalog.json'; catbytes=catpath.read_bytes();doc=json.loads(catbytes)
rec=next(x for x in doc['episodes'] if (x['role'],x['context'],x['episode'])==('sheep','weather','rainListen'))
assert rec['canvas']==448 and rec['mode']=='loop' and rec['sourcePoseCount']==12 and not rec.get('native') and len(rec['frames'])==20
M=[0,0,1,1,2,3,3,4,4,5,6,6,7,7,8,9,9,10,10,11]
assert [f['sourcePoseID'] for f in rec['frames']]==[f'pose{i:03d}' for i in M] and all(f['durationMS']==100 for f in rec['frames'])
D=catpath.parent/'v2/sheep/weather/rainListen/frames';sourceBytes={};src={};Png={}
for surf in ('ordinary','foreground'):
 sourceBytes[surf]=[(D/f'{i:03d}-{surf}.png').read_bytes() for i in range(20)]
 assert [sha(b) for b in sourceBytes[surf]]==[f[surf+'SHA'] for f in rec['frames']]
 src[surf]=[Image.open(io.BytesIO(b)).convert('RGBA') for b in sourceBytes[surf]]
 assert all(x.size==(448,448) for x in src[surf])
 assert len({sha(x.tobytes()) for x in src[surf]})==20
def encode(im):
 b=io.BytesIO();im.save(b,'PNG',optimize=True);return b.getvalue()
def pngcheck(b,sz):
 assert b[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>IIBBBBB',b,16)==(sz,sz,8,6,0,0,0)
 im=Image.open(io.BytesIO(b));assert im.mode=='RGBA' and im.size==(sz,sz);im.verify()
for sf in src:
 for sz in (160,320,448):
  v=sourceBytes[sf] if sz==448 else [encode(x.resize((sz,sz),Image.Resampling.LANCZOS)) for x in src[sf]]
  for b in v:pngcheck(b,sz)
  assert len({sha(Image.open(io.BytesIO(b)).tobytes()) for b in v})==20
  Png[sf,sz]=v
def nameTable(ps):
 raw=T[b'name'];fmt,n,start=struct.unpack_from('>HHH',raw);assert fmt==0
 ss=b'';rs=[];family=ps[:-len('-Regular')]
 for i in range(n):
  p,e,l,ni,ln,o=struct.unpack_from('>6H',raw,6+12*i);x=raw[start+o:start+o+ln]
  v={1:family,3:ps+'-IsolatedLab20261228',4:family+' Regular',6:ps}.get(ni)
  if v:x=v.encode('utf-16be' if p in (0,3) else 'mac_roman')
  rs.append(struct.pack('>6H',p,e,l,ni,len(x),len(ss)));ss+=x
 return struct.pack('>HHH',fmt,n,6+12*n)+b''.join(rs)+ss
def strike(sz,slots,dupe):
 imgs=[None,None,None]+slots[:10]+[None]+slots;payload=b'';offs=[]
 for i,b in enumerate(imgs):
  offs.append(144+len(payload))
  if b:
   if dupe and 3<=i<13:payload+=b'\0\0\0\0dupe'+struct.pack('>H',i+11)
   else:payload+=b'\0\0\0\0png '+b
 offs.append(144+len(payload));return struct.pack('>HH35I',sz,72,*offs)+payload
def build(sf,sizes,dupe):
 ps='SWLabSheepRain'+sf.title()+''.join(map(str,sizes))+('Dup' if dupe else 'Png')+'-Regular'
 chunks=[strike(sz,Png[sf,sz],dupe) for sz in sizes];offset=8+4*len(chunks);offs=[]
 for s in chunks:offs.append(offset);offset+=len(s)
 t=dict(T);t[b'name']=nameTable(ps);t[b'sbix']=struct.pack('>HHI',1,1,len(chunks))+struct.pack('>'+str(len(offs))+'I',*offs)+b''.join(chunks)
 raw=seal(t);actual=tables(raw)
 assert all(actual[k]==T[k] for k in T if k not in (b'head',b'name',b'sbix'))
 assert actual[b'head'][:8]==T[b'head'][:8] and actual[b'head'][12:]==T[b'head'][12:]
 sb=actual[b'sbix'];ver,flags,n=struct.unpack_from('>HHI',sb);assert (ver,flags,n)==(1,1,len(sizes))
 bounds=list(struct.unpack_from('>'+str(n)+'I',sb,8))+[len(sb)]
 for sz,a,z in zip(sizes,bounds,bounds[1:]):
  s=sb[a:z];assert struct.unpack_from('>HH',s)==(sz,72)
  off=struct.unpack_from('>35I',s,4);assert off[0]==144 and off[-1]==len(s) and list(off)==sorted(off)
  entries=[s[off[g]:off[g+1]] for g in range(34)]
  assert all(entries[g]==b'' for g in (0,1,2,13))
  for i in range(20):assert entries[14+i]==b'\0\0\0\0png '+Png[sf,sz][i]
  for j in range(10):
   target=entries[j+3]
   if dupe:assert target==b'\0\0\0\0dupe'+struct.pack('>H',14+j)
   else:assert target==entries[14+j]
 path=Q/(ps+'.ttf');path.write_bytes(raw)
 return ps,raw
def rasterProof(raw,sf,sz):
 face=ImageFont.truetype(io.BytesIO(raw),sz,layout_engine=ImageFont.Layout.RAQM)
 def draw(code,bg=None):
  width=int(face.getlength(code));assert width==sz*(1 if len(code)==1 else 8),(code,width)
  canvas=Image.new('RGBA',(width,sz),bg or (0,0,0,0))
  ImageDraw.Draw(canvas).text((0,sz),code,font=face,anchor='ls',embedded_color=True)
  return canvas.crop((width-sz,0,width,sz))
 codes=[f'10:59:{i//10:02d}.{i%10}' for i in range(20)]; rasters=[draw(x) for x in codes]
 assert len({sha(x.tobytes()) for x in rasters})==20
 assert all(draw(str(i)).tobytes()==rasters[i].tobytes() for i in range(10))
 assert all(draw(f'{hr:02d}:{mi:02d}:{sc:02d}.{t}').tobytes()==rasters[(sc%2)*10+t].tobytes() for hr,mi,sc in ((10,59,58),(10,59,59),(11,0,0),(11,0,1)) for t in range(10))
 maxerr=0;maxmae=0.;nativeHashes=[]
 for i,code in enumerate(codes):
  source=Image.open(io.BytesIO(Png[sf,sz][i])).convert('RGBA');rawr=rasters[i]
  assert rawr.getchannel('A').tobytes()==source.getchannel('A').tobytes()
  if sf=='ordinary':assert rawr.tobytes()==source.tobytes()
  nativeHashes.append(sha(rawr.tobytes()))
  for color in ((17,24,39,255),(245,238,221,255)):
   ideal=Image.new('RGBA',(sz,sz),color);ideal.alpha_composite(source)
   d=np.abs(np.asarray(draw(code,color),np.int16)-np.asarray(ideal,np.int16));maxerr=max(maxerr,int(d.max()));maxmae=max(maxmae,float(d.mean()))
 return dict(size=sz,slotCount=20,sourceBodyPoseCount=12,slotToBodyPose=M,standaloneAliasOK=10,timeBoundaryOK=40,alphaExactlyEqual=20,maxCompositeChannelDifference=maxerr,maxCompositeMeanDifference=maxmae,rastersSHA256=nativeHashes,bitmapPNG_SHA256=[sha(b) for b in Png[sf,sz]])
fonts=[]
for sf in ('ordinary','foreground'):
 for sz in (160,320,448):
  for dup in (False,True):
   ps,raw=build(sf,[sz],dup);proof=rasterProof(raw,sf,sz);fonts.append(dict(postscript=ps,surface=sf,strikes=[sz],duplicateFallbackAlias=dup,bytes=len(raw),underCurrent4MiB=len(raw)<=4*1024*1024,sha256=sha(raw),checks=[proof]));print(ps,len(raw),proof['maxCompositeChannelDifference'],flush=True)
ps,raw=build('foreground',[160,320],True);fonts.append(dict(postscript=ps,surface='foreground',strikes=[160,320],duplicateFallbackAlias=True,bytes=len(raw),underCurrent4MiB=len(raw)<=4*1024*1024,sha256=sha(raw),checks=[rasterProof(raw,'foreground',sz) for sz in (160,320)]))
O=np.array(src['ordinary'],np.float32);F=np.array(src['foreground'],np.float32);al=F[:,:,:,3,None]/255.;C=F[:,:,:,:3]*al;trans=1-al
assert (O[:,:,:,3]==255).all()
aa=F[:,:,:,3].min(axis=0);j=F[:,:,:,3].argmin(axis=0);X=np.arange(448)[None,:];Y=np.arange(448)[:,None];visible=O[j,Y,X,:3]
guess=np.zeros((448,448,3),np.float32)
for y in range(448):
 xs=np.where(aa[y]==0)[0]
 if len(xs):
  for c in range(3):guess[y,:,c]=np.interp(np.arange(448),xs,visible[y,xs,c])
 elif y:guess[y]=guess[y-1]
 else:raise ValueError('no known environment row')
eps=1.499;low=np.max(np.where(trans>0,(O[:,:,:,:3]-C-eps)/np.maximum(trans,1/255.),0),axis=0);high=np.min(np.where(trans>0,(O[:,:,:,:3]-C+eps)/np.maximum(trans,1/255.),255),axis=0)
L=np.maximum(0,np.ceil(low));H=np.minimum(255,np.floor(high));assert np.all(L<=H)
bg=np.round(np.clip(gaussian_filter(guess,sigma=(2.5,2.5,0)),L,H)).astype('uint8');bg[aa==0]=visible[aa==0];backdrop=Image.fromarray(bg).convert('RGBA')
backdrop.save(Q/'OrdinaryBackdrop-448.png',optimize=True)
backdropProof=[]
for sz in (160,320,448):
 base=backdrop if sz==448 else backdrop.resize((sz,sz),Image.Resampling.LANCZOS)
 if sz!=448:base.save(Q/f'OrdinaryBackdrop-{sz}.png',optimize=True)
 errs=[]
 for i in range(20):
  a=base.copy();a.alpha_composite(Image.open(io.BytesIO(Png['foreground',sz][i])).convert('RGBA'))
  approved=Image.open(io.BytesIO(Png['ordinary',sz][i])).convert('RGBA')
  d=np.abs(np.asarray(a,np.int16)-np.asarray(approved,np.int16))[:,:,:3];errs.append(d)
  if i in (0,5,19):a.save(Q/f'Composed-{sz}-{i:02d}.png',optimize=True)
 d=np.stack(errs);e=d.max(3);assert sz!=448 or e.max()<=1
 backdropProof.append(dict(size=sz,sourceIsPaired=True,backgroundSHA256=sha((Q/f'OrdinaryBackdrop-{sz}.png').read_bytes()),channelsMAE=float(d.mean()),maxChannel=int(d.max()),maxPixelsOver3=int((e>3).sum((1,2)).max()),maxPixelsOver10=int((e>10).sum((1,2)).max())))
board=Image.new('RGB',(960,345),'#f4eddf');draw=ImageDraw.Draw(board)
for i,(im,title) in enumerate(((src['ordinary'][5],'Approved complete ordinary'),(backdrop,'Fixed meadow (never-visible area independently filled)'),(Image.open(Q/'Composed-448-05.png'),'Recomposed genuine foreground+fixed meadow'))):
 board.paste(im.convert('RGB').resize((320,320)),(i*320,25));draw.text((i*320+4,5),title,fill='#333333')
board.save(Q/'backdrop-comparison.jpg',quality=90)
assert oldpath.read_bytes()==original and catpath.read_bytes()==catbytes
for sf in src:assert [(D/f'{i:03d}-{sf}.png').read_bytes() for i in range(20)]==sourceBytes[sf]
report=dict(status='ISOLATED Linux FreeType/RAQM experiment; NOT CoreText/iPhone/WidgetKit/device proof; do not register native',templateSHA256=sha(original),templateGSUB_SHA256=sha(T[b'GSUB']),catalogSHA256=sha(catbytes),controller='existing stopwatchDecisecondV1 layout, 20 display slots / 12 actual body poses',sourcePNG_SHA256={sf:[sha(b) for b in sourceBytes[sf]] for sf in src},fonts=fonts,backdrop=dict(neverVisiblePixels=int((aa==255).sum()),confirmedClearPixels=int((aa==0).sum()),hiddenFill='row interpolation from actually visible meadow; opaque region is not recovered original; never display without native foreground',checks=backdropProof))
(Q/'lab-proofs.json').write_text(json.dumps(report,indent=2));print('PASS offline only:',len(fonts),'lab faces; unchanged original/candidate catalog')
