import Foundation
import SwiftUI
import UniformTypeIdentifiers
import ImageIO
import CoreGraphics

extension UTType {
    static let widgetPackage = UTType(exportedAs: ProcessIdentity.packageUTI, conformingTo: .json)
}

enum PackageImportError: LocalizedError {
    case unsupported, tooLarge, notFile, badJSON, unknownField(String), duplicateKey(String), excessiveStructure, badPoster, invalidPackage
    var errorDescription: String? {
        switch self {
        case .unsupported: return "仅支持 .wpack 或 .json 声明式组件包。SWT、ZIP、JS、JSX 不会被执行或导入。"
        case .tooLarge: return "组件包超过 \(HostLimits.packageBytes / 1_048_576) MiB 本地导入预算。"
        case .notFile: return "请选一个普通的本地文件，不支持目录或符号链接。"
        case .badJSON: return "JSON 无法解析，请检查格式。"
        case .unknownField(let key): return "不支持的字段：\(key)。请移除后重新导入。"
        case .duplicateKey(let key): return "JSON 有重复字段：\(key)，已拒绝导入。"
        case .excessiveStructure: return "JSON 层级或节点数超过限制。"
        case .badPoster: return "图片必须是单帧 JPEG/PNG，≤1 MiB，宽高≤1024，总像素≤1,048,576。"
        case .invalidPackage: return "版本、名称或字段数量不符合组件包规则。"
        }
    }
}

/// Conservative, bounded JSON lexical pass. Foundation still validates syntax and Swift types.
/// Reject duplicate object keys (including escape-equivalent keys), huge nesting, and trailing tokens.
private struct JSONGate {
    let bytes: [UInt8]
    var i = 0
    var nodes = 0
    init(_ data: Data) { bytes = Array(data) }
    mutating func inspect() throws {
        try value(0)
        whitespace()
        guard i == bytes.count else { throw PackageImportError.badJSON }
    }
    mutating func whitespace() {
        while i < bytes.count && [UInt8(9),10,13,32].contains(bytes[i]) { i += 1 }
    }
    mutating func consume(_ c: UInt8) -> Bool {
        whitespace()
        if i < bytes.count, bytes[i] == c { i += 1; return true }
        return false
    }
    mutating func stringToken() throws -> Range<Int> {
        whitespace()
        guard i < bytes.count, bytes[i] == 34 else { throw PackageImportError.badJSON }
        let start = i
        i += 1
        while i < bytes.count {
            let c = bytes[i]
            i += 1
            if c == 34 { return start..<i }
            if c == 92 {
                guard i < bytes.count else { throw PackageImportError.badJSON }
                i += 1
            } else if c < 32 {
                throw PackageImportError.badJSON
            }
        }
        throw PackageImportError.badJSON
    }
    mutating func value(_ depth: Int) throws {
        guard depth <= 16, nodes < 8192 else { throw PackageImportError.excessiveStructure }
        nodes += 1
        whitespace()
        guard i < bytes.count else { throw PackageImportError.badJSON }
        switch bytes[i] {
        case 123: // object
            i += 1
            if consume(125) { return }
            var keys = Set<String>()
            while true {
                let range = try stringToken()
                guard range.count <= 512,
                      let key = try? JSONDecoder().decode(String.self, from: Data(bytes[range])) else {
                    throw PackageImportError.badJSON
                }
                guard keys.insert(key).inserted else { throw PackageImportError.duplicateKey(key) }
                guard consume(58) else { throw PackageImportError.badJSON }
                try value(depth + 1)
                if consume(125) { return }
                guard consume(44) else { throw PackageImportError.badJSON }
            }
        case 91: // array
            i += 1
            if consume(93) { return }
            while true {
                try value(depth + 1)
                if consume(93) { return }
                guard consume(44) else { throw PackageImportError.badJSON }
            }
        case 34:
            _ = try stringToken()
        default:
            let start = i
            while i < bytes.count && ![UInt8(9),10,13,32,44,93,125].contains(bytes[i]) { i += 1 }
            guard i > start else { throw PackageImportError.badJSON }
        }
    }
}

struct PackageReadFileCommand:HostFileCommand {
    let url:URL
    func execute()throws->ComponentPackage{try PackageImport.read(url)}
}
struct PackageEncodeCommand:HostFileCommand {
    let package:ComponentPackage
    func execute()throws->Data{try PackageImport.encoded(package)}
}

struct PureMediaReadCommand:HostFileCommand {
    let url:URL
    func execute()throws->PureMediaInput{
        let grant=url.startAccessingSecurityScopedResource()
        defer{if grant{url.stopAccessingSecurityScopedResource()}}
        let bytes:Data
        do{bytes=try AtomicFiles.readChecked(url,maxBytes:PureMediaSpec.maxGIFInputBytes)}
        catch AtomicFileReadError.tooLarge{throw HostError.invalid("媒体源文件超过 4 MiB")}
        return try Self.decode(bytes)
    }
    static func decode(_ bytes:Data)throws->PureMediaInput{
        if bytes.starts(with:[UInt8(137),80,78,71,13,10,26,10]) || bytes.starts(with:[UInt8(255),216,255]){
            // Format-specific errors: a malformed PNG never falls through to GIF.
            do{try SchemaValidator.image(bytes)}catch{throw PackageImportError.badPoster}
            guard let src=CGImageSourceCreateWithData(bytes as CFData,nil),
                  CGImageSourceCreateImageAtIndex(src,0,nil) != nil,CGImageSourceGetStatusAtIndex(src,0) == .statusComplete else{throw PackageImportError.badPoster}
            return .init(image:bytes,gif:nil)
        }
        guard bytes.starts(with:"GIF87a".utf8) || bytes.starts(with:"GIF89a".utf8) else{
            throw HostError.invalid("仅支持有效的 PNG、JPEG 或 GIF 文件")
        }
        let source=try PureMediaSpec.gifSource(bytes,input:true)
        let info=try PureMediaSpec.inspectGIF(bytes,input:true)
        try verifyFrames(source)
        var normalized=bytes,compressed=false
        if (try? PureMediaSpec.inspectGIF(bytes)) == nil{
            // Re-encode one full composited frame at a time. Bound both
            // source work and destination pixels; do not load an array of
            // full-resolution original frames. Never write an oversized WPACK.
            var accepted:Data?
            for side in [256,224,192,160] {
                if let output=try resizedGIF(source,info:info,side:side),
                   (try? PureMediaSpec.inspectGIF(output)) != nil{
                    let test=try PureMediaSpec.gifSource(output)
                    try verifyFrames(test)
                    accepted=output;break
                }
            }
            guard let accepted else{throw HostError.invalid("GIF 无法压缩到安全预算；请在外部缩小分辨率后导入")}
            normalized=accepted;compressed=true
        }
        let src=try PureMediaSpec.gifSource(normalized)
        guard let first=CGImageSourceCreateImageAtIndex(src,0,nil) else{throw HostError.invalid("GIF 首帧损坏")}
        let poster=try encodePoster(first)
        return .init(image:poster,gif:normalized,compressed:compressed)
    }
    static func verifyFrames(_ src:CGImageSource)throws{
        for i in 0..<CGImageSourceGetCount(src){
            let valid=autoreleasepool{
                CGImageSourceCreateImageAtIndex(src,i,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary) != nil &&
                    CGImageSourceGetStatusAtIndex(src,i) == .statusComplete
            }
            guard valid else{throw HostError.invalid("GIF 第 \(i+1) 帧损坏")}
        }
    }
    private static func resizedGIF(_ src:CGImageSource,info:PureMediaSpec.GIFInfo,side:Int)throws->Data?{
        let ratio=min(1.0,Double(side)/Double(max(info.width,info.height)))
        let w=max(1,Int((Double(info.width)*ratio).rounded())),h=max(1,Int((Double(info.height)*ratio).rounded()))
        let out=NSMutableData()
        guard let dest=CGImageDestinationCreateWithData(out as CFMutableData,UTType.gif.identifier as CFString,info.count,nil)
        else{return nil}
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for index in 0..<info.count{
            let ok=autoreleasepool{
                guard let img=CGImageSourceCreateImageAtIndex(src,index,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary),
                      img.width==info.width,img.height==info.height,
                      let canvas=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,
                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
                else{return false}
                canvas.interpolationQuality = .high
                canvas.draw(img,in:CGRect(x:0,y:0,width:CGFloat(w),height:CGFloat(h)))
                guard let frame=canvas.makeImage() else{return false}
                let delay=PureMediaSpec.delay(src,index)
                CGImageDestinationAddImage(dest,frame,[kCGImagePropertyGIFDictionary:[
                    kCGImagePropertyGIFDelayTime:delay,kCGImagePropertyGIFUnclampedDelayTime:delay]] as CFDictionary)
                return true
            }
            guard ok else{throw HostError.invalid("此 GIF 含无法安全转换的局部帧；请先在外部合成完整帧并缩小")}
        }
        guard CGImageDestinationFinalize(dest),out.length<=PureMediaSpec.maxGIFBytes else{return nil}
        return out as Data
    }
    private static func encodePoster(_ first:CGImage)throws->Data {
        // Most GIF first frames fit as PNG. A large detailed first frame
        // is thumbnailed without removing transparency.
        for side in [1024,512,256]{
            let scale=min(1.0,Double(side)/Double(max(first.width,first.height)))
            let w=max(1,Int(Double(first.width)*scale)),h=max(1,Int(Double(first.height)*scale))
            guard let canvas=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{continue}
            canvas.interpolationQuality = .high
            canvas.draw(first,in:CGRect(x:0,y:0,width:CGFloat(w),height:CGFloat(h)))
            guard let image=canvas.makeImage() else{continue}
            let out=NSMutableData()
            guard let dest=CGImageDestinationCreateWithData(out as CFMutableData,UTType.png.identifier as CFString,1,nil) else{continue}
            CGImageDestinationAddImage(dest,image,nil)
            if CGImageDestinationFinalize(dest),(try? SchemaValidator.image(out as Data)) != nil{return out as Data}
        }
        throw HostError.invalid("GIF 首帧未能安全转换为 PNG")
    }
}
struct PureMediaInput:Sendable {
    let image:Data
    let gif:Data?
    var compressed:Bool=false
    func package(name:String,fit:PureMediaFit,action:NativePetAction?=nil,original:ComponentPackage?=nil)throws->ComponentPackage{
        var p=original ?? PackageImport.blank(name:name)
        p.name=name;p.summary="纯媒体展示 · 不读取业务数据"
        p.parameters=[]
        var t=p.template
        let empty=BindingSpec(parameterID:nil,fallback:.string(""))
        t.title=empty;t.metric=empty;t.subtitle=empty;t.footer=empty
        t.accent = .init(parameterID:nil,fallback:.hexColor("#FFFFFF"))
        t.background = .init(parameterID:nil,fallback:.hexColor("#202020"))
        t.intensity = .init(parameterID:nil,fallback:.choice("medium"))
        t.animated = .init(parameterID:nil,fallback:.flag(false))
        t.composition=CompositionSpec(layout:.vertical,modules:[ModuleSpec(kind:.image,image:image,scale:.large)],media:.init(fit:fit,gif:gif,nativeAction:action?.rawValue))
        p.template=t
        try SchemaValidator.package(p)
        return p
    }
}

enum PackageImport {
    static let limit = HostLimits.packageBytes

    static func read(_ url: URL) throws -> ComponentPackage {
        let ext = url.pathExtension.lowercased()
        guard ext == "wpack" || ext == "json" else { throw PackageImportError.unsupported }
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        // Shared AtomicFiles opens once with no-follow/nonblocking and
        // validates type, length and metadata on that same fd. Never
        // authorize a second pathname open using pre-open resource values.
        let data:Data
        do{data=try AtomicFiles.readChecked(url,maxBytes:limit)}
        catch AtomicFileReadError.tooLarge{throw PackageImportError.tooLarge}
        catch AtomicFileReadError.notRegularFile{throw PackageImportError.notFile}
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> ComponentPackage {
        guard data.count <= limit else { throw PackageImportError.tooLarge }
        var gate = JSONGate(data)
        try gate.inspect()
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PackageImportError.badJSON
        }
        // Codable deliberately ignores unknown keys. The importer does not.
        try keys(object, ["schemaVersion","id","version","name","summary","parameters","template","poster"], "package")
        guard let parameters = object["parameters"] as? [[String:Any]],
              let template = object["template"] as? [String:Any], parameters.count <= HostLimits.maxParameters else {
            throw PackageImportError.invalidPackage
        }
        for (index, def) in parameters.enumerated() {
            let path = "parameters[\(index)]"
            try keys(def, ["id","key","label","type","defaultValue","allowsGlobal","constraint"], path)
            try valueKeys(def["defaultValue"], path + ".defaultValue")
            if let constraint = def["constraint"] as? [String:Any] {
                try keys(constraint, ["required","maxLength","minimum","maximum","step","options"], path + ".constraint")
            } else { throw PackageImportError.badJSON }
        }
        let slots = ["title","metric","subtitle","footer","accent","background","intensity","animated"]
        try keys(template, Set(slots + ["kind","composition"]), "template")
        for slot in slots {
            guard let bind = template[slot] as? [String:Any] else { throw PackageImportError.badJSON }
            try keys(bind, ["parameterID","fallback"], "template." + slot)
            try valueKeys(bind["fallback"], "template." + slot + ".fallback")
        }
        if let composition = template["composition"], !(composition is NSNull) {
            guard let object=composition as? [String:Any], let modules=object["modules"] as? [[String:Any]], (1...12).contains(modules.count) else {throw PackageImportError.badJSON}
            try keys(object, ["layout","spacing","appearance","modules","media"], "template.composition")
            if let media=object["media"], !(media is NSNull){
                guard let dict=media as? [String:Any] else{throw PackageImportError.badJSON}
                try keys(dict,["fit","gif","nativeAction"],"template.composition.media")
            }
            if let raw=object["appearance"], !(raw is NSNull) {
                guard let appearance=raw as? [String:Any] else {throw PackageImportError.badJSON}
                try keys(appearance, ["gradient","cornerRadius"], "template.composition.appearance")
                if let gradient=appearance["gradient"], !(gradient is NSNull) {
                    guard let colors=gradient as? [[String:Any]], (2...3).contains(colors.count) else {throw PackageImportError.badJSON}
                    for (i,b) in colors.enumerated(){try bindingKeys(b,"template.composition.appearance.gradient[\(i)]")}
                }
            }
            for (i,m) in modules.enumerated(){
                let path="template.composition.modules[\(i)]"
                let isSeries = ["sparkline","barChart"].contains(m["kind"] as? String ?? "")
                var allowed: Set<String> = ["id","kind","value","caption","tint","image","scale"]
                if isSeries { allowed.insert("samples") }
                if let kind=(m["kind"] as? String).flatMap(ModuleKind.init(rawValue:)),kind.defaultCellAlignment != nil {
                    allowed.insert("alignment")
                }
                try keys(m,allowed,path)
                if isSeries {
                    guard let values=m["samples"] as? [Any], (1...31).contains(values.count) else {
                        throw HostError.invalid("每张图需要 1 至 31 个手填数字")
                    }
                    // Codable checks number types (including booleans); Shared validates range.
                }
                for key in ["value","caption","tint"]{
                    if let b=m[key], !(b is NSNull){try bindingKeys(b,path+"."+key)}
                }
            }
        }
        let package = try JSONDecoder().decode(ComponentPackage.self, from: data)
        if let gif=package.template.composition?.media?.gif {
            let source=try PureMediaSpec.gifSource(gif)
            try PureMediaReadCommand.verifyFrames(source)
        }
        guard package.schemaVersion == 1, package.version >= 1,
              !package.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              package.name.count <= 48, package.summary.count <= 160 else { throw PackageImportError.invalidPackage }
        if let poster = package.poster { try checkPoster(poster) }
        for m in package.template.composition?.modules ?? []{if let image=m.image {try checkPoster(image)}}
        try SchemaValidator.package(package)
        return package
    }

    private static func keys(_ object: [String:Any], _ allowed: Set<String>, _ path: String) throws {
        if let unexpected = object.keys.sorted().first(where: { !allowed.contains($0) }) {
            throw PackageImportError.unknownField(path + "." + unexpected)
        }
    }
    private static func bindingKeys(_ value:Any,_ path:String)throws {
        guard let binding=value as? [String:Any] else {throw PackageImportError.badJSON}
        try keys(binding,["parameterID","fallback"],path)
        try valueKeys(binding["fallback"],path+".fallback")
    }
    private static func valueKeys(_ object: Any?, _ path: String) throws {
        guard let def = object as? [String:Any] else { throw PackageImportError.badJSON }
        try keys(def, ["type","text","number","bool"], path)
    }
    static func checkPoster(_ data: Data) throws {
        guard !data.isEmpty, data.count <= HostLimits.imageBytes,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source) == 1,
              let type = CGImageSourceGetType(source) as String?,
              type == UTType.jpeg.identifier || type == UTType.png.identifier,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, [kCGImageSourceShouldCache:false] as CFDictionary) as? [CFString:Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0, width <= HostLimits.maxImageDimension, height <= HostLimits.maxImageDimension, width * height <= HostLimits.maxImagePixels else {
            throw PackageImportError.badPoster
        }
    }
    static func loadSample(_ name: String) throws -> ComponentPackage {
        guard ["Piggy","Penguin","Otter"].contains(name),
              let url = Bundle.main.url(forResource: name, withExtension: "wpack") else { throw PackageImportError.notFile }
        var p = try read(url)
        p.id = UUID() // each explicit template creation becomes a new project, never overwrites
        return p
    }
    static func encoded(_ package: ComponentPackage) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(package)
        guard data.count <= limit else { throw PackageImportError.tooLarge }
        return data
    }
    /// A fresh portable template, never a migration or a saved-instance mutation.
    /// Artwork is copied into the package; importing devices need no catalog lookup.
    static func curatedPet(name:String,animal:WorkshopAnimal,finish:AnimalFinish,kind:ModuleKind,
                           background:String,accent:String,in bundle:Bundle = .main)throws->ComponentPackage{
        guard kind.isWork else{throw HostError.invalid("伙伴模板支持下班倒计时或今日工资估算。")}
        return try petDefinition(name:name,animal:animal,finish:finish,kind:kind,background:background,
                                 accent:accent,png:animal.imageData(finish,in:bundle))
    }
    private static func petDefinition(name:String,animal:WorkshopAnimal,finish:AnimalFinish,kind:ModuleKind,
                                      background:String,accent:String,png:Data)throws->ComponentPackage{
        let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard SchemaValidator.cleanName(title,max:48) else{throw HostError.invalid("名称需为 1–48 个字符。")}
        guard SchemaValidator.hex(background),SchemaValidator.hex(accent) else{throw HostError.invalid("配色不是有效的十六进制色值。")}
        func palette(_ key:String,_ label:String,_ color:String)->ParameterDefinition{
            .init(id:"pet."+key,key:key,label:label,type:.color,defaultValue:.hexColor(color),allowsGlobal:false,constraint:.init())
        }
        let paper=palette("paper","场景底色",background),ink=palette("ink","场景强调色",accent)
        var p=blank(name:title)
        p.parameters=[paper,ink]
        p.summary=animal.label+" · "+finish.label+" · "+kind.label+"；角色为本机静态插画。"
        p.template.background = .init(parameterID:paper.id,fallback:paper.defaultValue)
        p.template.accent = .init(parameterID:ink.id,fallback:ink.defaultValue)
        p.template.title = .init(parameterID:nil,fallback:.string(animal.label+"伙伴"))
        p.template.composition = .init(layout:.petScene,spacing:6,appearance:.init(cornerRadius:20),
                                       modules:[.init(kind:kind,scale:.large),.init(kind:.image,image:png,scale:.large)])
        try SchemaValidator.package(p)
        return p
    }
    /// Explicit independent copy of a featured declaration. The actual built-in
    /// is seeded by HostDiskStore and has its own durable reserved identity.
    static func featured(_ item:FeaturedComponent,in bundle:Bundle = .main,resourceDirectory:URL?=nil)throws->ComponentPackage{
        var p=try BuiltinCatalog.editableDefault(item,resourceDirectory:resourceDirectory,bundle:bundle).package
        p.id=UUID();return p
    }
    // Stable UI-only seed. It is a valid invisible layout spacer, replaced by
    // the first inserted module rather than converting demo text into content.
    static let emptyStarterID=UUID(uuidString:"00000000-0000-4000-8000-000000000051")!
    static func blank(name: String) -> ComponentPackage {
        let accent=ParameterDefinition(id:"shared.accent",key:"accent",label:"文字颜色",type:.color,defaultValue:.hexColor("#305642"),allowsGlobal:true,constraint:ParameterConstraint())
        let background=ParameterDefinition(id:"shared.background",key:"background",label:"背景颜色",type:.color,defaultValue:.hexColor("#E5EEE2"),allowsGlobal:true,constraint:ParameterConstraint())
        let empty=BindingSpec(parameterID:nil,fallback:.string(""))
        let template=RenderTemplate(kind:.composition,title:empty,metric:empty,subtitle:empty,footer:empty,
            accent:.init(parameterID:accent.id,fallback:accent.defaultValue),
            background:.init(parameterID:background.id,fallback:background.defaultValue),
            intensity:.init(parameterID:nil,fallback:.choice("medium")),
            animated:.init(parameterID:nil,fallback:.flag(false)),
            composition:CompositionSpec(modules:[ModuleSpec(id:emptyStarterID,kind:.space)]))
        return .init(schemaVersion:1,id:UUID(),version:1,name:name,summary:"用户新建 · 空白组合",parameters:[accent,background],template:template,poster:nil)
    }
}

struct WidgetPackageDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.widgetPackage,.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw PackageImportError.notFile }
        _ = try PackageImport.decode(bytes)
        self.data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Explicit, closed asset catalog. Paths never come from a downloaded package.
enum WorkshopAnimal:String,CaseIterable,Identifiable{
    case rat="Rat",ox="Ox",tiger="Tiger",rabbit="Rabbit",dragon="Dragon",snake="Snake",horse="Horse",goat="Goat",monkey="Monkey",rooster="Rooster",dog="Dog",pig="Pig",penguin="Penguin",otter="Otter"
    var id:Self{self}
    var label:String{
        switch self{
        case .rat:return "鼠";case .ox:return "牛";case .tiger:return "虎";case .rabbit:return "兔"
        case .dragon:return "龙";case .snake:return "蛇";case .horse:return "马";case .goat:return "羊"
        case .monkey:return "猴";case .rooster:return "鸡";case .dog:return "狗";case .pig:return "猪"
        case .penguin:return "企鹅";case .otter:return "水獭"
        }
    }
    var family:String{self == .otter || self == .penguin ? "极地与河岸" : "十二生肖"}
    func url(_ finish:AnimalFinish,in bundle:Bundle = .main)->URL?{
        bundle.url(forResource:rawValue,withExtension:"png",subdirectory:"AnimalAssets/"+finish.rawValue)
    }
    func imageData(_ finish:AnimalFinish,in bundle:Bundle = .main)throws->Data{
        guard let url=url(finish,in:bundle),
              let n=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,(1...HostLimits.imageBytes).contains(n) else{
            throw HostError.invalid("这个风格的本机素材不存在或超出图片预算")
        }
        let bytes=try Data(contentsOf:url,options:.mappedIfSafe)
        guard bytes.starts(with:[137,80,78,71,13,10,26,10]) else{throw PackageImportError.badPoster}
        try SchemaValidator.image(bytes)
        return bytes
    }
}

/// Both the editor and its persistence proofs use this operation. Never strip an
/// existing composition, change its layout, or clear parameters to fit an image.
enum WorkshopAssembly {
    static func appending(_ module:ModuleSpec,to original:ComponentPackage)throws->ComponentPackage{
        var p=original
        if p.template.kind == .composition {
            guard var c=p.template.composition else{throw HostError.invalid("组合缺少布局")}
            guard c.layout != .petScene else{throw HostError.invalid("伙伴场景保留一个班表模块和一只动物；如需添加其他模块，请先在高级编辑切换纵向或双列布局。")}
            guard c.modules.count<12 else{throw HostError.invalid("最多12个模块；先删除不需要的模块")}
            if c.modules.count==1,c.modules.first?.id==PackageImport.emptyStarterID,c.modules.first?.kind == .space{
                c.modules=[module]
            }else{c.modules.append(module)}
            p.template.composition=c
        }else{
            let fields:[(ModuleKind,BindingSpec)]=[(.title,p.template.title),(.text,p.template.metric),(.text,p.template.subtitle),(.text,p.template.footer)]
            var modules=fields.compactMap{kind,binding -> ModuleSpec? in
                guard binding.fallback.type == .text else{return nil}
                return .init(kind:kind,value:binding)
            }
            if let poster=p.poster{modules.append(.init(kind:.image,image:poster,scale:.large))}
            modules.append(module)
            p.poster=nil;p.template.kind = .composition;p.template.animated = .init(parameterID:nil,fallback:.flag(false))
            p.template.composition = CompositionSpec(modules:modules)
        }
        try SchemaValidator.package(p)
        return p
    }
}

/// Pure text adapter shared by the visual editor and offline import checks.
/// Hard separators delimit cells; a doubled comma means a missing value, not a zero.
enum WorkshopSeriesInput {
    static func display(_ values:[Double])->String {
        values.map { value in
            guard value.isFinite, abs(value) <= 1e12 else { return String(value) }
            return value.rounded() == value ? String(Int64(value)) : String(value)
        }.joined(separator:", ")
    }

    static func parse(_ raw:String)throws->[Double] {
        guard raw.utf8.count <= 2048 else { throw HostError.invalid("数列过长，最多 31 项") }
        let source=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !source.isEmpty else { throw HostError.invalid("请至少输入一个数字") }
        var values=[Double]()
        for cell in source.components(separatedBy:CharacterSet(charactersIn:",，;；")) {
            let words=cell.split(whereSeparator: { $0.isWhitespace })
            guard !words.isEmpty else { throw HostError.invalid("两个分隔符之间缺少数字") }
            for word in words {
                let index=values.count+1
                guard index<=31 else { throw HostError.invalid("最多支持 31 个数据点") }
                guard let value=Double(String(word)), value.isFinite, abs(value)<=1e12 else {
                    throw HostError.invalid("第 \(index) 个数字无效，绝对值不可超过 1 万亿")
                }
                values.append(value)
            }
        }
        return values
    }
}

/// Built-in, local, declarative compositions. Every label states its actual
/// data source. No API calls, automation, reminders delivery, or tracking.
enum WorkshopRecipe: String, CaseIterable, Identifiable {
    case note, reminderText, counter, savings, habit, focus, event, card, photo, weather
    case pocketMonth, weekMemo, monthTrail, readingLog, cashFlow, commuteLog, deliveryReview, weekDeadline
    case workDeparture, workEarnings
    var id:String{rawValue}
    var group:String{
        switch self{case .note,.reminderText,.focus,.habit:return "日常与专注"
        case .counter,.savings,.event:return "目标与时间"
        case .card,.photo,.weather:return "展示与生活"
        case .pocketMonth,.weekMemo,.monthTrail,.weekDeadline:return "日历与节奏"
        case .readingLog,.cashFlow,.commuteLog,.deliveryReview:return "手填数据图"
        case .workDeparture,.workEarnings:return "班表与收入"}
    }
    var label:String{
        switch self{case .note:return "便签";case .reminderText:return "提醒文案";case .counter:return "数字计数";case .savings:return "存钱目标";case .habit:return "手填习惯";case .focus:return "今日重点";case .event:return "活动倒计时";case .card:return "个人名片";case .photo:return "照片";case .weather:return "手填天气"
        case .workDeparture:return "下班路标";case .workEarnings:return "今日收入手记"
        case .pocketMonth:return "口袋月历";case .weekMemo:return "一周一件事";case .monthTrail:return "本月足迹";case .weekDeadline:return "近期里程碑"
        case .readingLog:return "阅读时长";case .cashFlow:return "每周收支差额";case .commuteLog:return "通勤用时";case .deliveryReview:return "迭代交付偏差"}
    }
    var detail:String{
        switch self{case .note:return "手填 · 一句话备忘"
        case .reminderText:return "手填 · 不发送系统提醒"
        case .counter:return "手填 · 不自动递增"
        case .savings:return "手填比例 · 无银行数据"
        case .habit:return "手填比例 · 不读健康数据"
        case .focus:return "手填 · 今日两件事"
        case .event:return "填写目标日期 · 系统计时"
        case .card:return "手填 · 本地联系方式"
        case .photo:return "内置示例图 · 点图像模块更换本机PNG/JPEG"
        case .weather:return "手填 · 不调用天气服务"
        case .workDeparture:return "按自己的班表计算；休息日不会假装还要上班"
        case .workEarnings:return "用本机设置的月薪和本月实际工作日估算，不读取银行记录"
        case .pocketMonth:return "本机日期 · 不读取系统日程"
        case .weekMemo:return "系统周历 + 一句手填的本周重点"
        case .monthTrail:return "显示当月经过的天数，不代表打卡"
        case .weekDeadline:return "本周日期 + 可改的目标倒计时，不读取日程"
        case .readingLog:return "手填每次阅读分钟数 · 不读取阅读 App"
        case .cashFlow:return "手填各周收入减支出 · 正负示例，不连银行"
        case .commuteLog:return "手填每次通勤用时 · 不读取位置"
        case .deliveryReview:return "手填每轮实交减计划的件数，不连接项目系统"}
    }
    var icon:String{
        switch self{case .note:return "text.alignleft";case .reminderText:return "bell.fill";case .counter:return "number";case .savings:return "chart.bar.fill";case .habit:return "checkmark.circle.fill";case .focus:return "star.fill";case .event:return "calendar";case .card:return "person.crop.rectangle";case .photo:return "photo";case .weather:return "cloud.sun.fill"
        case .workDeparture:return "figure.walk";case .workEarnings:return "yensign.circle"
        case .pocketMonth:return "calendar";case .weekMemo:return "calendar.day.timeline.left";case .monthTrail:return "circle.grid.3x3.fill";case .weekDeadline:return "flag.checkered"
        case .readingLog:return "book.fill";case .cashFlow:return "chart.bar.fill";case .commuteLog:return "tram.fill";case .deliveryReview:return "chart.bar.xaxis"}
    }
    var colors:(String,String){
        switch self{case .note:return("#FFF2DD","#6E482F");case .reminderText:return("#E0EBF3","#28566D");case .counter:return("#26374D","#CDEBFF");case .savings:return("#F6E3E8","#743851");case .habit:return("#E5EEE2","#325642");case .focus:return("#EDE7FA","#574477");case .event:return("#303449","#DCCAFB");case .card:return("#E1EBEB","#375960");case .photo:return("#F8EAE1","#784731");case .weather:return("#E3EDF6","#305E82")
        case .workDeparture:return("#DDECE5","#275645");case .workEarnings:return("#F5E8DF","#6C4337")
        case .pocketMonth:return("#F2ECDD","#744E30");case .weekMemo:return("#DDEBE4","#30594B")
        case .monthTrail:return("#192B44","#B3D8FF");case .weekDeadline:return("#E9E3F5","#584274")
        case .readingLog:return("#EBEADB","#445B35");case .cashFlow:return("#F4E6DD","#803F32")
        case .commuteLog:return("#233242","#BBDFDC");case .deliveryReview:return("#E5E9F4","#434E77")}
    }
    func applying(to original:ComponentPackage, photo:Data?=nil, now:Date=Date())throws->ComponentPackage{
        func binding(_ value:ParameterValue)->BindingSpec{.init(parameterID:nil,fallback:value)}
        func text(_ kind:ModuleKind,_ value:String,_ scale:ModuleScale = .medium)->ModuleSpec{.init(kind:kind,value:binding(.string(value)),scale:scale)}
        func bar(_ kind:ModuleKind,_ ratio:Double,_ caption:String)->ModuleSpec{.init(kind:kind,value:binding(.numeric(ratio)),caption:binding(.string(caption)))}
        func chart(_ kind: ModuleKind, _ samples:[Double], _ caption:String)->ModuleSpec {
            .init(kind:kind,caption:binding(.string(caption)),samples:samples)
        }
        let modules:[ModuleSpec]
        var layout:CompositionLayout = .vertical
        switch self{
        case .note:modules=[text(.title,"今日便签"),text(.text,"慢一点，也没关系。"),.init(kind:.divider),text(.text,"记下一件小事",.small)]
        case .reminderText:modules=[text(.symbol,"bell.fill",.large),text(.title,"别忘了"),text(.text,"喝一杯水 · 手填文案",.small)]
        case .counter:modules=[text(.title,"我的计数"),text(.text,"12",.large),text(.text,"次 · 请手动更新",.small)]
        case .savings:modules=[text(.title,"存钱目标"),bar(.linearProgress,0.60,"已完成 60% · 手填"),text(.text,"目标 ¥1,000",.small)]
        case .habit:modules=[text(.title,"习惯打卡"),bar(.ringProgress,0.40,"2/5 · 手填")]
        case .focus:modules=[text(.title,"今日重点"),text(.text,"01  完成项目计划"),.init(kind:.divider),text(.text,"02  回顾今日进度")]
        case .event:
            let target=now.addingTimeInterval(86400*7)
            modules=[text(.title,"下一场活动"),.init(kind:.countdown,value:binding(.string(CompositionClock.utcString(target))),caption:binding(.string("距开始还有")),scale:.large)]
        case .card:modules=[text(.symbol,"leaf.fill",.large),text(.title,"你好，我是"),text(.text,"填写昵称"),text(.text,"填写联系方式",.small)]
        case .photo:
            guard let photo else{throw HostError.invalid("请选择本地照片")}
            try SchemaValidator.image(photo)
            modules=[.init(kind:.image,image:photo,scale:.large),text(.text,"今日留影",.small)]
        case .workDeparture:modules=[.init(kind:.offDutyCountdown,scale:.large)]
        case .workEarnings:modules=[.init(kind:.earnedToday,scale:.large)]
        case .pocketMonth:modules=[.init(kind:.monthGrid)]
        case .weekMemo:modules=[.init(kind:.weekStrip),text(.text,"本周重点 · 待填写",.small)]
        case .monthTrail:modules=[text(.title,"本月足迹",.small),.init(kind:.monthDots)]
        case .weekDeadline:
            let target=Calendar.current.date(byAdding:.day,value:3,to:now) ?? now
            modules=[.init(kind:.weekStrip),.init(kind:.countdown,value:binding(.string(CompositionClock.utcString(target))),caption:binding(.string("示例目标 · 工作台可改")),scale:.small)]
        case .readingLog:modules=[text(.title,"阅读时长"),chart(.sparkline,[15,20,16,30,22,35,28],"手填示例 · 分钟")]
        case .cashFlow:modules=[text(.title,"每周收支差额"),chart(.barChart,[320,-70,105,0,-40,280],"手填示例 · 元")]
        case .commuteLog:modules=[text(.title,"通勤用时"),chart(.sparkline,[34,38,32,47,36],"手填示例 · 分钟")]
        case .deliveryReview:modules=[text(.title,"迭代交付偏差"),chart(.barChart,[-2,1,0,3,-1],"手填示例 · 实交减计划（件）")]
        case .weather:
            layout = .grid
            modules=[text(.symbol,"cloud.sun.fill",.large),text(.text,"20°",.large),text(.text,"多云"),text(.text,"手填天气",.small)]
        }
        var p=original
        p.poster=nil
        p.template.kind = .composition
        p.template.animated=binding(.flag(false))
        p.template.background=binding(.hexColor(colors.0))
        p.template.accent=binding(.hexColor(colors.1))
        p.template.composition = CompositionSpec(layout:layout,spacing:6,appearance:nil,modules:modules)
        try SchemaValidator.package(p)
        return p
    }
}

// Local editor drafts only; never accepted as ComponentPackage fields.
struct WorkSessionDraft:Identifiable {
    let id=UUID();var start:String;var end:String
    static func clock(_ m:Int)->String {String(format:"%02d:%02d",m/60,m%60)}
    init(_ s:LocalWorkSegment){start=Self.clock(s.start);end=Self.clock(s.end)}
    init(){start="08:30";end="17:00"}
    private static func minutes(_ raw:String)throws->Int{
        let t=raw.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:"：",with:":")
        let parts=t.split(separator:":",omittingEmptySubsequences:false)
        guard parts.count==2,(1...2).contains(parts[0].count),parts[1].count==2,
              parts.allSatisfy({$0.utf8.allSatisfy{(48...57).contains($0)}}),
              let h=Int(parts[0]),let m=Int(parts[1]),(0...24).contains(h),(0...59).contains(m),
              h<24 || m==0 else {throw HostError.invalid("请使用 24 小时制填时间，例如 09:00。")}
        return h*60+m
    }
    func segment()throws->LocalWorkSegment {try LocalWorkSegment(start:Self.minutes(start),end:Self.minutes(end))}
}
struct WorkSeasonDraft:Identifiable {
    let id=UUID()
    var month:Int,day:Int,sessions:[WorkSessionDraft]
    init(_ season:LocalWorkSeason) {month=season.month;day=season.day;sessions=season.segments.map(WorkSessionDraft.init)}
    init(month:Int=1) {self.month=month;day=1;sessions=[WorkSessionDraft()]}
    func season()throws->LocalWorkSeason{.init(month:month,day:day,segments:try sessions.map{try $0.segment()})}
}
struct WorkExceptionDraft:Identifiable{
    let id=UUID()
    var date:Date
    var working:Bool
    var customRegular:Bool
    var regular:[WorkSessionDraft]
    var overtime:[WorkSessionDraft]
    var multiplier:String
    static let zone=TimeZone(identifier:"Asia/Shanghai")!
    static var calendar:Calendar{var c=Calendar(identifier:.gregorian);c.timeZone=zone;return c}
    static var formatter:DateFormatter{let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.calendar=calendar;f.timeZone=zone;f.dateFormat="yyyy-MM-dd";return f}
    static let range:ClosedRange<Date>={let f=formatter;return f.date(from:"2026-01-01")!...f.date(from:"2027-12-31")!}()
    init(_ exception:LocalWorkException){
        date=Self.formatter.date(from:exception.date) ?? Self.range.lowerBound;working=exception.working
        customRegular=exception.regularSegments != nil
        regular=exception.regularSegments?.map(WorkSessionDraft.init) ?? []
        overtime=exception.overtimeSegments?.map(WorkSessionDraft.init) ?? []
        multiplier=exception.overtimeMultiplier ?? "1"
    }
    init(){date=min(max(Date(),Self.range.lowerBound),Self.range.upperBound);working=false;customRegular=false;regular=[];overtime=[];multiplier="1"}
    func exception()throws->LocalWorkException{
        let r=customRegular && working ? try regular.map{try $0.segment()}:nil
        if let r,r.isEmpty{throw HostError.invalid("请选择半日保留的常规时段")}
        let o=try overtime.map{try $0.segment()}
        if !o.isEmpty{_=try LocalWorkException.multiplier(multiplier)}
        return .init(date:Self.formatter.string(from:date),working:working,regularSegments:r,overtimeSegments:o.isEmpty ? nil:o,overtimeMultiplier:o.isEmpty ? nil:multiplier)
    }
}

/// Only apply newer durable snapshots from one repository process session.
/// Failure events are ordered independently of successful state: a late
/// success may still carry a valid newer state after a rejected command, but
/// cannot erase the message from that later failure.
struct HostResultGate:Sendable {
    private(set) var session:UUID?
    private(set) var stateSequence:UInt64=0
    private(set) var statusSequence:UInt64=0
    private mutating func belongs(_ incoming:UUID)->Bool{
        if session==nil{session=incoming}
        return session==incoming
    }
    mutating func acceptState(session incoming:UUID,sequence:UInt64)->(state:Bool,status:Bool){
        guard belongs(incoming),sequence>stateSequence else{return(false,false)}
        stateSequence=sequence
        let newest=sequence>=statusSequence
        if newest{statusSequence=sequence}
        return(true,newest)
    }
    mutating func acceptFailure(session incoming:UUID,sequence:UInt64)->Bool{
        guard belongs(incoming),sequence>statusSequence else{return false}
        statusSequence=sequence;return true
    }
}

/// Warn before saving any template edit (visual, recipe or JSON) that revokes private settings.
enum WorkshopWorkPrivacy {
    static func warning(before:ComponentPackage,after:ComponentPackage)->String?{
        let old=before.template.composition?.modules.map(\.kind) ?? []
        let new=after.template.composition?.modules.map(\.kind) ?? []
        let work:[ModuleKind]=[.offDutyCountdown,.earnedToday]
        let losesWork=old.contains(where:work.contains) && !new.contains(where:work.contains)
        let losesPay=old.contains(.earnedToday) && !new.contains(.earnedToday)
        if losesWork {
            return "移除最后一个工作模块前需先处理此组件独立班表"+(losesPay ? "及月薪":"")+"。不会静默删除私人配置；请先在本机关闭相应设置。"
        }
        if losesPay{return "移除最后一个工资模块前需先关闭此组件的本机月薪；不会静默删除私人设置。"}
        return nil
    }
}
