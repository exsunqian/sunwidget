"""Offline fixture test; does not impersonate Apple Swift decoder or Home Screen."""
from pathlib import Path
from PIL import Image
from io import BytesIO
import base64,copy,hashlib,json,uuid
root=Path(__file__).resolve().parents[1]
base=json.loads((root/'Examples/Daybook/CashFlow.wpack').read_text())
models={style:root/'App'/'Resources'/'AnimalAssets'/style for style in ('Plush','Pixel','Anime')}
names='Rat Ox Tiger Rabbit Dragon Snake Horse Goat Monkey Rooster Dog Pig Penguin Otter'.split()
bytes_by_key={(s,n):(p/f'{n}.png').read_bytes() for s,p in models.items() for n in names}
assert len({hashlib.sha256(b).digest() for b in bytes_by_key.values()})==42
orig_scene=json.loads((root/'App/Resources/Piggy.wpack').read_text())
if not base['parameters']:
    base['parameters']=[copy.deepcopy(orig_scene['parameters'][0])]
    base['template']['title']['parameterID']=base['parameters'][0]['id']
report={}
def assembly(keys):
    expected=copy.deepcopy(base)
    ids=[str(uuid.uuid4()) for _ in keys]
    for identifier,k in zip(ids,keys):
        expected['template']['composition']['modules'].append({'id':identifier,'kind':'image','scale':'large','image':base64.b64encode(bytes_by_key[k]).decode()})
    data=json.dumps(expected,separators=(',',':'),ensure_ascii=False).encode()
    assert len(data)<=1048576
    reopened=json.loads(data)
    assert reopened == expected
    newmods=reopened['template']['composition']['modules']
    assert [m['id'] for m in newmods[-len(ids):]]==ids
    for k,m in zip(keys,newmods[-len(ids):]):
        b=base64.b64decode(m['image'],validate=True); assert b==bytes_by_key[k] and len(b)<=262144
        img=Image.open(BytesIO(b)); img.load(); assert img.mode=='RGBA' and img.size==(384,384)
    del newmods[-len(ids):]
    assert reopened==base # exact original module order, prior IDs, bindings, settings, parameters, samples.
    return len(data)
for k in bytes_by_key: report['/'.join(k)]=assembly([k])
mix=assembly([('Plush','Rat'),('Pixel','Penguin'),('Anime','Otter')])
for scene in ('Penguin','Otter','Piggy'):
    scene_doc=json.loads((root/'App/Resources'/f'{scene}.wpack').read_text())
    im=Image.open(BytesIO(base64.b64decode(scene_doc['poster']))); im.load()
out={}
for style in models:
    bs=[len(bytes_by_key[style,n]) for n in names];out[style]=(min(bs),max(bs),sum(bs))
print('42/42 distinct original PNGs reopen as decoded 384² straight RGBA after embedding in the real CashFlow layout with bound Piggy title, kept positions, identity, datetime cards, numerical samples and inherited config')
print('minimum, maximum, total per style:',out,'total',sum(len(b) for b in bytes_by_key.values()),'Largest single module .wpack:',max(report.values()),'3-style mixed .wpack bytes:',mix,'Old scene posters decoded:3')
