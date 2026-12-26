import Foundation

@main struct DesktopPlacementChecks {
    static var count=0
    static func check(_ label:String,_ actual:UUID?,_ expected:UUID?) {
        guard actual==expected else{fatalError(label)}
        count+=1
    }
    static func main()throws {
        let defaults=try BuiltinCatalog.editableDefaults(resourceDirectory:URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true))
        let base="com.example.synthetic.render"
        let legacyPackage=UUID()
        var p=WidgetCompiler.example();p.id=UUID();p.name="合成组件"
        var q=p;q.id=UUID();q.name="合成副本"
        let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
        let j=InstanceRecord(id:UUID(),packageID:q.id,name:q.name,overrides:[:],customDefinitions:[],revision:3)
        var state=HostState(packages:defaults.map(\.package)+[p,q],instances:defaults.map(\.instance)+[i,j])
        state.singleComponentModel=true;state.featuredCatalogVersion=1
        state.legacyIdentity=[i.id:.init(packageID:legacyPackage,packageName:"旧共同组件",instanceName:"旧组件一"),
                              j.id:.init(packageID:legacyPackage,packageName:"旧共同组件",instanceName:"旧组件二")]
        try state.validate()
        let original=state
        func resolve(kind:String?=nil,selected:String?=nil,parent:String?=nil,instance:String?=nil,fallback:String?=nil,personal:Bool=true)->UUID?{
            ConfiguredDesktopComponent(kind:kind ?? base,selectedID:selected,legacyPackageID:parent,legacyInstanceID:instance,fallbackID:fallback)
                .packageID(in:state,baseKind:base,threeKinds:personal)
        }
        // Same identity for all three proved kinds; non-personal does not
        // accept the separately registered personal glass kinds.
        for (k,material) in DesktopMaterial.allCases.enumerated(){
            let kind=material.kind(base:base)
            for d in defaults{
                check("exact personal kind and stable builtin identity",resolve(kind:kind,selected:d.instance.id.uuidString),d.package.id)
                check("public kind availability",resolve(kind:kind,selected:d.instance.id.uuidString,personal:false),k==0 ? d.package.id:nil)
                check("valid legacy builtin pair",resolve(kind:kind,parent:d.package.id.uuidString,instance:d.instance.id.uuidString),d.package.id)
                check("legacy reserved mismatched pair",resolve(kind:kind,parent:p.id.uuidString,instance:d.instance.id.uuidString),nil)
            }
            check("exact custom selection",resolve(kind:kind,selected:i.id.uuidString),p.id)
            check("distinct copied identity",resolve(kind:kind,selected:j.id.uuidString),q.id)
            check("same old parent resolves exact first instance",resolve(kind:kind,parent:legacyPackage.uuidString,instance:i.id.uuidString),p.id)
            check("same old parent resolves exact second instance",resolve(kind:kind,parent:legacyPackage.uuidString,instance:j.id.uuidString),q.id)
        }
        check("new selection wins despite stale old parameters",resolve(selected:j.id.uuidString,parent:"bad",instance:i.id.uuidString,fallback:i.id.uuidString),q.id)
        check("malformed explicit selected doesn't fall back",resolve(selected:"bad",instance:i.id.uuidString),nil)
        check("unknown valid selected doesn't fall back",resolve(selected:UUID().uuidString,instance:i.id.uuidString),nil)
        check("package UUID is not instance UUID",resolve(selected:p.id.uuidString),nil)
        check("blank selected doesn't fall back",resolve(selected:"",instance:i.id.uuidString),nil)
        check("lowercase UUID accepted",resolve(selected:i.id.uuidString.lowercased()),p.id)
        check("explicit entity whitespace not allowed",resolve(selected:" "+i.id.uuidString),nil)
        check("legacy instance only",resolve(instance:i.id.uuidString),p.id)
        check("legacy fallback trimmed",resolve(fallback:" "+j.id.uuidString+"\n"),q.id)
        check("legacy parent and fallback validated",resolve(parent:legacyPackage.uuidString,fallback:i.id.uuidString),p.id)
        check("invalid legacy parent fails",resolve(parent:"bad",instance:i.id.uuidString),nil)
        check("mismatched live parent fails",resolve(parent:q.id.uuidString,instance:i.id.uuidString),nil)
        check("no selection no badge",resolve(),nil)
        check("parent alone no badge",resolve(parent:legacyPackage.uuidString),nil)
        check("receipt or UI focus not a configuration",resolve(),nil)
        check("removed/unknown configuration",resolve(selected:UUID().uuidString),nil)
        for falseKind in [base+".probe",base+".clear.other","other.app.render","",base.uppercased()]{
            check("unrecognized kind ignored",resolve(kind:falseKind,selected:i.id.uuidString),nil)
        }
        // Selection queries cannot mutate a record or copy sensitive data.
        guard state==original else{fatalError("read-only projection changed state")}
        count+=1
        try state.removeComponent(p.id)
        check("deleted target cannot be currently used",resolve(selected:i.id.uuidString),nil)
        check("independent copy remains valid",resolve(selected:j.id.uuidString),q.id)
        print("Desktop placement checks PASS \(count)")
    }
}
