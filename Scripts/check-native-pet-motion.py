#!/usr/bin/env python3
# Verify only prepared presentation assets; source SWT, device footage and
# private component data are intentionally not required by this script.
import argparse, hashlib, io, json, math, struct, zlib
from pathlib import Path
R=Path(__file__).resolve().parents[1]
ASSETS=R/'Resources/NativePetMotion'
EXPECTED=json.loads((R/'docs/NATIVE-PET-MOTION-ASSETS.json').read_text())
def require(ok,what):
    if not ok: raise ValueError(what)
def unpack(fmt,b,at=0):return struct.unpack_from('>'+fmt,b,at)
def pack(fmt,*v):return struct.pack('>'+fmt,*v)
def digest(b):return hashlib.sha256(b).hexdigest()
def sum32(b):
    b+=b'\0'*(-len(b)%4)
    return sum(x[0] for x in struct.iter_unpack('>I',b))&0xffffffff
def png(raw):
    require(raw.startswith(b'\x89PNG\r\n\x1a\n'),'PNG signature')
    at=8;tags=[];data=b''
    while at<len(raw):
        size=unpack('I',raw,at)[0];tag=raw[at+4:at+8]
        part=raw[at+8:at+8+size]
        require(at+12+size<=len(raw) and zlib.crc32(tag+part)==unpack('I',raw,at+8+size)[0],'PNG CRC')
        require(tag not in (b'acTL',b'fcTL',b'fdAT',b'eXIf',b'tEXt',b'zTXt',b'iTXt'),'no metadata, private text or animation')
        if tag==b'IHDR':
            require(unpack('IIBBBBB',part)==(160,160,8,6,0,0,0),'160x160 RGBA expected')
        if tag==b'IDAT':data+=part
        tags.append(tag);at+=12+size
    require(tags[0]==b'IHDR' and tags[-1]==b'IEND','PNG chunk order')
    dec=zlib.decompressobj();rows=dec.decompress(data,160*(1+160*4)+1)
    require(len(rows)==160*(1+160*4) and dec.eof and not dec.unused_data and not dec.unconsumed_tail,'PNG scanline bounds')
    return digest(raw)
def alpha_bounds(raw):
    at=8;data=b''
    while at<len(raw):
        n=unpack('I',raw,at)[0]
        if raw[at+4:at+8]==b'IDAT':data+=raw[at+8:at+8+n]
        at+=12+n
    plain=zlib.decompress(data);prev=bytearray(640);xs=[];ys=[]
    for y in range(160):
        f=plain[y*641];row=bytearray(plain[y*641+1:(y+1)*641])
        for j in range(640):
            l=row[j-4] if j>=4 else 0
            u=prev[j];ul=prev[j-4] if j>=4 else 0
            if f==1:v=l
            elif f==2:v=u
            elif f==3:v=(l+u)//2
            elif f==4:
                t=l+u-ul;d1,d2,d3=abs(t-l),abs(t-u),abs(t-ul)
                v=l if d1<=d2 and d1<=d3 else u if d2<=d3 else ul
            else:require(f==0,'PNG filter');v=0
            row[j]=(row[j]+v)&255
        for x in range(160):
            if row[4*x+3]:xs.append(x);ys.append(y)
        prev=row
    require(xs and ys,'empty pose')
    return min(xs),min(ys),max(xs)+1,max(ys)+1
def tables(data):
    require(sum32(data)==0xB1B0AFBA,'sfnt checksum')
    t={}
    for i in range(unpack('H',data,4)[0]):
        tag,checksum,off,n=unpack('4sIII',data,12+i*16);value=data[off:off+n]
        require(off+n<=len(data) and tag not in t,'sfnt bounds')
        check=value[:8]+b'\0'*4+value[12:] if tag==b'head' else value
        require(sum32(check)==checksum,'sfnt table checksum')
        t[tag]=value
    return t
def seal(t):
    n=len(t);keys=sorted(t);power=2**int(math.log2(n));head=bytearray(t[b'head']);struct.pack_into('>I',head,8,0)
    t=dict(t);t[b'head']=bytes(head)
    off=12+16*n;directory=pack('IHHHH',0x10000,n,power*16,int(math.log2(power)),n*16-power*16);parts=[]
    for k in keys:
        val=t[k];padded=val+b'\0'*(-len(val)%4)
        directory+=pack('4sIII',k,sum32(val),off,len(val));parts.append(padded);off+=len(padded)
    b=bytearray(directory+b''.join(parts));index=keys.index(b'head')
    location=unpack('4sIII',b,12+16*index)[2];struct.pack_into('>I',b,location+8,(0xB1B0AFBA-sum32(bytes(b)))&0xffffffff)
    return bytes(b)
def glyphs(t,slotmap=None):
    require(unpack('H',t[b'maxp'],4)[0]==34 and b'GSUB' in t and b'sbix' in t,'34 atomic color glyphs and GSUB')
    sb=t[b'sbix'];require(unpack('HHII',sb)==(1,1,1,12),'sbix single strike')
    strike=sb[12:];require(unpack('HH',strike)==(160,72),'strike')
    offs=unpack('35I',strike,4);require(offs[0]==144 and tuple(sorted(offs))==offs and offs[-1]==len(strike),'glyph offsets')
    out=[]
    for g in range(34):
        chunk=strike[offs[g]:offs[g+1]]
        if g in (0,1,2,13):require(not chunk,'empty glyph expected');out.append(None);continue
        require(chunk[:8]==b'\0\0\0\0png ','bitmap type, fixed origin')
        png(chunk[8:]);out.append(chunk[8:])
    require(out[3:13]==out[14:24],'standalone fallback digits must be known poses')
    seq=out[14:34];by_phase={}
    for i,img in enumerate(seq):
        k=slotmap[i] if slotmap is not None else i*16//20
        require(k not in by_phase or by_phase[k]==img,'repeated temporal slots must be exact')
        by_phase[k]=img
    require(len(by_phase)==(len(set(slotmap)) if slotmap is not None else 16),'underlying source pose count')
    return by_phase
def rebuild(t,frames,slotmap=None):
    seq=[frames[slotmap[i] if slotmap is not None else i*16//20] for i in range(20)]
    imgs=[None,None,None]+seq[:10]+[None]+seq
    payload=b'';offs=[]
    for img in imgs:
        offs.append(144+len(payload))
        if img:payload+=b'\0\0\0\0png '+img
    offs.append(144+len(payload))
    copy=dict(t);copy[b'sbix']=pack('HHIIHH',1,1,1,12,160,72)+pack('35I',*offs)+payload
    return seal(copy)
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--extract-approved-frames',type=Path,help='Optional new directory; writes only derived animation PNGs, no source projects')
    args=parser.parse_args()
    if args.extract_approved_frames:
        args.extract_approved_frames.mkdir(parents=True,exist_ok=False)
    project=(R/'WidgetHostMVP.xcodeproj/project.pbxproj').read_text()
    library=json.loads((R/'docs/COMPANION-MOTION-LIBRARY.json').read_text())
    import re
    for item in library.values():
        if item.get('deploymentTarget') != 'widgetExtensionOnly':continue
        for filename in item['files']:
            m=re.search(r'([A-F0-9]{24}) = \{ isa = PBXFileReference; [^\n]*?path = "Resources/NativePetMotion/'+re.escape(filename)+r'";',project)
            require(m is not None,'new resource registered')
            refs=re.findall(r'([A-F0-9]{24}) = \{ isa = PBXBuildFile; fileRef = '+m[1]+';',project)
            expected=['WidgetHostMVPWidget']
            if filename.endswith('.png') and item.get('staticPreviewTarget')=='hostAndWidget':
                expected.append('WidgetHostMVP')
            require(len(refs)==len(expected),'additional clip membership count')
            targets=[]
            for phase,members in re.findall(r'([A-F0-9]{24}) = \{ isa = PBXResourcesBuildPhase; [^\n]*?files = \(([^)]*)',project):
                if any(ref in members for ref in refs):
                    targets.extend(name for phases,name in re.findall(r'isa = PBXNativeTarget;.*?buildPhases = \(([^)]*)\);.*?name = ([^;]+);',project) if phase in phases)
            require(sorted(targets)==sorted(expected),'fonts remain extension-only; explicit static previews in both bundles')
    print('PASS extension-only fonts and explicit static previews')
    actual={x.name for x in ASSETS.iterdir() if x.is_file()}
    require(actual==set(EXPECTED),'asset inventory')
    for name,stat in EXPECTED.items():
        raw=(ASSETS/name).read_bytes()
        require(len(raw)==stat['bytes'] and digest(raw)==stat['sha256'],'approved resource digest '+name)
        if name.endswith('.png'):png(raw)
        else:
            t=tables(raw)
            if name.startswith('PetPose'):
                new_name=name[len("PetPose"):].split("-")[0];approved=json.loads((R/"docs/COMPANION-MOTION-LIBRARY.json").read_text()).get(new_name);slotmap=approved["slotToPose0Based"] if approved else None
                if approved:require(len(slotmap)==20 and (slotmap==sorted(slotmap) if approved.get("cyclesPer2Seconds",1)==1 else slotmap[:10]==slotmap[10:] and slotmap[:10]==sorted(slotmap[:10])) and set(slotmap)==set(range(approved["uniquePoseCount"])) and len(set(approved["sourceSHA256"]))==approved["uniquePoseCount"],"real source pose map")
                frames=glyphs(t,slotmap)
                if approved:require([digest(frames[i]) for i in range(len(frames))]==approved["glyphPoseSHA256"],"verified source cel hashes")
                require(rebuild(t,frames,slotmap)==raw,'lossless deterministic recomposition '+name)
                species=name[len('PetPose'):].split('-')[0]
                require((ASSETS/('PetStill'+species+'.png')).read_bytes()==frames[0],'fallback uses exact first pose '+species)
                # The geometry source and verified image payload must agree:
                # no foreground, even alpha=1 antialiasing, can be cropped.
                import re
                part=(R/'Shared/PetStateMotion.swift').read_text().split('var fullBounds:NativePoseBounds',1)[1].split('var bodyBounds:NativePoseBounds',1)[0]
                key=("penguinStep" if species=="Penguin" else species[:1].lower()+species[1:])
                pattern=r'case \.'+key+r':return \.init\(left:(\d+),top:(\d+),right:(\d+),bottom:(\d+)\)'
                want=tuple(map(int,re.search(pattern,part).groups()))
                boxes=[alpha_bounds(p) for p in frames.values()]
                actual=tuple(min(b[i] for b in boxes) if i<2 else max(b[i] for b in boxes) for i in range(4))
                require(actual==want,'runtime geometry alpha envelope '+species+' '+str(actual)+' != '+str(want))
                print('PASS all nonzero alpha within exact runtime bbox',species,actual)
                if args.extract_approved_frames:
                    for i,image in frames.items():
                        (args.extract_approved_frames/f'{species.lower()}-{i:02}.png').write_bytes(image)
                print(name,len(set(frames.values())),'unique source poses, 20 time slots, 100ms slots; sfnt/PNG/repack PASS')
            else:require(b'glyf' in t and b'sbix' not in t,'native monochrome rain mask')
    print('PASS:',len(EXPECTED),'bounded checksum-verified original-derived resources')
if __name__=='__main__':main()
