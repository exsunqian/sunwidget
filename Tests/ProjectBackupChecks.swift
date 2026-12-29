import Foundation

@main struct ProjectBackupChecks {
    static var count=0
    static func ok(_ value:@autoclosure ()throws->Bool,_ label:String)throws{guard try value() else{fatalError(label)};count+=1}
    static func reject(_ label:String,_ work:()throws->Void){do{try work();fatalError(label)}catch{count+=1}}
    static func checkRecovery(_ root:URL)throws{
        // A valid old host file in the bounded recovery window. Repeated
        // regular segments make the node count large without large images.
        let shifts=(0..<8).map{LocalWorkSegment(start:480+$0*60,end:540+$0*60)}
        let first=try CivilDay(2026,1,1).midnight
        let days=try (0..<730).map{offset -> LocalWorkException in
            let day=try CivilDay(at:first.addingTimeInterval(Double(offset*86400)))
            return .init(date:day.description,working:true,regularSegments:shifts)
        }
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:shifts)],overrides:days)
        var source=HostState(instanceWorkProfiles:[:],singleComponentModel:true)
        for index in 0..<36{
            var p=WidgetCompiler.example()
            p.name="Recovery-\(index)"
            p.template.kind = .composition
            p.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
            let row=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
            source.packages.append(p);source.instances.append(row)
            source.instanceWorkProfiles?[row.id]=profile
        }
        try AtomicFiles.directory(root)
        let file=root.appendingPathComponent("host-state.json")
        let raw=try WidgetCodec.encoder().encode(source)
        try raw.write(to:file)
        let disk=HostDiskStore(root:root)
        let loaded=try disk.loadWithStatus()
        try ok(loaded.requiresReduction,"large valid fixture loaded in recovery mode")
        let vault=BackupVault(root:root.appendingPathComponent("vault"))
        let archive=try ProjectArchive.capture(loaded.state,only:nil,privacy:.privateLocal)
        let bytes=try archive.data()
        let slot=try vault.save(bytes)
        let recovered=try ProjectArchive.readForRestore(vault.read(slot),localPrivate:true)
        try ok(recovered.needsSelection && recovered.archive==archive,"large private vault roundtrip")
        reject("large file cannot enter external path"){_=try ProjectArchive.read(bytes,localPrivate:false)}
        reject("normal write cap unchanged"){try disk.save(source)}
        reject("failed verification"){_=try vault.save(Data([0]))}
        try ok(try vault.entries()==[slot],"failed verification keeps prior backup only")
        try ok(try Data(contentsOf:file)==raw,"original host file unchanged")
        let row=source.instances[5]
        let single=try recovered.archive.component(row.packageID)
        try ok(single.shared==nil && single.scope == .component,"no shared values in a partial restore")
        reject("no substitution for missing component"){_=try recovered.archive.component(UUID())}
        let destination=HostDiskStore(root:root.appendingPathComponent("restored"))
        let empty=HostState(singleComponentModel:true)
        let restored=try single.preview(empty).apply(to:empty)
        try destination.save(restored)
        let reopened=try destination.load()
        try ok(reopened.instances==[row] && reopened.instanceWorkProfiles?[row.id]==profile,"restore one complete component to disk")
    }

    static func checkPending()throws{
        var base=HostState.initial()
        base.singleComponentModel=true
        base.globalValues["common.accent"] = .hexColor("#112233")
        let schedule=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:1080)])])
        base.sharedWorkProfile=schedule
        let archive=try ProjectArchive.capture(base,only:nil,privacy:.privateLocal)
        let now=try CivilDay(2026,12,29).midnight
        for change in ["accent","work","overridden"] {
            var current=base
            let id=UUID()
            var p=WidgetCompiler.example()
            p.template.kind = .composition
            p.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
            try HostCommand.importPackage(p,instanceID:id).apply(to:&current)
            if change=="accent"{current.globalValues["common.accent"] = .hexColor("#CC0000")}
            else{current.sharedWorkProfile=nil}
            if change=="overridden"{current.instanceWorkProfiles=[id:schedule]}
            // Staging after preview must also be checked at commit time.
            let preview=try archive.preview(current)
            let old=try current.stageAndRequest(instanceID:id,now:now)
            var restored=try preview.apply(to:current)
            let retry=try restored.stageAndRequest(instanceID:id,now:now)
            let plan=try WidgetCodec.decodePlan(retry.data)
            try ok(plan.accent=="#112233" && plan.composition?.workReadout?.days.first?.shifts.first?.start==540,"fresh inherited values "+change)
            try ok((retry==old)==(change=="overridden"),"reuse only unaffected pending data "+change)
        }
    }

    static func main()throws{
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer{try? FileManager.default.removeItem(at:dir)}
        let disk=HostDiskStore(root:dir)
        try checkPending()
        try checkRecovery(dir.appendingPathComponent("recovery"))
        // Only synthetic values; never copy an installed host-state or simulator data.
        let defs=try BuiltinCatalog.editableDefaults(resourceDirectory:URL(fileURLWithPath:"App/Resources"))
        var p=defs.first{$0.package.template.composition?.modules.contains(where:{$0.kind == .earnedToday})==true}!.package
        p.id=UUID();p.name="QA-design"
        let r=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:7)
        var old=HostState(packages:[p],instances:[r]);old.privateMonthlyPay=[r.id:"1234.56"]
        try disk.save(old)
        let s=try disk.load()
        try ok(s.singleComponentModel==true && s.instances[0].id==r.id,"legacy migration")
        var full=s;full.userGlobals=[.init(key:"test",label:"SYNTHETIC_ONLY",value:.string("PRIVATE_TEST_VALUE"))]
        let archive=try ProjectArchive.capture(full,only:nil,privacy:.designs),data=try archive.data()
        let safe=String(decoding:data,as:UTF8.self)
        try ok(!safe.contains("1234.56") && !safe.contains("PRIVATE_TEST_VALUE") && !safe.contains("bridgeOutbox"),"privacy allowlist")
        let safeRead=try ProjectArchive.read(data,localPrivate:false)
        let personal=try ProjectArchive.capture(full,only:nil,privacy:.privateLocal),bytes=try personal.data()
        reject("private data cannot enter public import"){_=try ProjectArchive.read(bytes,localPrivate:false)}
        let vault=BackupVault(root:dir.appendingPathComponent("vault"))
        let stored=try vault.save(bytes)
        try ok(try vault.entries()==[stored],"vault list")
        let local=try ProjectArchive.read(vault.read(stored),localPrivate:true)
        try ok(try !ProjectArchive.readForRestore(bytes,localPrivate:true).needsSelection,"normal project restores without selection")
        try ok(local==personal,"full archive roundtrip")
        var dest=HostState();dest.singleComponentModel=true
        let pre=try local.preview(dest)
        try ok(pre.adds==1 && pre.updates==0 && dest.instances.isEmpty,"preview never writes")
        let restored=try pre.apply(to:dest)
        try ok(restored.instance(r.id)?.packageID==p.id && restored.privateMonthlyPay==full.privateMonthlyPay && restored.userGlobals==full.userGlobals,"identity and personal inputs preserved")
        try ok(restored.instances[0].revision==0 && restored.bridgeOutbox==[r.id],"no receipt replay")
        var existing=restored;existing.privateMonthlyPay?[r.id]="2345.67"
        let preview=try safeRead.preview(existing),updated=try preview.apply(to:existing)
        try ok(updated.privateMonthlyPay==existing.privateMonthlyPay,"portable restore never erases current private values")
        var changed=existing; changed.privateMonthlyPay?[r.id]="3333.33"
        reject("stale preview"){_=try preview.apply(to:changed)}
        let scoped=try ProjectArchive.capture(full,only:p.id,privacy:.privateLocal)
        try ok(scoped.scope == .component && scoped.shared==nil && scoped.items.count==1,"one-component private scope")
        var corrupt=data;corrupt[corrupt.count-1]^=1
        reject("checksum"){_=try ProjectArchive.read(corrupt,localPrivate:false)}
        reject("truncated"){_=try ProjectArchive.read(data.prefix(12),localPrivate:false)}
        reject("size bound"){_=try ProjectArchive.read(Data(repeating:0,count:ProjectArchive.limit+1),localPrivate:false)}
        // The digest alone is not proof of safety: valid hashes around invalid JSON must fail.
        let payload=String(decoding:data.dropFirst("SUNWIDGET-BACKUP/1\n".utf8.count+65),as:UTF8.self)
        func wrapped(_ text:String)->Data{
            let body=Data(text.utf8)
            return Data(("SUNWIDGET-BACKUP/1\n"+WidgetCodec.sha256(body)+"\n").utf8)+body
        }
        reject("duplicate JSON field even with valid digest"){_=try ProjectArchive.read(wrapped("{\"format\":\"SunWidgetProject\","+String(payload.dropFirst())),localPrivate:false)}
        reject("extra JSON tokens"){_=try ProjectArchive.read(wrapped(payload+"{}"),localPrivate:false)}
        let duplicate=ProjectArchive(format:archive.format,version:1,scope:.project,privacy:.designs,items:archive.items+archive.items,shared:nil)
        reject("duplicate ID"){_=try ProjectArchive.read(duplicate.data(),localPrivate:false)}
        let future=ProjectArchive(format:archive.format,version:2,scope:.project,privacy:.designs,items:archive.items,shared:nil)
        reject("unknown schema"){_=try ProjectArchive.read(future.data(),localPrivate:false)}
        dest.deletedComponents=[r.id:2]
        reject("outstanding deletion"){_=try archive.preview(dest)}
        let copied=try scoped.asNewComponent(in:dest)
        let restoredAsCopy=try copied.preview(dest).apply(to:dest)
        try ok(restoredAsCopy.instances.first?.id != r.id && restoredAsCopy.packages.first?.id != p.id && restoredAsCopy.deletedComponents==dest.deletedComponents,"explicit copy never resurrects deleted ID")
        try ok(restoredAsCopy.privateMonthlyPay?.values.first=="1234.56","explicit private copy retains configured inputs")
        reject("project cannot be silently reidentified"){_=try local.asNewComponent(in:dest)}
        let baseline=try disk.load();var clash=baseline;clash.instances[0].id=UUID();clash.privateMonthlyPay=nil
        reject("ID conflict"){_=try archive.preview(clash)}
        try ok(try disk.load()==baseline,"failed preview no disk changes")
        var different=baseline;different.packages[0].name="Newer";different.instances[0].name="Newer";different.instances[0].revision=121
        let one=try archive.preview(different).apply(to:different)
        try ok(one.packages[0].version>different.packages[0].version && one.instances[0].revision==121,"restore never goes back in revision/version")
        try ok(try archive.preview(one).apply(to:one).packages[0].version==one.packages[0].version,"idempotent design import")
        let diagnostic=try WidgetCodec.encoder().encode(BackupDiagnostic(full))
        let object=try JSONSerialization.jsonObject(with:diagnostic) as! [String:Any]
        try ok(Set(object.keys)==["format","components","queued","hostSent","pendingRemovals"],"fixed diagnostics fields only")
        let builtins=HostDiskStore(root:dir.appendingPathComponent("fresh"),featuredDefaults:defs)
        let all=try builtins.load(),builtArchive=try ProjectArchive.capture(all,only:nil,privacy:.designs)
        try ok(try builtArchive.preview(all).updates==3,"three fixed built-ins replaced in place without duplication")
        var colliding=all;var sameName=WidgetCompiler.example();sameName.id=UUID();sameName.name=p.name
        colliding.packages.append(sameName);colliding.instances.append(.init(id:UUID(),packageID:sameName.id,name:p.name,overrides:[:],customDefinitions:[],revision:0))
        reject("same display name on different IDs cannot overwrite a user's component"){_=try archive.preview(colliding)}
        var coexist=all;let beforeIDs=coexist.instances.map(\.id);let proposed=try scoped.preview(coexist)
        coexist=try proposed.apply(to:coexist)
        try ok(coexist.instances.count==4 && beforeIDs.allSatisfy{coexist.instance($0) != nil},"unlisted components survive")
        try builtins.save(coexist);try ok(try builtins.load()==coexist,"restored state passes real host disk reload")
        for _ in 0..<7{_=try vault.save(bytes)}
        reject("backup quota refuses to overwrite older snapshots"){_=try vault.save(bytes)}
        try ok(try vault.read(stored)==bytes,"first slot unchanged when full")
        for item in try vault.entries() where item != stored{try vault.remove(item)}
        try vault.remove(stored);try ok(try vault.entries().isEmpty,"private archive delete")
        try ok(try disk.load()==baseline,"private archive delete does not modify live state")
        let file=dir.appendingPathComponent("host-state.json"),before=try Data(contentsOf:file)
        var invalid=baseline;invalid.instances.append(baseline.instances[0])
        reject("real disk precommit refuses invalid restored state"){try disk.save(invalid)}
        try ok(try Data(contentsOf:file)==before,"original host-state bytes unchanged after refused write")
        try ok(try disk.load()==baseline,"original persisted state readable after failure")
        // Build35 crossover: portable design retains geometry; meaningful user
        // records belong to the private vault, not to exported template JSON.
        let time=Date(timeIntervalSince1970:1_798_236_000),zone=TimeZone(secondsFromGMT:8*3600)!
        for theme in PracticalTheme.allCases {
            let design=theme.make(name:"Synthetic-"+theme.label)
            var row=InstanceRecord(id:UUID(),packageID:design.id,name:design.name,overrides:[:],customDefinitions:[],revision:0)
            let defaults=Dictionary(uniqueKeysWithValues:WidgetCompiler.resolve(package:design,instance:row,globals:[:],component:[:]).map{($0.id,$0.value)})
            let action:PracticalTheme.Action
            switch theme{case .counter:action = .step(1);case .checklist:action = .add("SYNTHETIC_PRIVATE_ENTRY");case .habit:action = .markToday}
            row.overrides=try theme.delta(action,values:defaults,at:time,zone:zone)
            try ok(!row.overrides.isEmpty,"synthetic data exists")
            var source=HostState(packages:[design],instances:[row]);source.singleComponentModel=true
            var empty=HostState();empty.singleComponentModel=true
            for flavor in [ProjectArchive.Privacy.designs,.privateLocal] {
                let file=try ProjectArchive.capture(source,only:design.id,privacy:flavor).data()
                let input=try ProjectArchive.read(file,localPrivate:flavor == .privateLocal)
                let after=try input.preview(empty).apply(to:empty)
                try ok(after.instance(row.id)?.overrides==(flavor == .privateLocal ? row.overrides:[:]),"archive must distinguish design from records")
                try ok(after.package(design.id).flatMap(PracticalTheme.match)==theme,"template remains recognizable after restore")
            }
        }
        var aligned=WidgetCompiler.example();aligned.id=UUID();aligned.poster=nil
        var symbol=ModuleSpec.example(kind:.symbol);symbol.alignment = .trailing
        aligned.template.kind = .composition;aligned.template.composition = .init(modules:[symbol])
        let row=InstanceRecord(id:UUID(),packageID:aligned.id,name:aligned.name,overrides:[:],customDefinitions:[],revision:0)
        var source=HostState(packages:[aligned],instances:[row]);source.singleComponentModel=true
        var empty=HostState();empty.singleComponentModel=true
        let raw=try ProjectArchive.capture(source,only:aligned.id,privacy:.designs).data()
        let result=try ProjectArchive.read(raw,localPrivate:false).preview(empty).apply(to:empty)
        let packet=try result.package(aligned.id).map{try WidgetCodec.decodePackage(WidgetCodec.encodePackage($0))}
        try ok(packet?.template.composition?.modules.first?.alignment == .trailing,"portable backup retains workbench alignment")
        print("Project backup: \(count) checks passed (synthetic data only)")
    }
}
