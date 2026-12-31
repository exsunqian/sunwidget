import Foundation
@main struct FeaturedIndependentChecks {
 static func main()throws{
    let root=URL(fileURLWithPath:CommandLine.arguments[1])
    let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    let bundleURL=tmp.appendingPathComponent("FeaturedTest.bundle",isDirectory:true), contents=bundleURL.appendingPathComponent("Contents",isDirectory:true), resources=contents.appendingPathComponent("Resources",isDirectory:true)
    try FileManager.default.createDirectory(at:resources,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:tmp)}
    try FileManager.default.copyItem(at:root.appendingPathComponent("AnimalAssets"),to:resources.appendingPathComponent("AnimalAssets"))
    for name in ["Piggy","Penguin","Otter"] {try FileManager.default.copyItem(at:root.appendingPathComponent(name+".wpack"),to:resources.appendingPathComponent(name+".wpack"))}
    try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"com.example.sunwidget.featured-fixture","CFBundleName":"FeaturedTest","CFBundlePackageType":"BNDL","CFBundleVersion":"1"],format:.xml,options:0).write(to:contents.appendingPathComponent("Info.plist"))
    let bundle=Bundle(url:bundleURL)!
    var n=0;func check(_ c:Bool,_ label:String){precondition(c,label);n+=1}
    let original=try BuiltinCatalog.examples(resourceDirectory:root,bundle:bundle)
    var ids=Set<UUID>()
    for role in FeaturedComponent.allCases{
        for _ in 0..<3{
            let p=try PackageImport.featured(role,in:bundle,resourceDirectory:root)
            check(p.version==1 && p.name==role.title,"editable starter identity")
            check(!BuiltinCatalog.isReservedPackage(p.id) && ids.insert(p.id).inserted,"fresh nonreserved identity")
            check(try PackageImport.decode(PackageImport.encoded(p))==p,"round trip")
            let iid=UUID(),row=InstanceRecord(id:iid,packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
            let render=try WidgetCompiler.compile(package:p,instance:row,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:Date())
            check(render.packageID==p.id && render.instanceID==iid,"same selection identity")
            check(render.weatherStation==nil && render.composition?.workReadout==nil,"does not write personal data or weather selection")
            switch role {
            case .pig,.penguin:
                let module:ModuleKind=role == .pig ? .earnedToday:.offDutyCountdown
                let m=render.composition?.modules ?? []
                check(render.composition?.layout == .aiScene && m.map(\.kind)==[module],"correct work module and AI scene")
                check(m.allSatisfy{$0.image==nil},"no legacy animal placeholder")
            case .otter:
                check(render.kind == .aiWeather && p.poster==nil && AICompanionSceneEligibility.poster(render,explicit:false),"weather AI scene without legacy poster")
                check(render.title=="GPT 龙娘 · 天气" && render.metric=="未选择城市" && render.subtitle=="请先设置天气","no fake location/temperature")
                check(p.parameters.allSatisfy{!$0.allowsGlobal},"legacy sample cannot inherit global demo data")
                check(NativePetSpecies.otter.legacyAction(title:render.title,metric:render.metric,subtitle:render.subtitle)==nil,"unconfigured weather uses still unknown")
            }
        }
    }
    check(ids.count==9,"nine editable unique ids")
    let after=try BuiltinCatalog.examples(resourceDirectory:root,bundle:bundle)
    check(after.map(\.package)==original.map(\.package) && after.map(\.instance)==original.map(\.instance),"old reserved sample declarations and IDs untouched")
    print("PASS \(n) independent featured package checks")
 }
}
