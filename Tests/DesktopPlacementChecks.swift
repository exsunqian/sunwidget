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
        try recoveryChecks(p:p,q:q,i:i,j:j,original:original)
        print("Desktop placement and selection recovery checks PASS \(count)")
    }
    static func recoveryChecks(p:ComponentPackage,q:ComponentPackage,i:InstanceRecord,j:InstanceRecord,original:HostState)throws{
        func expect(_ label:String,_ truth:Bool){guard truth else{fatalError(label)};count+=1}
        func resolve(_ selected:String?=nil,_ parent:String?=nil,_ instance:String?=nil,_ fallback:String?=nil)->WidgetSelectionIdentity{
            .resolve(selected:selected,parent:parent,instance:instance,fallback:fallback)
        }
        expect("missing selection classified",resolve().reason == .missing)
        expect("explicit malformed remains terminal",resolve("bad",nil,i.id.uuidString).reason == .malformed)
        expect("valid UUID retained independently of catalog",resolve(i.id.uuidString,"bad",j.id.uuidString).instanceID == i.id)
        expect("legacy parent rejects malformed",resolve(nil,"bad",i.id.uuidString).reason == .invalidLegacyParent)
        expect("legitimate legacy fallback retains identity",resolve(nil,p.id.uuidString,nil," "+i.id.uuidString+"\n").reason == .legacyFallback)
        let record=CatalogRecord(packageID:p.id,packageName:"测试记录",instanceID:i.id,instanceName:"测试记录")
        let available=WidgetEntityRecovery.resolve([i.id.uuidString,"invalid",j.id.uuidString.lowercased()]){[record]}
        expect("only valid UUIDs in original order",available.entries.map(\.id)==[i.id.uuidString,j.id.uuidString])
        expect("catalog title only for matching exact UUID",available.entries.map(\.title)==["测试记录","待加载组件"] && available.usedFallback)
        let unavailable=WidgetEntityRecovery.resolve([j.id.uuidString]){throw HostError.unavailable("synthetic")}
        expect("query exception does not lose legitimate selected ID",unavailable.entries.count==1 && unavailable.entries[0].id==j.id.uuidString && !unavailable.catalogAvailable && unavailable.usedFallback)
        let malformed=WidgetEntityRecovery.resolve(["invalid"," "+i.id.uuidString]){fatalError("invalid identifiers need no read")}
        expect("malformed never replaced by guessed record",malformed.entries.isEmpty)
        // Real immutable catalog reader must neither seed nor migrate, and
        // read only identity/name from real on-disk state.
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("widget-selection-check-"+UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:root)}
        let disk=HostDiskStore(root:root)
        let fresh=try disk.readConfigurationCatalog()
        expect("pure query does not seed filesystem",fresh.isEmpty && !FileManager.default.fileExists(atPath:root.path))
        try disk.save(original)
        let file=root.appendingPathComponent("host-state.json")
        let bytes=try Data(contentsOf:file),records=try disk.readConfigurationCatalog(),after=try Data(contentsOf:file)
        expect("catalog read leaves authoritative state byte identical",after==bytes)
        expect("read actual independent UUIDs without other data",records.count==original.instances.count && records.contains{$0.packageID==q.id && $0.instanceID==j.id && $0.packageName==q.name})
        let bad=Data("{not-json".utf8);try bad.write(to:file)
        do{_ = try disk.readConfigurationCatalog();fatalError("corrupt state must not be rebuilt")}catch{
            let unchanged=try Data(contentsOf:file);expect("failed read preserves damaged file",unchanged==bad)
        }
        expect("healthy valid selection keeps scheduling unchanged",WidgetRecoveryWindow.reason(selection:.current,hasPlan:true,hasID:true,canSync:true)==nil)
        expect("previous healthy cache on receiving failure unchanged",WidgetRecoveryWindow.reason(selection:.legacyInstance,hasPlan:true,hasID:true,canSync:true)==nil)
        expect("missing selection gets bounded diagnostic recovery",WidgetRecoveryWindow.reason(selection:.missing,hasPlan:false,hasID:false,canSync:false) == .configuration)
        expect("gallery preview cannot spend missing-selection retry budget",WidgetRecoveryWindow.reason(selection:.missing,hasPlan:false,hasID:false,canSync:false,isPreview:true)==nil)
        expect("gallery preview cannot spend selected snapshot retry budget",WidgetRecoveryWindow.reason(selection:.current,hasPlan:false,hasID:true,canSync:true,isPreview:true)==nil)
        expect("waiting selected snapshot gets bounded recovery",WidgetRecoveryWindow.reason(selection:.current,hasPlan:false,hasID:true,canSync:true) == .delivery)
        expect("deleted/mismatched selection has no recovery polling",WidgetRecoveryWindow.reason(selection:.current,hasPlan:false,hasID:true,canSync:false)==nil)
        expect("malformed configuration has no recovery polling",WidgetRecoveryWindow.reason(selection:.malformed,hasPlan:false,hasID:false,canSync:false)==nil)
        let now=Date(timeIntervalSince1970:1_800_000_000), interval=WidgetRecoveryWindow.interval
        let first=WidgetRecoveryWindow.advance(previous:nil,now:now)
        let unreadable=WidgetRecoveryWindow.advance(previous:nil,now:now,persistedUnreadable:true)
        expect("unreadable persisted allowance fails closed, unlike absence",unreadable.requests==2 && unreadable.due==nil && unreadable.exhaustedAt==now)
        for wrong in [WidgetRecoveryWindow(requests:-1,due:now,exhaustedAt:nil),
                      WidgetRecoveryWindow(requests:2,due:now,exhaustedAt:now)] {
            let stopped=WidgetRecoveryWindow.advance(previous:wrong,now:now)
            expect("malformed persisted allowance fails closed",stopped.requests==2 && stopped.due==nil && stopped.exhaustedAt==now)
        }
        expect("first limited WidgetKit request",first.requests==1 && first.due==now.addingTimeInterval(interval))
        let duplicate=WidgetRecoveryWindow.advance(previous:first,now:now.addingTimeInterval(1))
        expect("duplicate request before due doesn't spend retry",duplicate==first)
        let second=WidgetRecoveryWindow.advance(previous:first,now:first.due!)
        expect("second and last scheduled retry",second.requests==2 && second.due==first.due!.addingTimeInterval(interval))
        let exhausted=WidgetRecoveryWindow.advance(previous:second,now:second.due!)
        expect("no infinite recovery timeline",exhausted.requests==2 && exhausted.due==nil && exhausted.exhaustedAt==second.due)
        expect("duplicate after exhaustion cannot resume loop",WidgetRecoveryWindow.advance(previous:exhausted,now:exhausted.exhaustedAt!.addingTimeInterval(10))==exhausted)
        let reopened=WidgetRecoveryWindow.advance(previous:exhausted,now:exhausted.exhaustedAt!.addingTimeInterval(WidgetRecoveryWindow.cooldown+1))
        expect("later externally requested timeline has new window",reopened.requests==1 && reopened.due != nil)
    }
}
