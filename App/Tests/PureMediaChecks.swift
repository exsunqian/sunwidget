import Foundation
@main struct PureMediaChecks {
    static func expect(_ ok:@autoclosure ()throws->Bool,_ reason:String)throws {
        guard try ok() else{throw HostError.invalid(reason)}
    }
    static func reject(_ body:()throws->Void)throws{
        var accepted=true
        do{try body()}catch{accepted=false}
        try expect(!accepted,"invalid media accepted")
    }
    static func main()throws{
        let gif=Data(base64Encoded:"R0lGODlhBAAEAIEAAP8AAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAABAAEAAAICQABCBxIsCCAgAAh+QQBFAABACwAAAAABAAEAIEAAP8AAAAAAAAAAAAICQABCBxIsCCAgAA7")!
        let image=ModuleSpec.sampleImage!
        let p=try PureMediaInput(image:image,gif:gif).package(name:"媒体测试",fit:.fill)
        let b=try PackageImport.encoded(p)
        try expect(try PackageImport.decode(b)==p,"import roundtrip")
        try expect(try WidgetCodec.decodePackage(b)==p,"persistent package")
        let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
        let plan=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:Date())
        let restored=try WidgetCodec.decodePlan(WidgetCodec.encodePlan(plan))
        try expect(restored.composition?.media?.gif==gif,"media publication roundtrip")
        try expect(restored.composition?.workReadout==nil && restored.frames.isEmpty && !restored.animationRequested,"absence of fabricated business data")
        for (w,h) in [(158.0,158.0),(338.0,158.0),(338.0,354.0)]{
            try expect(CompositionGeometry.fitsDesktop(restored.composition!,width:w,height:h),"family fit")
        }
        try reject {var bad=p;bad.template.composition?.media?.gif=Data([1,2,3]);_=try PackageImport.encoded(bad)}
        try reject {var bad=p;bad.template.composition?.media?.nativeAction="unknown";_=try PackageImport.encoded(bad)}
        try reject {var bad=p;bad.template.composition?.modules.append(.init(kind:.earnedToday));_=try PackageImport.encoded(bad)}
        try reject {var bad=p;bad.template.title.fallback = .string("意外标题");_=try PackageImport.encoded(bad)}
        try reject {var bad=p;bad.template.composition?.media?.gif=Data(count:1_048_577);_=try PackageImport.encoded(bad)}
        let native=try PureMediaInput(image:image,gif:nil).package(name:"动作测试",fit:.fit,action:.rabbitGame)
        try expect(try PackageImport.decode(PackageImport.encoded(native)).template.composition?.media?.action == .rabbitGame,"native whitelist")
        print("PASS pure media import, encode, publication, all families, native whitelist, rejection")
    }
}
