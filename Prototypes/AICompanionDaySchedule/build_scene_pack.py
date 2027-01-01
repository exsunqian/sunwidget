"""Build an owner-local 320x320 RGBA test pack from the approved durable archive.

No network, no new artwork, no source modification. The original opaque review
MP4 is NEVER used as a transparent asset. This exports proxies, not masters.
Python 3.10+, Pillow, and a local FFmpeg with libvpx-vp9 are required.
"""
from __future__ import annotations
import argparse
import hashlib
import io
import json
import re
import stat
import subprocess
import shutil
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
DEFAULT_PACK = REPO / "App" / "Resources" / "GPTDayScenesPrivate" / "gptDragon"
DEFAULT_WIDGET_PACK = REPO / "Widget" / "Resources" / "GPTDayScenesPrivate" / "gptDragon"
SIZE = 320
ALL_IDS = tuple(f"{i:02d}" for i in range(1,21))
STAR_IDS = {"02","05","06","07","08","09","11","14","15"}
SLEEP_IDS = {"19","20"}
ONCE_IDS = {"01","10","12","18","19"}
CAP_BYTES = 400*1024*1024
CAP_FILES = 2000
CAP_PNG_BYTES = 1024*1024
CAP_CATALOG_BYTES = 1024*1024

def check(ok, message):
    if not ok:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def load_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))

def is_reparse(path):
    st = path.lstat()
    return path.is_symlink() or bool(getattr(st,"st_file_attributes",0)&getattr(stat,"FILE_ATTRIBUTE_REPARSE_POINT",0x400))

def confined(path, root):
    root=root.resolve(); resolved=path.resolve()
    check(resolved.is_relative_to(root),f"path escapes {root}: {path}")
    path=path.absolute()
    # Check actual filesystem traversals in the controlled tree.
    check(path.is_relative_to(root),f"path not in resolved root {root}: {path}")
    for p in (path,*path.parents):
        if p==root:break
        if p.exists():check(not is_reparse(p),f"symlink/reparse path forbidden: {p}")
    return resolved

def safe_pack_root(pack,widget=False):
    expected=(DEFAULT_WIDGET_PACK if widget else DEFAULT_PACK).resolve()
    check(pack.resolve()==expected,"this owner-local builder may write only the split private GPTDayScenes directory")
    pack=confined(pack,REPO)
    check(subprocess.run(["git","-C",str(REPO),"check-ignore",str(pack/"catalog.json")],
          capture_output=True).returncode==0,"private pack must remain Git ignored")
    return pack

def png_proxy(image):
    check(image.mode=="RGBA","true RGBA source required; opaque MP4 is not accepted")
    w,h=image.size; check(w>0 and h>0 and max(w,h)<=4096,"invalid source dimensions")
    scale=min(SIZE/w,SIZE/h)
    w2=max(1,round(w*scale));h2=max(1,round(h*scale))
    image=image.resize((w2,h2),Image.Resampling.LANCZOS)
    result=Image.new("RGBA",(SIZE,SIZE))
    result.paste(image,((SIZE-w2)//2,(SIZE-h2)//2))
    # Canonicalize hidden RGB for true visible-pixel dedup. No visible pixel changes.
    blank=Image.new("RGBA",result.size)
    mask=result.getchannel("A").point(lambda x:255 if x else 0)
    result=Image.composite(result,blank,mask)
    check(result.getchannel("A").getextrema()[0]==0,"opaque rectangular background is disallowed")
    return result

class PackWriter:
    def __init__(self, pack):
        self.root=pack
        self.by_pixels={}
        self.by_path={}
        self.total_bytes=0
        self.next_id={i:0 for i in ALL_IDS}
    def add(self,action_id,img):
        proxy=png_proxy(img)
        pixels=proxy.tobytes()
        digest=sha(pixels)
        dedupe_key=(action_id,digest)
        if dedupe_key in self.by_pixels:return self.by_pixels[dedupe_key]
        idx=self.next_id[action_id];self.next_id[action_id]+=1
        check(idx<1000,"too many unique frames in directory")
        relative=f"{action_id}/{idx:03d}.png"
        target=confined(self.root/relative,self.root)
        target.parent.mkdir(parents=True,exist_ok=True)
        encoded=io.BytesIO();proxy.save(encoded,format="PNG",optimize=True)
        data=encoded.getvalue()
        check(len(data)<=CAP_PNG_BYTES,"proxy PNG exceeds cap")
        check(self.total_bytes+len(data)<=CAP_BYTES,"private PNG pack exceeds byte budget")
        check(len(self.by_pixels)<CAP_FILES,"private pack exceeds global unique frame limit")
        # Deterministic rerun may reuse matching files; no clobber of different private assets.
        if target.exists():check(target.read_bytes()==data,f"existing file differs: {relative}")
        else:
            with target.open("xb") as out:out.write(data)
        meta={"file":relative,"sha256":sha(data),"bytes":len(data)}
        self.by_pixels[dedupe_key]=meta;self.by_path[relative]=meta;self.total_bytes+=len(data)
        return meta

def create_record(aid,meta_sequence,entry,core,exit,poster_exposure,note):
    check(0<=entry<=300 and 0<core<=300 and 0<=exit<=300,"invalid phase lengths")
    check(len(meta_sequence)==entry+core+exit and len(meta_sequence)<=300,"phase/sequence mismatch")
    unique=[];lookup={};sequence=[]
    for item in meta_sequence:
        path=item["file"]
        if path not in lookup:
            lookup[path]=len(unique);unique.append(item)
        sequence.append(lookup[path])
    check(entry<=poster_exposure<entry+core,"poster must come from core")
    mode="continuous" if aid=="20" else "onceThenStill" if aid in ONCE_IDS else "ambient"
    return {"id":aid,"fps":24,"width":SIZE,"height":SIZE,"files":unique,
            "sequence":sequence,"posterIndex":sequence[poster_exposure],
            "entryFrames":entry,"coreFrames":core,"exitFrames":exit,
            "playback":mode,"sourceNote":note}

def archive_index(archive):
    obj=load_json(archive/"archive-index.json")
    check(obj["total_scene_ids"]==20,"archive must cover exact 20 actions")
    check(set(obj["verified_raw_author_scene_ids"])==set(ALL_IDS)-STAR_IDS-SLEEP_IDS,"missing official original source coverage")
    return obj

def verify_file(path,meta):
    data=path.read_bytes()
    check(len(data)==meta["bytes"] and sha(data)==meta["sha256"],f"archive checksum mismatch: {path}")
    return data

def playback_frames(aid,scene_root,checksums):
    path=scene_root/"playback.json"
    verify_file(path, checksums[path.resolve()])
    m=load_json(path)
    check(m["scene"]==aid and m["fps"]==24 and len(m["frames"])==m["frame_count"],f"invalid playback: {aid}")
    fr=m["frames"];check([x["index"] for x in fr]==list(range(len(fr))),"noncontiguous timeline")
    if aid in STAR_IDS:
        check((m["entry"],m["core"],m["exit"])==(12,108,12) and m["frame_count"]==132 and m["original_core_preserved"],"star manifest differs from approved timing")
        check(fr[0]["max_alpha"]==fr[-1]["max_alpha"]==0,"star transition endpoints not transparent")
        phases=[("entry" if i<12 else "core" if i<120 else "exit") for i in range(132)]
        check([r["phase"] for r in fr]==phases,"unexpected star phases")
    else:
        check(m["no_fade_or_stars"],"sleep must have no fx/fade")
        expected=list(range(80)) if aid=="19" else list(range(80,102))+list(range(100,80,-1))
        check([x["source_frame"] for x in fr]==expected,"sleep source sequence differs from approved pair")
    return m

def archive_png(path,archive,checksums):
    p=confined(path,archive)
    data=verify_file(p,checksums[p])
    with Image.open(io.BytesIO(data)) as im:
        check(im.format=="PNG" and im.mode=="RGBA",f"not a real RGBA PNG: {p}")
        return im.copy()

def original_sequence(aid,scene_root,archive,checksums):
    p=scene_root/"author-source.json";verify_file(p,checksums[p.resolve()]);d=load_json(p)
    source=confined(scene_root/d["raw_full_webm"],archive)
    check(d["fps"]==24 and d["dimensions"]==[720,720] and d["alpha_verified"],f"unexpected author source: {aid}")
    check(checksums[source]["sha256"]==d["raw_sha256"],"source hash disagreement")
    v=d["verified_mapping"];lo,hi=v["src_frame_range_inclusive"]
    expected={"01":(0,48),"03":(49,144),"04":(0,120),"10":(0,131),"12":(0,95),"13":(0,168),"16":(0,144),"17":(98,217),"18":(0,95)}[aid]
    check((lo,hi)==expected,f"historical range changed for {aid}: {(lo,hi)}")
    if aid in {"01","10","18"}:
        indices=v["review_output_source_frames"]
        check(isinstance(indices,list) and indices and all(type(i)is int and lo<=i<=hi for i in indices),"missing exact historical exposure map")
        if aid=="01":
            check(indices==[0]*18+list(range(49))+[48]*29,"01 exact lead/core/tail mismatch")
            entry,core,exit=18,49,29
        else:entry,core,exit=0,len(indices),0
        timing="exact previously documented approved preview source exposure index sequence"
    else:
        indices=list(range(lo,hi+1));entry,core,exit=0,len(indices),0
        timing="native 24fps consecutive verified original source range"
        if aid in {"03","12"}:timing+="; old opaque review had extra endpoint holds, exact allocation unrecorded, not fabricated"
        if aid in {"13","16"}:timing+="; full source candidate instead of unknown 120-frame sample picks from old opaque preview"
    check(max(indices)<d["full_source_frames"],"source frame range out of bounds")
    note=f"Owner-local test proxy of original artist transparent {Path(source).name.removesuffix('-original.webm')}.webm, frames F{lo:03d}-F{hi:03d}; {timing}; old approved opaque MP4 and raw full source preserved separately."
    if aid=="10":note+=" Original treasure/coin action; prior sample glint/fictional salary text not bundled. Real accrual gating is scheduler-owned."
    if aid=="13":note+=" Prior sofa background not part of author raw visual; this test uses genuine original character action with transparency."
    if aid=="17":note+=" Prior running-track backdrop not part of author raw."
    return source,d["full_source_frames"],indices,entry,core,exit,note

def stream_selected_frames(ffmpeg,source,count,wanted):
    """Use explicit libvpx decoder; the default VP9 decoder can silently drop alpha."""
    ffprobe=ffmpeg.with_name("ffprobe"+ffmpeg.suffix)
    probe=json.loads(subprocess.check_output([str(ffprobe),"-v","error","-show_streams","-of","json",str(source)]))
    streams=probe["streams"]
    check(len(streams)==1 and streams[0]["codec_type"]=="video" and streams[0]["tags"]["alpha_mode"]=="1","source not visual-only alpha")
    check(streams[0]["width"]==720 and streams[0]["height"]==720 and streams[0]["r_frame_rate"]=="24/1","raw source geometry/fps changed")
    args=[str(ffmpeg),"-v","error","-threads","2","-c:v","libvpx-vp9","-i",str(source),"-an","-sn","-f","rawvideo","-pix_fmt","rgba","-"]
    proc=subprocess.Popen(args,stdout=subprocess.PIPE)
    n=720*720*4;actual=0
    try:
        while True:
            data=proc.stdout.read(n)
            if not data:break
            check(len(data)==n,"truncated raw frame")
            i=actual;actual+=1
            if i in wanted:
                im=Image.frombytes("RGBA",(720,720),data)
                check(im.getchannel("A").getextrema()[0]==0,"original decoder lost transparency")
                yield i,im
        check(proc.wait()==0 and actual==count,f"original source frame count mismatch {source}: {actual} != {count}")
    finally:
        proc.stdout.close()
        if proc.poll() is None:proc.kill();proc.wait()

def build(archive,pack,ffmpeg):
    archive=archive.resolve();pack=safe_pack_root(pack)
    check(ffmpeg.is_file(),"FFmpeg unavailable")
    check(archive.is_dir() and not is_reparse(archive),"archive not available or reparse path")
    archive_index(archive)
    cs=load_json(archive/"checksums.json")
    checksums={confined(archive/x["path"],archive):x for x in cs["files"]}
    pack.mkdir(parents=True,exist_ok=True)
    # Existing finished pack should be validated or explicitly rotated by owner;
    # the builder will not replace its catalog.
    check(not (pack/"catalog.json").exists(),"catalog already exists; validate existing pack instead of overwriting")
    writer=PackWriter(pack);records={};file_cache={}
    original_specs={}
    for aid in ALL_IDS:
        scene=archive/aid
        if aid in STAR_IDS|SLEEP_IDS:
            m=playback_frames(aid,scene,checksums)
            frames=[]
            for row in m["frames"]:
                path=confined(scene/row["file"],archive)
                if path not in file_cache:file_cache[path]=writer.add(aid,archive_png(path,archive,checksums))
                frames.append(file_cache[path])
            if aid in STAR_IDS:
                entry,core,exit=12,108,12;poster=12+54
                note="Exact approved V2 playback PNG sequence; already-composited independent stars in entry/exit only, original core exposures and alpha retained; 320px premultiplied-safe aspect-fit test proxy."
            elif aid=="19":
                entry,core,exit=0,80,0;poster=79
                note="Approved same-mat original j-idle04 F000-F079, one-shot natural pillow entry to action 20, no fade/FX; shared lavender mat reconstructs older stage; no invented blanket."
            else:
                entry,core,exit=0,42,0;poster=0
                note="Approved same-mat original j-idle04 F080-F101 then F100-F081, exact ping-pong sequence loops overnight, no fade/FX or entry replay."
            records[aid]=create_record(aid,frames,entry,core,exit,poster,note)
            print(aid,len(frames),"exposures",len(records[aid]["files"]),"unique-refs",flush=True)
        else:
            s=original_sequence(aid,scene,archive,checksums);original_specs[aid]=s
    # Each original WebM decoded once, even for 01 and 03 sharing work02.
    sources={}
    for aid,spec in original_specs.items():sources.setdefault(spec[0],[]).append(aid)
    for source,ids in sources.items():
        verify_file(source,checksums[source])
        wanted={}
        for aid in ids:
            for i in original_specs[aid][2]:wanted.setdefault(i,aid)
        actual={}
        count=original_specs[ids[0]][1]
        for i,im in stream_selected_frames(ffmpeg,source,count,wanted):
            actual[i]=writer.add(wanted[i],im)
        check(set(actual)==set(wanted),"selected source indices missing")
        for aid in ids:
            _,_,seq,entry,core,exit,note=original_specs[aid]
            poster=entry+core-1 if aid in ONCE_IDS else entry+core//2
            frames=[actual[i] for i in seq]
            records[aid]=create_record(aid,frames,entry,core,exit,poster,note)
            print(aid,len(frames),"exposures",len(records[aid]["files"]),"unique-refs",flush=True)
    check(set(records)==set(ALL_IDS),"build did not cover 20 scenes")
    catalog={"schema":1,"role":"gptDragon","actions":[records[i] for i in ALL_IDS]}
    data=(json.dumps(catalog,ensure_ascii=False,separators=(",",":"))+"\n").encode("utf8")
    check(len(data)<=CAP_CATALOG_BYTES,"catalog exceeds loader byte cap")
    path=pack/"catalog.json"
    with path.open("xb") as f:f.write(data)
    result={"schema":1,"pack":str(pack),"archive":str(archive),"actions":20,"all_exposures":sum(len(r["sequence"]) for r in catalog["actions"]),"global_unique_pngs":len(writer.by_path),"total_png_bytes":writer.total_bytes,"catalog_bytes":len(data),"unique_references":sum(len(r["files"]) for r in catalog["actions"]),"max_png_bytes":max(v["bytes"] for v in writer.by_path.values()),"catalog_sha256":sha(data),"note":"Owner-local preview/test assets; not approved for public/commercial redistribution."}
    print(json.dumps(result,indent=2,ensure_ascii=False),flush=True)
    return result

def build_widget_projection(host_pack,widget_pack):
    """Project one verified visible poster per action; do not bundle clips in Widget."""
    host_pack=safe_pack_root(host_pack);widget_pack=safe_pack_root(widget_pack,widget=True)
    catalog=load_json(host_pack/"catalog.json")
    check(catalog["schema"]==1 and catalog["role"]=="gptDragon","bad host catalog")
    check([r["id"] for r in catalog["actions"]]==list(ALL_IDS),"host actions not complete")
    widget_pack.mkdir(parents=True,exist_ok=True)
    check(not (widget_pack/"catalog.json").exists(),"widget catalog exists; validate rather than overwrite")
    metas={};paths={};records=[];total=0
    for r in catalog["actions"]:
        src=r["files"][r["posterIndex"]]
        f=confined(host_pack/src["file"],host_pack)
        data=verify_file(f,src)
        with Image.open(io.BytesIO(data)) as im:
            check(im.format=="PNG" and im.mode=="RGBA" and im.size==(SIZE,SIZE),"invalid host poster")
            check(im.getchannel("A").getextrema()==(0,255),"host poster not visible transparent foreground")
        digest=(r["id"],sha(data))
        if digest not in metas:
            rel=f"{r['id']}/000.png"
            target=confined(widget_pack/rel,widget_pack);target.parent.mkdir(parents=True,exist_ok=True)
            if target.exists():check(target.read_bytes()==data,"preexisting widget poster differs")
            else:
                with target.open("xb") as out:out.write(data)
            total+=len(data);metas[digest]={"file":rel,"sha256":digest,"bytes":len(data)}
        meta=metas[digest]
        records.append({"id":r["id"],"fps":24,"width":SIZE,"height":SIZE,"files":[meta],
                        "sequence":[0],"posterIndex":0,"entryFrames":0,"coreFrames":1,"exitFrames":0,
                        "playback":"posterOnly","sourceNote":"Owner-local Widget projection. Same verified host poster PNG, no animation frames or duplicated animation clip. "+r["sourceNote"]})
    check(total<=3*1024*1024,"widget poster projection exceeds 3 MiB budget")
    data=(json.dumps({"schema":1,"role":"gptDragon","actions":records},ensure_ascii=False,separators=(",",":"))+"\n").encode("utf8")
    check(len(data)<=CAP_CATALOG_BYTES,"widget catalog exceeds cap")
    path=widget_pack/"catalog.json"
    with path.open("xb") as f:f.write(data)
    return {"pack":str(widget_pack),"actions":20,"poster_files":len(metas),"poster_bytes":total,"catalog_bytes":len(data),"catalog_sha256":sha(data),"total_bytes":total+len(data)}

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive",type=Path,help="path to the local approved full-resolution archive (required to build host)")
    parser.add_argument("--repo",type=Path,default=REPO,help="must match the checkout containing this script")
    parser.add_argument("--pack",type=Path,default=DEFAULT_PACK)
    parser.add_argument("--widget-pack",type=Path,default=DEFAULT_WIDGET_PACK)
    parser.add_argument("--ffmpeg",type=Path,default=Path(shutil.which("ffmpeg") or "ffmpeg"),help="local FFmpeg executable with libvpx-vp9")
    parser.add_argument("--projection-only",action="store_true",help="use existing verified host catalog and build poster-only projection")
    args=parser.parse_args()
    check(args.repo.resolve()==REPO,"repo override must match checkout containing this script")
    if not args.projection_only:
        check(args.archive is not None,"--archive is required for host build")
        build(args.archive,args.pack,args.ffmpeg.resolve())
    print(json.dumps(build_widget_projection(args.pack,args.widget_pack),indent=2,ensure_ascii=False),flush=True)
