import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers
@main struct PureMediaChecks {
    static func expect(_ ok:@autoclosure ()throws->Bool,_ reason:String)throws {
        guard try ok() else{throw HostError.invalid(reason)}
    }
    static func reject(_ label:String="invalid media",_ body:()throws->Void)throws{
        var accepted=true
        do{try body()}catch{accepted=false}
        try expect(!accepted,label+" unexpectedly accepted")
    }
    static func syntheticGIF(side:Int,frames:Int)throws->Data {
        let bytes=NSMutableData()
        guard let dest=CGImageDestinationCreateWithData(bytes as CFMutableData,UTType.gif.identifier as CFString,frames,nil)
        else{throw HostError.invalid("synthetic GIF destination")}
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for i in 0..<frames {
            guard let cg=CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:0,
                    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{throw HostError.invalid("synthetic GIF canvas")}
            cg.setFillColor(red:CGFloat(i)/CGFloat(frames),green:0.3,blue:0.5,alpha:1)
            cg.fill(CGRect(x:0,y:0,width:CGFloat(side),height:CGFloat(side)))
            guard let img=cg.makeImage() else{throw HostError.invalid("synthetic GIF frame")}
            CGImageDestinationAddImage(dest,img,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.1]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else{throw HostError.invalid("synthetic GIF encode")}
        return bytes as Data
    }
    static func main()throws{
        let gif=Data(base64Encoded:"R0lGODlhBAAEAIEAAP8AAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAABAAEAAAICQABCBxIsCCAgAAh+QQBFAABACwAAAAABAAEAIEAAP8AAAAAAAAAAAAICQABCBxIsCCAgAA7")!
        let image=ModuleSpec.sampleImage!
        let selected=try PureMediaReadCommand.decode(gif)
        try expect(selected.gif==gif && !selected.compressed,"small GIF direct import")
        let synthetic=try syntheticGIF(side:64,frames:3)
        let info=try PureMediaSpec.inspectGIF(synthetic)
        try expect(info.width==64 && info.height==64 && info.count==3,"ImageIO GIF container metadata regression")
        let source=try PureMediaReadCommand.decode(synthetic)
        try expect(source.gif==synthetic,"three-frame synthetic GIF direct file decode")
        let large=try syntheticGIF(side:560,frames:96)
        let compressed=try PureMediaReadCommand.decode(large)
        let bounded=try PureMediaSpec.inspectGIF(compressed.gif!)
        try expect(bounded.width<=256 && bounded.height<=256 && bounded.count==96 && compressed.compressed,"96-frame source auto-normalization")
        try expect(compressed.gif!.count<=1_048_576,"normalized GIF byte limit")
        try reject{_=try PureMediaReadCommand.decode(Data(gif.dropLast()))}
        try reject{var extra=gif;extra.append(0);_=try PureMediaReadCommand.decode(extra)}
        try reject{var bomb=gif;bomb[6]=255;bomb[7]=255;_=try PureMediaReadCommand.decode(bomb)}
        let malformed=Data([137,80,78,71,13,10,26,10,0])
        do{_=try PureMediaReadCommand.decode(malformed);throw HostError.invalid("accepted malformed PNG")}
        catch PackageImportError.badPoster{}
        try expect(try PureMediaReadCommand.decode(image).gif==nil,"PNG direct read")

        let p=try PureMediaInput(image:image,gif:gif).package(name:"媒体测试",fit:.fill)
        let b=try PackageImport.encoded(p)
        try expect(try PackageImport.decode(b)==p,"import roundtrip")
        try expect(try WidgetCodec.decodePackage(b)==p,"persistent package")
        let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
        let plan=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:Date())
        let restored=try WidgetCodec.decodePlan(WidgetCodec.encodePlan(plan))
        try expect(plan.composition?.media?.gif==gif && restored.composition?.media?.gif==nil && restored.composition?.modules.first?.image==image,"App GIF retained; published still only")
        try expect(restored.composition?.workReadout==nil && restored.frames.isEmpty && !restored.animationRequested,"absence of fabricated business data")
        for (w,h) in [(158.0,158.0),(338.0,158.0),(338.0,354.0)]{
            try expect(CompositionGeometry.fitsDesktop(restored.composition!,width:w,height:h),"family fit")
        }
        // encoded() is a size-bounded JSON writer, not the schema/import boundary.
        // Produce bytes outside reject{}: failure to make a fixture must fail the test.
        func checkInvalid(_ name:String,_ mutate:(inout ComponentPackage)->Void)throws{
            var bad=p
            mutate(&bad)
            let bytes=try JSONEncoder().encode(bad)
            try expect(bytes.count<=PackageImport.limit,"fixture exceeds transport limit: "+name)
            try reject(name+" / file import"){_=try PackageImport.decode(bytes)}
            try reject(name+" / persistent read"){_=try WidgetCodec.decodePackage(bytes)}
            try reject(name+" / persistent write"){_=try WidgetCodec.encodePackage(bad)}
            try reject(name+" / compile"){_=try WidgetCompiler.compile(package:bad,instance:i,globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:Date())}
        }
        try checkInvalid("invalid GIF"){$0.template.composition?.media?.gif=Data([1,2,3])}
        try checkInvalid("unknown action"){
            $0.template.composition?.media?.gif=nil
            $0.template.composition?.media?.nativeAction="unknown"
        }
        try checkInvalid("GIF plus native action"){$0.template.composition?.media?.nativeAction=NativePetAction.rabbitGame.rawValue}
        try checkInvalid("extra business module"){$0.template.composition?.modules.append(.init(kind:.earnedToday))}
        try checkInvalid("nonempty title"){$0.template.title.fallback = .string("意外标题")}
        try checkInvalid("oversized media"){$0.template.composition?.media?.gif=Data(count:1_048_577)}
        try expect(restored.composition?.media?.fit == .fill,"desktop poster preserves fill")
        let native=try PureMediaInput(image:image,gif:nil).package(name:"动作测试",fit:.fit,action:.rabbitGame)
        try expect(try PackageImport.decode(PackageImport.encoded(native)).template.composition?.media?.action == .rabbitGame,"native whitelist")
        print("PASS pure media import, encode, publication, all families, native whitelist, rejection")
    }
}
