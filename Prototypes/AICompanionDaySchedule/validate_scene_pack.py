"""Validate split GPT owner-private host pack and poster-only Widget projection.
Checks independently from the builder. Reads only; optional adversarial tests mutate catalog copies in memory.
"""
from __future__ import annotations
import argparse
import copy
import hashlib
import io
import json
import re
import stat
from pathlib import Path
from PIL import Image

REPO=Path(__file__).resolve().parents[2]
HOST=REPO/"App"/"Resources"/"GPTDayScenesPrivate"/"gptDragon"
WIDGET=REPO/"Widget"/"Resources"/"GPTDayScenesPrivate"/"gptDragon"
ALL_IDS=tuple(f"{i:02d}" for i in range(1,21))
STAR_IDS={"02","05","06","07","08","09","11","14","15"}
ONCE_IDS={"01","10","12","18","19"}
PHASES={"01":(18,49,29),"03":(0,96,0),"04":(0,121,0),"10":(0,120,0),"12":(0,96,0),"13":(0,169,0),"16":(0,145,0),"17":(0,120,0),"18":(0,120,0),"19":(0,80,0),"20":(0,42,0)}
for k in STAR_IDS:PHASES[k]=(12,108,12)
MAX_CATALOG=1024*1024;MAX_FILE=1024*1024;MAX_FILES=2000;MAX_HOST=400*1024*1024;MAX_WIDGET=3*1024*1024
SAFE_PATH=re.compile(r"^(?:0[1-9]|1[0-9]|20)/[0-9]{3}\.png$")
HASH=re.compile(r"^[0-9a-f]{64}$")
ACTION_FIELDS={"id","fps","width","height","files","sequence","posterIndex","entryFrames","coreFrames","exitFrames","playback","sourceNote"}
FILE_FIELDS={"file","sha256","bytes"}

def check(ok,msg):
    if not ok:raise ValueError(msg)
def hash_bytes(b):return hashlib.sha256(b).hexdigest()
def is_link(p):
    st=p.lstat()
    return p.is_symlink() or bool(getattr(st,"st_file_attributes",0)&getattr(stat,"FILE_ATTRIBUTE_REPARSE_POINT",0x400))
def secure_path(root,name):
    check(type(name)is str and SAFE_PATH.fullmatch(name),"unsafe file path")
    q=root/name
    check(q.exists() and q.is_file() and q.resolve().is_relative_to(root),"file missing or outside pack")
    check(not is_link(q) and not is_link(q.parent),"private pack contains symlink or reparse path")
    return q
def load_catalog(root):
    p=root/"catalog.json"
    check(p.is_file() and not is_link(p),"missing or unsafe catalog")
    b=p.read_bytes();check(0<len(b)<=MAX_CATALOG,"catalog outside byte budget")
    return json.loads(b.decode("utf8")),len(b)
def validate_catalog(root,doc,kind,cache=None,inventory=True):
    root=root.resolve();check(root.is_dir() and not is_link(root),"unsafe pack root")
    if cache is None:cache={}
    check(type(doc)is dict and set(doc)=={"schema","role","actions"} and doc["schema"]==1 and doc["role"]=="gptDragon","catalog schema/role mismatch")
    actions=doc["actions"];check(type(actions)is list and len(actions)==20,"expected 20 exact actions")
    check([a.get("id") for a in actions]==list(ALL_IDS),"duplicate, missing, or invalid action IDs")
    by_path={};pixel_sha={};posters={};rows=[];dims=None
    for a in actions:
        aid=a["id"]
        check(set(a)==ACTION_FIELDS,"action fields mismatch")
        check(a["fps"]==24 and a["width"]==a["height"] and a["width"] in (320,384),"geometry/fps unsupported")
        if dims is None:dims=(a["width"],a["height"])
        check((a["width"],a["height"])==dims,"inconsistent dimensions")
        check(type(a["sourceNote"])is str and 0<len(a["sourceNote"])<=1024,"invalid source note")
        fs=a["files"];seq=a["sequence"]
        check(type(fs)is list and 0<len(fs)<=300 and type(seq)is list and 0<len(seq)<=300,"per-action file or exposure cap")
        check(type(a["posterIndex"])is int and 0<=a["posterIndex"]<len(fs),"invalid poster index")
        check(all(type(i)is int and 0<=i<len(fs) for i in seq),"invalid sequence index")
        check(set(seq)==set(range(len(fs))),"unused action file refs")
        e,c,x=a["entryFrames"],a["coreFrames"],a["exitFrames"]
        check(all(type(t)is int and t>=0 for t in (e,c,x)) and c>0 and e+c+x==len(seq),"phase lengths inconsistent")
        expected_mode="continuous" if aid=="20" else "onceThenStill" if aid in ONCE_IDS else "ambient"
        if kind=="host":check((e,c,x)==PHASES[aid] and a["playback"]==expected_mode,f"approved host timing/mode mismatch {aid}")
        elif kind=="widget":check((e,c,x)==(0,1,0) and a["playback"]=="posterOnly" and len(fs)==1 and seq==[0] and a["posterIndex"]==0,"Widget must be poster-only")
        else:raise ValueError("unknown pack kind")
        check(a["posterIndex"] in seq[e:e+c],"poster is not from core")
        names=[]
        for f in fs:
            check(type(f)is dict and set(f)==FILE_FIELDS,"file metadata shape mismatch")
            name=f["file"]
            check(type(name)is str and name.startswith(aid+"/"),"file must reside in exact action ID directory")
            check(type(f["bytes"])is int and 0<f["bytes"]<=MAX_FILE,"file over cap")
            check(type(f["sha256"])is str and HASH.fullmatch(f["sha256"]),"invalid SHA256")
            path=secure_path(root,name)
            if name in by_path:check(by_path[name]==f,"conflicting shared file metadata")
            by_path[name]=f
            # Cache only verified file bytes/hash and decoded pixel stats, never trust metadata.
            if name not in cache:
                b=path.read_bytes()
                check(len(b)==f["bytes"] and hash_bytes(b)==f["sha256"],f"hash or file size mismatch: {name}")
                with Image.open(io.BytesIO(b)) as im:
                    check(im.format=="PNG" and im.mode=="RGBA" and im.size==dims,f"non-RGBA or invalid PNG {name}")
                    au=im.getchannel("A");lo,hi=au.getextrema()
                    check(lo==0,"full opaque background disallowed")
                    cache[name]=(len(b),hash_bytes(b),dims,hash_bytes(im.tobytes()),lo,hi,au.point(lambda a:255 if a>16 else 0).histogram()[255])
            n,s,d,pix,lo,hi,nvisible=cache[name]
            check(n==f["bytes"] and s==f["sha256"] and d==dims,"cached file metadata mismatch")
            pixkey=(aid,pix)
            if pixkey in pixel_sha:check(pixel_sha[pixkey]==name,"duplicate file copy of identical RGBA pixels in same action")
            pixel_sha[pixkey]=name
            names.append(name)
        check(len(set(names))==len(names),"duplicate file in per-action files list")
        vis=[cache[names[i]][5:7] for i in seq]
        check(all(hi>0 and nvisible>=16 for hi,nvisible in vis[e:e+c]),"blank core frame")
        p=cache[names[a["posterIndex"]]]
        check(p[4]==0 and p[5]==255 and p[6]>=100,"poster is blank or nontransparent")
        if kind=="host" and aid in STAR_IDS:
            check(vis[0][0]==0 and vis[-1][0]==0,"star endpoints must be transparent")
            check(all(hi==255 for hi,_ in vis[12:120]),"star core alpha changed")
            check(any(hi>0 for hi,_ in vis[1:12]) and any(hi>0 for hi,_ in vis[120:-1]),"missing visual transitions")
        if aid in {"19","20"}:
            check(e==x==0 and all(hi>0 for hi,_ in vis),"sleep may not fade to blank")
        posters[aid]={"file":names[a["posterIndex"]],"sha256":p[1],"pixel_sha256":p[3]}
        rows.append({"id":aid,"sequence":len(seq),"unique_refs":len(fs),"mode":a["playback"],"poster":posters[aid]["file"]})
    total=sum(f["bytes"] for f in by_path.values())
    check(len(by_path)<=MAX_FILES and total<=(MAX_WIDGET if kind=="widget" else MAX_HOST),"pack global budget exceeded")
    if inventory:
        on_disk={p.relative_to(root).as_posix() for p in root.rglob("*.png")}
        check(on_disk==set(by_path),"unreferenced or missing PNG payload")
        # The split resource directory contains exactly catalog and the used PNGs; no hidden whole clips.
        extra={p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file() and p.name!="catalog.json" and p.suffix.lower()!=".png"}
        check(not extra,f"unexpected bundled files: {extra}")
    return {"kind":kind,"resolution":list(dims),"actions":20,"total_exposures":sum(r["sequence"] for r in rows),"unique_png_files":len(by_path),"unique_pixel_hashes_by_action":len(pixel_sha),"global_distinct_pixel_hashes":len({k[1] for k in pixel_sha}),"png_bytes":total,"largest_png_bytes":max(x["bytes"] for x in by_path.values()),"rows":rows,"posters":posters}

def validate_split(host,widget,self_test=False):
    host=host.resolve();widget=widget.resolve()
    hd,hbytes=load_catalog(host);wd,wbytes=load_catalog(widget)
    hc={};wc={}
    h=validate_catalog(host,hd,"host",hc);w=validate_catalog(widget,wd,"widget",wc)
    check(h["resolution"]==w["resolution"],"host/widget resolutions differ")
    for aid in ALL_IDS:check(h["posters"][aid]["sha256"]==w["posters"][aid]["sha256"],"Widget poster differs from host")
    check(w["unique_png_files"]<=20 and w["total_exposures"]==20,"Widget has duplicated animation")
    # Gap-free frame sequence: same approved mat geometry and adjacent original poses, no blank between 19→20.
    r19=hd["actions"][18];r20=hd["actions"][19]
    f19=r19["files"][r19["sequence"][-1]]["file"];f20=r20["files"][r20["sequence"][0]]["file"]
    with Image.open(host/f19) as i,Image.open(host/f20) as j:
        from PIL import ImageChops
        diff=ImageChops.difference(i,j).histogram()
        seam=sum((k%256)*n for k,n in enumerate(diff))/len(i.tobytes())
        check(seam<5.0,"unexpected 19→20 frame jump")
    report={"status":"PASS","host":{**h,"catalog_bytes":hbytes,"total_bytes":h["png_bytes"]+hbytes},"widget":{**w,"catalog_bytes":wbytes,"total_bytes":w["png_bytes"]+wbytes},"poster_hashes_match_all_twenty":True,"sleep_19_to_20_pixel_mae":seam}
    if self_test:
        failures=[]
        cases=[
          ("invalid role",lambda d:d.update(role="other")),
          ("duplicate action",lambda d:d["actions"].__setitem__(1,copy.deepcopy(d["actions"][0]))),
          ("unsafe path",lambda d:d["actions"][0]["files"][0].update(file="../escape.png")),
          ("cross-action file",lambda d:d["actions"][0]["files"][0].update(file=d["actions"][1]["files"][0]["file"])),
          ("invalid sequence",lambda d:d["actions"][0]["sequence"].__setitem__(0,99999)),
          ("wrong hash",lambda d:d["actions"][0]["files"][0].update(sha256="0"*64)),
          ("wrong bytes",lambda d:d["actions"][0]["files"][0].update(bytes=d["actions"][0]["files"][0]["bytes"]+1)),
          ("bad loop",lambda d:d["actions"][19].update(playback="ambient")),
          ("wrong timing",lambda d:d["actions"][0].update(coreFrames=48)),
        ]
        for name,mutate in cases:
            bad=copy.deepcopy(hd);mutate(bad)
            try:validate_catalog(host,bad,"host",hc,inventory=False)
            except (ValueError,KeyError,IndexError) as ex:failures.append({"case":name,"rejected":True,"error":str(ex)})
            else:raise ValueError(f"malformed catalog accepted: {name}")
        bad=copy.deepcopy(wd);bad["actions"][0].update(playback="ambient")
        try:validate_catalog(widget,bad,"widget",wc,inventory=False)
        except ValueError as ex:failures.append({"case":"non-poster widget","rejected":True,"error":str(ex)})
        else:raise ValueError("widget incorrectly accepted animation mode")
        report["negative_validation_tests"]=failures
    return report

if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--host",type=Path,default=HOST)
    ap.add_argument("--widget",type=Path,default=WIDGET)
    ap.add_argument("--self-test",action="store_true")
    args=ap.parse_args()
    r=validate_split(args.host,args.widget,args.self_test)
    print(json.dumps(r,ensure_ascii=False,indent=2))
