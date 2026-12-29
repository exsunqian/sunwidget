#!/usr/bin/env python3
"""Build a PRIVATE ordinary-material proof from 96 local frames, or a synthetic fixture.
Use only Pillow and fontTools, no third-party model/images included in this repository.
"""
import argparse, hashlib, io, json, math
from pathlib import Path
from PIL import Image, ImageDraw
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.ttLib import newTable
from fontTools.ttLib.tables.sbixGlyph import Glyph
from fontTools.ttLib.tables.sbixStrike import Strike

PS='SunSceneOffice-Regular'
DIGITS='zero one two three four five six seven eight nine'.split()
PHASES=['phase%02d'%i for i in range(40)]
PPEM=224
def png(im):
    buf=io.BytesIO(); im.save(buf,'PNG',optimize=True); return buf.getvalue()
def sha(blob): return hashlib.sha256(blob).hexdigest()
def fixture(i):
    # Independent originals: a swatch traverses a dial; no character art.
    im=Image.new('RGB',(320,264),'#283238'); d=ImageDraw.Draw(im)
    a=i*2*math.pi/96
    d.ellipse((79,52,241,214),outline='#818e88',width=3)
    x,y=160+74*math.cos(a),133+74*math.sin(a)
    d.ellipse((x-11,y-11,x+11,y+11),fill='#ffba69')
    return im
def square(im):
    # Keep ALL of the approved composition, including both horns and the desk feet.
    # Extend only the outermost background rows/columns, with no transparency or content distortion.
    im=im.convert('RGB'); w,h=im.size; ratio=PPEM/max(w,h)
    im=im.resize((max(1,round(w*ratio)),max(1,round(h*ratio))),Image.Resampling.LANCZOS)
    w,h=im.size; x,y=(PPEM-w)//2,(PPEM-h)//2
    out=Image.new('RGB',(PPEM,PPEM)); out.paste(im,(x,y))
    if y:
        out.paste(im.crop((0,0,w,1)).resize((w,y)),(x,0))
    if h+y<PPEM:
        out.paste(im.crop((0,h-1,w,h)).resize((w,PPEM-y-h)),(x,h+y))
    if x:
        out.paste(out.crop((x,0,x+1,PPEM)).resize((x,PPEM)),(0,0))
    if w+x<PPEM:
        out.paste(out.crop((x+w-1,0,x+w,PPEM)).resize((PPEM-x-w,PPEM)),(x+w,0))
    return out
def bake(out,source):
    if out.exists() and any(out.iterdir()): raise ValueError('choose empty output directory')
    out.mkdir(parents=True,exist_ok=True)
    src=[]
    if source:
        paths=[source/('frame_%04d.png'%(i+1)) for i in range(96)]
        if any(not f.is_file() for f in paths): raise ValueError('requires all 96 named frames')
        for f in paths:
            with Image.open(f) as im:
                if im.size!=(800,660) or im.mode!='RGB': raise ValueError('expected original opaque 800x660 RGB masters')
                im.verify()
            src.append(sha(f.read_bytes()))
    indices=[(k*24+5)//10 for k in range(40)] # nearest 24 fps source to each native tenth
    frames=[]
    for i in indices:
        if source:
            with Image.open(paths[i]) as a: im=square(a)
        else: im=square(fixture(i))
        frames.append(png(im))
    if len(set(frames))!=40: raise ValueError('repeated or empty motion phases')
    names=['.notdef','space','colon','period']+DIGITS+PHASES
    fb=FontBuilder(1000,isTTF=True); fb.setupGlyphOrder(names)
    fb.setupCharacterMap(dict([(32,'space'),(58,'colon'),(46,'period')]+[(48+i,k) for i,k in enumerate(DIGITS)]))
    fb.setupGlyf({name:TTGlyphPen(None).glyph() for name in names})
    fb.setupHorizontalMetrics({name:(1000,0) for name in names});fb.setupHorizontalHeader(ascent=1000,descent=0)
    fb.setupNameTable({'familyName':'SunSceneOffice','styleName':'Regular','uniqueFontIdentifier':PS+'-v1','fullName':'SunSceneOffice Regular','psName':PS,'version':'Version 1.0'})
    fb.setupOS2(sTypoAscender=1000,sTypoDescender=0,sTypoLineGap=0,usWinAscent=1000,usWinDescent=0)
    fb.setupPost();fb.setupMaxp()
    # Last TWO seconds digits are required for parity across ...09 to ...10.
    # Matching the decimal point makes minutes/hours irrelevant. Test with complete stopwatch strings.
    rules=[]
    for sec in range(60):
        for tenth in range(10):
            rules.append('sub %s %s period %s by %s;'%(DIGITS[sec//10],DIGITS[sec%10],DIGITS[tenth],PHASES[10*(sec%4)+tenth]))
    # For a formatter emitting seconds without a leading zero.
    for sec in range(10):
        for tenth in range(10):
            rules.append('sub %s period %s by %s;'%(DIGITS[sec],DIGITS[tenth],PHASES[10*(sec%4)+tenth]))
    addOpenTypeFeaturesFromString(fb.font,'languagesystem DFLT dflt; languagesystem latn dflt; feature liga {\n'+'\n'.join(rules)+'\n} liga;')
    st=Strike(ppem=PPEM,resolution=72)
    for k,name in enumerate(PHASES):
        st.glyphs[name]=Glyph(glyphName=name,graphicType='png ',imageData=frames[k])
    # No stray numeric art in the prefix; preceding stopwatch glyphs have empty outlines.
    sbix=newTable('sbix');sbix.strikes={PPEM:st};fb.font['sbix']=sbix
    fb.font.recalcTimestamp=False;fb.font['head'].created=fb.font['head'].modified=3660681600
    ttf=out/(PS+'.ttf'); fb.save(ttf)
    (out/'SunSceneOfficeStill.png').write_bytes(frames[0])
    manifest={'identifier':'ai.whiteDragon.office','source':'private-authorized-local' if source else 'synthetic-dial',
      'sourceFrames':96,'sourceFps':24,'durationSeconds':4,'nativePhaseStepMs':100,
      'sourceFrameNumbers':[i+1 for i in indices],'displayMode':'ordinary-opaque',
      'fontSHA256':sha(ttf.read_bytes()),'fontBytes':ttf.stat().st_size,'posterSHA256':sha(frames[0]),
      'phaseImagesSHA256':[sha(f) for f in frames]}
    if src:manifest['sourceSequenceHash']=sha(''.join(src).encode('ascii'))
    (out/'office-motion-manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print(f'{len(frames)} phases; {ttf.stat().st_size:,} B; {manifest["fontSHA256"]}')
if __name__=='__main__':
    p=argparse.ArgumentParser(); g=p.add_mutually_exclusive_group(required=True)
    g.add_argument('--frames',type=Path);g.add_argument('--fixture',action='store_true')
    p.add_argument('--output',type=Path,required=True); a=p.parse_args();bake(a.output,a.frames)
