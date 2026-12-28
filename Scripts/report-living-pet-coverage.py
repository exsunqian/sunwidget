#!/usr/bin/env python3
"""Read-only checked-commit report of approved LivingPets art; not device acceptance."""
from pathlib import Path
import argparse,ast,hashlib,json,re,subprocess

A='App/Resources/LivingPets/Episodes'
W='Widget/Resources/LivingPets/Episodes'
V='Scripts/check-living-pet-episodes.py'
MATERIALS=('ordinary','clear','refractive')
SURFACES=('ordinary','foreground')
LIMIT=4*1024*1024

def require(v,msg):
    if not v:raise ValueError(msg)
def strict_object(pairs):
    result=dict(pairs);require(len(result)==len(pairs),'duplicate JSON key');return result

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--repo',type=Path,default=Path.cwd());p.add_argument('--ref',default='HEAD')
    p.add_argument('--expect-tree');p.add_argument('--expect-catalog-blob');p.add_argument('--remote-label')
    p.add_argument('--format',choices=('markdown','json'),default='markdown');args=p.parse_args()
    def git(*cmd):return subprocess.check_output(['git','-C',str(args.repo),*cmd])
    require(re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._/-]*',args.ref),'unsafe git ref')
    commit=git('rev-parse','--verify',args.ref+'^{commit}').decode().strip()
    tree=git('rev-parse',commit+'^{tree}').decode().strip()
    require(not args.expect_tree or tree==args.expect_tree,'snapshot tree differs')
    raw=git('ls-tree','-r','-l','-z',commit,'--',A,W,V);entries={}
    for line in raw.split(b'\0'):
        if not line:continue
        meta,path=line.split(b'\t',1);mode,kind,oid,size=meta.split()
        require(kind==b'blob' and mode in (b'100644',b'100755'),'non-regular resource in snapshot')
        entries[path.decode()]=(oid.decode(),int(size))
    cache={}
    def read(path,limit):
        require(path in entries,f'missing {path}')
        oid,n=entries[path];require(n<=limit,f'oversize {path}')
        data=git('cat-file','blob',oid);require(len(data)==n,f'wrong blob size {path}');return data
    def verify(path,digest,limit):
        if path not in entries or not re.fullmatch(r'[a-f0-9]{64}',digest or ''):return False
        oid,n=entries[path]
        if n>limit:return False
        if oid not in cache:cache[oid]=hashlib.sha256(read(path,limit)).hexdigest()
        return cache[oid]==digest
    app_raw=read(A+'/catalog.json',LIMIT);widget_raw=read(W+'/catalog.json',LIMIT)
    catalog_blob=entries[A+'/catalog.json'][0];require(not args.expect_catalog_blob or catalog_blob==args.expect_catalog_blob,'wrong catalog blob')
    catalogs_equal=app_raw==widget_raw
    doc=json.loads(app_raw,object_pairs_hook=strict_object);require(doc.get('schema')==1 and isinstance(doc.get('episodes'),list),'bad catalog')
    # Parse project literal declarations without running validators or builds.
    values={}
    for node in ast.parse(read(V,1024*1024).decode()).body:
        if isinstance(node,ast.Assign):
            for target in node.targets:
                if isinstance(target,ast.Name) and target.id in {'ROLES','DOMAINS'}:values[target.id]=ast.literal_eval(node.value)
    roles=sorted(values['ROLES']);domains=values['DOMAINS'];expected={(r,c,e) for r in roles for c,es in domains.items() for e in es}
    require(len(expected)==sum(len(v) for v in domains.values())*len(roles),'duplicate domain slots')
    records={}
    for record in doc['episodes']:
        k=(record['role'],record['context'],record['episode']);require(k in expected and record.get('artVersion')=='v2' and k not in records,'unknown/duplicate scene')
        records[k]=record
    rows=[]
    for role,context,episode in sorted(expected):
        key=(role,context,episode);r=records.get(key)
        blank=dict(role=role,context=context,episode=episode,appCandidate=False,widgetStill=False,nativeMaterials=[],bodyPoses=0,eyeShapes=0,visibleEyes=0,displaySlots=0,durationMS=0,mode=None,status='missing',approvalIDs=[])
        if r is None:rows.append(blank);continue
        f=r['frames'];still=r['stillIndex'];native=r.get('native');blink=r.get('eyeBlink');n=len(f)
        require(6<=n<=60 and type(still) is int and 0<=still<n,'invalid frame bounds')
        base='v2/'+role+'/'+context+'/'+episode+'/'
        spec={f'{i:03d}-{s}.png':(rec[s+'SHA'],512*1024) for i,rec in enumerate(f) for s in SURFACES}
        def files(prefix,all_frames):
            result={prefix+'/'+base+'frames/'+name:meta for name,meta in spec.items() if all_frames or name.startswith(f'{still:03d}-')}
            if native:result.update({prefix+'/'+base+s+'.ttf':(native[s]['sha256'],4*1024*1024) for s in SURFACES})
            return result
        def ok(prefix,planned):
            actual={x for x in entries if x.startswith(prefix+'/'+base)}
            return actual==set(planned) and all(verify(path,digest,limit) for path,(digest,limit) in planned.items())
        approved=[r['approvalID'],r['poseReviewID'],r['spaceReviewID']]
        ids_ok=all(re.fullmatch(r'[A-Za-z0-9_-]{1,96}',x) and not x.lower().startswith('fixture-') for x in approved)
        app_ok=ids_ok and ok(A,files(A,True));widget_ok=app_ok and catalogs_equal and ok(W,files(W,native is not None))
        proven=[]
        # Recorded proof is not proof that this report ran on a device.
        if widget_ok and native and r['mode']=='loop' and r.get('sourcePoseCount') is None and blink is None:
            for m in MATERIALS:
                surface='ordinary' if m=='ordinary' else 'foreground';proof=native[surface].get('deviceProof',{}).get(m,'')
                if re.fullmatch(r'[A-Za-z0-9_-]{1,96}',proof) and not proof.lower().startswith('fixture-'):proven.append(m)
        blank.update(appCandidate=app_ok,widgetStill=widget_ok,nativeMaterials=proven,bodyPoses=(blink['bodyPoseCount'] if blink else r.get('sourcePoseCount',n)),eyeShapes=(blink['eyeShapeCount'] if blink else 0),visibleEyes=(len(blink['eyeROIs']) if blink else 0),displaySlots=n,durationMS=sum(x['durationMS'] for x in f),mode=r['mode'],status='candidate' if app_ok else 'invalid',approvalIDs=approved)
        rows.append(blank)
    valid=[x for x in rows if x['appCandidate']];missing=[x for x in rows if x['status']=='missing']
    summary=dict(total=len(rows),appCandidates=len(valid),widgetStills=sum(x['widgetStill'] for x in rows),nativeEpisodes=sum(bool(x['nativeMaterials']) for x in rows),missing=len(missing),invalid=sum(x['status']=='invalid' for x in rows),bodyPoses=sum(x['bodyPoses'] for x in valid),displaySlots=sum(x['displaySlots'] for x in valid),eyeShapeStates=sum(x['eyeShapes'] for x in valid),fixedBodyEyeEpisodes=sum(bool(x['eyeShapes']) for x in valid),oneShots=sum(x['mode']=='oneShotThenStill' for x in valid),loops=sum(x['mode']=='loop' for x in valid))
    def group(name,items):
        return dict(group=name,total=len(items),app=sum(x['appCandidate'] for x in items),widgetStill=sum(x['widgetStill'] for x in items),native=sum(bool(x['nativeMaterials']) for x in items),missing=sum(x['status']=='missing' for x in items),bodyPoses=sum(x['bodyPoses'] for x in items if x['appCandidate']),displaySlots=sum(x['displaySlots'] for x in items if x['appCandidate']))
    by_role=[group(r,[x for x in rows if x['role']==r]) for r in roles];by_domain=[group(c,[x for x in rows if x['context']==c]) for c in domains]
    good={(x['role'],x['context'],x['episode']) for x in valid};priority=[]
    def priority_group(stage,why,context,options,preferred):
        for role in roles:
            if not any((role,context,e) in good for e in options):
                target=preferred[role] if isinstance(preferred,dict) else preferred
                if (role,context,target) in expected:priority.append(dict(stage=stage,role=role,context=context,episode=target,reason=why))
    # Fill one high-value story per real state before adding a second same-state story.
    priority_group('P0a','正计薪独立道具','salary',['collectCoin'],'collectCoin')
    priority_group('P0a','正常工作','sharedWorkState',['workKeyboard','workDocuments','workDrink','workStretch'],{'pig':'workKeyboard','penguin':'workKeyboard','rabbit':'workDocuments','sheep':'workDocuments'})
    priority_group('P0a','最后班次临近结束','countdown',['anticipateClock','anticipateRestless'],{'pig':'anticipateClock','penguin':'anticipateClock','rabbit':'anticipateRestless','sheep':'anticipateRestless'})
    priority_group('P0a','清醒回家有生活场景','sharedWorkState',['homeGame','homeRead','homeTV','homeExercise','homeMeal'],{'pig':'homeTV','penguin':'homeGame','rabbit':'homeGame','sheep':'homeRead'})
    priority_group('P0a','深夜熟睡','sharedWorkState',['sleepDeep'],'sleepDeep')
    priority_group('P0a','连续下雨','weather',['rainShelter','rainListen'],'rainShelter')
    for e1,e2,reason in [('sunBask','sunExplore','晴天'),('cloudLook','cloudRest','多云'),('snowInspect','snowFootprints','雪天'),('windBrace','windSeekLee','大风'),('nightMoon','nightRest','晴夜')]:
        priority_group('P0b','天气基础覆盖: '+reason,'weather',[e1,e2],e1)
    result=dict(localCommit=commit,contentTree=tree,remoteLabel=args.remote_label,appCatalogBlob=catalog_blob,widgetCatalogBlob=entries[W+'/catalog.json'][0],catalogsEqual=catalogs_equal,validatorBlob=entries[V][0],summary=summary,byRole=by_role,byDomain=by_domain,rows=rows,priority=priority,note='App artwork candidates/Widget still projection only. Recorded native proof is not a new SDK or real-device test. Body poses, display slots, and eye shapes are distinct counts.')
    if args.format=='json':print(json.dumps(result,ensure_ascii=False,indent=2));return
    print('# SunWidget 鲜活伙伴覆盖清单')
    print(f'\n内容树 {tree} / catalog blob {catalog_blob}。远端标签：{args.remote_label or "未指定"}。')
    print(f'\nApp候选 **{summary["appCandidates"]}/{summary["total"]}**；缺失 **{summary["missing"]}**，资源异常 {summary["invalid"]}；Widget静帧 {summary["widgetStills"]}，有原生证明记录 {summary["nativeEpisodes"]}。不代表真机验收。')
    print(f'\n原身体 {summary["bodyPoses"]}、显示槽 {summary["displaySlots"]}、局部睑形 {summary["eyeShapeStates"]}（{summary["fixedBodyEyeEpisodes"]}套固定身体）；单次 {summary["oneShots"]}，循环 {summary["loops"]}。')
    for title,table in [('角色',by_role),('场景域（工作生活共享只计一次）',by_domain)]:
        print(f'\n## {title}\n|项目|App候选/计划|Widget静帧|原生|缺失|\n|---|---:|---:|---:|---:|')
        for g in table:print(f'|{g["group"]}|{g["app"]}/{g["total"]}|{g["widgetStill"]}|{g["native"]}|{g["missing"]}|')
    print('\n## 逐场景\nA=审过素材候选；S=Widget静帧文件；N=材质原生证明记录；缺=无批准素材。b=身体；e=睑形；s=显示槽。')
    print('|场景域 / 动作|'+ '|'.join(roles)+'|\n|---|'+'---|'*len(roles));idx={(x['role'],x['context'],x['episode']):x for x in rows}
    def cell(x):
        if x['status']=='missing':return '缺'
        if x['status']=='invalid':return '资源异常'
        flag='A'+('+S' if x['widgetStill'] else '')+('+N:'+','.join(x['nativeMaterials']) if x['nativeMaterials'] else '')
        count=f'{x["bodyPoses"]}b'+(f'+{x["eyeShapes"]}e' if x['eyeShapes'] else '')+f'/{x["displaySlots"]}s'
        return flag+' '+count
    for c,es in domains.items():
        for e in sorted(es):print('|'+c+' / '+e+'|'+ '|'.join(cell(idx[(r,c,e)]) for r in roles)+'|')
    print('\n## 建议优先缺口')
    for item in priority:print(f'- {item["stage"]} {item["role"]}/{item["episode"]}：{item["reason"]}')
    print('\n注：已有旧版但未通过本版素材审核的动作，仍归缺失。此脚本不运行Xcode、真机或原生动画测试，也不能替代PNG视觉独立及审核验证。')
if __name__=='__main__':main()
