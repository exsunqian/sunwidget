"""Local, synthetic test fixtures only. No distributed character artwork."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
from PIL import Image, ImageDraw

repo=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location("pack",repo/"Scripts/install-ai-companion-pack.py")
pack=importlib.util.module_from_spec(spec)
spec.loader.exec_module(pack)
passed=0

def check(ok,name):
    global passed
    assert ok,name
    passed+=1

def reject(action,name):
    global passed
    try:
        action()
    except (ValueError,FileNotFoundError):
        passed+=1
    else:
        raise AssertionError(name)

with tempfile.TemporaryDirectory(prefix="sunwidget-ai-pack-test-") as work:
    root=Path(work)
    src=root/"fixture";src.mkdir()
    dest=root/"output"
    names=[]
    for i in range(4):
        name=f"test-{i}.png";names.append(name)
        image=Image.new("RGBA",(64,64),(0,0,0,0))
        ImageDraw.Draw(image).rectangle((3+i*5,5,15+i*5,37),fill=(i*45,100,190,255))
        image.save(src/name)
    # This is unmistakably a unit-test fixture, not artwork or a real license assertion.
    meta=dict(character="gptDragon",scene="work",sourceURL="https://example.invalid/unit-test",
              author="Synthetic test fixture",license="Test fixture only, not distributed",
              fps=2,poster=names[0],frames=names,widgetTwoSecondLoopApproved=True)
    def write(m):
        (src/"source.json").write_text(json.dumps(m),encoding="utf-8")
    write(meta)
    reject(lambda:pack.install(src,dest),"unapproved install must be refused")
    bad=copy.deepcopy(meta);bad["license"]="unknown";write(bad)
    reject(lambda:pack.install(src,dest,True),"unknown rights must be refused")
    bad=copy.deepcopy(meta);bad["frames"][0]="../outside.png";write(bad)
    reject(lambda:pack.install(src,dest,True),"traversal must be refused")
    bad=copy.deepcopy(meta);bad["frames"][1]=bad["frames"][0];write(bad)
    reject(lambda:pack.install(src,dest,True),"duplicate filenames must be refused")
    Image.new("RGBA",(32,64)).save(src/"wrong.png")
    bad=copy.deepcopy(meta);bad["frames"][1]="wrong.png";write(bad)
    reject(lambda:pack.install(src,dest,True),"different canvas must be refused")
    write(meta)
    installed=pack.install(src,dest,True)
    m=pack.verified_pack(installed)
    check(installed==dest/"PrivatePacks/gptDragon/work","exact scene path")
    check(m["authorization"]=="owner-local-approved","explicit local approval")
    check(m["character"]=="gptDragon" and m["scene"]=="work","exact role/scene")
    check((installed/"poster.png").read_bytes()==(src/names[0]).read_bytes(),"poster preserved")
    for i,name in enumerate(names):
        data=(src/name).read_bytes()
        check((installed/f"frame-{i:04d}.png").read_bytes()==data and m["frames"][i]["sha256"]==hashlib.sha256(data).hexdigest(),"source frame preserved")
    check("widgetFont" not in m,"no unrequested font adaptation")
    check(not (dest/"PrivatePacks/gptDragon/gaming").exists(),"no cross-scene substitution")
    reject(lambda:pack.install(src,dest,True),"overwrite refused")
    (installed/"frame-0000.png").write_bytes((src/names[1]).read_bytes())
    reject(lambda:pack.verified_pack(installed),"corrupted integrity detected")
    bad=copy.deepcopy(meta);bad["scene"]="gaming";bad["widgetTwoSecondLoopApproved"]=False;write(bad)
    reject(lambda:pack.install(src,dest,True,True),"two-second widget approval separately required")
    bad["widgetTwoSecondLoopApproved"]=True;bad["fps"]=3;write(bad)
    reject(lambda:pack.install(src,dest,True,True),"incorrect native loop duration denied")
    # Native adaptation uses a second test-only destination; no public resource is changed.
    write(meta)
    native=pack.install(src,root/"native",True,True)
    loaded=pack.verified_pack(native)
    font=(native/"widget.ttf").read_bytes()
    check(loaded["widgetFont"]["postScriptName"]=="AICompaniongptDragonwork-Regular","unique font identity")
    check(pack.checksum(font)==0xB1B0AFBA,"sfnt checksum")
    tables=pack.font_tables(font);sbix=tables[b"sbix"]
    version,flags,strikes,strike_offset=struct.unpack_from(">HHII",sbix,0)
    check((version,strikes)==(1,1),"valid sbix strike")
    offsets=struct.unpack_from(">35I",sbix,strike_offset+4)
    expected={pack.square_png((src/name).read_bytes(),320) for name in names}
    bitmaps=[]
    for a,b in zip(offsets,offsets[1:]):
        if b>a:
            record=bytes(sbix[strike_offset+a:strike_offset+b])
            check(record[4:8]==b"png " and record[8:] in expected,"every nonempty glyph uses test source bitmap")
            bitmaps.append(record[8:])
    check(len(bitmaps)==30 and set(bitmaps)==expected,"all 30 bitmaps replaced with exact scene source")
print(f"AI COMPANION PACK: {passed} PASS (synthetic test fixtures, no real art or iOS runtime)")
