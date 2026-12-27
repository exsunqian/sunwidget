#!/usr/bin/env python3
"""Native child-process fault matrix, isolated temp roots only."""
import argparse, hashlib, json, os, pathlib, shutil, subprocess, tempfile, time
HERE=pathlib.Path(__file__).resolve().parent
BIN=HERE/'stage-b-proof'
parser=argparse.ArgumentParser()
parser.add_argument('--skip-benchmark',action='store_true')
parser.add_argument('--skip-capacity',action='store_true')
parser.add_argument('--only-benchmark',action='store_true')
args=parser.parse_args()
results={};checks=[]
LIMIT=12*1048576

def ok(label,condition):
    if not condition:raise AssertionError(label)
    checks.append(label);print('PASS',label,flush=True)
def call(mode,root,*options,fault=None,reject=False):
    cmd=[str(BIN),mode,str(root),*map(str,options)]
    if fault:cmd.append('fault='+fault)
    p=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,timeout=600)
    if fault:
        if p.returncode!=91 or ('FAULT '+fault) not in p.stderr:raise RuntimeError((cmd,p.returncode,p.stdout[-600:],p.stderr[-1200:]))
        return {'processExit':p.returncode,'fault':fault,'stderr':p.stderr.strip()}
    if reject:
        if p.returncode!=2 or not p.stderr.startswith('REJECT '):raise AssertionError(('expected controlled rejection',cmd,p.returncode,p.stderr[-1000:]))
        return {'processExit':p.returncode,'stderr':p.stderr[:300]}
    if p.returncode:raise RuntimeError((cmd,p.returncode,p.stdout[-1000:],p.stderr[-1600:]))
    return json.loads(p.stdout)
def snap(root):return call('inspect',root)
def byid(items):return {x['id']:x for x in items}
def raw(root):return (root/'host/host-state.json').read_bytes()
def exact_private_shared_files(root):
    # Genuine bytes plus inode identity; not just decoded receipt fields.
    return {str(p.relative_to(root)):(p.stat().st_ino,p.stat().st_size,hashlib.sha256(p.read_bytes()).hexdigest())
            for d in ('host','stage','bridge') for p in (root/d).iterdir() if p.is_file() and not p.is_symlink()}
def copy_seed(seed,dst):
    (dst/'host').mkdir(parents=True);shutil.copyfile(seed/'host/host-state.json',dst/'host/host-state.json')
def settle(root,limit=59):
    for _ in range(limit):
        p=call('pump',root)
        if not p['dirty']:return p
        # Do not spin indefinitely on blocked bridge; callers test no progress.
    raise AssertionError('dirty outbox did not finish within bounded passes')
def same_refs(refs,sent):
    a,b=byid(refs),byid(sent)
    return all(k in b and all(v[x]==b[k][x] for x in ('id','revision','pub','sha','bytes')) for k,v in a.items())

def fault_matrix(base):
    matrix=[]
    for point in ['before-business-rename','after-business','stage-1','stage-2','stage-3','after-stage-tail','after-prepared-before-journal','after-pointer','before-pointer-state-rename','after-pointer-state','send-1','send-2','send-3','after-fold-intent','before-fold-rename','after-fold-state','before-fold-journal-unlink','after-fold-journal-unlink']:
        root=base/point
        initial=call('seed',root,3,5);old=raw(root);inode=(root/'batch.lock').stat().st_ino
        abrupt=call('editpump',root,fault=point);cut=snap(root)
        leftovers=[(str(p.relative_to(root)),p.stat().st_size) for p in root.rglob('.swb-tmp-*') if p.is_file()]
        if point=='before-business-rename':
            ok(point+' old durable bytes unchanged and failed temporary bytes observed',raw(root)==old and not cut['bridge'] and sum(n for _,n in leftovers)>0)
            # Deliberate new fixture user confirmation; not blind retry of
            # an unacknowledged non-idempotent user command.
            _=call('edit',root)
        else:
            ok(point+' real confirmed business data durable',cut['accent']=='#112233' and cut['sha']!=initial['sha'])
        if point.startswith('stage-') or point in {'after-stage-tail','after-prepared-before-journal','after-pointer','before-pointer-state-rename'}:
            ok(point+' no mock exposure before persisted revision',not cut['bridge'] and all(x['revision']==0 for x in cut['rows']))
        if point=='after-pointer-state':ok('prepared durable revisions precede first mock send',not cut['bridge'] and all(x['revision']==1 for x in cut['rows']))
        if point in ('before-fold-journal-unlink','after-fold-journal-unlink'):
            ok(point+' obsolete private stages already swept; exact successor retained',len(cut['stageFiles'])==1 and '-fold-' in cut['stageFiles'][0] and len(cut['sent'])==3 and same_refs(cut['bridge'],cut['sent']) and not cut['dirty'] and cut['journalPhase']==('fold' if point.startswith('before') else 'none'))
        out=settle(root)
        ok(point+' child exit+stable inode+exact recovery',abrupt['processExit']==91 and (root/'batch.lock').stat().st_ino==inode and not out['dirty'] and not out['journalRefs'] and not out['stageFiles'] and len(out['sent'])==3 and len(out['bridge'])==3 and same_refs(cut['journalRefs'],out['sent']) and same_refs(cut['bridge'],out['bridge']) and all(x['revision']==1 for x in out['rows']) and out['ackCount']==0)
        matrix.append({'point':point,'cut':cut,'recovered':out,'failedTemporaryWritesObserved':leftovers,'lockInode':inode})
    results['processFaultMatrix']=matrix

def barriers(base):
    root=base/'partial';call('seed',root,3,5);call('edit',root);first=call('pump',root,'failSecond')
    ok('partial send keeps one dirty exact staged ref and two real mock sends',len(first['dirty'])==1 and len(first['journalRefs'])==1 and len(first['bridge'])==2 and len(first['sent'])==2 and first['ackCount']==0)
    exact=exact_private_shared_files(root);no_op=call('edit',root)
    ok('authorized same-value command against active journal preserves exact durable bytes, refs and succeeds',
       exact_private_shared_files(root)==exact and first['journalRefs']==no_op['journalRefs'] and first['sha']==no_op['sha'] and no_op['metrics']['logicalFileIO']=={})
    out=settle(root)
    ok('partial retry uses original complete stage bytes',same_refs(first['journalRefs'],out['sent']) and same_refs(first['bridge'],out['bridge']))
    results['partial']={'before':first,'after':out}
    for point in ['after-invalidate-intent','before-business-rename','after-business','before-invalidate-journal-unlink','after-invalidate-journal-unlink']:
        root=base/('invalidate-'+point);call('seed',root,3,5);call('edit',root);old=call('pump',root,'failSecond');oldref=old['journalRefs'][0]
        call('editB',root,fault=point);cut=snap(root);recovered=call('recover',root)
        if point in ('after-business','before-invalidate-journal-unlink','after-invalidate-journal-unlink'):
            if point.endswith('journal-unlink'):
                ok(point+' old private stage gone before journal unlinks; only committed next state remains',len(cut['stageFiles'])==1 and '-business-' in cut['stageFiles'][0])
            ok('new business committed before crash explicitly invalidates prior stage',recovered['accent']=='#445566' and recovered['journalPhase']=='none' and not recovered['journalRefs'] and all(x['revision']==1 for x in recovered['rows']))
            out=settle(root)
            ok('new business after old stage preserves monotonic revision; no old identity replays',all(r['revision']==2 for r in out['rows']) and byid(out['sent'])[oldref['id']]['pub']!=oldref['pub'])
        else:
            ok('uncommitted new command cannot discard previous exact stage ('+point+')',recovered['accent']=='#112233' and same_refs(old['journalRefs'],recovered['journalRefs']))
            out=settle(root);ok(point+' preserves original exact old retry',same_refs(old['journalRefs'],out['sent']))
        results['invalidate-'+point]={'before':old,'cut':cut,'recovered':recovered,'after':out}
    root=base/'send-before-new-business';call('seed',root,3,5);call('editpump',root,fault='send-1');old=snap(root)
    committed=call('editB',root);ok('new business barrier first folds already actually sent exact envelope',old['bridge'] and same_refs(old['bridge'],committed['sent']) and committed['accent']=='#445566' and committed['journalPhase']=='none')
    final=settle(root);ok('new business cannot send earlier not-yet-sent refs',all(x['revision']==2 for x in final['rows']) and all(x['revision']==2 for x in final['bridge']))
    results['priorExactSendFold']={'cut':old,'newBusiness':committed,'after':final}
    # Bounded pump explicitly gives up the stable worker lock, so a second edit
    # can commit after one finite publication batch rather than wait for all.
    root=base/'bounded-interleave';call('seed',root,15,5);call('edit',root);p=call('pump',root,'rows=8')
    ok('8-row bounded pass returns with seven pending real rows',len(p['sent'])==8 and len(p['dirty'])==7 and p['journalPhase']=='none')
    edit2=call('editB',root);p2=call('pump',root,'rows=8');ok('new confirmed input interleaves between finite batches',edit2['accent']=='#445566' and len(p2['dirty'])==7)
    d=settle(root);ok('bounded subsequent batches preserve all latest rows',not d['dirty'] and len(d['sent'])==15 and d['accent']=='#445566' and all(x['revision']>=1 for x in d['rows']))
    results['bounded']={'first':p,'second':p2,'final':d}
    root=base/'domain';call('seed',root,3,5);d=call('domain',root)
    for label in d['checks']:ok(label,True)
    results['realDomain']=d

def corruption(base):
    root=base/'old-reader-writer';call('seed',root,3,5);call('editpump',root,fault='after-pointer-state');cut=snap(root);prior=raw(root)
    _=call('oldread',root);ok('actual old schema1 reader can read intact business state while candidate paused',raw(root)==prior)
    _=call('oldwriter',root);changed=raw(root);ok('actual old writer created different authoritative bytes',changed!=prior)
    call('pump',root,reject=True);after=snap(root);ok('old writer mismatch rejects without new state/stage/publish',raw(root)==changed and same_refs(cut['journalRefs'],after['journalRefs']) and not after['bridge'])
    results['oldWriter']={'before':cut,'after':after}
    root=base/'stage-corruption';call('seed',root,3,5);call('editpump',root,fault='after-pointer-state');cut=snap(root);old=raw(root)
    path=root/'stage'/cut['journalRefs'][0]['file'];data=path.read_bytes();path.write_bytes(bytes([data[0]^1])+data[1:])
    call('pump',root,reject=True);ok('corrupt known staged bytes fail closed, no regeneration or host rewrite',raw(root)==old and path.read_bytes()!=data and not snap(root)['bridge'] and same_refs(cut['journalRefs'],snap(root)['journalRefs']))
    root=base/'journal-corruption';call('seed',root,3,5);call('editpump',root,fault='after-pointer-state');old=raw(root);f=root/'batch-journal.json';f.write_bytes(b'{corrupt')
    call('pump',root,reject=True);ok('unreadable journal never causes new state or mock exposure',raw(root)==old and not list((root/'bridge').glob('*.json')) and f.read_bytes()==b'{corrupt')
    # Independent genuine file-loss experiments on synthetic roots, after
    # the exact host revision is already durable, not merely corrupt JSON.
    for label,point,remove_plans in [('missing-after-real-send','send-1',False),('missing-after-pointer','after-pointer-state',False),('missing-prepared-only','after-pointer-state',True)]:
        root=base/label;call('seed',root,3,5);call('editpump',root,fault=point);before=snap(root)
        if remove_plans:
            for f in (root/'stage').glob('*.plan'):f.unlink()
        (root/'batch-journal.json').unlink()
        exact=exact_private_shared_files(root)
        failed=call('pump',root,reject=True)
        ok(label+' real journal deletion rejects without re-creating a revision/pub or changing any surviving bytes/inodes',
           'missing journal' in failed['stderr'] and exact_private_shared_files(root)==exact and not (root/'batch-journal.json').exists() and snap(root)['rows']==before['rows'] and snap(root)['bridge']==before['bridge'])
        rejected_edit=call('editB',root,reject=True)
        ok(label+' subsequent confirmed edit also fails closed, does not discard unknown prior authoritative publication',
           'missing journal' in rejected_edit['stderr'] and exact_private_shared_files(root)==exact and not (root/'batch-journal.json').exists())
        results[label]={'cut':before,'rejection':failed,'rejectedEdit':rejected_edit,'survivingFileEvidence':exact}
    root=base/'stage-link';call('seed',root,3,5);call('editpump',root,fault='after-pointer-state');cut=snap(root);old=raw(root);f=root/'stage'/cut['journalRefs'][0]['file'];f.unlink();target=root/'unknown.keep';target.write_bytes(b'untouched');f.symlink_to(target)
    call('pump',root,reject=True);ok('canonical stage symlink rejected; target and all durable state preserved',raw(root)==old and f.is_symlink() and target.read_bytes()==b'untouched' and not list((root/'bridge').glob('*.json')))
    root=base/'unknown-file';call('seed',root,3,5);(root/'stage'/'unknown.keep').write_bytes(b'keep exact')
    _=call('recover',root);ok('unrelated stage file is never swept', (root/'stage'/'unknown.keep').read_bytes()==b'keep exact')
    root=base/'legacy-oversized';old=call('seed',root,52,500);before=raw(root)
    ok('actual fixture is old >720k node budget',old['nodes']>720000)
    call('pump',root,reject=True);ok('legacy recovery state cannot stage, seed or publish',raw(root)==before and not list((root/'stage').iterdir()) and not list((root/'bridge').glob('*.json')) and not (root/'batch-journal.json').exists())
    results['oldOversized']={'nodes':old['nodes'],'bytes':old['stateBytes'],'originalSHA':old['sha']}

def capacity(base):
    root=base/'real-near-cap';fixture=HERE.parent/'integration-stage-b-gate/capacity-fixture/synthetic-host-state.json'
    (root/'host').mkdir(parents=True);shutil.copyfile(fixture,root/'host'/'host-state.json')
    seeded=snap(root);first=call('pump',root)
    ok('real near-limit plans fit three raw queue accounts, fourth stays dirty',len(first['bridge'])==3 and sum(x['bytes'] for x in first['bridge'])<=LIMIT and len(first['dirty'])==1 and len(first['sent'])==3 and first['journalPhase']=='none')
    existing=min(x['id'] for x in first['bridge']);_=call('dirtyFirst',root);next=call('pump',root)
    ok('same-ID replacement consumes actual replace delta; fourth remains queued',len(next['bridge'])==3 and len(next['dirty'])==1 and byid(next['bridge'])[existing]['revision']==2 and byid(next['bridge'])[existing]['sha']!=byid(first['bridge'])[existing]['sha'])
    _=call('consumeOne',root);final=call('pump',root)
    ok('synthetic capacity release only after folded exact send; fourth actual plan now sends',not final['dirty'] and len(final['bridge'])==3 and final['ackCount']==0)
    results['actualNearLimit']={'fixture':seeded,'first':first,'replacement':next,'release':final}
    root=base/'real-priority';(root/'host').mkdir(parents=True);shutil.copyfile(fixture,root/'host'/'host-state.json')
    init=snap(root);priority=max(x['id'] for x in init['rows']);p=call('pump',root,'priorityLast')
    ok('priority current row selected within actual near-limit capacity',priority in byid(p['sent']) and len(p['dirty'])>=1 and sum(x['bytes'] for x in p['bridge'])<=LIMIT)
    results['priority']=p
    root=base/'exact4';call('seed',root,4,5);call('edit',root);full=call('pump',root,'pad4')
    ok('exact 3 x validated 4MiB transport equals independent raw queue 12MiB',len(full['bridge'])==3 and sum(x['bytes'] for x in full['bridge'])==LIMIT and len(full['dirty'])==1 and full['metrics']['peakKnownStageLogicalBytes']>=LIMIT)
    results['exact4MiB']=full
    root=base/'over4';call('seed',root,1,5);call('edit',root);before=raw(root);over=call('pump',root,'padOver')
    ok('4MiB+1 candidate skipped, exact business bytes and revision retained',raw(root)==before and len(over['dirty'])==1 and not over['bridge'] and not over['stageFiles'] and over['rows'][0]['revision']==0)
    results['oversizePlan']=over

def benchmarks(base):
    seed=base/'benchmark-seed';initial=call('seed',seed,52,140);legacy=base/'legacy';batch=base/'batch59';small=base/'batch8'
    for root in [legacy,batch,small]:copy_seed(seed,root)
    print('BENCH starting native 52-row old synchronous prepare/send/fold',flush=True);a=call('legacy',legacy)
    print('BENCH starting native 52-row background batch59',flush=True);b=call('batchAsync',batch)
    print('BENCH starting native 52-row background batch8',flush=True);c=call('batchAsync',small,'rows=8')
    cmp=call('compare',legacy,batch);cmp8=call('compare',legacy,small)
    ok('actual same 52-row HostState all business data and legal plans identical beyond independent publication UUID',cmp['checks'] and cmp8['checks'] and len(a['sent'])==len(b['sent'])==len(c['sent'])==52)
    ok('real full host-state replacement count 106 vs 3 and bounded batches',a['metrics']['logicalFileIO']['host']['replaces']==106 and b['metrics']['logicalFileIO']['host']['replaces']==3 and c['metrics']['logicalFileIO']['host']['replaces']==15)
    ok('background Swift MainActor heartbeat actual while worker runs',b['metrics']['MainActorTicks']>0 and c['metrics']['MainActorTicks']>0)
    results['benchmark']={'fixture':{'bytes':initial['stateBytes'],'nodes':initial['nodes'],'rows':52},'legacy':a['metrics'],'batch59':b['metrics'],'batch8':c['metrics'],'samePlanAndBusiness':True}
    print('BENCH',json.dumps(results['benchmark'],sort_keys=True),flush=True)

with tempfile.TemporaryDirectory(prefix='sunwidget-stage-b-native-') as td:
    base=pathlib.Path(td)
    if not args.only_benchmark:
        fault_matrix(base/'faults');barriers(base/'barriers');corruption(base/'corrupt')
        if not args.skip_capacity:capacity(base/'capacity')
    if not args.skip_benchmark:benchmarks(base/'bench')
results['checks']=checks;results['checksPassed']=len(checks)
output=HERE/('benchmark-results.json' if args.only_benchmark else 'native-results.json')
output.write_text(json.dumps(results,ensure_ascii=False,sort_keys=True,indent=2))
print('PASS',len(checks),'native orchestration checks; '+output.name,flush=True)
