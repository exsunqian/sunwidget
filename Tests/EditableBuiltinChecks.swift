import Foundation

@main struct EditableBuiltinChecks {
    static var count=0
    static func ok(_ label:String,_ expr:@autoclosure ()throws->Bool)throws {
        guard try expr() else{fatalError(label)};count+=1
    }
    static func reject(_ label:String,_ f:()throws->Void)throws{
        do{try f();fatalError(label)}catch{count+=1}
    }
    static func main()throws {
        let assets=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let defaults=try BuiltinCatalog.editableDefaults(resourceDirectory:assets)
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("SunWidget-featured-check-"+UUID().uuidString,isDirectory:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let disk=HostDiskStore(root:root.appendingPathComponent("new"),featuredDefaults:defaults,initializeSharedWorkDefault:true)
        let seeded=try disk.load()
        try ok("clean installation seeds exactly three durable editable components",seeded.packages.count==3 && seeded.instances.count==3 && seeded.featuredCatalogVersion==1 && seeded.singleComponentModel==true)
        try ok("first-run includes only requested shared hours, not private salary/weather/overrides",seeded.privateMonthlyPay==nil && seeded.instanceWorkProfiles==nil && seeded.weatherStations==nil && seeded.sharedWorkProfile == .sharedWinterSummer && seeded.sharedWorkDefaultInitialized==true)
        try ok("all three are queued for auto publication",seeded.bridgeOutbox==Set(defaults.map{$0.instance.id}))
        try ok("repeated launch no duplicates or overwrite",try disk.load()==seeded)
        // Real previous stock layout and exact old title at reserved identity.
        var previousStock=seeded
        let legacyPig=try Data(contentsOf:assets.appendingPathComponent("AnimalAssets/Plush/Pig.png"))
        previousStock.packages[0].name="小猪存钱罐";previousStock.instances[0].name="小猪存钱罐"
        previousStock.packages[0].template.title.fallback = .string("猪伙伴")
        previousStock.packages[0].template.composition?.layout = .petScene
        previousStock.packages[0].template.composition?.modules.append(.init(kind:.image,image:legacyPig,scale:.large))
        previousStock.packages[1].name="我自定义的下班组件";previousStock.instances[1].name="我自定义的下班组件"
        previousStock.appearances=[defaults[0].instance.id:.init(background:"#345678",animal:.penguin)]
        previousStock.privateMonthlyPay=[defaults[0].instance.id:"1234.56"]
        previousStock.bridgeOutbox=[]
        let stockBefore=previousStock
        try ok("migrates exact previous stock names",try previousStock.migrateAICompanionLabels())
        try ok("preserves reserved identity and renamed actual record",previousStock.packages[0].id==stockBefore.packages[0].id && previousStock.instances[0].id==stockBefore.instances[0].id && previousStock.packages[0].name==defaults[0].package.name && previousStock.instances[0].name==defaults[0].package.name)
        try ok("legacy stock image remains recoverable and private values unchanged",previousStock.packages[0].template.composition?.modules.last?.image==legacyPig && previousStock.appearances==stockBefore.appearances && previousStock.privateMonthlyPay==stockBefore.privateMonthlyPay)
        try ok("only intended row republished and historical declaration saved",previousStock.bridgeOutbox==[defaults[0].instance.id] && previousStock.versions?[defaults[0].package.id]?.first?.package==stockBefore.packages[0])
        try ok("custom name and record untouched",previousStock.packages[1]==stockBefore.packages[1] && previousStock.instances[1]==stockBefore.instances[1])
        try ok("migration idempotent",try !previousStock.migrateAICompanionLabels())
        // The formal phone has a collision-generated legacy suffix. Upgrade
        // that reserved row in place; never touch an ordinary user component
        // with the same historical label. A prior AI stock name and its
        // collision variant also need migration, independent of role choice.
        try ok("fresh role-neutral title",defaults[0].package.name=="上班的一天" &&
            defaults[0].instance.name=="上班的一天" &&
            defaults[0].package.template.title.fallback == .string("上班的一天"))
        for (oldName,version,isLegacy) in [
            ("小猪存钱罐 · 内置",1,true),
            ("GPT 龙娘 · 今日工资",2,false),
            ("GPT 龙娘 · 今日工资 · 内置",3,false)
        ] {
            var prior=isLegacy ? stockBefore:seeded
            let pid=defaults[0].package.id,iid=defaults[0].instance.id
            prior.packages[0].name=oldName;prior.instances[0].name=oldName
            prior.packages[0].version=version
            prior.packages[0].template.title.fallback = .string(isLegacy ? "猪伙伴":"GPT 龙娘")
            prior.appearances=[iid:.init(background:"#345678",animal:.penguin)]
            prior.privateMonthlyPay=[iid:"1234.56"]
            prior.sharedWorkProfile = .sharedWinterSummer
            prior.instanceWorkProfiles=[iid:.sharedWinterSummer]
            prior.instances[0].overrides=["pet.paper":.hexColor("#456789")]
            var own=WidgetCompiler.example();own.id=UUID();own.name="小猪存钱罐"
            let ownRow=InstanceRecord(id:UUID(),packageID:own.id,name:own.name,overrides:[:],customDefinitions:[],revision:3)
            prior.packages.append(own);prior.instances.append(ownRow)
            prior.bridgeOutbox=[]
            let otherPending=try prior.stageAndRequest(instanceID:ownRow.id,now:Date(timeIntervalSince1970:1_798_815_600))
            let before=prior
            let migrationDisk=HostDiskStore(root:root.appendingPathComponent("name-"+UUID().uuidString),featuredDefaults:defaults)
            try migrationDisk.save(prior)
            let after=try migrationDisk.load()
            try ok("actual disk upgrade of stock alias "+oldName,after.package(pid)?.name=="上班的一天" &&
                after.instance(iid)?.name=="上班的一天" && after.package(pid)?.version==version+1)
            try ok("original work, override, appearance, UUIDs and salary preserved",
                after.package(pid)?.template.composition==before.package(pid)?.template.composition &&
                after.instance(iid)?.overrides==before.instance(iid)?.overrides &&
                after.instance(iid)?.revision==before.instance(iid)?.revision &&
                after.privateMonthlyPay==before.privateMonthlyPay && after.appearances==before.appearances &&
                after.sharedWorkProfile==before.sharedWorkProfile && after.instanceWorkProfiles==before.instanceWorkProfiles)
            try ok("other user card definition unchanged",after.package(own.id)==own)
            try ok("other user card record unchanged",after.instance(ownRow.id)==before.instance(ownRow.id))
            try ok("other in-flight publication unchanged",after.pending==otherPending)
            try ok("only renamed built-in queued",after.bridgeOutbox==[iid])
            try ok("other default and custom cards unchanged",after.packages.filter{$0.id != pid}==before.packages.filter{$0.id != pid})
            try ok("migration stores previous declaration",after.versions?[pid]?.first?.package==before.package(pid))
            let chooser=BuiltinCatalog.selectableRecords(after.instances.map{
                .init(packageID:$0.packageID,packageName:$0.name,instanceID:$0.id,instanceName:$0.name)
            }).filter{$0.instanceID==iid}
            try ok("new actual chooser label",chooser.count==1 && chooser.first?.instanceName=="上班的一天")
            let bytes=try Data(contentsOf:migrationDisk.root.appendingPathComponent("host-state.json"))
            let reopened=try migrationDisk.load()
            try ok("migration is idempotent on disk",reopened.package(pid)==after.package(pid) &&
                reopened.instance(iid)==after.instance(iid) && (try Data(contentsOf:migrationDisk.root.appendingPathComponent("host-state.json")))==bytes)
        }
        var custom=seeded
        custom.packages[0].name="我的上班日常";custom.instances[0].name="我的上班日常"
        try ok("reserved custom name untouched",try !custom.migrateAICompanionLabels())
        var collision=seeded
        collision.packages[0].name="GPT 龙娘 · 今日工资";collision.instances[0].name="GPT 龙娘 · 今日工资"
        var already=WidgetCompiler.example();already.id=UUID();already.name="上班的一天"
        let alreadyRow=InstanceRecord(id:UUID(),packageID:already.id,name:already.name,overrides:[:],customDefinitions:[],revision:0)
        collision.packages.append(already);collision.instances.append(alreadyRow)
        try ok("migration keeps occupied own canonical title",try collision.migrateAICompanionLabels() &&
            collision.packages[0].name=="上班的一天 · 内置" && collision.instances[0].name=="上班的一天 · 内置" &&
            collision.package(already.id)==already && collision.instance(alreadyRow.id)==alreadyRow)
        let catalog=BuiltinCatalog.selectableRecords([])
        try ok("three direct choices, no old sample labels",catalog.count==3 && catalog.allSatisfy{$0.packageName==$0.instanceName && !$0.packageName.contains("示例")})
        let legacy=try BuiltinCatalog.examples(resourceDirectory:assets)
        try ok("legacy rain remains readable but not selectable",legacy.count==4 && BuiltinCatalog.selectableRecords(legacy.map(\.catalog)).count==3)
        let now=try CivilDay(2026,12,28).midnight
        var old=HostState();old.singleComponentModel=true
        var copy=defaults[0].package;copy.id=UUID()
        let copyRow=InstanceRecord(id:UUID(),packageID:copy.id,name:copy.name,overrides:["pet.paper":.hexColor("#ABCDEF")],customDefinitions:[],revision:42)
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:510,end:690),.init(start:810,end:1020)])])
        old.packages=[copy];old.instances=[copyRow];old.selected=copyRow.id
        old.privateMonthlyPay=[copyRow.id:"4321.23"];old.instanceWorkProfiles=[copyRow.id:profile]
        old.appearances=[copyRow.id:.init(background:"#2A5042")]
        old.bridgeOutbox=[copyRow.id]
        // Full previously supported capacity, including an existing user copy
        // with the canonical name and settings. The three new rows may not
        // overwrite, rename, or displace any of them.
        for j in 1..<56{
            var p=WidgetCompiler.example();p.id=UUID();p.name="已有用户组件"+String(j)
            old.packages.append(p);old.instances.append(.init(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:j))
        }
        let pre=HostDiskStore(root:root.appendingPathComponent("upgrade"));try pre.save(old)
        let upgrade=HostDiskStore(root:pre.root,featuredDefaults:defaults,initializeSharedWorkDefault:true)
        var s=try upgrade.load()
        try ok("capacity preserves all previous 56 and adds fixed three",s.packages.count==59 && s.instances.count==59)
        try ok("old definitions exact",old.packages.allSatisfy{s.package($0.id)==$0})
        try ok("old records exact",old.instances.allSatisfy{s.instance($0.id)==$0})
        try ok("existing personal data preserved and not copied",s.privateMonthlyPay==old.privateMonthlyPay && s.instanceWorkProfiles==old.instanceWorkProfiles && s.appearances==old.appearances && s.weatherStations==old.weatherStations)
        try ok("old selected ID and component name stay exact",s.selected==copyRow.id && s.package(copy.id)?.name==copy.name)
        try ok("built-in conflicting name distinguished without altering existing user name",s.package(defaults[0].package.id)?.name==defaults[0].package.name+" · 内置")
        try ok("migration idempotent",try upgrade.load()==s)
        let named=BuiltinCatalog.selectableRecords([.init(packageID:defaults[0].package.id,packageName:"我改过的内置猪",instanceID:defaults[0].instance.id,instanceName:"我改过的内置猪")])
        try ok("actual edited names preferred over static fallback",named.count==3 && named.first?.packageName=="我改过的内置猪")
        let cache=PlanCache(root:root.appendingPathComponent("cache"))
        for (index,d) in defaults.enumerated(){
            let original=legacy[index+1]
            try ok("historic desktop selection remains exact",d.instance.id==original.instance.id && d.package.id==original.package.id)
            let staged=try s.prepareBridge(d.instance.id,now:now),plan=try WidgetCodec.decodePlan(staged.data)
            let envelope=LocalBridgeEnvelope(instanceID:d.instance.id,revision:plan.revision,sha256:staged.request.sha256,data:staged.data,publicationID:plan.publicationID)
            try envelope.validate()
            _=try cache.commit(staged.data,expectedSHA:envelope.sha256,expectedInstance:d.instance.id,expectedRevision:plan.revision,expectedPublication:plan.publicationID)
            try ok("ordinary secure publication of former reserved desktop identity",try cache.display(instanceID:original.instance.id)?.plan==plan)
            try ok("no fabricated pay or weather in the new default",plan.weatherStation==nil && (index==2 ? plan.composition?.workReadout==nil:plan.composition?.workReadout?.salaryEnabled==false))
            if index==2{try ok("replacement default otter not fake observation",plan.metric=="未选择城市" && plan.subtitle=="请先设置天气")}
            else{
                try ok("actual work module and AI scene without placeholder",plan.composition?.layout == .aiScene && plan.composition?.modules.map(\.kind)==[index==0 ? .earnedToday:.offDutyCountdown] && plan.composition?.modules.first?.image==nil)
            }
        }
        let pig=defaults[0],otter=defaults[2],pid=pig.package.id,iid=pig.instance.id
        let pi=s.packages.firstIndex{$0.id==pid}!,ii=s.instances.firstIndex{$0.id==iid}!
        s.packages[pi].name="我改过的猪";s.instances[ii].name="我改过的猪";s.packages[pi].version=3
        s.instances[ii].overrides=["pet.paper":.hexColor("#123456")]
        s.appearances?[iid] = .init(background:"#345678")
        s.privateMonthlyPay?[iid]="6789.12";s.instanceWorkProfiles?[iid]=profile
        s.weatherStations=[otter.instance.id:.hangzhou]
        s.bridgeOutbox=[]
        let pendingOther=try s.stageAndRequest(instanceID:copyRow.id,now:now)
        let before=s
        try s.resetFeatured(pig);try s.recordVersions(from:before,now:now);s.markBridgeChanges(from:before)
        try ok("reset declaration maintains name, package ID, desktop ID and revision",s.package(pid)?.name=="我改过的猪" && s.package(pid)?.version==4 && s.instance(iid)?.revision==before.instance(iid)?.revision && s.instance(iid)?.packageID==pid)
        try ok("reset clears scoped design overrides and external appearance only",s.instance(iid)?.overrides.isEmpty==true && s.instance(iid)?.customDefinitions.isEmpty==true && s.appearances?[iid]==nil && s.package(pid)?.template==pig.package.template)
        try ok("reset preserves private and global business data",s.privateMonthlyPay==before.privateMonthlyPay && s.instanceWorkProfiles==before.instanceWorkProfiles && s.weatherStations==before.weatherStations && s.globalValues==before.globalValues)
        try ok("another independent component's explicit pending relay remains byte-identical",s.pending==pendingOther)
        try ok("reset version history and dirty only selected original",s.versions?[pid]?.first?.package==before.package(pid) && s.bridgeOutbox==[iid])
        try ok("reset does not modify user copy or other built-in",s.package(copy.id)==before.package(copy.id) && s.instance(copyRow.id)==before.instance(copyRow.id) && s.package(otter.package.id)==before.package(otter.package.id))
        try s.resetFeatured(otter)
        try ok("otter reset retains chosen city",s.weatherStations?[otter.instance.id] == .hangzhou)
        let revised=try s.prepareBridge(iid,now:now),newPlan=try WidgetCodec.decodePlan(revised.data)
        try ok("automatic publication of reset leaves unrelated pending relay intact",s.pending==pendingOther)
        var same=s;_=try same.stageAndRequest(instanceID:iid,now:now)
        try same.resetFeatured(pig)
        try ok("reset invalidates only its own now-stale explicit pending relay",same.pending==nil)
        _=try cache.commit(revised.data,expectedSHA:revised.request.sha256,expectedInstance:iid,expectedRevision:newPlan.revision,expectedPublication:newPlan.publicationID)
        try ok("legacy placement accepts reset/edit as newer revision on same ID",try cache.display(instanceID:iid)?.plan==newPlan && newPlan.revision>1)
        try reject("fixed built-in cannot be deleted"){try s.removeComponent(pid)}
        try reject("cache refuses tombstone on built-in"){try cache.delete(instanceID:iid,revision:999)}
        try reject("bridge rejects built-in tombstone"){try LocalBridgeEnvelope(instanceID:iid,revision:999,sha256:WidgetCodec.sha256(Data()),data:nil,publicationID:nil).validate()}
        var wrongPackage=pig.package;wrongPackage.id=UUID()
        var wrongRow=s.instance(iid)!;wrongRow.packageID=wrongPackage.id
        let wrong=try WidgetCompiler.compile(package:wrongPackage,instance:wrongRow,globals:[:],component:[:],revision:newPlan.revision+1,publicationID:UUID(),createdAt:now)
        let forged=try WidgetCodec.encodePlan(wrong)
        try reject("reserved desktop ID cannot impersonate different package"){try LocalBridgeEnvelope(instanceID:iid,revision:wrong.revision,sha256:WidgetCodec.sha256(forged),data:forged,publicationID:wrong.publicationID).validate()}
        try reject("cache rejects wrong pair"){_=try cache.commit(forged,expectedSHA:WidgetCodec.sha256(forged),expectedInstance:iid,expectedRevision:wrong.revision,expectedPublication:wrong.publicationID)}
        var incomplete=s;incomplete.featuredCatalogVersion=nil
        try reject("reserved identities require successful migration marker"){try incomplete.validate()}
        var partial=s;partial.packages.removeAll{$0.id==pid}
        try reject("missing reserved component rejected"){try partial.validate()}
        try ok("reset and publication still satisfy complete state",try {try s.validate();return true}())
        print("EDITABLE BUILTIN / LEGACY UUID / CACHE: \(count) PASS")
    }
}
