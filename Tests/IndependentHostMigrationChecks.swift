import Foundation

@main struct IndependentHostMigrationChecks {
    static var count=0
    static func ok(_ name:String,_ x:Bool){guard x else{fatalError(name)};count+=1}
    static func bad(_ name:String,_ f:()throws->Void){do{try f();fatalError(name)}catch{count+=1}}
    static func main()throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        guard !FileManager.default.fileExists(atPath:root.path) else{fatalError("Use a new isolated test directory")}
        let disk=HostDiskStore(root:root.appendingPathComponent("host")),cache=PlanCache(root:root.appendingPathComponent("cache"))
        let now=try CivilDay(2026,12,21).midnight
        var base=WidgetCompiler.example();base.name="共享模板"
        let shared=["common.accent":ParameterValue.hexColor("#335577"),"common.headline":.string("组件默认标题")]
        let global=["common.accent":ParameterValue.hexColor("#115599")]
        var old=HostState();old.packages=[base];old.globalValues=global;old.componentValues=[base.id:shared]
        for j in 0..<32 {
            let overrides:[String:ParameterValue] = (j%2==0 ? ["common.headline":.string("独立标题\(j)")]:[:])
            old.instances.append(.init(id:UUID(),packageID:base.id,name:"原桌面\(j)",overrides:overrides,customDefinitions:[],revision:j))
        }
        // Maximum old shape: one template with 32 existing placements, plus
        // all 23 otherwise empty old templates. The upgrade cannot drop either.
        for j in 1...23 {var p=base;p.id=UUID();p.name="空模板\(j)";old.packages.append(p)}
        old.selected=old.instances[3].id;try disk.save(old)
        var migrated=try disk.load()
        ok("24 packages and all 32 old independent instances become 55 components",migrated.packages.count==55 && migrated.instances.count==55)
        ok("all original unreferenced package IDs retained",Set(old.packages.map(\.id)).isSubset(of:Set(migrated.packages.map(\.id))))
        ok("all names unique, component identity one-to-one",Set(migrated.packages.map(\.name)).count==55 && Set(migrated.instances.map(\.packageID)).count==55)
        ok("selected old UUID retained",migrated.selected==old.selected)
        for before in old.instances {
            guard let after=migrated.instance(before.id),let pkg=migrated.package(after.packageID) else{fatalError("old ID lost")}
            ok("old UUID/revision/legacy package identity",after.revision==before.revision && migrated.legacyIdentity?[before.id]?.packageID==base.id)
            let pre=WidgetCompiler.resolve(package:base,instance:before,globals:global,component:shared)
            let post=WidgetCompiler.resolve(package:pkg,instance:after,globals:migrated.globalValues,component:[:])
            ok("every effective value preserved across migration",Dictionary(uniqueKeysWithValues:pre.map{($0.id,$0.value)})==Dictionary(uniqueKeysWithValues:post.map{($0.id,$0.value)}))
        }
        ok("migration automatically marks every new component for publication",migrated.bridgeOutbox==Set(migrated.instances.map(\.id)))
        ok("migration is persisted and idempotent",try disk.load()==migrated)
        migrated.bridgeOutbox=[];let previous=migrated;let target=old.instances[3].id,untouched=old.instances[2].id
        let idx=migrated.instances.firstIndex(where:{$0.id==target})!
        migrated.instances[idx].overrides["common.headline"] = .string("新值")
        migrated.markBridgeChanges(from:previous)
        ok("ordinary edit dirties only selected independent component",migrated.bridgeOutbox==Set([target]))
        let oldTarget=old.instance(target)!,oldOther=old.instance(untouched)!
        func stageOld(_ i:InstanceRecord)throws->PublishedReceipt {
            let plan=try WidgetCompiler.compile(package:base,instance:i,globals:global,component:shared,revision:max(1,i.revision),publicationID:UUID(),createdAt:now)
            let raw=try WidgetCodec.encodePlan(plan)
            return try cache.commit(raw,expectedSHA:WidgetCodec.sha256(raw),expectedInstance:i.id,expectedRevision:max(1,i.revision),expectedPublication:plan.publicationID)
        }
        _=try stageOld(oldTarget);let otherReceipt=try stageOld(oldOther)
        let next=try migrated.prepareBridge(target,now:now),np=try WidgetCodec.decodePlan(next.data)
        ok("automatic bridge uses same desktop UUID and original package alias",np.instanceID==target && np.legacyPackageID==base.id && np.revision==oldTarget.revision+1)
        let envelope=LocalBridgeEnvelope(instanceID:target,revision:np.revision,sha256:next.request.sha256,data:next.data,publicationID:np.publicationID);try envelope.validate()
        _=try cache.commit(next.data,expectedSHA:envelope.sha256,expectedInstance:target,expectedRevision:np.revision,expectedPublication:np.publicationID)
        let got=try cache.display(instanceID:target),other=try cache.display(instanceID:untouched)
        ok("same existing cache updated without changing selection; other unaffected",got?.plan.title=="新值" && other?.receipt.sha256==otherReceipt.sha256 && other?.receipt.revision==otherReceipt.revision)
        let beforeDelete=migrated;let pkgId=migrated.instance(target)!.packageID
        try migrated.removeComponent(pkgId);try migrated.validate()
        ok("delete removes only chosen declaration/instance and retains all others",migrated.instance(target)==nil && migrated.packages.count==54 && migrated.instance(untouched)==beforeDelete.instance(untouched))
        let tomb=migrated.deletedComponents![target]!
        try cache.delete(instanceID:target,revision:tomb)
        ok("tombstone deletes only chosen cache",try cache.display(instanceID:target)==nil && cache.display(instanceID:untouched)?.receipt.sha256==otherReceipt.sha256)
        bad("tombstone blocks stale replay"){_=try cache.commit(next.data,expectedSHA:envelope.sha256,expectedInstance:target,expectedRevision:np.revision,expectedPublication:np.publicationID)}
        // Profiles and salary are keyed by the *old* instance IDs and never
        // copied to other migrated components merely because same package.
        var wp=WidgetCompiler.example();wp.name="工资模板";wp.template.kind = .composition;wp.template.composition = .init(modules:[.init(kind:.offDutyCountdown),.init(kind:.earnedToday)]);wp.poster=nil
        let i1=InstanceRecord(id:UUID(),packageID:wp.id,name:"A",overrides:[:],customDefinitions:[],revision:8),i2=InstanceRecord(id:UUID(),packageID:wp.id,name:"B",overrides:[:],customDefinitions:[],revision:11)
        let work=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:690),.init(start:750,end:990)])])
        let individual=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:480,end:720),.init(start:810,end:1020)])])
        var ws=HostState();ws.packages=[wp];ws.instances=[i1,i2];ws.sharedWorkProfile=work;ws.instanceWorkProfiles=[i2.id:individual];ws.privateMonthlyPay=[i2.id:"4312.34"]
        _=try ws.migrateSingleComponents();try ws.validate()
        ok("private schedule/salary stay scoped to original UUID",ws.instanceWorkProfiles==[i2.id:individual] && ws.privateMonthlyPay==[i2.id:"4312.34"] && ws.sharedWorkProfile==work)
        let r1=try WidgetCodec.decodePlan(ws.prepareBridge(i1.id,now:now).data).composition!.workReadout!
        let r2=try WidgetCodec.decodePlan(ws.prepareBridge(i2.id,now:now).data).composition!.workReadout!
        ok("migrated user without salary stays unauthorized",!r1.salaryEnabled && r1.days[0].shifts[0].start==540 && r1.days.allSatisfy{$0.monthBefore==nil})
        ok("migrated user with salary/local schedule retained",r2.salaryEnabled && r2.days[0].shifts[0].start==480 && r2.days[0].monthBefore != nil)
        print("INDEPENDENT HOST MIGRATION/CACHE: \(count) PASS")
    }
}
