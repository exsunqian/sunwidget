import Foundation

enum CheckFailure: Error { case failed(String) }

@main
struct ImportChecks {
    static var count=0
    static func check(_ condition: @autoclosure () -> Bool,_ message:String)throws {
        guard condition() else {throw CheckFailure.failed(message)}
        count += 1
        print("PASS",message)
    }
    static func rejected(_ label:String,_ block:()throws->Void)throws {
        var didReject=false
        do {try block()} catch {didReject=true}
        try check(didReject,label)
    }
    static func main()throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let samples=["Piggy","Penguin","Otter"]
        var packages:[ComponentPackage]=[]
        for name in samples {
            let path=root.appendingPathComponent(name+".wpack")
            let p=try PackageImport.read(path)
            packages.append(p)
            try check(p.poster != nil && p.template.kind == .metric,name+" real .wpack and poster")
            let roundtrip=try PackageImport.decode(PackageImport.encoded(p))
            try check(roundtrip==p,name+" export → reimport equality")
            let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
            let plan=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:Date(timeIntervalSince1970:0))
            try SchemaValidator.plan(plan)
            try check(plan.poster==p.poster && !plan.animationAvailable,name+" actual valid static RenderPlan")
            let encoded=try WidgetCodec.encodePlan(plan)
            try check(encoded.count<=HostLimits.publicationBytes,name+" validated plan payload ≤1MiB")
            print("  PLAN",encoded.count,WidgetCodec.sha256(encoded))
        }
        let original=try PackageImport.encoded(packages[0])
        try rejected("malformed JSON") {_=try PackageImport.decode(Data("{".utf8))}
        try rejected("duplicate object keys") {_=try PackageImport.decode(Data("{\"schemaVersion\":1,\"schemaVersion\":1}".utf8))}
        try rejected("escaped duplicate key") {_=try PackageImport.decode(Data("{\"version\":1,\"\\u0076ersion\":2}".utf8))}
        try rejected("JSON nesting >16") {_=try PackageImport.decode(Data((String(repeating:"[",count:20)+"0"+String(repeating:"]",count:20)).utf8))}
        try rejected("4MiB+1 limit") {_=try PackageImport.decode(Data(repeating:0,count:HostLimits.packageBytes+1))}
        func mutated(_ block:(inout [String:Any])->Void)throws->Data{
            var object=try JSONSerialization.jsonObject(with:original) as! [String:Any]
            block(&object)
            return try JSONSerialization.data(withJSONObject:object)
        }
        try rejected("unknown executable top-level field") {
            _=try PackageImport.decode(mutated{$0["script"]="evil()"})
        }
        try rejected("unknown nested field") {
            _=try PackageImport.decode(mutated {o in
                var t=o["template"] as! [String:Any]
                var b=t["title"] as! [String:Any];b["network"]="https://invalid.example";t["title"]=b;o["template"]=t
            })
        }
        try rejected("incorrect schema version") {_=try PackageImport.decode(mutated{$0["schemaVersion"]=999})}
        try rejected("malformed image bytes") {_=try PackageImport.decode(mutated{$0["poster"]=Data("not an image".utf8).base64EncodedString()})}
        try rejected("oversized image 1MiB+1") {_=try PackageImport.decode(mutated{$0["poster"]=Data(repeating:0,count:HostLimits.imageBytes+1).base64EncodedString()})}
        try rejected("SWT explicitly refused before reading") {_=try PackageImport.read(root.appendingPathComponent("example.swt"))}
        let p=packages[0]
        let a=InstanceRecord(id:UUID(),packageID:p.id,name:"实例 A",overrides:["shared.accent":.hexColor("#112233")],customDefinitions:[],revision:1)
        let b=InstanceRecord(id:UUID(),packageID:p.id,name:"实例 B",overrides:[:],customDefinitions:[],revision:1)
        let global:[String:ParameterValue]=["shared.accent":.hexColor("#445566")]
        let component:[String:ParameterValue]=["shared.accent":.hexColor("#778899")]
        func resolved(_ i:InstanceRecord,_ g:[String:ParameterValue],_ c:[String:ParameterValue])->ResolvedParameter?{
            WidgetCompiler.resolve(package:p,instance:i,globals:g,component:c).first(where:{$0.definition.id=="shared.accent"})
        }
        try check(resolved(a,global,component)?.value == .hexColor("#112233") && resolved(a,global,component)?.source == .instance,"A instance overrides component/global")
        try check(resolved(b,global,component)?.value == .hexColor("#778899") && resolved(b,global,component)?.source == .component,"B preserves component value")
        var restored=a;restored.overrides.removeValue(forKey:"shared.accent")
        try check(resolved(restored,global,component)?.source == .component,"restore inheritance removes override")
        try check(resolved(restored,global,[:])?.source == .global,"global fallback after component removal")
        try check(resolved(restored,[:],[:])?.source == .schema,"schema fallback after global removal")
        let d=ParameterDefinition(id:"instance.custom.coinScale",key:"coinScale",label:"金币大小",type:.number,defaultValue:.numeric(1),allowsGlobal:false,constraint:ParameterConstraint(minimum:0,maximum:2,step:0.1))
        try SchemaValidator.definition(d,custom:true)
        var custom=a;custom.customDefinitions=[d];custom.overrides["instance.custom.coinScale"] = .numeric(0)
        let vals=WidgetCompiler.resolve(package:p,instance:custom,globals:global,component:component)
        try check(vals.first(where:{$0.definition.id==d.id})?.value == .numeric(0),"custom numeric zero is not inherited")
        try check(WidgetCompiler.resolve(package:p,instance:b,globals:global,component:component).allSatisfy{$0.definition.id != d.id},"B has no A custom field")
        try rejected("custom number type mismatch") {try SchemaValidator.value(.flag(false),definition:d)}
        try rejected("custom number range invalid") {try SchemaValidator.value(.numeric(3),definition:d)}
        try rejected("custom number step invalid") {try SchemaValidator.value(.numeric(0.31),definition:d)}
        let state=HostState(packages:packages,instances:[a,b],globalValues:global,componentValues:[p.id:component],selected:a.id)
        try state.validate()
        try check(true,"three example packages and A/B local state validate")
        let blank=PackageImport.blank(name:"空白组件")
        for kind in [ModuleKind.title,.text,.symbol,.date,.weekday,.clock] {
            for alignment in ModuleAlignment.allCases {
                var package=blank,m=ModuleSpec.example(kind:kind);m.alignment=alignment
                package.template.composition = .init(modules:[m])
                let saved=try PackageImport.decode(WidgetCodec.encodePackage(package))
                try check(saved.template.composition?.modules.first?.alignment==alignment,"real workbench importer "+kind.rawValue+" "+alignment.rawValue)
            }
        }
        try rejected("workbench import rejects alignment on unsupported module"){
            var package=blank,m=ModuleSpec.example(kind:.divider);m.alignment = .trailing
            package.template.composition = .init(modules:[m])
            _ = try PackageImport.decode(JSONEncoder().encode(package))
        }

        let decodedBlank=try PackageImport.decode(PackageImport.encoded(blank))
        try check(decodedBlank==blank,"blank component encodes and imports")
        try check(blank.template.kind == .composition && blank.template.composition?.modules.map(\.kind)==[.space],"fresh canvas contains no demo text")
        let first=try WorkshopAssembly.appending(.init(kind:.offDutyCountdown),to:blank)
        try check(first.template.composition?.modules.map(\.kind)==[.offDutyCountdown],"first insert replaces only the empty starter")
        let second=try WorkshopAssembly.appending(.init(kind:.date),to:first)
        try check(second.template.composition?.modules.map(\.kind)==[.offDutyCountdown,.date],"subsequent insert preserves chosen modules")

        // Real catalog recipes: every declared card must compile and survive
        // export/import; identity, versions and legacy parameters stay intact.
        let date=Date(timeIntervalSince1970:1_800_000_000)
        let examples=root.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/Daybook",isDirectory:true)
        for (file,kind) in [("PocketMonth",ModuleKind.monthGrid),("WeekMemo",.weekStrip),("MonthTrail",.monthDots),("ReadingLog",.sparkline),("CashFlow",.barChart)] {
            let sample=try PackageImport.read(examples.appendingPathComponent(file+".wpack"))
            try check(sample.template.composition?.modules.contains{$0.kind==kind} == true,"public .wpack includes "+kind.rawValue)
            let shared=try WidgetCodec.decodePackage(PackageImport.encoded(sample))
            let reopened=try PackageImport.decode(WidgetCodec.encodePackage(shared))
            try check(sample==shared && sample==reopened,"app → strict shared bridge → app roundtrip "+file)
            let instance=InstanceRecord(id:UUID(),packageID:sample.id,name:"示例",overrides:[:],customDefinitions:[],revision:1)
            let plan=try WidgetCompiler.compile(package:sample,instance:instance,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:date)
            let republished=try WidgetCodec.decodePlan(WidgetCodec.encodePlan(plan))
            try check(republished==plan,"strict publication plan roundtrip "+file)
        }
        let typed=try WorkshopSeriesInput.parse("1，-2.5；0 3\n4")
        try check(typed==[1,-2.5,0,3,4],"Chinese/ASCII separators preserve signed ordered values")
        let edited=try WorkshopSeriesInput.parse(WorkshopSeriesInput.display(typed))
        try check(edited==typed,"editor format/reopen round trip")
        let edgeValues:[Double]=[1e12,-1e12,0.00000000001,0]
        let edgeRound=try WorkshopSeriesInput.parse(WorkshopSeriesInput.display(edgeValues))
        try check(edgeRound==edgeValues,"editor does not round signed limits or small decimals")
        for raw in ["0","+5","-2","1,1,1","-2 -2 0 2",Array(repeating:"1",count:31).joined(separator:",")] {
            let output=try WorkshopSeriesInput.parse(raw)
            try check(!output.isEmpty,"accept valid hand-entered series "+String(raw.prefix(8)))
        }
        for raw in ["", "1,,2", ",1", "2;", "1,fish,2", "NaN","inf","1e13", Array(repeating:"1",count:32).joined(separator:","),String(repeating:"0",count:2049)] {
            try rejected("refuse invalid series without dropping data "+String(raw.prefix(12))){_=try WorkshopSeriesInput.parse(raw)}
        }

        for recipe in WorkshopRecipe.allCases{
            let composed=try recipe.applying(to:blank,photo:packages[1].poster,now:date)
            try check(composed.id==blank.id && composed.version==blank.version && composed.parameters==blank.parameters && composed.poster==nil,"recipe "+recipe.rawValue+" preserves identity")
            let output=try PackageImport.decode(PackageImport.encoded(composed))
            try check(composed==output,"recipe "+recipe.rawValue+" strict JSON roundtrip")
            let i=InstanceRecord(id:UUID(),packageID:composed.id,name:"测试",overrides:[:],customDefinitions:[],revision:1)
            let render=try WidgetCompiler.compile(package:output,instance:i,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:date)
            try SchemaValidator.plan(render)
            try check(render.kind == .composition && render.composition != nil,"recipe "+recipe.rawValue+" native composition plan")
        }
        // Use a real bundle API just as the Workbench does. The distributable
        // blue folder ref copies this exact directory into the iOS host.
        let testingDirectory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let bundleURL=testingDirectory.appendingPathComponent("Shelf.bundle",isDirectory:true)
        let contentsURL=bundleURL.appendingPathComponent("Contents",isDirectory:true)
        let resourcesURL=contentsURL.appendingPathComponent("Resources",isDirectory:true)
        try FileManager.default.createDirectory(at:resourcesURL,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:testingDirectory)}
        try FileManager.default.copyItem(at:root.appendingPathComponent("AnimalAssets"),to:resourcesURL.appendingPathComponent("AnimalAssets"))
        let info=["CFBundleIdentifier":"com.example.daybook.shelf-fixture","CFBundleName":"Shelf","CFBundlePackageType":"BNDL","CFBundleVersion":"1"]
        let plist=try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0)
        try plist.write(to:contentsURL.appendingPathComponent("Info.plist"))
        guard let animalBundle=Bundle(url:bundleURL) else{throw CheckFailure.failed("cannot locate bundled test resources")}
        let featured=try FeaturedComponent.allCases.map{item in try PackageImport.featured(item,in:animalBundle,resourceDirectory:root)}
        try check(featured.count==3 && Set(featured.map(\.id)).count==3,"three featured components have distinct editable identities")
        for (item,p) in zip(FeaturedComponent.allCases,featured){
            let next=try PackageImport.featured(item,in:animalBundle,resourceDirectory:root)
            try check(p.id != next.id && !BuiltinCatalog.isReservedPackage(p.id),"featured creates fresh ID "+item.title)
            let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
            let plan=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:i.id,createdAt:Date(timeIntervalSince1970:0),workProfile:nil,monthlyPay:nil,workDate:Date())
            try check(plan.weatherStation==nil,"featured has no default weather station "+item.title)
            switch item{
            case .pig,.penguin:
                let kind:ModuleKind=item == .pig ? .earnedToday:.offDutyCountdown
                try check(plan.composition?.layout == .petScene && plan.composition?.modules.first?.kind==kind
                   && NativePetSpecies.curatedImage(plan.composition?.modules.last?.image)==(item == .pig ? .pig:.penguin),"featured uses real work module and approved pet "+item.title)
                try check(plan.composition?.workReadout==nil,"no invented schedule or wage "+item.title)
            case .otter:
                try check(plan.kind == .metric && NativePetSpecies.legacyPoster(plan.poster) == .otter,"featured uses original weather artwork")
                try check(plan.metric=="未选择城市" && plan.subtitle=="请先设置天气" && !plan.title.contains("示例城市") && !plan.metric.contains("6°"),"weather data is unconfigured, never old sample")
                try check(NativePetSpecies.otter.legacyAction(title:plan.title,metric:plan.metric,subtitle:plan.subtitle)==nil,"no synthetic rain before city authorization")
            }
        }

        // Command-line tests inject a directory bundle of the SAME resources
        // the actual app loads from Bundle.main; no fake animal or mock PNG.
        for (animal,finish,kind) in [(WorkshopAnimal.penguin,AnimalFinish.plush,ModuleKind.offDutyCountdown),(.pig,.pixel,.earnedToday),(.otter,.anime,.earnedToday)] {
            let prepared=try PackageImport.curatedPet(name:"工作伙伴",animal:animal,finish:finish,kind:kind,
                                                       background:"#F9F0E5",accent:"#72371C",in:animalBundle)
            let copy=try PackageImport.decode(PackageImport.encoded(prepared)),mods=copy.template.composition?.modules ?? []
            let image=try animal.imageData(finish,in:animalBundle)
            try check(prepared==copy && mods.map(\.kind)==[kind,.image] && mods.last?.image==image,"catalog -> portable pet scene -> WPACK reimport")
            try check(copy.parameters.count==2 && copy.parameters.allSatisfy{!$0.allowsGlobal},"pet colors do not inherit unrelated global palettes")
            try rejected("locked scene does not silently append") {_=try WorkshopAssembly.appending(.init(kind:.space),to:copy)}
            var unlocked=copy;unlocked.template.composition?.layout = .vertical
            let appended=try WorkshopAssembly.appending(.init(kind:.space),to:unlocked)
            try check(appended.template.composition?.modules.count==3 && copy.template.composition?.modules.count==2,"explicitly unlocking permits free composition without mutating original")
        }
        try rejected("not a work module"){_=try PackageImport.curatedPet(name:"测试",animal:.pig,finish:.plush,kind:.clock,background:"#FFFFFF",accent:"#101010",in:animalBundle)}
        // These installed-by-user samples carry only module declarations. The sensitive
        // inputs are intentionally not importable at package, template or module level.
        var editingTime=WorkSessionDraft()
        editingTime.start=" 9：04 ";editingTime.end="12:20"
        let inputTime=try editingTime.segment()
        try check(inputTime == LocalWorkSegment(start:544,end:740),"editor parses local 24-hour clock, including full-width colon")
        for invalid in ["24:12","", "09:60","-1:00","9:5","1e1:10"]{
            editingTime.start=invalid
            try rejected("invalid time input is not silently replaced"){_=try editingTime.segment()}
        }
        let firstSeason=LocalWorkSeason(month:2,day:15,segments:[.init(start:544,end:740),.init(start:811,end:990)])
        let roundSeason=try WorkSeasonDraft(firstSeason).season()
        try check(roundSeason == firstSeason,"season, time intervals and unpaid gap round trip in editor")
        let firstException=LocalWorkException(date:"2027-03-07",working:false)
        let revivedException=try WorkExceptionDraft(firstException).exception()
        try check(revivedException==firstException,"exception date and rest override remain in Shanghai on reopen")
        let oneShift=try WorkshopRecipe.workDeparture.applying(to:blank,now:date)
        let payOnly=try WorkshopRecipe.workEarnings.applying(to:blank,now:date)
        let both=try WorkshopAssembly.appending(.init(kind:.offDutyCountdown),to:payOnly)
        try check(WorkshopWorkPrivacy.warning(before:oneShift,after:both)==nil,"adding a second work module never warns of data erasure")
        try check(WorkshopWorkPrivacy.warning(before:both,after:oneShift)?.contains("本机月薪")==true,"last salary module warns before isolated amount deletion")
        try check(WorkshopWorkPrivacy.warning(before:both,after:blank)?.contains("独立班表及月薪")==true,"removing every work module warns before package-wide privacy revocation")
        let workExamples=root.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/Workday")
        for (filename,kind,recipe) in [("OffDuty",ModuleKind.offDutyCountdown,WorkshopRecipe.workDeparture),
                                        ("EarnedToday",.earnedToday,.workEarnings)] {
            let external=try PackageImport.read(workExamples.appendingPathComponent(filename+".wpack"))
            let module=external.template.composition?.modules.first
            try check(external.parameters.isEmpty && external.poster==nil && module?.kind==kind && module?.value==nil && module?.samples==nil,"real work sample contains a module declaration only: "+filename)
            let fromRecipe=try recipe.applying(to:blank,now:date)
            try check(fromRecipe.template.composition?.modules.map(\.kind)==[kind] && fromRecipe.parameters==blank.parameters,"workbench quick recipe opens matching local work kind: "+filename)
            let portable=try PackageImport.encoded(external)
            let reopened=try PackageImport.decode(portable)
            try check(reopened==external,"declaration-only file survives export and reopen: "+filename)
            let pair=try WorkshopAssembly.appending(.init(kind:.text,value:.init(parameterID:nil,fallback:.string("便签"))),to:external)
            try check(pair.id==external.id && pair.template.composition?.modules.first?.id==module?.id,"manual mixed layout preserves original work module identity")
            for key in ["monthlyPay","sharedWorkProfile","dailyEstimate","workPayload"] {
                var file=try JSONSerialization.jsonObject(with:portable) as! [String:Any]
                var template=file["template"] as! [String:Any];var composition=template["composition"] as! [String:Any]
                var modules=composition["modules"] as! [[String:Any]];modules[0][key]="test-marker"
                composition["modules"]=modules;template["composition"]=composition;file["template"]=template
                let bad=try JSONSerialization.data(withJSONObject:file)
                try rejected("work module refuses private snapshot/input field "+key){_=try PackageImport.decode(bad)}
            }
        }
        let structured=try WorkshopRecipe.cashFlow.applying(to:blank,now:date)
        var hashes=Set<String>()
        for finish in AnimalFinish.allCases{
            for animal in WorkshopAnimal.allCases{
                let bytes=try animal.imageData(finish,in:animalBundle)
                hashes.insert(WidgetCodec.sha256(bytes))
                let added=try WorkshopAssembly.appending(.init(kind:.image,image:bytes,scale:.large),to:structured)
                let out=try PackageImport.decode(PackageImport.encoded(added))
                var original=out;let back=original.template.composition?.modules.popLast()
                try check(back?.kind == .image && back?.image==bytes && original==structured,"preserve original modules, parameters, UUID and art bytes "+finish.rawValue+"/"+animal.rawValue)
            }
        }
        try check(hashes.count==42,"42 unique PNG assets; styles are not substituted")
        let samplePig=try WorkshopAnimal.pig.imageData(.plush,in:animalBundle)
        let converted=try WorkshopAssembly.appending(.init(kind:.image,image:samplePig),to:packages[0])
        let oldPoster=packages[0].poster
        try check(converted.id==packages[0].id && converted.parameters==packages[0].parameters && converted.template.composition?.modules.contains{$0.image != nil && $0.image==oldPoster}==true,"confirmed legacy conversion keeps prior poster, IDs and parameters")
        var full=structured
        full.template.composition?.modules=(0..<12).map{_ in ModuleSpec.example(kind:.space)}
        try rejected("full composition refuses 13th module without replacing any"){_=try WorkshopAssembly.appending(.init(kind:.image,image:samplePig),to:full)}
        let note=try WorkshopRecipe.note.applying(to:blank,now:date)
        func malformedComposition(_ alter:(inout [String:Any])->Void)throws->Data {
            var o=try JSONSerialization.jsonObject(with:PackageImport.encoded(note)) as! [String:Any]
            var t=o["template"] as! [String:Any];var c=t["composition"] as! [String:Any]
            alter(&c);t["composition"]=c;o["template"]=t
            return try JSONSerialization.data(withJSONObject:o)
        }
        try rejected("composition rejects arbitrary executable field") {
            _=try PackageImport.decode(malformedComposition{$0["rawScript"]="return 1"})
        }
        try rejected("module rejects unknown nested network key") {
            _=try PackageImport.decode(malformedComposition{c in var modules=c["modules"] as! [[String:Any]];modules[0]["url"]="https://example.invalid";c["modules"]=modules})
        }
        try rejected("module binding rejects hidden nested key") {
            _=try PackageImport.decode(malformedComposition{c in var modules=c["modules"] as! [[String:Any]];var b=modules[0]["value"] as! [String:Any];var f=b["fallback"] as! [String:Any];f["execute"]="evil";b["fallback"]=f;modules[0]["value"]=b;c["modules"]=modules})
        }
        try rejected("module IDs duplicate") {
            _=try PackageImport.decode(malformedComposition{c in var modules=c["modules"] as! [[String:Any]];modules.append(modules[0]);c["modules"]=modules})
        }
        try rejected("module list size 13") {
            _=try PackageImport.decode(malformedComposition{c in let m=(c["modules"] as! [[String:Any]])[0];c["modules"]=Array(repeating:m,count:13)})
        }
        try rejected("appearance gradient unknown field") {
            _=try PackageImport.decode(malformedComposition{c in c["appearance"]=["cornerRadius":20,"gradient": [["fallback":["type":"color","text":"#112233","privateURL":"https://example.invalid"]],["fallback":["type":"color","text":"#334455"]]]]})
        }
        func alteredChart(_ field:Any?,_ kind:String="barChart")throws->Data{
            try malformedComposition{c in
                var m:[String:Any]=["id":UUID().uuidString,"kind":kind,"scale":"small"]
                if let field{m["samples"]=field}
                c["modules"]=[m]
            }
        }
        for (label,bad) in [("missing",nil),("empty",[]),("long",Array(repeating:1,count:32)),("mixed",[0,"4"] as [Any]),("bool",[true]),("null",NSNull()),("bound",[1.1e12])] as [(String,Any?)]{
            try rejected("reject ambiguous/out-of-bounds chart "+label){_=try PackageImport.decode(alteredChart(bad))}
        }
        try rejected("calendar cannot smuggle even null samples"){_=try PackageImport.decode(alteredChart(NSNull(),"monthGrid"))}
        let chart=try PackageImport.decode(alteredChart([-4.5,0,1.25]))
        try check(chart.template.composition?.modules.first?.samples == [-4.5,0,1.25],"strict chart accepts signed ordered samples")
        try rejected("photo recipe must use a real image") {_=try WorkshopRecipe.photo.applying(to:blank,now:date)}
        var sorted=note
        sorted.template.composition!.modules.swapAt(0,1)
        let decodedSorted=try PackageImport.decode(PackageImport.encoded(sorted))
        try check(decodedSorted.template.composition?.modules.map(\.id)==sorted.template.composition?.modules.map(\.id),"module sort survives encoded JSON order")
        print("TOTAL",count,"PASSED")
    }
}
