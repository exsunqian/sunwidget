#!/usr/bin/env python3
"""Offline QA for the bundled PNG catalog, build membership and privacy. Standard library only."""
from hashlib import sha256
from pathlib import Path
import json, re, struct, sys, zlib

ROOT = Path(__file__).resolve().parents[1]
NAMES = "Rat Ox Tiger Rabbit Dragon Snake Horse Goat Monkey Rooster Dog Pig Penguin Otter".split()
STYLES = ["Plush", "Pixel", "Anime"]
def must(test, why):
    if not test:
        raise ValueError(why)

def inspect_png(path):
    data = path.read_bytes()
    must(len(data) <= 262144 and data.startswith(b"\x89PNG\r\n\x1a\n"), str(path))
    at = 8
    tags, compressed = [], bytearray()
    w = h = channels = None
    while at < len(data):
        n = int.from_bytes(data[at:at+4], "big")
        tag = data[at+4:at+8]
        payload = data[at+8:at+8+n]
        crc = int.from_bytes(data[at+8+n:at+12+n], "big")
        must(at + 12+n <= len(data) and zlib.crc32(tag + payload) == crc, "invalid PNG chunk " + path.name)
        must(tag not in (b"acTL", b"fcTL", b"fdAT", b"eXIf", b"tEXt", b"zTXt", b"iTXt"), "private metadata or animation in " + path.name)
        if tag == b"IHDR":
            w,h,depth,color,compression,filtering,interlace = struct.unpack(">IIBBBBB", payload)
            must((w,h,depth,compression,filtering,interlace) == (384,384,8,0,0,0), "unsupported image geometry")
            channels = {4: 2, 6: 4}.get(color)
            must(channels, "8-bit PNG with real alpha required")
        elif tag == b"IDAT":
            compressed.extend(payload)
        tags.append(tag); at+=12+n
    must(tags[0]==b"IHDR" and tags[-1]==b"IEND" and tags.count(b"IHDR")==1 and tags.count(b"IEND")==1, "invalid chunk order")
    expected = h*(1+w*channels)
    z = zlib.decompressobj(); scan = z.decompress(compressed,expected+1)
    must(len(scan)==expected and z.eof and not z.unused_data and not z.unconsumed_tail,"invalid image scanlines")
    return len(data), sha256(data).hexdigest()

def main():
    asset_dir = ROOT / "App/Resources/AnimalAssets"
    expected = {f"{style}/{name}.png" for style in STYLES for name in NAMES}
    actual = {str(p.relative_to(asset_dir)) for p in asset_dir.rglob("*") if p.is_file()}
    must(expected==actual, "missing or unexpected resources: "+str(sorted(expected ^ actual)))
    rows = {path:inspect_png(asset_dir / path) for path in sorted(actual)}
    must(len({v[1] for v in rows.values()})==len(expected), "duplicate art across animals or styles")
    pbx = (ROOT/"WidgetHostMVP.xcodeproj/project.pbxproj").read_text()
    file_ref = re.search(r'([A-F0-9]{24}) = \{ isa = PBXFileReference; lastKnownFileType = folder; path = "App/Resources/AnimalAssets";',pbx).group(1)
    build_file = re.search(r'([A-F0-9]{24}) = \{ isa = PBXBuildFile; fileRef = '+file_ref+';',pbx).group(1)
    phases = [i for i, members in re.findall(r'([A-F0-9]{24}) = \{ isa = PBXResourcesBuildPhase; [^\n]*?files = \(([^)]*)',pbx) if build_file in members]
    must(len(phases)==1,"duplicate/missing build copy")
    targets = [name for phases2,name in re.findall(r'isa = PBXNativeTarget;.*?buildPhases = \(([^)]*)\);.*?name = ([^;]+);',pbx) if phases[0] in phases2]
    must(targets==["WidgetHostMVP"],"animal directory must be in the main app only")
    # Only six additional original images are copied for explicit companion
    # overrides. Keep the full 42-image catalog in the App only. Distinct
    # destinations prevent PNG basename collisions across finishes.
    for style in ("Pixel", "Anime"):
        phase = re.search(r'([A-F0-9]{24}) = \{ isa = PBXCopyFilesBuildPhase; [^\n]*?dstPath = "AnimalAssets/'+style+r'"; dstSubfolderSpec = 7; files = \(([^)]*)',pbx)
        must(phase is not None,"missing style-selective extension copy: "+style)
        phase_id, members = phase.groups()
        expected_refs=[]
        for name in ("Pig","Penguin","Otter"):
            ref=re.search(r'([A-F0-9]{24}) = \{ isa = PBXFileReference; lastKnownFileType = image.png; path = "App/Resources/AnimalAssets/'+style+'/'+name+r'\.png";',pbx)
            must(ref is not None,"missing approved source ref")
            build=re.search(r'([A-F0-9]{24}) = \{ isa = PBXBuildFile; fileRef = '+ref.group(1)+r';',pbx)
            must(build is not None,"missing approved copy reference")
            expected_refs.append(build.group(1))
        must(set(m.strip() for m in members.split(","))==set(expected_refs),"unexpected extension catalog membership")
        selected_targets=[name for phases2,name in re.findall(r'isa = PBXNativeTarget;.*?buildPhases = \(([^)]*)\);.*?name = ([^;]+);',pbx) if phase_id in phases2]
        must(selected_targets==["WidgetHostMVPWidget"],"copy only to widget target")
    for old in ("Piggy","Penguin","Otter"):
        must((ROOT/"App/Resources"/(old+".wpack")).is_file(),"original scene not retained")
    if "--json" in sys.argv:
        print(json.dumps({k:{"bytes":v[0],"sha256":v[1]} for k,v in rows.items()},indent=2))
    else:
        for style in STYLES:
            subset=[v[0] for path,v in rows.items() if path.startswith(style+"/")]
            print(f"PASS {style}: {len(subset)} PNGs; {sum(subset):,} bytes; largest {max(subset):,}")
        print("PASS: 42 unique, bounded, static RGBA/GA files; full app catalog; six exact alternate-style extension images; legacy scenes preserved.")
        print("No iOS rendering or artistic judgement is implied.")
if __name__=="__main__": main()
