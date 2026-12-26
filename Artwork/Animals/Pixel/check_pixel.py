"""Validate shape envelope, palette quantization and transparency; emit checksum manifest."""
import hashlib,json,sys
from pathlib import Path
from PIL import Image
root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parent
names='Rat Ox Tiger Rabbit Dragon Snake Horse Goat Monkey Rooster Dog Pig Penguin Otter'.split()
assert {p.stem for p in (root/'Pixel').glob('*.png')}==set(names)
records=[]
for name in names:
 p=root/'Pixel'/f'{name}.png';a=Image.open(p);b=a.getbbox()
 assert a.mode=='RGBA' and a.size==(384,384) and min(b[:2])>=18 and b[2]<=366 and b[3]==348,(name,b)
 assert not sum(a.getchannel('A').histogram()[1:255])
 assert a.tobytes()==a.resize((64,64),Image.Resampling.NEAREST).resize((384,384),Image.Resampling.NEAREST).tobytes()
 assert p.stat().st_size < 256*1024
 records.append(dict(name=p.name,sha256=hashlib.sha256(p.read_bytes()).hexdigest(),bytes=p.stat().st_size,bbox=list(b),colors=len(a.getcolors(4096))-1))
(root/'pixel-qc.json').write_text(json.dumps(records,indent=2)+'\n')
print(len(records),'sprites passed, bytes',sum(r['bytes'] for r in records))
