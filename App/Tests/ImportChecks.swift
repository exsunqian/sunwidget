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
        try rejected("1MiB+1 limit") {_=try PackageImport.decode(Data(repeating:0,count:1_048_577))}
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
        try rejected("oversized image 256KiB+1") {_=try PackageImport.decode(mutated{$0["poster"]=Data(repeating:0,count:262_145).base64EncodedString()})}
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
        let decodedBlank=try PackageImport.decode(PackageImport.encoded(blank))
        try check(decodedBlank==blank,"blank component encodes and imports")
        print("TOTAL",count,"PASSED")
    }
}
