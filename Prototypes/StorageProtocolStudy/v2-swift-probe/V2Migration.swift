import Foundation
import Darwin
struct LegacyProofFixture{
    let paths:ProbePaths,state:HostState,raw:Data,indexRaw:Data,plans:[String:FixturePlan],permits:[String:LegacyPermit]
}
extension V2Checks {
    static func legacyFixture(_ base:URL,_ name:String,n:Int=59,terminals:Int=512,omitFirst:Bool=false,orphan:Bool=false)throws->LegacyProofFixture{
        let p=try sandbox(base,name),cache=PlanCache(root:p.legacy)
        var state=HostState();state.singleComponentModel=true;state.bridgeSent=[:]
        var plans:[String:FixturePlan]=[:],permits:[String:LegacyPermit]=[:]
        state.deletedComponents=Dictionary(uniqueKeysWithValues:(0..<terminals).map{_ in (UUID(),2)})
        state.userGlobals=[.init(key:"SyntheticGlobal",label:"Synthetic global",value:.string("kept"))]
        state.globalValues=["common.accent":.hexColor("#123456")]
        state.sharedWorkProfile=VF.profile
        for i in 0..<n{
            let r=VF.row(),k=pidKey(r.id),privacy=i==0 ? 7:0,version=i==0 ? 2:1
            let package=VF.package(r,privacy:privacy,name:"Legacy component \(i)",version:version)
            let revision=i==1 ? 2:1
            let f=try VF.plan(r,revision:revision,privacy:privacy,package:package)
            var instance=InstanceRecord(id:r.id,packageID:r.package,name:package.name,overrides:[:],customDefinitions:[],revision:revision)
            if i==0{
                let key="instance.custom.note"
                instance.customDefinitions=[.init(id:key,key:"note",label:"Private synthetic note",type:.text,defaultValue:.string(""),allowsGlobal:false,constraint:.init())]
                instance.overrides[key] = .string("synthetic local field")
                state.instanceWorkProfiles=[r.id:VF.profile];state.privateMonthlyPay=[r.id:"10000"];state.weatherStations=[r.id:VF.station]
                state.legacyIdentity=[r.id:.init(packageID:UUID(),packageName:"Historical alias",instanceName:"Synthetic former name")]
                var prior=package;prior.version=1
                state.versions=[r.package:[.init(savedAt:VF.day,package:prior)]]
            }
            state.packages.append(package);state.instances.append(instance)
            state.bridgeSent?[r.id]=VF.receipt(f)
            plans[k]=f;permits[k]=LegacyPermit(id:r.id,package:r.package,head:f.head)
            if omitFirst && i==0{continue}
            if i==1{
                let earlier=try VF.plan(r,revision:1,package:package)
                _=try cache.commit(earlier.data,expectedSHA:earlier.head.sha,expectedInstance:r.id,expectedRevision:1,expectedPublication:earlier.head.pub)
            }
            _=try cache.commit(f.data,expectedSHA:f.head.sha,expectedInstance:r.id,expectedRevision:revision,expectedPublication:f.head.pub)
        }
        state.selected=state.instances.first?.id
        try state.validate()
        let original=try WidgetCodec.encoder().encode(state)
        try PDisk.write(original,p.state,limit:HostLimits.maxHostStateBytes)
        var idx=try cache.index();idx.tombstones=state.deletedComponents
        try idx.validate()
        let indexRaw=try WidgetCodec.encoder().encode(idx)
        try PDisk.write(indexRaw,p.legacyIdx,limit:524_288)
        if orphan{
            let unseen=try VF.plan(VF.row(),revision:1)
            let name="plan-"+pidKey(unseen.row.id)+"-"+pidKey(unseen.head.pub)+".json"
            try PDisk.write(unseen.data,p.legacy.appendingPathComponent(name),limit:probePlanLimit)
        }
        return .init(paths:p,state:state,raw:original,indexRaw:indexRaw,plans:plans,permits:permits)
    }
    static func migration(_ base:URL)throws{
        let f=try legacyFixture(base,"migration59"),p=f.paths,h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        let oldDisk=HostDiskStore(root:p.host),oldCache=PlanCache(root:p.legacy)
        try pass("actual schema1 reader accepts full 59-business/512 terminal fixture",try oldDisk.load()==f.state && oldCache.index().items.count==59)
        try h.prepareMigration(permits:f.permits)
        try pass("v2 prepare preserves exact original schema1 main+cache bytes",
            try PDisk.read(p.state,limit:HostLimits.maxHostStateBytes)==f.raw && PDisk.read(p.legacyIdx,limit:524_288)==f.indexRaw)
        try h.cutover()
        let cutBytes=try PDisk.read(p.state,limit:HostLimits.maxHostStateBytes),initial=try h.read()
        try pass("cutover nested complete actual business state equals original including private/versions/legacy identity",initial.legacyBusiness==f.state &&
            initial.desired.rows.count==59 && initial.legacySHA==WidgetCodec.sha256(f.raw))
        try reject("actual unchanged v1 host load rejects schema2 fence"){_=try oldDisk.load()}
        try pass("old schema1 reader leaves new durable cutover bytes intact",try PDisk.read(p.state,limit:HostLimits.maxHostStateBytes)==cutBytes)
        try reject("any gen1 generic update blocked until exact migration sweep complete"){_=try h.change{$0.removeAll()}}
        try e.migrateLegacy()
        let migrated=try e.read()
        try pass("all 59 exact v1 current caches adopted in place, no v2 payload duplication",
            try migrated.rows.count==59 && PDisk.listed(p.cache).isEmpty && PDisk.read(p.legacyArchive,limit:524_288)==f.indexRaw)
        for (id,plan) in f.plans{try require(e.display(UUID(uuidString:id)!)==plan.data,"migration exact known payload")}
        try pass("all 59 independently verified actual migrated views equal source bytes",migrated.rows.count==59)
        let ordinary=f.state.instances[1],oldRefs=migrated.rows[pidKey(ordinary.id)]!
        try pass("verified nonsensitive current+historical prior both retained",oldRefs.previous != nil && oldRefs.previous?.location == .legacy)
        try reject("actual unchanged v1 cache reader rejects schema2 quarantine marker"){_=try oldCache.index()}
        try pass("auth-only migration successful strict sweep true even without new heads",try e.sweep() && h.vault.ack()?.sweepComplete==true)
        let businessAfter=try h.deleteMigrated(ordinary.packageID)
        try pass("actual migrated domain delete with original512 legacy terminals succeeds",businessAfter.localSaved && businessAfter.sharedPublished &&
            (try h.read()).legacyBusiness?.instances.count==58 && (try h.read()).legacyBusiness?.deletedComponents?.count==512)
        try pass("migrated actual current/previous strictly removed after authority removal",try e.display(ordinary.id)==nil && e.sweep() &&
            !PDisk.exists(oldRefs.current.path(p)) && !PDisk.exists(oldRefs.previous!.path(p)))
        let addition=VF.package(VF.row(),name:"New after actual v1 migration")
        let id=UUID(),created=try h.createMigrated(addition,id:id),new=try h.read()
        try pass("actual migrated domain create reaches59 again without terminal growth",created.localSaved && created.sharedPublished &&
            new.legacyBusiness?.instances.count==59 && new.desired.rows[pidKey(id)]?.package==addition.id && new.legacyBusiness?.deletedComponents?.count==512)
        let kept=f.state.instances[0]
        try pass("unaffected verified old business IDs/private/custom/versions/alias/global remain",
            new.legacyBusiness?.instance(kept.id)==kept && new.legacyBusiness?.privateMonthlyPay?[kept.id]==f.state.privateMonthlyPay?[kept.id] &&
            new.legacyBusiness?.instanceWorkProfiles?[kept.id]==f.state.instanceWorkProfiles?[kept.id] &&
            new.legacyBusiness?.weatherStations?[kept.id]==f.state.weatherStations?[kept.id] &&
            new.legacyBusiness?.legacyIdentity?[kept.id]==f.state.legacyIdentity?[kept.id] &&
            new.legacyBusiness?.versions?[kept.packageID]==f.state.versions?[kept.packageID] &&
            new.legacyBusiness?.userGlobals==f.state.userGlobals && new.legacyBusiness?.globalValues==f.state.globalValues)
        let unknown=try legacyFixture(base,"migration-unknown",n:1,terminals:0,omitFirst:true,orphan:true)
        let uh=ProbeHost(paths:unknown.paths),ue=ProbeExtension(paths:unknown.paths)
        let orphan=try PDisk.listed(unknown.paths.legacy).first{$0.lastPathComponent.hasPrefix("plan-")}!,
            orphanBytes=try PDisk.read(orphan,limit:probePlanLimit)
        try uh.prepareMigration(permits:unknown.permits);try uh.cutover();try ue.migrateLegacy()
        try pass("host sent-only receipt without actual verified cache not adopted",try ue.read().rows.isEmpty && ue.read().legacyUnresolved)
        try pass("unknown legacy file not displayed or purged",try ue.display(unknown.state.instances[0].id)==nil && PDisk.read(orphan,limit:probePlanLimit)==orphanBytes)
        try pass("unknown legacy blocks full sweep and fake aggregate ACK",try !ue.sweep() && uh.vault.ack()==nil)
        try reject("unknown legacy intentionally blocks gen1 new publication or business"){_=try uh.change{$0.removeAll()}}
        try pass("unresolved legacy and original payload stay present; explicit recovery still needed",try PDisk.read(orphan,limit:probePlanLimit)==orphanBytes && uh.read().desired.generation==1)
        // Actual persisted old over-budget state that previous v1 writer could
        // have accepted. Candidate must not use the legacy read budget to write.
        let large=try sandbox(base,"migration-big"),lh=ProbeHost(paths:large)
        let start=try CivilDay(2026,1,1),segments=(0..<8).map{LocalWorkSegment(start:330+$0*60,end:360+$0*60)}
        let overrides=try (0..<500).map{offset -> LocalWorkException in
            let date=CivilDay.calendar.date(byAdding:.day,value:offset,to:start.midnight)!
            return .init(date:try CivilDay(at:date).description,working:true,regularSegments:segments)
        }
        let prof=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:segments)],overrides:overrides)
        var old=HostState();old.singleComponentModel=true;old.instanceWorkProfiles=[:]
        for i in 0..<52{
            let r=VF.row(),pkg=VF.package(r,privacy:1,name:"Budget component \(i)")
            old.packages.append(pkg);old.instances.append(.init(id:r.id,packageID:r.package,name:pkg.name,overrides:[:],customDefinitions:[],revision:0))
            old.instanceWorkProfiles?[r.id]=prof
        }
        try old.validate();let oldRaw=try WidgetCodec.encoder().encode(old),nodes=try WidgetCodec.inspectJSON(oldRaw,maxNodes:HostDiskStore.recoveryNodeLimit)
        try PDisk.write(oldRaw,large.state,limit:HostLimits.maxHostStateBytes)
        try pass("real legal old host fixture exceeds720k structure gate",nodes>HostDiskStore.writeNodeLimit)
        try reject("v2 prepare refuses over-budget old state without rewriting"){try lh.prepareMigration(permits:[:])}
        try pass("over-budget original exact bytes no prepared candidate",try PDisk.read(large.state,limit:HostLimits.maxHostStateBytes)==oldRaw && !PDisk.exists(large.prepared))
        print("METRIC old recovery fixture bytes=\(oldRaw.count) nodes=\(nodes)")
    }
    static func migrationCrashes(_ base:URL)throws{
        for stage in ["hostAfterSave","hostAfterAuthority"]{
            let f=try legacyFixture(base,"cutover-"+stage,n:1,terminals:0),p=f.paths,h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
            try h.prepareMigration(permits:f.permits)
            try runCrash(["cutover",p.root.path,stage])
            try pass("actual cutover child crash "+stage+" keeps complete durable original business",try h.read().legacyBusiness==f.state)
            try h.resume();try e.migrateLegacy()
            let row=f.state.instances[0].id
            try pass("cutover recovery exactly displays legacy current after grant recovery",try e.display(row)==f.plans[pidKey(row)]!.data && e.sweep())
        }
        for stage in ["migrationAfterIndex","migrationAfterMarker"]{
            let f=try legacyFixture(base,"receiver-"+stage,n:2,terminals:1),p=f.paths,h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
            try h.prepareMigration(permits:f.permits);try h.cutover()
            try runCrash(["migrate",p.root.path,stage])
            try pass("actual migration child crash "+stage+" preserves old index archive",try PDisk.read(p.legacyArchive,limit:524_288)==f.indexRaw && h.vault.ack()==nil)
            try e.migrateLegacy()
            try pass("migration index/marker retry has two exact caches without payload duplicates",try e.read().rows.count==2 && PDisk.listed(p.cache).isEmpty && e.sweep())
        }
        let f=try legacyFixture(base,"synthetic-restored-legacy-with-v2-anchor",n:1,terminals:0),p=f.paths,h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        try h.prepareMigration(permits:f.permits);try h.cutover();try e.migrateLegacy();_=try e.sweep()
        let anchorSHA=try fileSHA(p.anchor),indexSHA=try fileSHA(p.index,limit:524_288)
        // Synthetic old-file rollback only: remaining V2 trust artifacts
        // must not be treated as a clean first migration.
        try PDisk.write(f.raw,p.state,limit:HostLimits.maxHostStateBytes);try PDisk.strictRemove(h.vault.authorityURL)
        try reject("restored old schema-one file with retained v2 anchor cannot re-prepare"){
            try h.prepareMigration(permits:f.permits)
        }
        try pass("refused synthetic rollback leaves raw legacy source and surviving v2 anchors intact",
                 try PDisk.read(p.state,limit:HostLimits.maxHostStateBytes)==f.raw && fileSHA(p.anchor)==anchorSHA &&
                 fileSHA(p.index,limit:524_288)==indexSHA && !PDisk.exists(h.vault.authorityURL))
    }
}
