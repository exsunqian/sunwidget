#!/usr/bin/env python3
"""Owner-local 10 fps native color glyph adaptation of exact approved full core cels.

No new art; no asset upload. Uses original catalog integrity and existing
synthetic stopwatch TTF template. Ambient/continuous only. Source timing is
sampled at actual 100ms intervals, then a minimal explicit terminal hold
allows exact 60-second clock wrap. One-shot footage is intentionally excluded.
"""
import argparse, hashlib, importlib.util, io, json, math, struct
from pathlib import Path
from PIL import Image

REPO=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location("carrier",REPO/"Scripts/install-ai-companion-pack.py")
carrier=importlib.util.module_from_spec(spec);spec.loader.exec_module(carrier)
TEMPLATE=REPO/"Resources/NativePetMotion/PetPosePenguinRest-Regular.ttf"
SOURCE=REPO/"App/Resources/GPTDayScenesPrivate/gptDragon"
TARGET=REPO/"Widget/Resources/GPTDayScenesPrivate/gptDragon"
MAX_FONT=10*1024*1024
ONCE={"01","10","12","18","19"}
def h(*a):return struct.pack(">"+"H"*len(a),*a)
def sha(data):return hashlib.sha256(data).hexdigest()
def require(yes,why):
    if not yes:raise ValueError(why)

def ligature_gsub(template,loop):
    # Retain DFLT/liga/lookup list structure of the verified native template.
    # The full seconds tens+ones+. +tenth consumes four glyphs and chooses
    # 14 + ((seconds*10+tenth)%loop). A shorter fallback handles single digit
    # seconds. Longer records first so the single-digit rule cannot steal a match.
    sets=[]
    for first in range(10):
        records=[]
        if first<6:
            for ones in range(10):
                for tenth in range(10):
                    records.append(h(14+((first*100+ones*10+tenth)%loop),4,3+ones,13,3+tenth))
        for tenth in range(10):
            records.append(h(14+((first*10+tenth)%loop),3,13,3+tenth))
        start=2+2*len(records); offsets=[];body=b""
        for row in records:offsets.append(start+len(body));body+=row
        sets.append(h(len(records),*offsets)+body)
    start=6+2*len(sets);offsets=[];body=b""
    for row in sets:offsets.append(start+len(body));body+=row
    coverage=h(1,10,*range(3,13))
    sub=h(1,start+len(body),len(sets),*offsets)+body+coverage
    gsub=bytes(template[:44])+h(1,4)+h(4,0,1,8)+sub
    # Prefix copied from the existing synthetic carrier contains precisely the
    # header/script/feature lists; verify that lookupList starts at 44.
    require(struct.unpack_from(">H",gsub,8)[0]==44,"Template GSUB layout changed")
    return bytearray(gsub)

def source_bytes(row):
    path=SOURCE/row["file"]
    require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(SOURCE.resolve()),"Unsafe source path")
    raw=path.read_bytes()
    require(len(raw)==row["bytes"] and sha(raw)==row["sha256"],"Source catalog mismatch: "+str(path))
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=="PNG" and im.size==(320,320) and im.mode=="RGBA" and getattr(im,"n_frames",1)==1,"Source must be exact 320px RGBA")
        im.verify()
    return raw

def make(a,duplicate=True):
    ident=a["id"]
    require(ident not in ONCE and a["playback"] in ("ambient","continuous"),"No finite action is made into a loop")
    fps=a["fps"];entry=a["entryFrames"];core=a["coreFrames"];exit=a["exitFrames"]
    require(entry+core+exit==len(a["sequence"]) and core>0,"Wrong core timeline")
    core_ticks=(core*10+fps-1)//fps
    divisors=[d for d in range(core_ticks,101) if 600%d==0]
    require(divisors,"No bounded minute-aligned loop for this core")
    loop=divisors[0];hold=loop-core_ticks
    seq=a["sequence"][entry:entry+core]
    source_frames=[min(core-1,t*fps//10) for t in range(core_ticks)]+[core-1]*hold
    selected=[seq[t] for t in source_frames]
    cache={i:source_bytes(a["files"][i]) for i in sorted(set(selected))}
    require(len(cache)>=2,"No actual authored motion")
    payloads=[None]*14+[cache[i] for i in selected]
    for i in range(10):payloads[3+i]=payloads[14+i%loop]
    # Store identical payload bytes once; sbix 'dupe' records reference the
    # first real glyph. For fallback digits, also reference real slot glyphs.
    # CoreText verifies this in the companion script.
    first={}
    for i in range(14,len(payloads)):
        first.setdefault(sha(payloads[i]),i)
    records=[]
    for i,raw in enumerate(payloads):
        if raw is None:records.append(b"");continue
        prior=first[sha(raw)]
        rec=struct.pack(">hh",0,0)
        if duplicate and i!=prior:rec+=b"dupe"+h(prior)
        else:rec+=b"png "+raw
        records.append(rec)
    start=4+4*(len(records)+1);offsets=[];body=b""
    for rec in records:offsets.append(start+len(body));body+=rec
    offsets.append(start+len(body))
    strike=h(320,72)+b"".join(struct.pack(">I",x) for x in offsets)+body
    base=TEMPLATE.read_bytes()
    require(sha(base)==carrier.TEMPLATE_SHA,"Template hash mismatch")
    tables=carrier.font_tables(base)
    require(struct.unpack_from(">H",tables[b"maxp"],4)[0]==34,"Original glyph count mismatch")
    stem="GPTDayScene"+ident
    tables[b"name"]=carrier.rename_font(tables[b"name"],stem)
    tables[b"GSUB"]=ligature_gsub(tables[b"GSUB"],loop)
    count=len(records)
    struct.pack_into(">H",tables[b"maxp"],4,count)
    tables[b"loca"]=bytearray(2*(count+1))
    tables[b"hmtx"]=bytearray(h(1000,0)+b"\0"*(2*(count-1)))
    tables[b"sbix"]=bytearray(struct.pack(">HHII",1,1,1,12)+strike)
    font=carrier.seal(tables)
    require(len(font)<=MAX_FONT,"Font exceeds 16MiB budget")
    assert carrier.checksum(font)==0xB1B0AFBA
    out=TARGET/ident
    require(out.is_dir() and not out.is_symlink(),"Missing private widget scene directory")
    # Explicit separate files; refuse overwrite unless an exact same file.
    ms=dict(schema=1,id=ident,file="widget.ttf",sha256=sha(font),bytes=len(font),
            postScriptName=stem+"-Regular",fps=10,loopFrames=loop,coreTicks=core_ticks,holdTicks=hold,
            playback=a["playback"],sourceFps=fps,sourceCoreFrames=core,
            sourceCoreSeconds=core/fps,sourceIndices=selected,sourceFrameSlots=source_frames,
            sourceFrameFiles=[a["files"][i]["file"] for i in selected],
            sourceFrameSHA256=[a["files"][i]["sha256"] for i in selected],
            uniquePayloads=len(set(sha(v) for v in cache.values())),encoding="sbix/GSUB",minuteAligned=True)
    meta=json.dumps(ms,indent=2,ensure_ascii=False).encode("utf8")+b"\n"
    for p,data in [(out/"widget.ttf",font),(out/"widget-motion.json",meta)]:
        if p.exists():require(p.read_bytes()==data,"Refusing overwrite "+str(p))
        else:
            tmp=p.with_suffix(p.suffix+".tmp")
            require(not tmp.exists(),"Temporary path used by another build")
            tmp.write_bytes(data);tmp.rename(p)
    print(ident,loop,"slots",core_ticks,"core",hold,"hold",len(cache),"source files",len(font),"bytes",sha(font),flush=True)

def main():
    p=argparse.ArgumentParser();p.add_argument("actions",nargs="+");p.add_argument("--no-dupe",action="store_true");args=p.parse_args()
    catalog=json.loads((SOURCE/"catalog.json").read_text())
    data={a["id"]:a for a in catalog["actions"]}
    for ident in args.actions:
        make(data[ident],not args.no_dupe)
if __name__=="__main__":main()
