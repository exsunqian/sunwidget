#!/usr/bin/env python3
"""Copy only approved Widget resources, retaining exact source manifest bytes."""
import argparse, json, os, runpy, shutil, stat, tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'App/Resources/LivingPets'; DST=ROOT/'Widget/Resources/LivingPets'
MAX_CATALOG=4*1024*1024
STATIC={Path('V2/Pig.png'):'47fe31dfd0d4f49cdda69df4af0abfe963e4b021fd4b036e7881511ae0db9d73',
        Path('V2/Sheep.png'):'62c88d579b672c03838db6d4475d250ea496f50b75182e0001fde467d6501646'}
H=runpy.run_path(str(ROOT/'Scripts/check-living-pet-episodes.py'))
ROLES,DOMAINS,SURFACES=H['ROLES'],H['DOMAINS'],H['SURFACES']
require,sha,identity,digest=H['require'],H['sha'],H['identity'],H['digest']
def check_directory(path):
    require(not path.is_symlink() and path.is_dir(),f'unsafe directory {path}')
def tree(root):
    check_directory(root); files=set()
    for parent,dirs,names in os.walk(root,followlinks=False):
        p=Path(parent)
        for name in dirs: check_directory(p/name)
        for name in names:
            f=p/name
            require(stat.S_ISREG(f.lstat().st_mode),f'non-regular file {f}')
            files.add(f.relative_to(root))
    return files
def data(path,limit):
    require(not path.is_symlink() and path.is_file() and path.stat().st_size<=limit,f'unsafe/oversized {path}')
    with path.open('rb') as f:b=f.read(limit+1)
    require(len(b)<=limit,f'oversized {path}'); return b
def unique_dict(pairs):
    d=dict(pairs);require(len(d)==len(pairs),'duplicate JSON key');return d
def episode_specs(root,fixture=False):
    raw=data(root/'catalog.json',MAX_CATALOG)
    doc=json.loads(raw,object_pairs_hook=unique_dict)
    require(set(doc)=={'schema','episodes'} and doc['schema']==1 and isinstance(doc['episodes'],list) and len(doc['episodes'])<=140,'catalog bounds')
    specs={Path('catalog.json'):(sha(raw),MAX_CATALOG)}; seen=set()
    for r in doc['episodes']:
        role,version,domain,episode=(r[k] for k in ('role','artVersion','context','episode'))
        require(role in ROLES and version=='v2' and domain in DOMAINS and episode in DOMAINS[domain],'invalid scene')
        key=(version,role,domain,episode);require(key not in seen,'duplicate scene');seen.add(key)
        review=[r[k] for k in ('approvalID','poseReviewID','spaceReviewID')]
        require(all(identity(x) for x in review) and (fixture or not any(x.lower().startswith('fixture-') for x in review)),'invalid approval')
        frames=r['frames']; still=r['stillIndex']; native=r.get('native')
        require(isinstance(frames,list) and 6<=len(frames)<=60 and type(still) is int and 0<=still<len(frames),'invalid still')
        for i,f in enumerate(frames):
            require(f['poseID']==f'pose{i:03d}' and all(digest(f[s+'SHA']) for s in SURFACES),'invalid frame metadata')
        indices=range(len(frames)) if native is not None else (still,)
        base=Path(*key)
        for i in indices:
            for s in SURFACES:
                specs[base/'frames'/f'{i:03d}-{s}.png']=(frames[i][s+'SHA'],512*1024)
        if native is not None:
            require(native['format']=='stopwatchDecisecondV1' and r['mode']=='loop' and r['canvas']==160,'invalid native')
            proofs=[]
            for s in SURFACES:
                f=native[s];require(digest(f['sha256']),'invalid native digest')
                permitted={'ordinary'} if s=='ordinary' else {'clear','refractive'}
                proof=f['deviceProof'];require(isinstance(proof,dict) and set(proof)<=permitted and all(identity(x) for x in proof.values()),'invalid native proof')
                proofs.extend(proof.values());specs[base/f'{s}.ttf']=(f['sha256'],4*1024*1024)
            require(proofs and (fixture or not any(x.lower().startswith('fixture-') for x in proofs)),'missing/native fixture proof')
    return specs
def check_exact(root,specs):
    actual=tree(root); expect=set(specs)
    require(actual==expect,f'projection differs; missing={sorted(map(str,expect-actual))[:8]}; extra={sorted(map(str,actual-expect))[:8]}')
    actual_dirs={p.relative_to(root) for p in root.rglob('*') if p.is_dir()}
    expected_dirs={q for p in expect for q in p.parents if q!=Path('.')}
    require(actual_dirs==expected_dirs,'projection has unexpected empty directory')
    total=0
    for p,(h,lim) in specs.items():
        b=data(root/p,lim);require(sha(b)==h,f'hash mismatch {p}');total+=len(b)
    return len(actual),total
def living_specs(root,validate_source=False):
    actual=tree(root)
    require({p for p in actual if p.parts[0]!='Episodes'}==set(STATIC),'unexpected static asset')
    if validate_source:H['validate'](root/'Episodes')
    e=episode_specs(root/'Episodes')
    out={Path('Episodes')/p:v for p,v in e.items()}
    out.update({p:(h,1024*1024) for p,h in STATIC.items()})
    for p,(h,lim) in out.items():require(sha(data(root/p,lim))==h,f'source mismatch {p}')
    return out
def copy_exact(src,dst,specs):
    require(not dst.exists() and not dst.is_symlink(),f'refuse existing {dst}');dst.mkdir()
    for p in sorted(specs):
        (dst/p).parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(src/p,dst/p)
    return check_exact(dst,specs)
def publish(src,dst,specs):
    check_directory(dst.parent.parent)
    if not dst.parent.exists():dst.parent.mkdir()
    check_directory(dst.parent)
    require(not dst.is_symlink(),'unsafe projection root')
    if dst.exists():
        old=living_specs(dst);check_exact(dst,old)
    with tempfile.TemporaryDirectory(prefix='.livingpets-stage-',dir=dst.parent) as temp:
        temp=Path(temp);stage=temp/'new';backup=temp/'old'
        count,total=copy_exact(src,stage,specs)
        if dst.exists():dst.rename(backup)
        try:stage.rename(dst)
        except BaseException:
            if backup.exists():backup.rename(dst)
            raise
    assert check_exact(dst,specs)==(count,total)
    return count,total
def must_fail(f):
    try:f()
    except (ValueError,OSError,KeyError,TypeError):return
    raise AssertionError('tampered projection accepted')
def self_test():
    with tempfile.TemporaryDirectory(prefix='living-widget-projection-qa-') as folder:
        temp=Path(folder);fixtures=temp/'fixture';H['make_fixture'](fixtures)
        for name,expected in [('valid',7),('native-valid',19)]:
            src=fixtures/name;tree(src);H['validate'](src,fixture=True);specs=episode_specs(src,fixture=True)
            dst=temp/(name+'-projected');count,_=copy_exact(src,dst,specs);assert count==expected,(name,count)
            metadata=dst/'catalog.json';assert metadata.read_bytes()==(src/'catalog.json').read_bytes()
            still=next(p for p in specs if p.suffix=='.png');original=(dst/still).read_bytes();(dst/still).write_bytes(original+b'bad');must_fail(lambda:check_exact(dst,specs));(dst/still).write_bytes(original)
            extra=dst/'unapproved.txt';extra.write_text('fixture');must_fail(lambda:check_exact(dst,specs));extra.unlink()
            empty=dst/'unapproved';empty.mkdir();must_fail(lambda:check_exact(dst,specs));empty.rmdir()
            (dst/still).unlink();(dst/still).symlink_to(src/still);must_fail(lambda:check_exact(dst,specs));(dst/still).unlink();(dst/still).write_bytes(original)
            if name=='native-valid':
                font=next(p for p in specs if p.suffix=='.ttf');raw=(dst/font).read_bytes();(dst/font).unlink();must_fail(lambda:check_exact(dst,specs));(dst/font).write_bytes(raw)
            check_exact(dst,specs)
        big=temp/'large-catalog';shutil.copytree(fixtures/'valid',big);m=big/'catalog.json';raw=m.read_bytes()
        m.write_bytes(raw+b' '*(512*1024+1-len(raw)));assert H['validate'](big,fixture=True)==3
        m.write_bytes(raw+b' '*(MAX_CATALOG+1-len(raw)));must_fail(lambda:episode_specs(big,fixture=True))
        m.write_bytes(b'{"schema":1,"schema":1,"episodes":[]}');must_fail(lambda:episode_specs(big,fixture=True))
    print('PROJECTION fixture tests PASS')
def main():
    p=argparse.ArgumentParser(description='Project reviewed App resources into bounded Widget bundle')
    g=p.add_mutually_exclusive_group(required=True);g.add_argument('--write',action='store_true');g.add_argument('--check',action='store_true');g.add_argument('--self-test',action='store_true')
    args=p.parse_args()
    if args.self_test:self_test();return
    for path in [ROOT/'App', ROOT/'App/Resources', SRC]:check_directory(path)
    specs=living_specs(SRC,validate_source=True)
    if args.write:result=publish(SRC,DST,specs)
    else:
        check_directory(DST.parent.parent);check_directory(DST.parent)
        result=check_exact(DST,specs)
    files=tree(SRC);before=sum((SRC/p).stat().st_size for p in files)
    print(f'Widget projection: {result[0]} files, {result[1]} bytes; full={len(files)} files/{before} bytes; saved={before-result[1]} bytes')
if __name__=='__main__':main()
