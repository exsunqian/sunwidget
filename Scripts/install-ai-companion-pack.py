#!/usr/bin/env python3
"""Install an explicitly approved, existing 2D scene sequence to an ignored local bundle folder.

No downloads, images generated, animations invented, or public uploads.
The optional native widget adaptation changes only the reviewed source frames'
canvas/slot sampling, reusing the project's existing synthetic glyph carrier.
"""
import argparse
import hashlib
import io
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import tempfile
from urllib.parse import urlsplit
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
CHARACTERS = frozenset(("gptDragon","claudeLady","grok","deepseekFish","gemini","glm","qwen","kimi","minimax","doubao"))
SCENES = frozenset(("work","gaming","rest","sleep","rain","idle"))
MAX_PNG = 1_048_576
MAX_TOTAL = 32*1_048_576
MAX_FONT = 8*1_048_576
MAX_MANIFEST = 65_536
TEMPLATE_SHA = "d5545808b5be67165cf48f571c8de49920f1f67cfa80d0e7a3a48a34131128b9"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read_file(folder, name, cap):
    require(isinstance(name,str) and name not in ("",".","..") and re.fullmatch(r"[A-Za-z0-9_.-]+",name),
            "Unsafe source basename")
    path=folder/name
    require(not path.is_symlink() and path.is_file() and path.resolve().parent==folder.resolve(),"Missing or unsafe file")
    require(0<path.stat().st_size<=cap,"File exceeds bounded size")
    raw=path.read_bytes()
    require(0<len(raw)<=cap,"File read exceeds size")
    return raw


def png_shape(raw):
    require(raw.startswith(b"\x89PNG\r\n\x1a\n"),"Only existing single-frame PNG is accepted")
    with Image.open(io.BytesIO(raw)) as image:
        require(image.format=="PNG" and getattr(image,"n_frames",1)==1,"Expected one PNG frame")
        w,h=image.size
        require(1<=w<=1024 and 1<=h<=1024 and w*h<=1_048_576,"PNG resolution exceeds bounded budget")
        image.verify()
    return w,h


def metadata(folder):
    src=json.loads(read_file(folder,"source.json",MAX_MANIFEST))
    required={"character","scene","sourceURL","author","license","fps","poster","frames"}
    require(isinstance(src,dict) and required<=set(src) and set(src)<=required|{"widgetTwoSecondLoopApproved"},
            "source.json keys are missing or unknown")
    require(src["character"] in CHARACTERS and src["scene"] in SCENES,"Unknown character or scene")
    url=urlsplit(src["sourceURL"])
    require(url.scheme=="https" and bool(url.netloc) and len(src["sourceURL"])<=1500,"Require an identifiable HTTPS source")
    for key,cap in (("author",200),("license",500)):
        require(isinstance(src[key],str) and src[key].strip() and len(src[key])<=cap
                and src[key].strip().lower() not in ("unknown","unverified","pending"),"Missing creator/verified license")
    fps=src["fps"]
    require(type(fps)==int and 1<=fps<=24,"Frame rate must be an integer between 1 and 24")
    frames=src["frames"]
    require(isinstance(frames,list) and 2<=len(frames)<=180 and all(isinstance(n,str) for n in frames)
            and len(set(frames))==len(frames),"Need 2-180 separate authored frames")
    return src


def checksum(blob):
    blob=bytes(blob)+b"\0"*(-len(blob)%4)
    return sum(struct.unpack(">"+str(len(blob)//4)+"I",blob))&0xffffffff


def font_tables(source):
    count=struct.unpack_from(">H",source,4)[0]
    return {k:bytearray(source[o:o+n]) for k,_,o,n in
           [struct.unpack_from(">4sIII",source,12+i*16) for i in range(count)]}


def rename_font(raw,base):
    fmt,count,start=struct.unpack_from(">HHH",raw)
    recs=[];strings=b""
    for i in range(count):
        p,e,lang,n,size,off=struct.unpack_from(">6H",raw,6+12*i)
        b=bytes(raw[start+off:start+off+size])
        replacement={1:base,3:base+"-Regular-owner-local",4:base+" Regular",6:base+"-Regular"}.get(n)
        if replacement is not None:
            b=replacement.encode("utf-16be" if p==3 else "mac_roman")
        recs.append(struct.pack(">6H",p,e,lang,n,len(b),len(strings)));strings+=b
    return struct.pack(">HHH",fmt,count,6+12*count)+b"".join(recs)+strings


def seal(t):
    struct.pack_into(">I",t[b"head"],8,0)
    keys=sorted(t);n=len(keys);search=2**int(math.log2(n));offset=12+16*n
    header=struct.pack(">IHHHH",0x10000,n,search*16,int(math.log2(search)),n*16-search*16)
    body=b""
    for key in keys:
        table=bytes(t[key]);aligned=table+b"\0"*(-len(table)%4)
        header+=struct.pack(">4sIII",key,checksum(table),offset,len(table));body+=aligned;offset+=len(aligned)
    result=bytearray(header+body)
    head=struct.unpack_from(">4sIII",result,12+16*keys.index(b"head"))[2]
    struct.pack_into(">I",result,head+8,(0xB1B0AFBA-checksum(result))&0xffffffff)
    require(checksum(result)==0xB1B0AFBA,"Invalid output sfnt checksum")
    return bytes(result)


def square_png(raw,ppem):
    with Image.open(io.BytesIO(raw)) as image:
        im=image.convert("RGBA")
        # The complete approved scene remains intact; this only letterboxes
        # the image to a fixed square for the native color glyph carrier.
        im.thumbnail((ppem,ppem),Image.Resampling.LANCZOS)
        canvas=Image.new("RGBA",(ppem,ppem),(0,0,0,0))
        canvas.alpha_composite(im,((ppem-im.width)//2,(ppem-im.height)//2))
        b=io.BytesIO();canvas.save(b,format="PNG",optimize=True)
    return b.getvalue()


def native_font(src,frames,template):
    require(src.get("widgetTwoSecondLoopApproved") is True,"Require explicit approval of this scene's two-second widget loop")
    require(abs(len(frames)/src["fps"]-2.0)<0.025,"Native stopwatch carrier is a two-second loop; make the intended two-second version explicitly")
    base=template.read_bytes()
    require(digest(base)==TEMPLATE_SHA,"The known native glyph carrier template changed")
    t=font_tables(base)
    require(b"sbix" in t and b"GSUB" in t and struct.unpack_from(">H",t[b"maxp"],4)[0]==34,"Unexpected synthetic template")
    stem="AICompanion"+src["character"]+src["scene"]
    t[b"name"]=rename_font(t[b"name"],stem)
    # Rebuild every sbix bitmap. No animal bitmap bytes are copied from the template.
    # The 20 glyph-time slots are the previously verified two-second stopwatch path.
    sequence=[square_png(frames[min(len(frames)-1,i*len(frames)//20)],320) for i in range(20)]
    require(len(set(sequence))>=2,"Optional widget adaptation has no actual image changes")
    glyphs=[None,None,None]+sequence[:10]+[None]+sequence
    require(len(glyphs)==34,"Unexpected glyph layout")
    offsets=[];body=b"";base_offset=4+4*(len(glyphs)+1)
    for payload in glyphs:
        offsets.append(base_offset+len(body))
        if payload:body+=struct.pack(">hh",0,0)+b"png "+payload
    offsets.append(base_offset+len(body))
    strike=struct.pack(">HH",320,72)+b"".join(struct.pack(">I",v) for v in offsets)+body
    t[b"sbix"]=struct.pack(">HHII",1,1,1,12)+strike
    font=seal(t)
    require(len(font)<=MAX_FONT,"Native adaptation exceeds font budget")
    return font,stem+"-Regular"


def verified_pack(folder):
    manifest=json.loads(read_file(folder,"manifest.json",MAX_MANIFEST))
    require(manifest.get("schemaVersion")==1 and manifest.get("authorization")=="owner-local-approved","Unreviewed manifest")
    require(manifest.get("character") in CHARACTERS and manifest.get("scene") in SCENES,"Unknown character or scene")
    require(isinstance(manifest.get("fps"),int) and not isinstance(manifest["fps"],bool) and 1<=manifest["fps"]<=24,"Invalid frame rate")
    require(manifest.get("author") and manifest.get("license") and urlsplit(manifest.get("sourceURL","")).scheme=="https","Manifest attribution missing")
    frames=manifest.get("frames",[])
    require(2<=len(frames)<=180 and len(set(f.get("sha256") for f in frames))>=2,"Invalid frame sequence")
    require([f.get("name") for f in frames]==[f"frame-{i:04d}.png" for i in range(len(frames))],"Invalid frame order")
    poster=manifest.get("poster",{})
    require(poster.get("name")=="poster.png","No authored poster")
    shape=None;total=0
    for f in [poster]+frames:
        data=read_file(folder,f["name"],MAX_PNG)
        require(digest(data)==f.get("sha256"),"Frame integrity failure")
        sz=png_shape(data)
        require(shape is None or shape==sz,"Frames must share the exact canvas")
        shape=sz;total+=len(data)
        require(total<=MAX_TOTAL,"Sequence exceeds memory/storage budget")
    font=manifest.get("widgetFont")
    if font is not None:
        f=font["file"];expected="AICompanion"+manifest["character"]+manifest["scene"]+"-Regular"
        require(f["name"]=="widget.ttf" and font["postScriptName"]==expected,"Unexpected font name")
        data=read_file(folder,f["name"],MAX_FONT)
        require(digest(data)==f["sha256"] and checksum(data)==0xB1B0AFBA,"Native glyph integrity failure")
    return manifest


def install(source,root,approved=False,widget=False,template=None):
    require(approved,"No owner-reviewed release authorization; do not integrate previews or rejected art")
    source=source.resolve()
    src=metadata(source)
    poster=read_file(source,src["poster"],MAX_PNG)
    frames=[read_file(source,name,MAX_PNG) for name in src["frames"]]
    shape=png_shape(poster)
    require(all(png_shape(f)==shape for f in frames),"Poster and every source frame must have identical dimensions")
    require(len(set(digest(f) for f in frames))>=2,"No real frame changes; cannot be labeled animation")
    require(len(poster)+sum(map(len,frames))<=MAX_TOTAL,"Frame sequence exceeds bounded package budget")
    root=root.resolve()
    parent=root/"PrivatePacks"/src["character"]
    parent.mkdir(parents=True,exist_ok=True)
    require(parent.resolve()==parent and (root/"PrivatePacks").resolve()==root/"PrivatePacks","Unsafe private directory")
    target=parent/src["scene"]
    require(not target.exists() and not target.is_symlink(),"Scene already installed; preserve existing approved pack")
    stage=Path(tempfile.mkdtemp(prefix=".install-",dir=parent))
    try:
        manifest={k:src[k] for k in ("character","scene","sourceURL","author","license","fps")}
        manifest.update(schemaVersion=1,authorization="owner-local-approved",poster={"name":"poster.png","sha256":digest(poster)},frames=[])
        (stage/"poster.png").write_bytes(poster)
        for i,frame in enumerate(frames):
            name=f"frame-{i:04d}.png"
            (stage/name).write_bytes(frame)
            manifest["frames"].append({"name":name,"sha256":digest(frame)})
        if widget:
            tf,name=native_font(src,frames,template or REPO/"Resources/NativePetMotion/PetPosePenguinRest-Regular.ttf")
            (stage/"widget.ttf").write_bytes(tf)
            manifest["widgetFont"]={"file":{"name":"widget.ttf","sha256":digest(tf)},"postScriptName":name}
        (stage/"manifest.json").write_text(json.dumps(manifest,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
        verified_pack(stage)
        require(not target.exists(),"Scene installed concurrently; refuse overwrite")
        stage.rename(target)
    finally:
        if stage.exists() and stage.resolve().parent==parent.resolve() and stage.name.startswith(".install-"):
            # Only clean the unique staging directory created by this call.
            shutil.rmtree(stage)
    return target


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path,help="Local original PNG sequence and source.json; never a remote URL")
    p.add_argument("--destination-root",type=Path,default=REPO/"Resources/AICompanions")
    p.add_argument("--owner-approved",action="store_true",help="Use only after actual source/creator rights and this scene's quality have been approved")
    p.add_argument("--native-widget-loop",action="store_true",help="Optional specifically approved 2-second native format; requires real-device verification")
    p.add_argument("--verify",action="store_true",help="Only verify an already installed pack directory")
    a=p.parse_args()
    if a.verify:
        m=verified_pack(a.source.resolve());print("Verified",m["character"],m["scene"],len(m["frames"]),"actual source frames")
    else:
        target=install(a.source,a.destination_root,a.owner_approved,a.native_widget_loop)
        m=verified_pack(target);print("Installed owner-local only",target,len(m["frames"]),"actual source frames")
        if m.get("widgetFont") and not a.verify: print("Desktop glyph generated; verify on a real device before claiming animation works.")


if __name__=="__main__":
    main()
