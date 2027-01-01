#!/usr/bin/env python3
"""Owner-local original-timing native finite motion; never loops one-shot entry.
A contextual GSUB guard recognizes positive elapsed minute/hour digits before
the finite ligature lookup. Ordinary terminal fallback is the final visible
source frame. Sleep 19 instead falls into the exact 20 continuous breathing
loop after its single entry; no invented interpolation/geometry/colors.
"""
import argparse,importlib.util,io,json,struct
from pathlib import Path
from PIL import Image

REPO=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location("gptmotion",REPO/"Scripts/build-gpt-widget-motion.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
h=m.h
digits=list(range(3,13));nonzero=list(range(4,13))
VALID={"01","10","12","18","19"}
MAX_FONT=10*1024*1024
def cov(ids):return h(1,len(ids),*ids)
def lookup(kind,subs):
    pos=6+2*len(subs);offsets=[];body=b""
    for sub in subs:offsets.append(pos+len(body));body+=sub
    return h(kind,0,len(subs),*offsets)+body
def chain(back):
    # GSUB type6 format3, nearest backtrack glyph first.
    groups=back+[digits];start=16+2*len(back);offsets=[];body=b""
    for c in groups:offsets.append(start+len(body));body+=cov(c)
    return h(3,len(back),*offsets[:-1],1,offsets[-1],0,1,0,1)+body
def finite_ligature(ticks):
    sets=[]
    for first in range(10):
        records=[]
        for ones in range(10):
            for tenth in range(10):
                tick=(first*10+ones)*10+tenth
                if tick<ticks:records.append(h(14+tick,4,3+ones,13,3+tenth))
        for tenth in range(10):
            tick=first*10+tenth
            if tick<ticks:records.append(h(14+tick,3,13,3+tenth))
        if records:
            pos=2+2*len(records);offs=[];body=b""
            for r in records:offs.append(pos+len(body));body+=r
            sets.append((3+first,h(len(records),*offs)+body))
    pos=6+2*len(sets);offs=[];body=b""
    for _,r in sets:offs.append(pos+len(body));body+=r
    return h(1,pos+len(body),len(sets),*offs)+body+cov([i for i,_ in sets])
def ambient_ligature(ticks,loop,markers):
    sets=[]
    for first in range(10):
        records=[]
        if first<6:
            for ones in range(10):
                for tenth in range(10):
                    out=14+ticks+((first*100+ones*10+tenth-ticks)%loop)
                    for t in (3+tenth,markers+tenth):records.append(h(out,4,3+ones,13,t))
        for tenth in range(10):
            out=14+ticks+((first*10+tenth-ticks)%loop)
            for t in (3+tenth,markers+tenth):records.append(h(out,3,13,t))
        pos=2+2*len(records);offs=[];body=b""
        for r in records:offs.append(pos+len(body));body+=r
        sets.append(h(len(records),*offs)+body)
    pos=6+2*len(sets);offs=[];body=b""
    for r in sets:offs.append(pos+len(body));body+=r
    return h(1,pos+len(body),len(sets),*offs)+body+cov(digits)
def gsub(ticks,loop):
    # Guard full/short seconds, positive minute digits, and positive hours
    # before the ligature can accidentally match a zero suffix.
    contexts=[chain([[13]]+[digits]*j+[nonzero]) for j in range(1,8)]
    for sw in (1,2):
        base=[[13]]+[digits]*sw+[[2]]
        for j in range(8):contexts.append(chain(base+[digits]*j+[nonzero]))
        for mw in (1,2):
            hours=base+[digits]*mw+[[2]]
            for j in range(8):contexts.append(chain(hours+[digits]*j+[nonzero]))
    guard=lookup(6,contexts);terminal=14+ticks;markers=terminal+loop
    replacements=list(range(markers,markers+10)) if loop else [terminal]*10
    single=lookup(1,[h(2,6+2*len(digits),len(digits),*replacements)+cov(digits)])
    lookups=[guard,single,lookup(4,[finite_ligature(ticks)])];indices=[0,2]
    if loop:lookups.append(lookup(4,[ambient_ligature(ticks,loop,markers)]));indices.append(3)
    pos=2+2*len(lookups);offs=[];body=b""
    for r in lookups:offs.append(pos+len(body));body+=r
    ll=h(len(lookups),*offs)+body
    script=h(1)+b"DFLT"+h(8)+h(4,0)+h(0,0xffff,1,0)
    feature=h(1)+b"liga"+h(8)+h(0,len(indices),*indices)
    return bytearray(h(1,0,10,10+len(script),10+len(script)+len(feature))+script+feature+ll)
def sample(a,hold=0):
    fps=a["fps"];seq=a["sequence"];n=(len(seq)*10+fps-1)//fps
    m.require(a["entryFrames"]+a["coreFrames"]+a["exitFrames"]==len(seq),"Incomplete source timeline")
    frames=[min(len(seq)-1,i*fps//10) for i in range(n)]+[len(seq)-1]*hold
    return [a["files"][seq[t]] for t in frames],frames
def visible_terminal(a):
    # Full-source terminal preferred. If a source really fades entirely out,
    # choose its exact last visible core cel, not a fabricated empty frame.
    seq=a["sequence"]
    order=[len(seq)-1]+list(range(a["entryFrames"]+a["coreFrames"]-1,a["entryFrames"]-1,-1))
    for n in order:
        row=a["files"][seq[n]];raw=m.source_bytes(row)
        with Image.open(io.BytesIO(raw)) as im:
            if im.getchannel("A").getextrema()[1]>=128:return row,n
    raise ValueError("No visible terminal source frame")
def make(a,byid):
    ident=a["id"];m.require(ident in VALID and a["playback"]=="onceThenStill","Unexpected finite action")
    rows,frames=sample(a);ticks=len(rows);loop=0;terminal=None;terminal_tick=None;mode="onceThenStill"
    m.require(1<=ticks<100,"Finite action length exceeds verified seconds mapping")
    source_actions=[ident]*ticks;terminal_source=None
    if ident=="19":
        later,lf=sample(byid["20"],hold=2)
        loop=len(later);m.require(ticks==34 and loop==20 and 600%loop==0,"Sleep source timing changed")
        rows+=later;frames+=lf;source_actions+=["20"]*loop;mode="onceThenSleep"
    else:
        terminal_source,n=visible_terminal(a);rows.append(terminal_source);frames.append(n);source_actions.append(ident);terminal=14+ticks;terminal_tick=ticks
    cache={r["sha256"]:m.source_bytes(r) for r in {r["sha256"]:r for r in rows}.values()}
    payloads=[None]*14+[cache[r["sha256"]] for r in rows]
    for j in range(10):payloads[3+j]=payloads[14+ticks+((j-ticks)%loop)] if loop else payloads[-1]
    if loop:payloads+=[payloads[14+ticks+((j-ticks)%loop)] for j in range(10)]
    first={}
    for i in range(14,14+len(rows)):first.setdefault(m.sha(payloads[i]),i)
    records=[]
    for i,raw in enumerate(payloads):
        if not raw:records.append(b"");continue
        j=first[m.sha(raw)]
        records.append(struct.pack(">hh",0,0)+(b"png "+raw if i==j else b"dupe"+h(j)))
    start=4+4*(len(records)+1);offs=[];body=b""
    for r in records:offs.append(start+len(body));body+=r
    offs.append(start+len(body));strike=h(320,72)+b"".join(struct.pack(">I",x) for x in offs)+body
    base=m.TEMPLATE.read_bytes();m.require(m.sha(base)==m.carrier.TEMPLATE_SHA,"Template hash mismatch")
    tables=m.carrier.font_tables(base);stem="GPTDayOnce"+ident
    tables[b"name"]=m.carrier.rename_font(tables[b"name"],stem);tables[b"GSUB"]=gsub(ticks,loop);count=len(records)
    struct.pack_into(">H",tables[b"maxp"],4,count)
    tables[b"loca"]=bytearray(2*(count+1));tables[b"hmtx"]=bytearray(h(1000,0)+b"\0"*(2*(count-1)))
    tables[b"sbix"]=bytearray(struct.pack(">HHII",1,1,1,12)+strike)
    font=m.carrier.seal(tables);m.require(len(font)<=MAX_FONT,"Single finite font exceeds 10MiB")
    assert m.carrier.checksum(font)==0xB1B0AFBA
    meta=dict(schema=1,id=ident,file="widget-once.ttf",sha256=m.sha(font),bytes=len(font),
            postScriptName=stem+"-Regular",fps=10,playTicks=ticks,entryTicks=ticks,terminalTick=terminal_tick,
            terminalGlyph=terminal,loopFrames=loop,mode=mode,
            sourceFps=a["fps"],sourceEntryFrames=a["entryFrames"],sourceCoreFrames=a["coreFrames"],sourceExitFrames=a["exitFrames"],
            sourceFullFrames=len(a["sequence"]),sourceDurationSeconds=len(a["sequence"])/a["fps"],
            sourceFrameSlots=frames,sourceFrameFiles=[r["file"] for r in rows],sourceFrameSHA256=[r["sha256"] for r in rows],
            sourceActions=source_actions,uniquePayloads=len(cache),encoding="sbix/GSUB",requiresStableEventAnchor=True)
    out=m.TARGET/ident
    m.require(out.is_dir() and not out.is_symlink(),"Missing private destination")
    data=json.dumps(meta,indent=2,ensure_ascii=False).encode("utf8")+b"\n"
    for p,b in [(out/"widget-once.ttf",font),(out/"widget-once.json",data)]:
        if p.exists():m.require(p.read_bytes()==b,"Refusing overwrite "+str(p))
        else:
            tmp=p.with_suffix(p.suffix+".tmp");m.require(not tmp.exists(),"Temporary path busy")
            tmp.write_bytes(b);tmp.rename(p)
    print(ident,mode,ticks,"play ticks",loop,"loop ticks",len(font),"bytes",m.sha(font),flush=True)

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("actions",nargs="+",choices=sorted(VALID));args=p.parse_args()
    byid={a["id"]:a for a in json.loads((m.SOURCE/"catalog.json").read_text())["actions"]}
    for ident in args.actions:make(byid[ident],byid)
