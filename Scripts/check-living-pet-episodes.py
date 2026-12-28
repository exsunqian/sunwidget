#!/usr/bin/env python3
"""Validate shipped complete v2 scene pairs. Test fixtures never ship."""
import argparse
import hashlib
import json
import re
import runpy
import shutil
import struct
import tempfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PRODUCTION = ROOT / "App/Resources/LivingPets/Episodes"
ROLES = {"pig", "penguin", "rabbit", "sheep"}
DOMAINS = {
    "neutralFallback": {"idleLook"},
    "salary": {"collectCoin"},
    "countdown": {"anticipateClock", "anticipateRestless", "anticipatePack"},
    "weather": {"sunBask", "sunExplore", "cloudLook", "cloudRest", "rainShelter", "rainListen",
                "snowInspect", "snowFootprints", "windBrace", "windSeekLee", "nightMoon", "nightRest"},
    "sharedWorkState": {"prepareDesk", "prepareStretch", "workKeyboard", "workDocuments", "workDrink",
                        "workSneakPhone", "workStretch", "breakMeal", "breakNap", "shiftCelebrate",
                        "homeGame", "homeRead", "homeTV", "homeExercise", "homeMeal", "sleepYawn",
                        "sleepCovers", "sleepDeep"},
}
SINGLE = {"collectCoin", "shiftCelebrate", "anticipatePack", "sleepYawn", "sleepCovers"}
SURFACES = ("ordinary", "foreground")


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def identity(value):
    return isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,96}", value)


def digest(value):
    return isinstance(value, str) and re.fullmatch(r"[a-f0-9]{64}", value)


def keys(value, exact):
    require(isinstance(value, dict) and set(value) == set(exact.split()), "unexpected manifest fields")


def bounded_file(path, limit):
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= limit, "missing/unsafe/oversized file " + str(path))
    with path.open("rb") as stream:
        raw=stream.read(limit+1)
    require(len(raw)<=limit,"oversized read "+str(path))
    return raw


def unique_dict(pairs):
    result=dict(pairs)
    require(len(result)==len(pairs),"duplicate JSON field")
    return result


MAX_CATALOG_BYTES=4*1024*1024

def rgba_png(data, side, eye_rois=None, proof=None):
    """Inspect exact RGBA8 single-frame PNG and actual alpha bounds."""
    require(data.startswith(b"\x89PNG\r\n\x1a\n"), "PNG magic")
    offset = 8
    tags, compressed = [], []
    while offset < len(data):
        require(offset + 12 <= len(data), "truncated PNG chunk")
        n = struct.unpack_from(">I", data, offset)[0]
        tag = data[offset+4:offset+8]
        require(offset+n+12 <= len(data), "PNG chunk range")
        payload = data[offset+8:offset+8+n]
        require(zlib.crc32(tag+payload) == struct.unpack_from(">I", data, offset+n+8)[0], "PNG CRC")
        require(tag not in {b"acTL", b"fcTL", b"fdAT", b"eXIf", b"tEXt", b"zTXt", b"iTXt"}, "only single PNG, no private metadata")
        if tag == b"IHDR":
            require(struct.unpack(">IIBBBBB", payload) == (side, side, 8, 6, 0, 0, 0), "expected RGBA8 square canvas")
        if tag == b"IDAT":
            compressed.append(payload)
        tags.append(tag)
        offset += n+12
    require(tags[0] == b"IHDR" and tags[-1] == b"IEND" and tags.count(b"IHDR")==tags.count(b"IEND")==1, "PNG chunk order")
    stride=4*side
    limit=side*(stride+1)
    decoder=zlib.decompressobj()
    plain=decoder.decompress(b"".join(compressed), limit+1)
    require(len(plain)==limit and decoder.eof and not decoder.unconsumed_tail and not decoder.unused_data, "bounded PNG scanlines")
    prev=bytearray(stride)
    left=top=side
    right=bottom=0
    opaque=0
    pixels=hashlib.sha256()
    if eye_rois is not None:
        out_hash=hashlib.sha256();alpha_hash=hashlib.sha256();eye_hashes=[hashlib.sha256() for _ in eye_rois]
    for y in range(side):
        f=plain[y*(stride+1)]
        row=bytearray(plain[y*(stride+1)+1:(y+1)*(stride+1)])
        require(f<=4,"PNG filter")
        for j in range(stride):
            l=row[j-4] if j>=4 else 0
            u=prev[j]
            ul=prev[j-4] if j>=4 else 0
            if f==1: v=l
            elif f==2:v=u
            elif f==3:v=(l+u)//2
            elif f==4:
                p=l+u-ul; ds=(abs(p-l),abs(p-u),abs(p-ul));v=(l,u,ul)[ds.index(min(ds))]
            else:v=0
            row[j]=(row[j]+v)&255
        canonical=bytearray(row)
        for x,a in enumerate(row[3::4]):
            if not a:
                canonical[x*4:x*4+3]=b"\x00\x00\x00"
            if a:
                left=min(left,x);top=min(top,y);right=max(right,x+1);bottom=max(bottom,y+1)
            if a==255:opaque+=1
        pixels.update(canonical)
        if eye_rois is not None:
            # Independent proof: all raw alpha and all non-eye RGBA bytes
            # must stay identical. Both individual eye regions must change.
            alpha_hash.update(row[3::4]);excluded=[]
            for hsh,(x0,y0,x1,y1) in zip(eye_hashes,eye_rois):
                if y0<=y<y1:
                    hsh.update(row[x0*4:x1*4]);excluded.append((x0,x1))
            start=0
            for x0,x1 in sorted(excluded):
                out_hash.update(row[start*4:x0*4]);start=x1
            out_hash.update(row[start*4:])
        prev=row
    require(right>left and bottom>top,"nonempty image")
    if eye_rois is not None:
        require(proof is not None,"blink proof requested")
        proof.update(outside=out_hash.hexdigest(),alpha=alpha_hash.hexdigest(),eyes=[x.hexdigest() for x in eye_hashes])
    return (left,top,right,bottom),opaque,pixels.hexdigest()


def postscript_names(table):
    fmt,count,start=struct.unpack_from(">HHH",table)
    require(fmt in (0,1),"font name format")
    out=set()
    for i in range(count):
        platform,encoding,lang,name_id,length,offset=struct.unpack_from(">6H",table,6+12*i)
        require(start+offset+length<=len(table),"font name bounds")
        if name_id==6:
            raw=table[start+offset:start+offset+length]
            out.add(raw.decode("utf-16-be" if platform in (0,3) else "mac_roman"))
    return out


def verify_native(record, directory, expected, fixture):
    n=record.get("native")
    if n is None:
        return
    keys(n,"format ordinary foreground")
    frames=record["frames"]
    require(record["mode"]=="loop" and record["canvas"]==160 and n["format"]=="stopwatchDecisecondV1"
            and sum(f["durationMS"] for f in frames)==2000 and all(f["durationMS"]%100==0 for f in frames), "native known 2s/20-slot loops only")
    slotmap=[i for i,f in enumerate(frames) for _ in range(f["durationMS"]//100)]
    require(len(slotmap)==20,"20 native timing slots")
    helper=runpy.run_path(str(ROOT/"Scripts/check-native-pet-motion.py"))
    old=helper["tables"]((ROOT/"Resources/NativePetMotion/PetPosePig-Regular.ttf").read_bytes())
    proof_count=0
    for surf in SURFACES:
        f=n[surf]
        keys(f,"postScriptName sha256 deviceProof")
        wanted="LivingPoseV2"+record["role"].capitalize()+record["episode"].capitalize()+surf.capitalize()+"-Regular"
        require(f["postScriptName"]==wanted and digest(f["sha256"]), "verified unique PS name/hash")
        proofs=f["deviceProof"]
        allowed={"ordinary"} if surf=="ordinary" else {"clear","refractive"}
        require(isinstance(proofs,dict) and set(proofs)<=allowed and all(identity(x) for x in proofs.values()) and (fixture or not any(x.lower().startswith("fixture-") for x in proofs.values())), "per-material actual-device proof record")
        proof_count+=len(proofs)
        path=directory/(surf+".ttf")
        raw=bounded_file(path,4*1024*1024);expected.add(path)
        require(sha(raw)==f["sha256"],"TTF SHA")
        t=helper["tables"](raw)
        require(postscript_names(t[b"name"])=={wanted},"actual PS name")
        for tag in (b"GSUB",b"cmap",b"hmtx",b"hhea",b"maxp"):
            require(t[tag]==old[tag],"compatible proven shaping tables")
        require(t[b"head"][18:20]==old[b"head"][18:20],"same units per em")
        glyphs=helper["glyphs"](t,slotmap)
        require(set(glyphs)==set(range(len(frames))),"all distinct authored poses represented")
        for i,raw_png in glyphs.items():
            require(sha(raw_png)==frames[i][surf+"SHA"],"exact approved complete frame used in native color glyph")
    require(proof_count>0,"no actual-device proof recorded")


def validate(root, fixture=False):
    manifest=root/"catalog.json"
    require(root.is_dir() and not root.is_symlink(),"resource root")
    d=json.loads(bounded_file(manifest,MAX_CATALOG_BYTES),object_pairs_hook=unique_dict)
    keys(d,"schema episodes")
    require(d["schema"]==1 and isinstance(d["episodes"],list) and len(d["episodes"])<=140,"manifest bounds")
    expected={manifest}
    seen_keys=set()
    seen_hashes=set()
    seen_visual=set()
    for r in d["episodes"]:
        required="role artVersion context episode mode approvalID poseReviewID spaceReviewID canvas left top right bottom anchors frames stillIndex"
        keys(r,required+(" native" if "native" in r else "")+(" sourcePoseCount" if "sourcePoseCount" in r else "")+(" eyeBlink" if "eyeBlink" in r else ""))
        require(r["role"] in ROLES and r["artVersion"]=="v2" and r["context"] in DOMAINS and r["episode"] in DOMAINS[r["context"]],"role/version/scene key")
        k=(r["artVersion"],r["role"],r["context"],r["episode"])
        require(k not in seen_keys,"duplicate key");seen_keys.add(k)
        review=[r[x] for x in ("approvalID","poseReviewID","spaceReviewID")]
        require(all(identity(x) for x in review) and (fixture or not any(x.lower().startswith("fixture-") for x in review)), "approval/visual/complete spatial review records")
        require(r["mode"] in ("oneShotThenStill","loop") and (r["episode"] not in SINGLE or r["mode"]=="oneShotThenStill"),"clip mode")
        side=r["canvas"]
        require(type(side) is int and 160<=side<=512,"bounded canvas")
        box=tuple(r[x] for x in ("left","top","right","bottom"))
        l,t,rr,b=box
        require(all(type(x) is int for x in box) and 2<=l<rr<=side-2 and 2<=t<b<=side-2,"foreground allocation and margins")
        anchors=r["anchors"]
        require(isinstance(anchors,list) and 1<=len(anchors)<=12,"bounded contacts")
        ids=[]
        for a in anchors:
            keys(a,"id x y");ids.append(a["id"])
            require(identity(a["id"]) and type(a["x"]) is int and type(a["y"]) is int and l<=a["x"]<=rr and t<=a["y"]<=b,"declared contact")
        require("support" in ids and len(ids)==len(set(ids)),"support anchor and unique anchor names")
        frames=r["frames"]
        require(isinstance(frames,list) and 6<=len(frames)<=60 and type(r["stillIndex"]) is int and 0<=r["stillIndex"]<len(frames),"distinct bounded poses and static choice")
        blink=r.get("eyeBlink");eye_rois=None;eye_refs={};eye_seen={}
        if r["episode"]=="idleLook":
            require("eyeBlink" in r,"reviewed fixed-body idle requires explicit eye proof")
        if "eyeBlink" in r:
            keys(blink,"sourceStaticSHA bodyPoseCount eyeShapeCount progressPermille eyeROIs")
            approved={
                "sheep":('62c88d579b672c03838db6d4475d250ea496f50b75182e0001fde467d6501646', [0, 60, 180, 380, 580, 780, 1000, 690, 430, 140], [[236, 158, 294, 208], [308, 151, 344, 195]], [1500, 1200, 30, 30, 30, 30, 60, 30, 40, 50]),
                "pig":('47fe31dfd0d4f49cdda69df4af0abfe963e4b021fd4b036e7881511ae0db9d73', [0, 60, 180, 380, 580, 780, 1000, 690, 430, 140], [[248, 177, 297, 228], [320, 159, 358, 201]], [2440, 70, 40, 40, 40, 40, 70, 40, 70, 150]),
                "rabbit":('d90a255366344e5f5a595806b5607c246008bf7224ab4fc3d8db35834c43fd41', [0, 60, 180, 380, 580, 780, 1000, 690, 430, 140], [[240, 177, 284, 220], [307, 168, 342, 207]], [1500, 1200, 30, 30, 30, 30, 60, 30, 40, 50]),
                "penguin":('01e331fcf3fb7ad429cc7d654ffe82aa84321720fd09b597eea4a50415558b41', [0, 70, 180, 380, 580, 800, 1000, 670, 420, 160], [[260, 151, 305, 202]], [2700, 30, 30, 30, 30, 30, 60, 30, 30, 30]),
            }
            src,progress,rois,durations=approved[r["role"]]
            require((r["context"],r["episode"])==("neutralFallback","idleLook")
                    and "sourcePoseCount" not in r and "native" not in r and r["mode"]=="loop"
                    and side==448 and r["stillIndex"]==0
                    and blink["sourceStaticSHA"]==src
                    and type(blink["bodyPoseCount"]) is int and type(blink["eyeShapeCount"]) is int
                    and blink["bodyPoseCount"]==1 and blink["eyeShapeCount"]==len(frames)==10
                    and blink["progressPermille"]==progress
                    and all(type(x) is int for x in blink["progressPermille"])
                    and blink["eyeROIs"]==rois
                    and all(type(x) is int for roi in blink["eyeROIs"] for x in roi)
                    and [f.get("durationMS") for f in frames]==durations,
                    "only exact reviewed bounded role-specific idle eyelid micro-motion")
            eye_rois=blink["eyeROIs"]
        # Distinct weather/prop display slots are not necessarily distinct body poses.
        source_count=r.get("sourcePoseCount")
        if r["episode"]=="collectCoin" and r["role"] in {"rabbit","penguin"}:
            require("sourcePoseCount" in r,"recovered salary clip must count original bodies")
        if "sourcePoseCount" in r:
            require(type(source_count) is int,"exact source pose count")
            if r["context"]=="weather":
                approved_maps={
                    ("sheep","rainListen",12):[0,0,1,1,2,3,3,4,4,5,6,6,7,7,8,9,9,10,10,11],
                    ("rabbit","rainListen",16):[0,0,1,2,3,4,5,6,7,8,8,9,10,11,11,12,13,14,15,15],
                    ("penguin","rainShelter",9):[0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,8],
                }
                map_key=(r["role"],r["episode"],source_count)
                require(map_key in approved_maps and r["mode"]=="loop" and "native" not in r and len(frames)==20,
                        "rain slot provenance (App only)")
                expected_map=approved_maps[map_key];expected_ms=[100]*20
            elif r["context"]=="salary":
                approved_salary={
                    ("rabbit",11):([0,1,2,3,4,5,6,7,8,9,10,10],[240,100,100,100,110,110,130,110,110,100,240,550]),
                    ("penguin",10):([0,1,2,3,4,5,6,7,8,8,9,9],[200,110,90,100,110,100,130,110,110,90,250,600])
                }
                map_key=(r["role"],source_count)
                require(map_key in approved_salary and r["episode"]=="collectCoin" and r["mode"]=="oneShotThenStill" and "native" not in r and "eyeBlink" not in r and side==448 and len(frames)==12 and r["stillIndex"]==11,
                        "only exact recovered salary body/prop provenance (App one-shot)")
                expected_map,expected_ms=approved_salary[map_key]
            else:
                raise ValueError("source pose provenance is exact reviewed weather or salary only")
            sequence=[f.get("sourcePoseID") for f in frames]
            ids=[f"pose{i:03}" for i in range(source_count)]
            require(all(x in ids for x in sequence),"valid source pose IDs")
            mapped=[ids.index(x) for x in sequence]
            require(mapped==expected_map and mapped[0]==0 and mapped[-1]==source_count-1
                    and set(mapped)==set(range(source_count))
                    and all(b-a in (0,1) for a,b in zip(mapped,mapped[1:]))
                    and [f.get("durationMS") for f in frames]==expected_ms,
                    "ordered complete source bodies across reviewed scene display slots")
        else:
            require(not any("sourcePoseID" in f for f in frames),"source pose metadata requires declared provenance")
        directory=root.joinpath(*k)
        require(directory.resolve().is_relative_to(root.resolve()),"directory escapes root")
        elapsed=clip_bytes=0
        union=[side,side,0,0]
        for i,f in enumerate(frames):
            keys(f,"poseID durationMS ordinarySHA foregroundSHA"+(" sourcePoseID" if source_count is not None else ""))
            require(f["poseID"]==f"pose{i:03}" and type(f["durationMS"]) is int and 20<=f["durationMS"]<=(2700 if blink is not None and i==0 else 1500),"pose id/hold")
            elapsed+=f["durationMS"]
            for surf in SURFACES:
                path=directory/"frames"/f"{i:03}-{surf}.png"
                require(path.resolve().is_relative_to(root.resolve()),"frame path escape")
                raw=bounded_file(path,512*1024)
                expected.add(path)
                clip_bytes+=len(raw)
                h=f[surf+"SHA"]
                require(digest(h) and sha(raw)==h and h not in seen_hashes,"unique exact reviewed frame, no same-image cross-domain reuse/hold")
                seen_hashes.add(h)
                proof={}
                bbox,opaque,visual=rgba_png(raw,side,eye_rois,proof)
                if eye_rois is not None:
                    if i==0:
                        eye_refs[surf]=proof
                        eye_seen[surf]=[set() for _ in eye_rois]
                    for seen,digest_eye in zip(eye_seen[surf],proof["eyes"]):
                        require(digest_eye not in seen,"each eye has independently distinct eyelid shape")
                        seen.add(digest_eye)
                    if i!=0:
                        ref=eye_refs[surf]
                        require(proof["outside"]==ref["outside"] and proof["alpha"]==ref["alpha"] and
                                all(a!=b for a,b in zip(proof["eyes"],ref["eyes"])),
                                "blink changes both eyes only; body and alpha fixed")
                require(visual not in seen_visual,"duplicate decoded visual frame (recompression/transparent RGB is not independent motion)")
                seen_visual.add(visual)
                if surf=="foreground":
                    require(opaque<side*side and l<=bbox[0] and t<=bbox[1] and bbox[2]<=rr and bbox[3]<=b,"transparent full foreground containment")
                    union=[min(union[0],bbox[0]),min(union[1],bbox[1]),max(union[2],bbox[2]),max(union[3],bbox[3])]
                else:
                    require(opaque>side*side//2,"complete ordinary environment, not an absent background")
        if eye_rois is not None:
            require(all(len(seen)==len(frames) for sent in eye_seen.values() for seen in sent),"all eyelid forms individually unique")
        require(tuple(union)==box and 300<=elapsed<=15000 and clip_bytes<=24*1024*1024,"exact foreground union/duration/resource budget")
        verify_native(r,directory,expected,fixture)
    actual={p for p in root.rglob("*") if p.is_file() or p.is_symlink()}
    require(actual==expected,"unexpected files in episode catalog (never ship fixtures or unapproved draft images)")
    return len(d["episodes"])


def make_png(side, index, ordinary, seed):
    """Synthetic QA rectangle, never an actual animal motion/approved PNG."""
    rows=[]
    for y in range(side):
        row=bytearray([0])
        for x in range(side):
            l=20+index; t=24; r=side-24; b=side-20
            if l<=x<r and t<=y<b:
                color=((50+seed+index*7)%220,(80+index*11)%256,110+seed%70,255)
            elif ordinary:color=(228,218,202,255)
            else:color=(0,0,0,0)
            row.extend(color)
        rows.append(row)
    def chunk(tag,body):
        return struct.pack(">I",len(body))+tag+body+struct.pack(">I",zlib.crc32(tag+body))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",side,side,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(b"".join(rows),9))+chunk(b"IEND",b"")


def make_fixture(root):
    require(not root.exists(),"only make a new isolated fixture directory")
    valid=root/"valid"
    valid.mkdir(parents=True)
    records=[]
    for role,domain,episode,mode,side,seed in [
        ("rabbit","weather","rainShelter","loop",160,1),
        ("pig","salary","collectCoin","oneShotThenStill",160,23),
        ("penguin","sharedWorkState","workKeyboard","loop",192,53),
    ]:
        directory=valid/"v2"/role/domain/episode/"frames"
        directory.mkdir(parents=True)
        frames=[]
        for i,ms in enumerate([100,200,100,300,100,200]):
            frame=dict(poseID=f"pose{i:03}",durationMS=ms)
            for surf in SURFACES:
                raw=make_png(side,i,surf=="ordinary",seed)
                filename=directory/f"{i:03}-{surf}.png"
                filename.write_bytes(raw)
                frame[surf+"SHA"]=sha(raw)
            frames.append(frame)
        records.append(dict(role=role,artVersion="v2",context=domain,episode=episode,mode=mode,
                            approvalID="fixture-only",poseReviewID="fixture-pose",spaceReviewID="fixture-space",
                            canvas=side,left=20,top=24,right=side-24,bottom=side-20,
                            anchors=[dict(id="support",x=side//2,y=side-20)],frames=frames,stillIndex=0))
    def write(folder, rows):
        (folder/"catalog.json").write_text(json.dumps(dict(schema=1,episodes=rows)),encoding="utf-8")
    write(valid,records)
    require(validate(valid,fixture=True)==3,"synthetic validator positive")
    blink_p0={};blink_p1={}
    rgba_png(make_png(160,0,False,15),160,[[40,45,60,65],[90,45,110,65]],blink_p0)
    rgba_png(make_png(160,1,False,15),160,[[40,45,60,65],[90,45,110,65]],blink_p1)
    require(blink_p0["outside"]!=blink_p1["outside"] and blink_p0["alpha"]!=blink_p1["alpha"],
            "non-eye or alpha edits cannot satisfy protected pixel proof")
    # Synthetic native format acceptance, isolated exclusively under a
    # temp test folder. Reuse only the proven shaping-table structure;
    # every embedded bitmap is our QA rectangle, NOT legacy animal art.
    native_dir=root/"native-valid"
    shutil.copytree(valid,native_dir)
    import copy
    native_records=copy.deepcopy(records)
    row=native_records[0]
    for f,ms in zip(row["frames"],[300,300,300,300,400,400]):
        f["durationMS"]=ms
    helper=runpy.run_path(str(ROOT/"Scripts/check-native-pet-motion.py"))
    base=helper["tables"]((ROOT/"Resources/NativePetMotion/PetPosePig-Regular.ttf").read_bytes())
    slot=[i for i,f in enumerate(row["frames"]) for _ in range(f["durationMS"]//100)]
    target=native_dir/"v2/rabbit/weather/rainShelter"
    row["native"]={"format":"stopwatchDecisecondV1"}
    def font_names(ps):
        labels={1:ps,2:"Regular",3:ps,4:ps,6:ps}
        records=b""; strings=b""
        for name_id,label in labels.items():
            encoded=label.encode("utf-16-be")
            records+=struct.pack(">6H",3,1,0x409,name_id,len(encoded),len(strings))
            strings+=encoded
        return struct.pack(">HHH",0,len(labels),6+12*len(labels))+records+strings
    for surf in SURFACES:
        name="LivingPoseV2RabbitRainshelter"+surf.capitalize()+"-Regular"
        skeleton=dict(base);skeleton[b"name"]=font_names(name)
        raw=helper["rebuild"](skeleton,[(target/"frames"/f"{i:03}-{surf}.png").read_bytes() for i in range(6)],slot)
        (target/(surf+".ttf")).write_bytes(raw)
        row["native"][surf]=dict(postScriptName=name,sha256=sha(raw),
                                  deviceProof={"ordinary":"fixture-native"} if surf=="ordinary" else {"clear":"fixture-native"})
    write(native_dir,native_records)
    require(validate(native_dir,fixture=True)==3,"synthetic native format checks")
    bad_native=root/"bad-native"
    shutil.copytree(native_dir,bad_native)
    (bad_native/"v2/rabbit/weather/rainShelter/foreground.ttf").write_bytes(b"invalid")
    optional_single=root/"optional-single"
    shutil.copytree(valid,optional_single)
    optional_rows=copy.deepcopy(records)
    optional_rows[0]["mode"]="oneShotThenStill"
    write(optional_single,optional_rows)
    require(validate(optional_single,fixture=True)==3,"optional shelter one-shot allowed")
    tampered=root/"tampered"
    shutil.copytree(valid,tampered)
    (tampered/"v2/rabbit/weather/rainShelter/frames/000-ordinary.png").write_bytes(b"invalid")
    tampered_motion=root/"tampered-motion-only"
    shutil.copytree(valid,tampered_motion)
    (tampered_motion/"v2/rabbit/weather/rainShelter/frames/005-ordinary.png").write_bytes(b"invalid")
    conflict=root/"conflict"
    shutil.copytree(valid,conflict)
    write(conflict,records+[records[0]])
    wrong=root/"wrong-context"
    shutil.copytree(valid,wrong)
    import copy
    wrong_rows=copy.deepcopy(records)
    wrong_rows[0]["context"]="sharedWorkState"
    write(wrong,wrong_rows)
    rain_slots=root/"rain-slots"
    rain_directory=rain_slots/"v2/sheep/weather/rainListen/frames"
    rain_directory.mkdir(parents=True)
    source_map=[0,0,1,1,2,3,3,4,4,5,6,6,7,7,8,9,9,10,10,11]
    rain_record=dict(role="sheep",artVersion="v2",context="weather",episode="rainListen",mode="loop",
                     approvalID="fixture-rain",poseReviewID="fixture-pose",spaceReviewID="fixture-space",
                     canvas=160,left=20,top=24,right=136,bottom=140,
                     anchors=[dict(id="support",x=80,y=140)],frames=[],stillIndex=0,sourcePoseCount=12)
    for i,j in enumerate(source_map):
        frame=dict(poseID=f"pose{i:03}",sourcePoseID=f"pose{j:03}",durationMS=100)
        for surf in SURFACES:
            raw=make_png(160,i,surf=="ordinary",83)
            (rain_directory/f"{i:03}-{surf}.png").write_bytes(raw)
            frame[surf+"SHA"]=sha(raw)
        rain_record["frames"].append(frame)
    write(rain_slots,[rain_record])
    require(validate(rain_slots,fixture=True)==1,"20 environment slots and 12 source poses")
    rabbit_slots=root/"rabbit-rain-slots"
    shutil.copytree(rain_slots,rabbit_slots)
    rdir=rabbit_slots/"v2/rabbit/weather"
    rdir.mkdir(parents=True)
    shutil.move(str(rabbit_slots/"v2/sheep/weather/rainListen"),str(rdir/"rainListen"))
    (rabbit_slots/"v2/sheep/weather").rmdir()
    (rabbit_slots/"v2/sheep").rmdir()
    rr=copy.deepcopy(rain_record);rr.update(role="rabbit",sourcePoseCount=16)
    rabbit_map=[0,0,1,2,3,4,5,6,7,8,8,9,10,11,11,12,13,14,15,15]
    for f,j in zip(rr["frames"],rabbit_map):f["sourcePoseID"]=f"pose{j:03}"
    write(rabbit_slots,[rr]);require(validate(rabbit_slots,fixture=True)==1,"20 weather slots and 16 rabbit poses")
    rabbit_wrong_hold=root/"rabbit-rain-wrong-hold"
    shutil.copytree(rabbit_slots,rabbit_wrong_hold)
    wrong_hold=copy.deepcopy(rr);wrong_hold["frames"][1]["sourcePoseID"]="pose001"
    write(rabbit_wrong_hold,[wrong_hold])
    penguin_slots=root/"penguin-rain-slots"
    shutil.copytree(rain_slots,penguin_slots)
    pdir=penguin_slots/"v2/penguin/weather"
    pdir.mkdir(parents=True)
    shutil.move(str(penguin_slots/"v2/sheep/weather/rainListen"),str(pdir/"rainShelter"))
    (penguin_slots/"v2/sheep/weather").rmdir()
    (penguin_slots/"v2/sheep").rmdir()
    pr=copy.deepcopy(rain_record);pr.update(role="penguin",episode="rainShelter",sourcePoseCount=9)
    penguin_map=[0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,8]
    for f,j in zip(pr["frames"],penguin_map):f["sourcePoseID"]=f"pose{j:03}"
    write(penguin_slots,[pr]);require(validate(penguin_slots,fixture=True)==1,"20 rain slots and 9 penguin poses")
    salary_slots=root/"salary-source-slots"
    salary_rows=[]
    for role,mapped,durations,seed in [
        ("rabbit",[0,1,2,3,4,5,6,7,8,9,10,10],[240,100,100,100,110,110,130,110,110,100,240,550],97),
        ("penguin",[0,1,2,3,4,5,6,7,8,8,9,9],[200,110,90,100,110,100,130,110,110,90,250,600],151),
    ]:
        target=salary_slots/"v2"/role/"salary"/"collectCoin"/"frames"
        target.mkdir(parents=True)
        frames=[]
        for i,(source,ms) in enumerate(zip(mapped,durations)):
            frame=dict(poseID=f"pose{i:03}",durationMS=ms,sourcePoseID=f"pose{source:03}")
            for surface in SURFACES:
                raw=make_png(448,i,surface=="ordinary",seed)  # synthetic QA only
                (target/f"{i:03}-{surface}.png").write_bytes(raw)
                frame[surface+"SHA"]=sha(raw)
            frames.append(frame)
        salary_rows.append(dict(role=role,artVersion="v2",context="salary",episode="collectCoin",mode="oneShotThenStill",approvalID="fixture-salary",poseReviewID="fixture-pose",spaceReviewID="fixture-space",canvas=448,left=20,top=24,right=424,bottom=428,anchors=[dict(id="support",x=224,y=428)],frames=frames,stillIndex=11,sourcePoseCount=max(mapped)+1))
    write(salary_slots,salary_rows);require(validate(salary_slots,fixture=True)==2,"exact two nonnative salary source-pose fixtures")
    salary_bad=[]
    for name,mutate in [
        ("salary-source-wrong-hold",lambda r:[f.update(sourcePoseID=f"pose{max(0,i-1):03}") for i,f in enumerate(r["frames"])]),
        ("salary-source-wrong-still",lambda r:r.update(stillIndex=10)),
        ("salary-source-wrong-timing",lambda r:(r["frames"][0].update(durationMS=241),r["frames"][1].update(durationMS=99))),
        ("salary-source-loop",lambda r:r.update(mode="loop")),
        ("salary-source-omitted",lambda r:(r.pop("sourcePoseCount"),[f.pop("sourcePoseID") for f in r["frames"]])),
    ]:
        dest=root/name;shutil.copytree(salary_slots,dest);rows=copy.deepcopy(salary_rows);mutate(rows[0]);write(dest,rows);salary_bad.append(dest)
    bad_slots=[rabbit_wrong_hold]
    for name,change in [
        ("rain-source-missing",lambda r:r["frames"][2].pop("sourcePoseID")),
        ("rain-source-jump",lambda r:r["frames"][2].update(sourcePoseID="pose004")),
        ("rain-source-backward",lambda r:r["frames"][4].update(sourcePoseID="pose000")),
        ("rain-source-count",lambda r:r.update(sourcePoseCount=20)),
        ("rain-source-native",lambda r:r.update(native={})),
        ("rain-source-timing",lambda r:r["frames"][0].update(durationMS=90)),
        ("rain-source-role",lambda r:r.update(role="invalidRole")),
        ("rain-source-orphan",lambda r:r.pop("sourcePoseCount")),
    ]:
        candidate=root/name
        shutil.copytree(rain_slots,candidate)
        clone=copy.deepcopy(rain_record)
        change(clone)
        write(candidate,[clone])
        bad_slots.append(candidate)
    for invalid in [tampered,tampered_motion,conflict,wrong,bad_native]+bad_slots+salary_bad:
        try:validate(invalid,fixture=True)
        except ValueError:pass
        else:raise AssertionError("invalid fixture accepted")
    try:validate(valid)
    except ValueError:pass
    else:raise AssertionError("fixture admitted as production")
    print("LIVING EPISODES fixture checks PASS (synthetic, separate)")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--make-fixture",type=Path)
    args=parser.parse_args()
    print(f"LIVING EPISODES: {validate(PRODUCTION)} approved bundled episodes (not a device-motion test)")
    if args.make_fixture:
        make_fixture(args.make_fixture)


if __name__=="__main__":
    main()
