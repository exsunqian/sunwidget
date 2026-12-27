import Foundation
import Darwin

/// Pure synthetic proofs against the same immutable authority used inside
/// HostRepository.update. Never touch a real App Group, Keychain or user data.
@main struct WorkshopAuthorityChecks {
    static var checks=0
    static func require(_ name:String,_ condition:@autoclosure ()throws->Bool)throws{
        guard try condition() else{throw HostError.invalid("test: "+name)}
        checks+=1;print("PASS "+name)
    }
    static func reject(_ name:String,_ work:()throws->Void)throws{
        do{try work()}catch{checks+=1;print("PASS "+name+" rejected");return}
        throw HostError.invalid("test erroneously accepted "+name)
    }
    static func makeRow(_ p:ComponentPackage)->InstanceRecord{
        .init(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
    }
    static func main()throws{
        let a=PackageImport.blank(name:"Synthetic A")
        let b=PackageImport.blank(name:"Synthetic B")
        let ia=makeRow(a),ib=makeRow(b)
        var baseline=HostState(packages:[a,b],instances:[ia,ib],singleComponentModel:true,selected:ia.id)
        try baseline.validate()
        let authority=try WorkshopSaveAuthority(package:a,instanceID:ia.id)
        let backup=baseline
        // The exact attack originally succeeds because both declarations are V1.
        var swapped=a;swapped.id=b.id;swapped.name=b.name
        swapped.template.title.fallback = .string("DO NOT WRITE B")
        try reject("edited JSON swapped to same-version B"){_=try authority.applying(swapped,to:baseline)}
        try require("A and B unchanged after rejected attempt",baseline==backup)
        var modified=a;modified.template.title.fallback = .string("safe A")
        let saved=try authority.applying(modified,to:baseline)
        try require("explicit A changed only A",saved.package(a.id)?.version==2 && saved.package(b.id)==b && saved.instance(ib.id)==ib)
        try require("A instance UUID remains unchanged",saved.instance(ia.id)?.packageID==a.id)
        try reject("stale authority after save"){_=try authority.applying(modified,to:saved)}
        var wrongVersion=a;wrongVersion.version=2
        try reject("JSON base version changed"){_=try authority.applying(wrongVersion,to:baseline)}
        var renamed=b;renamed.id=a.id
        try reject("existing B name cannot overwrite A"){_=try authority.applying(renamed,to:baseline)}
        // A deleted component can be re-imported with its old declaration
        // UUID and V1 but a distinct durable internal row.
        var changedBase=baseline
        changedBase.packages[0].template.title.fallback = .string("different even with V1")
        try reject("same row/version different base declaration"){_=try authority.applying(modified,to:changedBase)}
        baseline.instances[0]=makeRow(a)
        baseline.selected=baseline.instances[0].id
        try reject("ABA same UUID/base, new row"){_=try authority.applying(modified,to:baseline)}
        try require("re-import state unaffected",baseline.package(a.id)==a && baseline.instances[0].id != ia.id)
        let newOwner=try WorkshopSaveAuthority(package:a,instanceID:baseline.instances[0].id)
        try require("explicit new row succeeds",try newOwner.applying(modified,to:baseline).package(a.id)?.version==2)
        // Invalid effective render values can obey the declaration's generic
        // 160-char text constraint but exceed RenderPlan.footer's 100 chars.
        var foot=a
        let d=ParameterDefinition(id:"test.footer",key:"foot",label:"附注",type:.text,defaultValue:.string("ok"),allowsGlobal:true,constraint:.init(maxLength:160))
        foot.parameters.append(d)
        foot.template.footer = .init(parameterID:d.id,fallback:.string("ok"))
        var fi=makeRow(foot)
        fi.overrides[d.id] = .string(String(repeating:"x",count:101))
        try SchemaValidator.value(fi.overrides[d.id]!,definition:d)
        var invalid=HostState(packages:[foot],instances:[fi],singleComponentModel:true,selected:fi.id)
        try invalid.validate()
        let invalidBefore=invalid
        try reject("101-char resolved footer fails actual compile/encode"){_=try invalid.prepareBridge(fi.id)}
        try require("no mutation on failed actual preparation",invalid==invalidBefore)
        invalid.instances[0].overrides[d.id] = .string(String(repeating:"x",count:100))
        let staged=try invalid.prepareBridge(fi.id,now:Date(timeIntervalSince1970:0))
        try require("100-character boundary accepted",try WidgetCodec.decodePlan(staged.data).footer.count==100)
        // Exact same desktop available space as the real CompositionNativeView.
        let pocket=try WorkshopRecipe.pocketMonth.applying(to:a)
        let row=makeRow(pocket)
        let plan=try WidgetCompiler.compile(package:pocket,instance:row,globals:[:],component:[:],
            revision:1,publicationID:row.id,createdAt:Date(timeIntervalSince1970:0))
        let c=plan.composition!
        try require("legacy wrong capacity reproduces PocketMonth rejection",CompositionGeometry.fit(c,width:118,height:104)==nil)
        for (w,h) in [(158.0,158.0),(338.0,158.0),(338.0,354.0)]{
            try require("real desktop capacity \(w)x\(h)",CompositionGeometry.fitsDesktop(c,width:w,height:h) &&
                        CompositionGeometry.fit(c,width:w-8,height:h-8) != nil)
        }
        try require("tiny malformed display rejected",!CompositionGeometry.fitsDesktop(c,width:20,height:20))
        try require("nonfinite display rejected",!CompositionGeometry.fitsDesktop(c,width:.nan,height:158))
        // Material policy does not simulate wallpaper; ordinary in full color
        // uses system light/dark only when explicitly selected, same as desktop.
        for material in DesktopMaterial.allCases{
            for preference in ComponentMaterialPreference.allCases{
                for color in [nil,"#ABCDEF"] as [String?]{
                    for full in [false,true]{
                        for dark in [false,true]{
                            let wanted:String?=material != .ordinary ? nil : (preference == .system && full ? (dark ? "#1C1C1E":"#F2F2F7") : color)
                            try require("ordinary resolver \(material) \(preference) \(color ?? "nil") \(full) \(dark)",
                                DesktopSurfacePolicy.ordinaryColor(material:material,preference:preference,customColor:color,fullColor:full,dark:dark)==wanted)
                        }
                    }
                }
            }
        }
        try require("package budget message 4 MiB",PackageImportError.tooLarge.localizedDescription.contains("4 MiB"))
        try require("individual image remains 1 MiB",PackageImportError.badPoster.localizedDescription.contains("1 MiB") && HostLimits.imageBytes==1_048_576)
        // Real user URL import now uses the bounded descriptor reader (B).
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("workbench-import-qa-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:dir)}
        let regular=dir.appendingPathComponent("valid.wpack")
        var padded=try WidgetCodec.encodePackage(a)
        padded.append(Data(repeating:32,count:HostLimits.packageBytes-padded.count))
        try padded.write(to:regular)
        try require("exact 4 MiB real URL import",try PackageImport.read(regular)==a)
        let oversize=dir.appendingPathComponent("oversize.wpack")
        try (padded+Data([32])).write(to:oversize)
        var correct=false
        do{_=try PackageImport.read(oversize)}catch PackageImportError.tooLarge{correct=true}
        try require("4 MiB +1 real URL import has exact budget error",correct)
        let link=dir.appendingPathComponent("link.wpack")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:regular)
        correct=false
        do{_=try PackageImport.read(link)}catch PackageImportError.notFile{correct=true}
        try require("symlink real URL import refused",correct)
        let fifo=dir.appendingPathComponent("pipe.wpack")
        try require("isolated FIFO fixture",fifo.path.withCString{Darwin.mkfifo($0,0o600)}==0)
        correct=false
        do{_=try PackageImport.read(fifo)}catch PackageImportError.notFile{correct=true}
        try require("FIFO real URL import refused without blocking",correct)
        // UI completion order may differ from the serial worker order.
        let session=UUID(),other=UUID()
        var gate=HostResultGate()
        try require("initial store gate has no session",gate.session==nil && gate.stateSequence==0)
        let first=gate.acceptState(session:session,sequence:1)
        try require("first load accepted",first.state && first.status && gate.session==session)
        try require("newer failed command accepted",gate.acceptFailure(session:session,sequence:3))
        let late=gate.acceptState(session:session,sequence:2)
        try require("late durable success accepted after newer failure",late.state && !late.status)
        try require("failure status remains newer than successful state",gate.stateSequence==2 && gate.statusSequence==3)
        try require("older state never overwrites newer record",!gate.acceptState(session:session,sequence:1).state)
        try require("duplicate result ignored",!gate.acceptState(session:session,sequence:2).state)
        try require("older failure never erases newer status",!gate.acceptFailure(session:session,sequence:2))
        try require("other session cannot replace owner",!gate.acceptState(session:other,sequence:99).state && !gate.acceptFailure(session:other,sequence:100))
        let current=gate.acceptState(session:session,sequence:4)
        try require("latest refresh applies state and status",current.state && current.status && gate.stateSequence==4 && gate.statusSequence==4)
        var freshGate=HostResultGate()
        try require("rebuilt UI binds new session explicitly",freshGate.acceptState(session:other,sequence:1).state && freshGate.session==other)
        print("PASS \(checks) workbench authority, effective render boundary, desktop geometry/material checks")
    }
}
