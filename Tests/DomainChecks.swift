import Foundation

@main struct DomainChecks {
    static var passed=0
    static var failed=0
    static func check(_ title:String,_ condition:@autoclosure () throws->Bool) {
        do {if try condition(){passed+=1;print("PASS \(title)")}else{failed+=1;print("FAIL \(title)")}}
        catch{failed+=1;print("FAIL \(title): \(error)")}
    }
    static func reject(_ title:String,_ body:()throws->Void){
        do{try body();failed+=1;print("FAIL \(title): unexpectedly accepted")}
        catch{passed+=1;print("PASS \(title)")}
    }
    // Codable secondsSince1970 can round the sub-microsecond portion of a
    // Foundation Date. Verify receipt identity and exact bytes/digest, and
    // compare persisted receipt time within one microsecond separately.
    static func sameReceipt(_ a:PublishedReceipt?,_ b:PublishedReceipt)->Bool{
        guard let a else{return false}
        return a.instanceID==b.instanceID && a.revision==b.revision &&
            a.publicationID==b.publicationID && a.sha256==b.sha256 &&
            a.byteCount==b.byteCount && abs(a.receivedAt.timeIntervalSince(b.receivedAt))<0.000001
    }
    static func main()throws {
        let fm=FileManager.default
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        guard !fm.fileExists(atPath:root.path) else{fatalError("Use a fresh isolated test directory")}
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        let disk=HostDiskStore(root:root.appendingPathComponent("host"))
        let cache=PlanCache(root:root.appendingPathComponent("cache"))
        let empty=try disk.load()
        check("first-run has no unsolicited examples",empty.packages.isEmpty && empty.instances.isEmpty && empty.selected==nil)
        check("empty first-run persisted",try disk.load()==empty)
        let state=HostState.initial()
        try disk.save(state)
        let migratedSeed=try disk.load()
        check("existing seeded declaration and original widget identity retained",migratedSeed.package(state.packages[0].id)==state.packages[0] && migratedSeed.instances==state.instances && migratedSeed.singleComponentModel==true)
        let pkg=state.packages[0]
        var a=state.instances[0]
        var b=InstanceRecord(id:UUID(),packageID:pkg.id,name:"B",overrides:[:],customDefinitions:[],revision:0)
        let date=Date(timeIntervalSince1970:1_800_000_000)
        func make(_ i:InstanceRecord,_ rev:Int,globals:[String:ParameterValue]=[:],comp:[String:ParameterValue]=[:])throws->(RenderPlan,Data) {
            let p=try WidgetCompiler.compile(package:pkg,instance:i,globals:globals,component:comp,revision:rev,publicationID:UUID(),createdAt:date)
            return (p,try WidgetCodec.encodePlan(p))
        }
        func commit(_ p:RenderPlan,_ data:Data)throws->PublishedReceipt{
            try cache.commit(data,expectedSHA:WidgetCodec.sha256(data),expectedInstance:p.instanceID,expectedRevision:p.revision,expectedPublication:p.publicationID)
        }
        let global=["common.accent":ParameterValue.hexColor("#223344")]
        let component=["common.headline":ParameterValue.string("组件"),"common.accent":.hexColor("#334455")]
        a.overrides["common.headline"] = .string("独立A")
        a.overrides["common.accent"] = .hexColor("#446677")
        b.overrides["rain.animated"] = .flag(false)
        let a1=try make(a,1,globals:global,comp:component)
        let b1=try make(b,1,globals:global,comp:component)
        check("legacy ordinary widget kind unchanged",DesktopMaterial.ordinary.kind(base:"base")=="base")
        check("three distinct material kinds",Set(DesktopMaterial.allCases.map{$0.kind(base:"base")}).count==3)
        let host=PersonalGlassPolicy.host,kind=PersonalGlassPolicy.baseKind,widget=host+".widget"
        let allowedOS=OperatingSystemVersion(majorVersion:27,minorVersion:3,patchVersion:0)
        func enabled(_ bundle:String=widget,_ hostID:String=host,_ selectedKind:String=kind,_ os:OperatingSystemVersion=allowedOS,_ optIn:Bool=true)->Bool{
            PersonalGlassPolicy.authorized(hostID:hostID,kind:selectedKind,processID:bundle,widget:true,os:os,optIn:optIn)
        }
        check("opt-in exact personal host+widget kind allow",enabled() && PersonalGlassPolicy.authorized(hostID:host,kind:kind,processID:host,widget:false,os:allowedOS,optIn:true))
        check("reject default compile policy",!enabled(widget,host,kind,allowedOS,false))
        check("reject wrong bundle/host/kind",!enabled("com.example.sunwidget.widget") && !enabled(widget,"com.example.sunwidget") && !enabled(widget,host,"other.render"))
        check("reject older and changed OS",!enabled(widget,host,kind,.init(majorVersion:27,minorVersion:2,patchVersion:0)) && !enabled(widget,host,kind,.init(majorVersion:27,minorVersion:3,patchVersion:1)))
        check("ordinary exact kind remains old 0.7",DesktopMaterial.ordinary.kind(base:kind)=="com.example.glassdescriptorlab.device20261226.sunwidget07.render")
        for material in [DesktopMaterial.clear,.refractive]{
            check("authorized exact verified readback "+material.title,PersonalGlassPolicy.verified(material,authorized:true,abi:true,readback:material.rawValue)==material)
            check("wrong readback/ABI/identity fail ordinary "+material.title,
                PersonalGlassPolicy.verified(material,authorized:true,abi:true,readback:0) == .ordinary &&
                PersonalGlassPolicy.verified(material,authorized:true,abi:false,readback:material.rawValue) == .ordinary &&
                PersonalGlassPolicy.verified(material,authorized:false,abi:true,readback:material.rawValue) == .ordinary)
        }
        check("normal ordinary unaffected by private verification",PersonalGlassPolicy.verified(.ordinary,authorized:true,abi:true,readback:2) == .ordinary)
        check("personal ordinary keeps color and does not inherit old system surface",PersonalGlassPolicy.ordinaryPreference(explicit:nil,component:.system,personalThreeKinds:true) == .ordinary)
        check("public old style inheritance preserved",PersonalGlassPolicy.ordinaryPreference(explicit:nil,component:.system,personalThreeKinds:false) == .system)
        check("hidden explicit old system choice no longer suppresses App color in three kinds",PersonalGlassPolicy.ordinaryPreference(explicit:.system,component:.ordinary,personalThreeKinds:true) == .ordinary)

        check("normalize RGB",DesktopMaterial.rgb(" ab12EF ")=="#AB12EF")
        check("handle valid opaque black",DesktopMaterial.rgb("#000000")=="#000000")
        for value in ["12345","22CC11FF","#xyzxyz","#ABA","＃123456","1234567",""] {
            check("reject invalid color "+value,DesktopMaterial.rgb(value)==nil)
        }
        check("absent or invalid colors preserve byte-identical plan",try WidgetCodec.encodePlan(a1.0.withDesktopBackground("bad"))==a1.1)
        let custom=a1.0.withDesktopBackground("Fa207e")
        check("custom color stored only in presentation copy",custom.background=="#FA207E" && a1.0.background != custom.background && custom.withDesktopBackground(a1.0.background)==a1.0)
        for (n,expected) in [(2,"Pig"),(3,"Penguin"),(4,"Otter")] {
            check("reserved animal foreground "+expected,BuiltinCatalog.foregroundAsset(UUID(uuidString:"B7200000-0000-4000-8000-00000000000"+String(n))!)==expected)
        }
        check("unknown imported artwork is not substituted",BuiltinCatalog.foregroundAsset(UUID())==nil)
        check("no motion for absent or custom art",NativePetSpecies.legacyPoster(nil)==nil && NativePetSpecies.curatedImage(Data([1,2,3]))==nil)
        check("salary pet follows actual work state",NativePetSpecies.pig.workMotion(kind:.earnedToday,working:true,resting:false) && !NativePetSpecies.pig.workMotion(kind:.earnedToday,working:false,resting:true))
        check("countdown pet can animate during break",NativePetSpecies.penguin.workMotion(kind:.offDutyCountdown,working:false,resting:true))
        check("no work-rain false interpretation",!NativePetSpecies.otter.workMotion(kind:.earnedToday,working:true,resting:false))
        check("legacy penguin resting uses real game action",NativePetSpecies.penguin.legacyAction(title:"放松时间",metric:"下班啦",subtitle:"游戏和休息") == .penguinRest)
        check("legacy penguin sleeping is not gaming",NativePetSpecies.penguin.legacyAction(title:"睡觉",metric:"已下班",subtitle:"休息")==nil)
        check("legacy penguin work uses stepping, not gaming",NativePetSpecies.penguin.legacyAction(title:"距离下班",metric:"01:25:00",subtitle:"工作中")==NativePetAction.penguinStep)
        for phase in [WorkPhase.beforeWork,.onBreak,.afterWork,.dayOff] {
            check("real rest game phase "+phase.rawValue,NativePetSpecies.penguin.workAction(kind:.offDutyCountdown,phase:phase)==NativePetAction.penguinRest)
        }
        check("real working penguin steps",NativePetSpecies.penguin.workAction(kind:.offDutyCountdown,phase:.working)==NativePetAction.penguinStep)
        let monday=try CivilDay(2026,12,28)
        let readout=WorkReadout(start:monday.description,days:[.init(date:monday.description,
            shifts:[.init(start:510,end:690),.init(start:810,end:1020)],dailyEstimate:nil)],salaryEnabled:false)
        let boundaryDates=NativePetTimeline.upcoming(readout,after:monday.midnight.addingTimeInterval(9*3600))
        check("penguin plans actual lunch and end boundary",Array(boundaryDates.prefix(3))==[11.5,13.5,17.0].map{monday.midnight.addingTimeInterval($0*3600)})
        check("scheduled lunch and afterwork use rest, noon return steps",Array(boundaryDates.prefix(3)).map{
            NativePetSpecies.penguin.workAction(kind:.offDutyCountdown,phase:readout.reading(at:$0)?.phase)}==[.penguinRest,.penguinStep,.penguinRest])
        check("unknown work profile not fabricated",NativePetSpecies.penguin.workAction(kind:.offDutyCountdown,phase:nil)==nil && NativePetSpecies.penguin.workAction(kind:.offDutyCountdown,phase:.unknown)==nil)
        check("read-only known card uses twelve point safe footer",NativePetChrome.footerInset(wide:false,hasControls:false,hasIssue:false)==12)
        check("small sync button gets 26 point safe footer",NativePetChrome.footerInset(wide:false,hasControls:true,hasIssue:false)==26)
        check("small sync with message reserves 38 points",NativePetChrome.footerInset(wide:false,hasControls:true,hasIssue:true)==38)
        check("wide footer stays in data column",NativePetChrome.footerInset(wide:true,hasControls:true,hasIssue:true)==12)
        for (cw,ch,rw,rh,footer) in [(169.0,169.0,169.0,130.0,12.0),(344.0,169.0,185.0,169.0,12.0),(169.0,169.0,169.0,126.0,26.0),(169.0,169.0,169.0,126.0,38.0),(153.0,153.0,153.0,117.0,12.0)] {
            for action in NativePetAction.allCases {
                let fit=NativePetStagePlacement.fit(action,canvasW:cw,canvasH:ch,regionW:rw,regionH:rh,bottomInset:footer)!
                check("all source pixels safe "+action.rawValue+" "+String(cw)+" "+String(footer),
                      fit.visible.left>=3 && fit.visible.right<=rw-3 && fit.visible.top>=2.99 && fit.visible.bottom<=rh-footer+0.001)
                check("shared absolute bottom "+action.rawValue+" "+String(cw),abs(fit.baseline-(rh-footer))<0.001)
                check("stage never stretched "+action.rawValue+" "+String(cw),fit.stage>20 && fit.stage<=240)
            }
        }
        check("unknown composition geometry unchanged",PetSceneGeometry.fit(width:169,height:143)==PetSceneGeometry.fit(width:169,height:143,nativeMotion:false))
        check("native geometry reserves larger actor area",PetSceneGeometry.fit(width:169,height:143,nativeMotion:true)!.illustration.height>PetSceneGeometry.fit(width:169,height:143)!.illustration.height)
        check("legacy penguin explicit countdown compatible",NativePetSpecies.penguin.legacyMotion(title:"距离下班",metric:"01:25:00",subtitle:"工作中"))
        check("legacy pig no fake accumulation during rest",!NativePetSpecies.pig.legacyMotion(title:"今日工资",metric:"¥ 100",subtitle:"休息日"))
        check("weather respects explicit condition",NativePetSpecies.otter.weatherIsRain("小雨 · 体感5°") && !NativePetSpecies.otter.weatherIsRain("晴 · 无雨"))
        let res=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("App/Resources")
        for (name,species) in [("Piggy",NativePetSpecies.pig),("Penguin",.penguin),("Otter",.otter)] {
            let pkg=try WidgetCodec.decodePackage(Data(contentsOf:res.appendingPathComponent(name+".wpack")))
            check("verified original poster "+name,NativePetSpecies.legacyPoster(pkg.poster)==species)
            let image=try Data(contentsOf:res.appendingPathComponent("AnimalAssets/Plush/"+species.rawValue.capitalized+".png"))
            check("verified approved plush "+name,NativePetSpecies.curatedImage(image)==species)
            let pixel=try Data(contentsOf:res.appendingPathComponent("AnimalAssets/Pixel/"+species.rawValue.capitalized+".png"))
            check("don't override alternate style "+name,NativePetSpecies.curatedImage(pixel)==nil)
        }
        // Real original catalog bytes, not user labels, decide finish.
        // All 14 original species remain themselves when inheriting, and
        // the three explicit companion overrides preserve each original style.
        let stockNames=["Rat","Ox","Tiger","Rabbit","Dragon","Snake","Horse","Goat","Monkey","Rooster","Dog","Pig","Penguin","Otter"]
        for finish in AnimalFinish.allCases {
            for name in stockNames {
                let image=try Data(contentsOf:res.appendingPathComponent("AnimalAssets/"+finish.rawValue+"/"+name+".png"))
                let original=NativeCompanionArt(name:name,finish:finish)
                check("catalog exact bytes "+finish.rawValue+" "+name,NativeCompanionCatalog.identify(image)==original)
                let inherited=NativeCompanionCatalog.choice(image:image,requested:nil)
                check("inherit preserves original "+finish.rawValue+" "+name,inherited.replacement==nil && inherited.motionSpecies==(finish == .plush ? original.species:nil))
                for target in NativePetSpecies.allCases {
                    let selected=NativeCompanionCatalog.choice(image:image,requested:target)
                    let expected:NativeCompanionArt?=original.species==target ? nil:.init(name:target.rawValue.capitalized,finish:finish)
                    check("override preserves finish "+finish.rawValue+" "+name+" -> "+target.rawValue,
                          selected.replacement==expected && selected.motionSpecies==(finish == .plush ? target:nil))
                }
            }
        }
        for target in NativePetSpecies.allCases{
            let unknown=Data([7,9,11])
            check("explicit override cannot replace unknown art",NativeCompanionCatalog.choice(image:unknown,requested:target)==NativeCompanionChoice(replacement:nil,motionSpecies:nil))
            check("explicit override cannot replace missing art",NativeCompanionCatalog.choice(image:nil,requested:target)==NativeCompanionChoice(replacement:nil,motionSpecies:nil))
            for name in ["Piggy","Penguin","Otter"]{
                let p=try WidgetCodec.decodePackage(Data(contentsOf:res.appendingPathComponent(name+".wpack")))
                let old=NativePetSpecies.legacyPoster(p.poster)
                let expected:NativeCompanionArt?=old==target ? nil:.init(name:target.rawValue.capitalized,finish:.plush)
                check("legacy override preserves approved poster data "+name+" -> "+target.rawValue,NativeCompanionCatalog.legacyReplacement(poster:p.poster,requested:target)==expected)
            }
        }
        check("A override beats shared",a1.0.title=="独立A" && a1.0.accent=="#446677")
        check("B component beats global",b1.0.title=="组件" && b1.0.accent=="#334455")
        check("global accent beats schema",try make(b,1,globals:global).0.accent=="#223344")
        check("title never inherits global",try make(b,1,globals:["common.headline":.string("不应传播")]).0.title=="窗边听雨")
        check("explicit false not missing",b1.0.frames.count==1 && !b1.0.animationAvailable)
        check("prototype complete frames",a1.0.frames.count==16 && a1.0.animationAvailable)
        check("render plan roundtrip",try WidgetCodec.decodePlan(a1.1)==a1.0)
        let pData=try WidgetCodec.encodePackage(pkg)
        check("package roundtrip",try WidgetCodec.decodePackage(pData)==pkg)
        for f in ["Piggy","Penguin","Otter"]{
            let bytes=try Data(contentsOf:URL(fileURLWithPath:"App/Resources/\(f).wpack"))
            let p=try WidgetCodec.decodePackage(bytes)
            var i=a;i.packageID=p.id;i.overrides=[:];i.customDefinitions=[]
            let plan=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:date)
            check("real \(f) poster full plan",plan.poster?.count ?? 0 > 10_000 && plan.kind == .metric && plan.frames.isEmpty)
            check("real \(f) under 1MiB",try WidgetCodec.encodePlan(plan).count<HostLimits.publicationBytes)
        }
        for rain in ["light","medium","heavy"]{
            let frames=(0..<16).map{WidgetCompiler.frame(index:$0,intensity:rain)}
            check("\(rain) each 16 frames left and right rain",frames.allSatisfy{f in
                let visible=f.drops.filter{$0.y>=0 && $0.y-$0.length<=1}
                return visible.contains{$0.x<0.5} && visible.contains{$0.x>=0.5}
            })
            check("\(rain) 16 exact modular loop",frames[0].drops==WidgetCompiler.frame(index:16,intensity:rain).drops)
            let fingerprints=try frames.map{WidgetCodec.sha256(try WidgetCodec.encoder().encode($0.drops))}
            check("\(rain) all poses unique",Set(fingerprints).count==16)
        }
        let dup=Data(String(data:a1.1,encoding:.utf8)!.replacingOccurrences(of:"\"schemaVersion\":1",with:"\"schemaVersion\":1,\"schemaVersion\":1").utf8)
        reject("plan duplicate JSON key"){_=try WidgetCodec.decodePlan(dup)}
        let escaped=Data(String(data:a1.1,encoding:.utf8)!.replacingOccurrences(of:"\"schemaVersion\":1",with:"\"schemaVersion\":1,\"\\u0073chemaVersion\":1").utf8)
        reject("plan escape-equivalent duplicate"){_=try WidgetCodec.decodePlan(escaped)}
        reject("deep nesting rejected before Codable"){try WidgetCodec.inspectJSON(Data((String(repeating:"[",count:100)+"0"+String(repeating:"]",count:100)).utf8))}
        reject("trailing JSON rejected"){try WidgetCodec.inspectJSON(Data("{}{}".utf8))}
        var huge=a;huge.overrides["rain.mood"] = .string(String(repeating:"x",count:101))
        // Direct compiler ignores invalid override, while HostState validates.
        var invalid=state;invalid.instances=[huge]
        reject("invalid instance override not saved"){try disk.save(invalid)}
        check("failed state save preserves migrated old",try disk.load()==migratedSeed)
        var duplicate=a;let d=pkg.parameters[0];duplicate.customDefinitions=[d]
        reject("duplicate resolved IDs do not crash"){_=try make(duplicate,1)}
        var st=state;var savedA=a;savedA.revision=1
        st.instances=[savedA,b];st.selected=savedA.id
        st.globalValues=global;st.componentValues[pkg.id]=component
        let req=PublicationRequest(instanceID:a.id,revision:1,publicationID:a1.0.publicationID,byteCount:a1.1.count,sha256:WidgetCodec.sha256(a1.1),stagedAt:date)
        st.pending=StagedPublication(request:req,data:a1.1)
        try disk.save(st)
        let split=try disk.load()
        check("split old multi-instance into independent declarations",split.packages.count==2 && split.instances.count==2 && split.instance(a.id)?.packageID != split.instance(b.id)?.packageID)
        check("split preserves widget UUIDs and exact revisions",split.instance(a.id)?.revision==1 && split.instance(b.id)?.revision==0 && split.legacyIdentity?[b.id]?.packageID==pkg.id)
        check("split retains precedence and does not freeze globals",split.instance(a.id)?.overrides["common.accent"] == .hexColor("#446677") && split.instance(b.id)?.overrides["common.accent"] == .hexColor("#334455") && split.globalValues==global)
        check("old unpublished bytes invalidated without clearing known revisions",split.pending==nil && split.bridgeOutbox == Set([a.id,b.id]))
        var stagedSplit=split
        let stagedNext=try stagedSplit.stageAndRequest(instanceID:a.id,now:date)
        try disk.save(stagedSplit)
        check("staged state atomic roundtrip",try disk.load()==stagedSplit)
        var bad=stagedSplit;bad.pending=StagedPublication(request:stagedNext.request,data:stagedNext.data+Data([32]))
        reject("tampered staged bytes cannot be saved"){try disk.save(bad)}
        check("pending staging remains valid after failure",try disk.load()==stagedSplit)
        let ar1=try commit(a1.0,a1.1)
        let br1=try commit(b1.0,b1.1)
        check("separate A persisted",try sameReceipt(cache.display(instanceID:a.id)?.receipt,ar1))
        check("separate B persisted",try sameReceipt(cache.display(instanceID:b.id)?.receipt,br1))
        check("unknown no fake content",try cache.display(instanceID:UUID())==nil)
        check("idempotent same explicit retry",try sameReceipt(commit(a1.0,a1.1),ar1))
        reject("bad hash"){_=try cache.commit(a1.1,expectedSHA:String(repeating:"0",count:64),expectedInstance:a.id,expectedRevision:1,expectedPublication:a1.0.publicationID)}
        reject("wrong instance"){_=try cache.commit(a1.1,expectedSHA:WidgetCodec.sha256(a1.1),expectedInstance:b.id,expectedRevision:1,expectedPublication:a1.0.publicationID)}
        reject("wrong publication"){_=try cache.commit(a1.1,expectedSHA:WidgetCodec.sha256(a1.1),expectedInstance:a.id,expectedRevision:1,expectedPublication:UUID())}
        reject("wrong revision"){_=try cache.commit(a1.1,expectedSHA:WidgetCodec.sha256(a1.1),expectedInstance:a.id,expectedRevision:9,expectedPublication:a1.0.publicationID)}
        reject("oversize before parsing"){_=try cache.commit(Data(repeating:0,count:HostLimits.publicationBytes+1),expectedSHA:String(repeating:"0",count:64),expectedInstance:a.id,expectedRevision:2,expectedPublication:UUID())}
        a.overrides["common.headline"] = .string("新版 A")
        let a2=try make(a,2)
        let ar2=try commit(a2.0,a2.1)
        check("A r2 leaves B unchanged",try sameReceipt(cache.display(instanceID:a.id)?.receipt,ar2) && sameReceipt(cache.display(instanceID:b.id)?.receipt,br1))
        check("previous verified selectable",try cache.display(instanceID:a.id)?.hasPrevious==true)
        let stale=try make(a,1)
        reject("stale re-publication"){_=try commit(stale.0,stale.1)}
        check("rollback to old verified",try sameReceipt(cache.rollback(instanceID:a.id),ar1))
        check("rollback maxRevision stays 2",try cache.index().items[a.id]?.maxRevision==2)
        reject("same revision rejected after rollback"){_=try commit(a2.0,a2.1)}
        check("redo via other verified revision",try sameReceipt(cache.rollback(instanceID:a.id),ar2))
        let filename="plan-"+a.id.uuidString.lowercased()+"-"+ar2.publicationID.uuidString.lowercased()+".json"
        try Data("corrupt".utf8).write(to:cache.root.appendingPathComponent(filename))
        check("corrupt current falls back to older verified",try cache.display(instanceID:a.id)?.isFallback==true && sameReceipt(cache.display(instanceID:a.id)?.receipt,ar1))
        check("B unaffected by A corruption",try sameReceipt(cache.display(instanceID:b.id)?.receipt,br1))
        let orphan=cache.root.appendingPathComponent("plan-"+UUID().uuidString.lowercased()+"-"+UUID().uuidString.lowercased()+".json")
        let unrelated=cache.root.appendingPathComponent("unrelated-test-sentinel")
        try Data("orphan".utf8).write(to:orphan);try Data("sentinel".utf8).write(to:unrelated)
        a.overrides["common.headline"] = .string("修复 A")
        let a3=try make(a,3);let ar3=try commit(a3.0,a3.1)
        check("repaired revision committed",try sameReceipt(cache.display(instanceID:a.id)?.receipt,ar3))
        check("only owned orphans cleaned",!fm.fileExists(atPath:orphan.path) && fm.fileExists(atPath:unrelated.path))
        check("corrupt former file cleaned",!fm.fileExists(atPath:cache.root.appendingPathComponent(filename).path))
        let invalidReceipt=PublishedReceipt(instanceID:a.id,revision:1,publicationID:UUID(),byteCount:Int.max,sha256:ar1.sha256,receivedAt:date)
        let invalidIndex=CacheIndex(items:[a.id:CacheRecord(displayName:"bad",current:invalidReceipt,previous:ar1,maxRevision:2)])
        reject("malformed huge receipt rejected without integer overflow"){try invalidIndex.validate()}
        let catalog=try cache.catalog()
        check("cache catalog old-protocol data groups A and B",catalog.count==2 && catalog.allSatisfy{$0.packageID==pkg.id})
        check("cache catalog keeps distinct UUIDs",Set(catalog.map(\.instanceID))==Set([a.id,b.id]))
        let builtins=try BuiltinCatalog.examples(resourceDirectory:URL(fileURLWithPath:"App/Resources",isDirectory:true))
        let second=try BuiltinCatalog.examples(resourceDirectory:URL(fileURLWithPath:"App/Resources",isDirectory:true))
        check("4 built-in actual immutable examples",builtins.count==4 && builtins.filter{$0.package.poster != nil}.count==3)
        check("built-in UUIDs stable on reload",builtins.map(\.catalog)==second.map(\.catalog))
        check("built-in IDs distinct from editable host IDs",builtins.allSatisfy{e in
            e.package.id != pkg.id && e.instance.id != a.id && e.instance.id != b.id &&
            BuiltinCatalog.isReservedPackage(e.package.id) && BuiltinCatalog.isReservedInstance(e.instance.id)
        })
        check("built-in rendered bytes valid for extension",try builtins.allSatisfy{e in
            let p=try e.render();return try WidgetCodec.decodePlan(WidgetCodec.encodePlan(p))==p
        })
        let built=try builtins[0].render()
        let builtBytes=try WidgetCodec.encodePlan(built)
        reject("read-only bundled instance cannot be replaced by publication"){_=try commit(built,builtBytes)}
        var reserved=state;reserved.packages=[builtins[0].package];reserved.instances=[builtins[0].instance];reserved.selected=builtins[0].instance.id
        reject("read-only sample not editable host identity"){try reserved.validate()}
        // Real v0.1 fixture: former global title gets moved without changing
        // effective display, pending byte identity, old instance IDs or revisions.
        var legacy=st;legacy.packages[0].parameters[0].allowsGlobal=true
        legacy.globalValues["common.headline"] = .string("旧全局标题")
        legacy.componentValues[pkg.id]?.removeValue(forKey:"common.headline")
        let legacyDisk=HostDiskStore(root:root.appendingPathComponent("legacy"))
        try AtomicFiles.directory(legacyDisk.root)
        let legacyFile=legacyDisk.root.appendingPathComponent("host-state.json")
        try AtomicFiles.write(WidgetCodec.encoder().encode(legacy),to:legacyFile,maxBytes:HostLimits.maxHostStateBytes)
        let migrated=try legacyDisk.load()
        check("legacy title moved to each component with original override priority",migrated.instance(b.id)?.overrides["common.headline"] == .string("旧全局标题") && migrated.instance(a.id)?.overrides["common.headline"] == .string("独立A"))
        check("legacy title no longer global",migrated.globalValues["common.headline"]==nil && migrated.package(pkg.id)?.parameters.first?.allowsGlobal==false)
        check("old configured UUIDs and revisions preserved",Set(migrated.instances.map(\.id))==Set(legacy.instances.map(\.id)) && migrated.instances.allSatisfy{i in legacy.instance(i.id)?.revision==i.revision} && migrated.pending==nil)
        check("migration persisted exactly once",try legacyDisk.load()==migrated)
        var keepOverride=legacy
        keepOverride.componentValues[pkg.id,default:[:]]["common.headline"] = .string("原组件标题")
        _=try keepOverride.migrateTitleScopes()
        check("migration preserves explicit component title",keepOverride.componentValues[pkg.id]?["common.headline"] == .string("原组件标题"))
        var mixed=legacy
        var legitimate=legacy.packages[0];legitimate.id=UUID();legitimate.name="另一个组件"
        legitimate.template.title.parameterID=nil
        legitimate.template.metric.parameterID="common.headline"
        legitimate.template.metric.fallback = .string("共享正文")
        mixed.packages.append(legitimate)
        _=try mixed.migrateTitleScopes()
        check("non-title explicit global field remains shared",mixed.globalValues["common.headline"] == .string("旧全局标题") && mixed.package(legitimate.id)?.parameters[0].allowsGlobal==true)
        check("mixed migration valid", { do{try mixed.validate();return true}catch{return false} }())
        reject("imported global title definition refused"){try SchemaValidator.package(legacy.packages[0])}
        var direct=state
        direct.instances.append(b)
        let ds=try direct.stageAndRequest(instanceID:a.id,now:date)
        check("first explicit sync stages and requests without prepare",ds.request.revision==1 && direct.lastRequest?.sha256==ds.request.sha256 && direct.pending==ds)
        let retry=try direct.stageAndRequest(instanceID:a.id,now:date.addingTimeInterval(1))
        check("same pending reuses exact publication bytes",retry==ds && direct.instance(a.id)?.revision==1)
        let db=try direct.stageAndRequest(instanceID:b.id,now:date)
        check("B direct sync keeps A revision",db.request.instanceID==b.id && db.request.revision==1 && direct.instance(a.id)?.revision==1)
        direct.instances[0].overrides["common.headline"] = .string("新标题")
        direct.pending=nil
        let updated=try direct.stageAndRequest(instanceID:a.id,now:date)
        check("edit then direct sync uses current title and next revision",try WidgetCodec.decodePlan(updated.data).title=="新标题" && updated.request.revision==2)
        reject("direct sync missing instance rejected"){_=try direct.stageAndRequest(instanceID:UUID())}
        check("direct staging state validates",{do{try direct.validate();return true}catch{return false}}())
        // Reproduce the stale desktop case without real user data or OS
        // routing: save a newly assembled component over a published R1.
        // Until the explicit handoff, the extension must keep its valid R1.
        var assembly=HostState.initial()
        let assemblyID=assembly.instances[0].id
        assembly.packages[0].template.kind = .metric
        assembly.packages[0].template.title = .init(parameterID:nil,fallback:.string("Hello"))
        assembly.packages[0].template.background = .init(parameterID:nil,fallback:.hexColor("#245BC5"))
        assembly.packages[0].template.animated = .init(parameterID:nil,fallback:.flag(false))
        let assemblyCache=PlanCache(root:root.appendingPathComponent("assembly-cache"))
        let v1=try assembly.stageAndRequest(instanceID:assemblyID,now:date)
        let r1=try assemblyCache.commit(v1.data,expectedSHA:v1.request.sha256,expectedInstance:assemblyID,expectedRevision:v1.request.revision,expectedPublication:v1.request.publicationID)
        let animal=try Data(contentsOf:URL(fileURLWithPath:"App/Resources/AnimalAssets/Plush/Rabbit.png"))
        let modules:[ModuleSpec] = [.init(kind:.image,image:animal,scale:.large)] + (0..<4).map{_ in ModuleSpec.example(kind:.text)} + [.init(kind:.offDutyCountdown)]
        assembly.packages[0].template.kind = .composition
        assembly.packages[0].template.background = .init(parameterID:nil,fallback:.hexColor("#F4E6D1"))
        assembly.packages[0].template.composition = .init(layout:.vertical,spacing:6,modules:modules)
        assembly.packages[0].version+=1
        assembly.pending=nil
        try assembly.validate()
        check("saving assembly preserves old desktop receipt until explicitly synced",try assemblyCache.display(instanceID:assemblyID)?.receipt.sha256==r1.sha256 && assembly.instance(assemblyID)?.revision==1)
        let v2=try assembly.stageAndRequest(instanceID:assemblyID,now:date.addingTimeInterval(1))
        let newPlan=try WidgetCodec.decodePlan(v2.data)
        check("next sync uses edited composition and revision 2",v2.request.revision==2 && newPlan.kind == .composition && newPlan.background=="#F4E6D1" && newPlan.composition?.modules.map(\.id)==modules.map(\.id))
        check("rabbit pixels retained and unconfigured work schedule stays nil",newPlan.composition?.modules[0].image==animal && newPlan.composition?.workReadout==nil)
        check("host request alone never constitutes extension receipt",try assemblyCache.display(instanceID:assemblyID)?.receipt.sha256==r1.sha256 && assembly.lastRequest?.revision==2 && v2.request.sha256 != r1.sha256)
        let delivered=try assemblyCache.commit(v2.data,expectedSHA:v2.request.sha256,expectedInstance:assemblyID,expectedRevision:v2.request.revision,expectedPublication:v2.request.publicationID)
        check("after verified handoff desktop cache renders new composition",try assemblyCache.display(instanceID:assemblyID)?.plan==newPlan && delivered.revision==2 && delivered.sha256==v2.request.sha256 && delivered.sha256 != r1.sha256)
        // Diagnostic errors never persist associated payloads or parameter text.
        let diagnostic=PublicationAttempt(attemptID:UUID(),instanceID:assemblyID,startedAt:date,updatedAt:date,phase:.failure(HostError.invalid("SYNTHETIC_PRIVATE_FIELD")))
        let encodedDiagnostic=try WidgetCodec.encoder().encode(diagnostic)
        check("host diagnostic contains only failure category, never error payload",diagnostic.phase == .invalidContent && !String(decoding:encodedDiagnostic,as:UTF8.self).contains("SYNTHETIC_PRIVATE_FIELD"))
        check("host diagnostic roundtrip",try WidgetCodec.decoder().decode(PublicationAttempt.self,from:encodedDiagnostic)==diagnostic)
        check("host distinguishes selection and capacity errors",PublicationAttempt.Phase.failure(HostError.invalid("所选实例不属于该组件，请重新选择")) == .invalidSelection && PublicationAttempt.Phase.failure(HostError.invalid("发布计划超过1MiB")) == .capacity)
        let hostFile=disk.root.appendingPathComponent("host-state.json")
        try Data("invalid".utf8).write(to:hostFile)
        reject("corrupted host state not silently reseeded"){_=try disk.load()}
        check("corrupted state retained for recovery",try Data(contentsOf:hostFile)==Data("invalid".utf8))
        // New secure deletion and independent component versions.
        let live=try cache.index().items[a.id]!
        reject("old tombstone cannot erase active cache"){try cache.delete(instanceID:a.id,revision:live.maxRevision)}
        try cache.delete(instanceID:a.id,revision:live.maxRevision+1)
        check("authenticated tombstone removes only selected component",try cache.display(instanceID:a.id)==nil && sameReceipt(cache.display(instanceID:b.id)?.receipt,br1) && cache.index().tombstones?[a.id]==live.maxRevision+1)
        reject("tombstoned UUID rejects any old replay"){_=try commit(a3.0,a3.1)}
        let e=LocalBridgeEnvelope(instanceID:b.id,revision:b1.0.revision,sha256:WidgetCodec.sha256(b1.1),data:b1.1,publicationID:b1.0.publicationID)
        check("bridge checks exact identity and content",{do{try e.validate();return true}catch{return false}}())
        reject("bridge rejects tampered data"){try LocalBridgeEnvelope(instanceID:b.id,revision:b1.0.revision,sha256:e.sha256,data:b1.1+Data([0]),publicationID:e.publicationID).validate()}
        var hist=split
        let p0=hist.packages[0]
        var p1=p0;p1.version+=1;p1.summary="新的说明";hist.packages[0]=p1
        try hist.recordVersions(from:split,now:date)
        check("records declaration-only version",hist.versions?[p0.id]?.first?.package==p0)
        try hist.restoreDeclaration(p0.id,oldVersion:p0.version)
        check("restore keeps stable component and instance identity and creates a new version",hist.package(p0.id)?.version==p1.version+1 && hist.package(p0.id)?.summary==p0.summary && hist.instance(a.id)?.id==a.id && hist.instance(b.id)?.id==b.id)
        var noRow=state
        var emptyP=pkg;emptyP.id=UUID();emptyP.name=pkg.name
        noRow.packages.append(emptyP)
        _=try noRow.migrateSingleComponents()
        check("empty component receives one unique internal identity",noRow.packages.count==2 && noRow.instances.count==2 && Set(noRow.packages.map(\.name)).count==2)
        var inherit=state;inherit.globalValues=global
        _=try inherit.migrateSingleComponents()
        check("untouched global values still inherit",inherit.instances.first?.overrides["common.accent"]==nil && inherit.globalValues==global)
        print("RESULT \(passed) PASS / \(failed) FAIL")
        if failed>0{exit(1)}
    }
}
