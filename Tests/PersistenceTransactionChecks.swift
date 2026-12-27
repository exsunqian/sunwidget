import Foundation
@main enum PersistenceTransactionChecks {
    static var tests=0
    static func ok(_ label:String,_ check: @autoclosure () throws -> Bool) rethrows {
        let passed=try check();precondition(passed,label);tests+=1;print("PASS",label)
    }
    static func reject(_ label:String,_ f:()throws->Void){
        do{try f();fatalError("FAIL "+label)}catch{tests+=1;print("PASS",label)}
    }
    static func bigFixture()throws->HostState {
        var state=HostState();state.singleComponentModel=true
        let start=try CivilDay(2026,1,1)
        let segments=(0..<8).map{LocalWorkSegment(start:330+$0*60,end:360+$0*60)}
        let overrides=try (0..<500).map{offset -> LocalWorkException in
            let date=CivilDay.calendar.date(byAdding:.day,value:offset,to:start.midnight)!
            return .init(date:try CivilDay(at:date).description,working:true,regularSegments:segments)
        }
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:segments)],overrides:overrides)
        state.instanceWorkProfiles=[:]
        for index in 0..<52 {
            var pkg=WidgetCompiler.example();pkg.id=UUID();pkg.name="synthetic budget \(index)";pkg.template.kind = .composition
            pkg.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
            let row=InstanceRecord(id:UUID(),packageID:pkg.id,name:pkg.name,overrides:[:],customDefinitions:[],revision:0)
            state.packages.append(pkg);state.instances.append(row);state.instanceWorkProfiles?[row.id]=profile
        }
        try state.validate()
        return state
    }
    static func main()throws {
        let fm=FileManager.default
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        precondition(!fm.fileExists(atPath:root.path),"isolated fresh directory required")
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:root)}
        let disk=HostDiskStore(root:root.appendingPathComponent("host"))
        let file=disk.root.appendingPathComponent("host-state.json")
        let empty=try disk.load();let emptyBytes=try Data(contentsOf:file)
        let big=try bigFixture();let bytes=try WidgetCodec.encoder().encode(big)
        let count=try WidgetCodec.inspectJSON(bytes,maxNodes:HostDiskStore.recoveryNodeLimit)
        print("repro profiles=52 overrides=500 segments=8 bytes=\(bytes.count) nodes=\(count)")
        ok("valid schema exceeds write-node gate but not file budget",count>HostDiskStore.writeNodeLimit && bytes.count<HostLimits.maxHostStateBytes)
        reject("oversized valid-state save rejects"){try disk.save(big)}
        try ok("old bytes intact after rejected save",Data(contentsOf:file)==emptyBytes)
        // Manufacture the legacy bytes intentionally (old version could save
        // them but its normal loader could not read them). No production roots.
        try bytes.write(to:file,options:.atomic)
        let loaded=try disk.loadWithStatus()
        ok("bounded old-state recovery retains all rows",loaded.requiresReduction && loaded.state==big)
        try ok("catalog accessible for recovered legacy state",disk.readConfigurationCatalog().count==52)
        try ok("legacy recovery does not rewrite bytes",Data(contentsOf:file)==bytes)
        var reduced=loaded.state
        let first=reduced.instances[0]
        reduced.instanceWorkProfiles?.removeValue(forKey:first.id)
        let firstCount=try WidgetCodec.inspectJSON(WidgetCodec.encoder().encode(reduced),maxNodes:HostDiskStore.recoveryNodeLimit)
        ok("first reduction remains above ordinary gate",firstCount>HostDiskStore.writeNodeLimit)
        reject("ordinary/background save cannot use recovery gate"){try disk.save(reduced)}
        try ok("failed ordinary save preserves oversized original",Data(contentsOf:file)==bytes)
        try ok("explicit monotonic partial reduction can safely write",disk.save(reduced,allowLegacyReduction:true))
        try ok("partial reduction cold-loads full state and stays recovery mode",disk.loadWithStatus().requiresReduction && disk.load()==reduced)
        let partialBytes=try Data(contentsOf:file)
        reject("recovery forbids re-expansion"){try disk.save(big,allowLegacyReduction:true)}
        reject("recovery forbids no-op reserialization"){try disk.save(reduced,allowLegacyReduction:true)}
        try ok("rejected recovery edits preserve original partial bytes",Data(contentsOf:file)==partialBytes)
        for r in reduced.instances.prefix(6).dropFirst(){reduced.instanceWorkProfiles?.removeValue(forKey:r.id)}
        try disk.save(reduced,allowLegacyReduction:true)
        try ok("explicit reduction returns strict readable state",disk.loadWithStatus().requiresReduction==false && disk.load()==reduced)
        var p=WidgetCompiler.example()
        p.name="bound countdown"
        p.template.kind = .composition
        let target=ParameterDefinition(id:"demo.target",key:"target",label:"目标",type:.text,defaultValue:.string("2030-01-01T00:00:00Z"),allowsGlobal:true,constraint:.init())
        p.parameters.append(target)
        p.template.composition = .init(modules:[.init(kind:.countdown,value:.init(parameterID:target.id,fallback:target.defaultValue))])
        let row=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        var good=HostState();good.singleComponentModel=true;good.packages=[p];good.instances=[row]
        try good.validateRenderableChanges(from:empty)
        try disk.save(good);let before=try Data(contentsOf:file)
        var bad=good;bad.globalValues[target.id] = .string("not-a-countdown")
        try bad.validate() // structural validation alone accepts this global value
        reject("resolved invalid countdown blocked before commit"){try bad.validateRenderableChanges(from:good)}
        try ok("failed compile has no storage changes",Data(contentsOf:file)==before && disk.load()==good)
        // The old declaration can be invalid at render time without blocking an unrelated edit.
        var unrelated=bad;unrelated.selected=row.id
        try unrelated.validateRenderableChanges(from:bad)
        ok("unrelated selection does not recompile old invalid plan",unrelated.affectedRenderIDs(from:bad).isEmpty)
        // Renderer footer limit is stricter than the unrestricted text value.
        // Reproduce the historical structurally-valid but unpublishable edit.
        var footerState=good;footerState.packages[0].template.footer = .init(parameterID:nil,fallback:.string(String(repeating:"x",count:100)))
        try footerState.validateRenderableChanges(from:good)
        var oversizedFooter=footerState;oversizedFooter.packages[0].template.footer = .init(parameterID:nil,fallback:.string(String(repeating:"x",count:101)))
        reject("101 UTF-8 footer characters fail publication preflight"){try oversizedFooter.validateRenderableChanges(from:footerState)}
        var fixed=bad;fixed.globalValues[target.id] = .string("2030-02-02T00:00:00Z")
        try fixed.validateRenderableChanges(from:bad)
        ok("valid repair compiles and marks only affected",fixed.affectedRenderIDs(from:bad)==[row.id])
        // A gradient-only reference used to be omitted from bridge dependencies.
        var q=WidgetCompiler.example();q.name="gradient"
        q.template.kind = .composition
        q.template.background = .init(parameterID:nil,fallback:.hexColor("#263139"))
        let colors=ParameterDefinition(id:"demo.gradient",key:"gradientColor",label:"渐变",type:.color,defaultValue:.hexColor("#224466"),allowsGlobal:true,constraint:.init())
        q.parameters.append(colors)
        q.template.composition = .init(appearance:.init(gradient:[.init(parameterID:colors.id,fallback:colors.defaultValue),.init(parameterID:nil,fallback:.hexColor("#AACCFF"))]),modules:[.init(kind:.text,value:.init(parameterID:nil,fallback:.string("gradient-only")))])
        var gradient=HostState();gradient.singleComponentModel=true
        let gRow=InstanceRecord(id:UUID(),packageID:q.id,name:q.name,overrides:[:],customDefinitions:[],revision:0)
        gradient.packages=[q];gradient.instances=[gRow];gradient.bridgeOutbox=[]
        let prev=gradient
        let entry=UserGlobalParameter(key:colors.key,label:"全局渐变",value:.hexColor("#334455"))
        try gradient.saveUserGlobal(entry)
        ok("gradient-only reference reported as adopted",gradient.usage(of:entry).used==1)
        try gradient.validateRenderableChanges(from:prev)
        gradient.markBridgeChanges(from:prev)
        ok("gradient-only global change enqueued",gradient.bridgeOutbox==[gRow.id])
        let staged=try gradient.prepareBridge(gRow.id)
        try ok("actual render gradient resolves new value",WidgetCodec.decodePlan(staged.data).composition?.gradient==["#334455","#AACCFF"])
        var overridden=prev;overridden.instances[0].overrides[colors.id] = .hexColor("#112233")
        let prior=overridden;try overridden.saveUserGlobal(entry)
        overridden.markBridgeChanges(from:prior)
        ok("instance override excludes global-only publication",overridden.bridgeOutbox?.isEmpty==true)
        // P2-13 safe portion: shared schedule changes do not republish non-work
        // modules or components with a private override.
        var work1=WidgetCompiler.example();work1.name="work inherits";work1.template.kind = .composition
        work1.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
        var work2=work1;work2.id=UUID();work2.name="work override"
        var staticCard=WidgetCompiler.example();staticCard.name="nonwork"
        let a=InstanceRecord(id:UUID(),packageID:work1.id,name:work1.name,overrides:[:],customDefinitions:[],revision:0)
        let b=InstanceRecord(id:UUID(),packageID:work2.id,name:work2.name,overrides:[:],customDefinitions:[],revision:0)
        let c=InstanceRecord(id:UUID(),packageID:staticCard.id,name:staticCard.name,overrides:[:],customDefinitions:[],revision:0)
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:510,end:1020)])])
        var schedules=HostState();schedules.singleComponentModel=true
        schedules.packages=[work1,work2,staticCard];schedules.instances=[a,b,c];schedules.sharedWorkProfile=profile
        schedules.instanceWorkProfiles=[b.id:profile];schedules.bridgeOutbox=[]
        let initialSchedules=schedules
        schedules.sharedWorkProfile?.weekdays.append(6)
        schedules.markBridgeChanges(from:initialSchedules)
        ok("shared work edit affects only actively inheriting work widget",schedules.bridgeOutbox==[a.id])
        try schedules.validateRenderableChanges(from:initialSchedules)
        // P2-04 risk was reported against legacy user field IDs colliding
        // with new built-ins. Real shipped defaults deliberately opt out.
        let assets=URL(fileURLWithPath:"App/Resources",isDirectory:true)
        let defaults=try BuiltinCatalog.editableDefaults(resourceDirectory:assets)
        ok("all shipped default declarations are local, not globally bound",defaults.count==3 && defaults.allSatisfy{!$0.package.parameters.contains(where:{$0.allowsGlobal})})
        var legacy=HostState();var legacyPackage=WidgetCompiler.example();legacyPackage.name="old competing global ID"
        legacyPackage.parameters.append(.init(id:"pet.paper",key:"oldpaper",label:"旧局部语义",type:.text,defaultValue:.string("default"),allowsGlobal:true,constraint:.init(maxLength:50)))
        let legacyRow=InstanceRecord(id:UUID(),packageID:legacyPackage.id,name:legacyPackage.name,overrides:[:],customDefinitions:[],revision:2)
        legacy.packages=[legacyPackage];legacy.instances=[legacyRow];legacy.globalValues=["pet.paper":.string("kept-original")];legacy.selected=legacyRow.id
        let migrationDisk=HostDiskStore(root:root.appendingPathComponent("migration"),featuredDefaults:defaults)
        try migrationDisk.save(legacy)
        let migrated=try migrationDisk.load()
        ok("legacy overlapping but incompatible field ID survives featured migration",migrated.instances.count==4 && migrated.instance(legacyRow.id)?.packageID==legacyPackage.id && migrated.selected==legacyRow.id && migrated.globalValues["pet.paper"] == .string("kept-original"))
        print("PASS \(tests) persistence transaction checks")
    }
}
