#!/usr/bin/env python3
"""Audit private assets/fixture without Apple SDK. Requires Pillow, fontTools and libharfbuzz."""
import argparse, ctypes as c, ctypes.util, hashlib, io, json
from pathlib import Path
from PIL import Image
from fontTools.ttLib import TTFont
p=argparse.ArgumentParser();p.add_argument('assets',type=Path);a=p.parse_args()
R=a.assets;m=json.loads((R/'office-motion-manifest.json').read_text());f=R/'SunSceneOffice-Regular.ttf'
sha=lambda blob:hashlib.sha256(blob).hexdigest()
assert sha(f.read_bytes())==m['fontSHA256'] and f.stat().st_size<4*1024*1024
assert len(m['sourceFrameNumbers'])==40 and m['sourceFrameNumbers']==[1+(k*24+5)//10 for k in range(40)]
assert m['durationSeconds']==4 and m['displayMode']=='ordinary-opaque' and m['nativePhaseStepMs']==100
post=R/'SunSceneOfficeStill.png'
assert sha(post.read_bytes())==m['posterSHA256']
with TTFont(f,checkChecksums=2) as font:
    assert font['name'].getDebugName(6)=='SunSceneOffice-Regular'
    st=font['sbix'].strikes[224]
    bitmap=[st.glyphs['phase%02d'%i].imageData for i in range(40)]
    assert len(set(bitmap))==40 and bitmap[0]==post.read_bytes()
    assert [sha(b) for b in bitmap]==m['phaseImagesSHA256']
    for b in bitmap:
        with Image.open(io.BytesIO(b)) as im:assert im.size==(224,224) and im.mode=='RGB'; im.verify()
    ids={i:font.getGlyphID('phase%02d'%i) for i in range(40)}
libname=ctypes.util.find_library('harfbuzz')
if not libname:raise SystemExit('libharfbuzz unavailable: shaping not tested')
hb=c.CDLL(libname); ptr=c.c_void_p; ui=c.c_uint32; ch=c.c_char_p; i32=c.c_int
def declare(fn,result,args):
    fun=getattr(hb,fn);fun.restype=result;fun.argtypes=args;return fun
class Info(c.Structure):_fields_=[('gid',ui),('mask',ui),('cluster',ui),('v1',ui),('v2',ui)]
blob=declare('hb_blob_create_from_file_or_fail',ptr,[ch])(str(f).encode())
face=declare('hb_face_create',ptr,[ptr,ui])(blob,0)
font=declare('hb_font_create',ptr,[ptr])(face);declare('hb_ot_font_set_funcs',None,[ptr])(font)
mk=declare('hb_buffer_create',ptr,[]); drop=declare('hb_buffer_destroy',None,[ptr])
add=declare('hb_buffer_add_utf8',None,[ptr,ch,i32,ui,i32])
guess=declare('hb_buffer_guess_segment_properties',None,[ptr]); shape=declare('hb_shape',None,[ptr,ptr,ptr,ui])
infos=declare('hb_buffer_get_glyph_infos',c.POINTER(Info),[ptr,c.POINTER(ui)])
def last(s):
    s=s.encode('ascii'); buf=mk()
    try:
        add(buf,s,len(s),0,len(s));guess(buf);shape(font,buf,None,0)
        n=ui(0);seq=infos(buf,c.byref(n));return seq[n.value-1].gid
    finally:drop(buf)
cases=0
for sec in range(60):
    for tenth in range(10):
        for text in [f'7:13:{sec:02}.{tenth}',f'00:{sec:02}.{tenth}',f'{sec}.{tenth}']:
            assert last(text)==ids[(sec%4)*10+tenth],text;cases+=1
print('PASS:',cases,'shaped stopwatch samples; 40 unique full poses; poster/bytes/hash/cadence verified; no iOS run implied.')
