import Foundation
import ImageIO
import UniformTypeIdentifiers
import CryptoKit

// MVP, versioned, bounded declaration format. No JavaScript evaluation, ZIP,
// filesystem paths or network actions appear in either package or RenderPlan.
enum HostError: LocalizedError {
    case invalid(String), conflict(String), unavailable(String), io(String)
    var errorDescription: String? {
        switch self {
        case .invalid(let m): return "校验失败："+m
        case .conflict(let m): return "冲突："+m
        case .unavailable(let m): return "不可用："+m
        case .io(let m): return "存储失败："+m
        }
    }
}
enum HostLimits {
    static let packageBytes=1_048_576
    static let publicationBytes=1_048_576
    static let imageBytes=262_144
    static let maxPackages=24
    static let maxInstances=32
    static let maxParameters=32
    static let maxCustom=16
    static let maxStrokes=96
    static let maxCacheBytes=12*1_048_576
    static let maxHostStateBytes=12*1_048_576
    static let maxImageDimension=768
    static let maxImagePixels=400_000
}

enum ParameterType:String,Codable,CaseIterable,Identifiable {
    case text, number, boolean, option, date, color
    var id:String { rawValue }
    var label:String {
        switch self {
        case .text:return "文本"
        case .number:return "数字"
        case .boolean:return "开关"
        case .option:return "选项"
        case .date:return "日期"
        case .color:return "颜色"
        }
    }
}
struct ParameterValue:Codable,Equatable {
    var type:ParameterType
    var text:String?=nil
    var number:Double?=nil
    var bool:Bool?=nil
    static func string(_ s:String)->Self { .init(type:.text,text:s) }
    static func numeric(_ n:Double)->Self { .init(type:.number,number:n) }
    static func flag(_ b:Bool)->Self { .init(type:.boolean,bool:b) }
    static func choice(_ s:String)->Self { .init(type:.option,text:s) }
    static func dateString(_ s:String)->Self { .init(type:.date,text:s) }
    static func hexColor(_ s:String)->Self { .init(type:.color,text:s) }
    var display:String {
        switch type {
        case .number:
            guard let n=number,n.isFinite else {return "无效"}
            return n.formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
        case .boolean:return bool == true ? "开启" : "关闭"
        default:return text ?? ""
        }
    }
}
struct ParameterConstraint:Codable,Equatable {
    var required:Bool?=nil
    var maxLength:Int?=nil
    var minimum:Double?=nil
    var maximum:Double?=nil
    var step:Double?=nil
    var options:[String]?=nil
}
struct ParameterDefinition:Codable,Equatable,Identifiable {
    var id:String
    var key:String
    var label:String
    var type:ParameterType
    var defaultValue:ParameterValue
    var allowsGlobal:Bool
    var constraint:ParameterConstraint
}
struct BindingSpec:Codable,Equatable {
    var parameterID:String?
    var fallback:ParameterValue
}
enum SceneKind:String,Codable,CaseIterable,Identifiable {
    case rainWindow,metric
    var id:String{rawValue}
}
struct RenderTemplate:Codable,Equatable {
    var kind:SceneKind
    var title:BindingSpec
    var metric:BindingSpec
    var subtitle:BindingSpec
    var footer:BindingSpec
    var accent:BindingSpec
    var background:BindingSpec
    var intensity:BindingSpec
    var animated:BindingSpec
}
struct ComponentPackage:Codable,Equatable,Identifiable {
    var schemaVersion:Int
    var id:UUID
    var version:Int
    var name:String
    var summary:String
    var parameters:[ParameterDefinition]
    var template:RenderTemplate
    var poster:Data?=nil
}
struct InstanceRecord:Codable,Equatable,Identifiable {
    var id:UUID
    var packageID:UUID
    var name:String
    var overrides:[String:ParameterValue]
    var customDefinitions:[ParameterDefinition]
    var revision:Int
}
enum ParameterSource:String,Codable,CaseIterable {
    case instance,component,global,schema
    var label:String {
        switch self{
        case .instance:return "实例独立"
        case .component:return "组件共享"
        case .global:return "全局共享"
        case .schema:return "默认值"
        }
    }
}
struct ResolvedParameter:Identifiable,Equatable {
    let definition:ParameterDefinition
    let value:ParameterValue
    let source:ParameterSource
    var id:String{definition.id}
}
struct PublicationRequest:Codable,Equatable {
    let instanceID:UUID
    let revision:Int
    let publicationID:UUID
    let byteCount:Int
    let sha256:String
    let stagedAt:Date
}
struct PublicationReceipt:Codable,Equatable {
    let instanceID:UUID
    let revision:Int
    let publicationID:UUID
    let byteCount:Int
    let sha256:String
    let requestedAt:Date
}
struct PublishedReceipt:Codable,Equatable {
    let instanceID:UUID
    let revision:Int
    let publicationID:UUID
    let byteCount:Int
    let sha256:String
    let receivedAt:Date
}
struct RainStroke:Codable,Equatable {
    let x:Double
    let y:Double
    let length:Double
    let opacity:Double
}
struct RenderFrame:Codable,Equatable,Identifiable {
    let index:Int
    let drops:[RainStroke]
    var id:Int{index}
}
struct RenderPlan:Codable,Equatable,Identifiable {
    let schemaVersion:Int
    let instanceID:UUID
    let packageID:UUID
    let packageVersion:Int
    let publicationID:UUID
    let revision:Int
    let createdAt:Date
    let instanceName:String
    let packageName:String
    let title:String
    let metric:String
    let subtitle:String
    let footer:String
    let accent:String
    let background:String
    let kind:SceneKind
    let intensity:String
    let animationRequested:Bool
    let frames:[RenderFrame]
    let poster:Data?
    var id:UUID{publicationID}
    var animationAvailable:Bool {
        animationRequested && kind == .rainWindow && poster == nil && frames.count==16
    }
}

enum SchemaValidator {
    static func key(_ value:String)->Bool {
        (1...80).contains(value.utf8.count) &&
        value.utf8.allSatisfy{(65...90).contains($0)||(97...122).contains($0)||(48...57).contains($0)||[45,46,95].contains($0)}
    }
    static func cleanName(_ value:String,max:Int)->Bool {
        !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && cleanText(value,max:max,bytes:512)
    }
    static func cleanText(_ value:String,max:Int,bytes:Int=1024)->Bool {
        value.count<=max && value.utf8.count<=bytes && !value.unicodeScalars.contains{CharacterSet.controlCharacters.contains($0)}
    }
    static func hex(_ value:String)->Bool {
        [7,9].contains(value.utf8.count) && value.first=="#" &&
        value.utf8.dropFirst().allSatisfy{(48...57).contains($0)||(65...70).contains($0)||(97...102).contains($0)}
    }
    static func date(_ value:String)->Bool {
        let s=value.split(separator:"-",omittingEmptySubsequences:false)
        guard s.count==3,s[0].count==4,s[1].count==2,s[2].count==2,
              let y=Int(s[0]),let m=Int(s[1]),let d=Int(s[2]),(1900...2100).contains(y) else{return false}
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(secondsFromGMT:0)!
        let c=DateComponents(year:y,month:m,day:d)
        guard let v=calendar.date(from:c) else{return false}
        let back=calendar.dateComponents([.year,.month,.day],from:v)
        return back.year==y && back.month==m && back.day==d
    }
    static func value(_ v:ParameterValue,definition d:ParameterDefinition?=nil)throws {
        if let d, v.type != d.type {throw HostError.invalid("\(d.label) 类型不一致")}
        let c=d?.constraint ?? ParameterConstraint()
        switch v.type {
        case .number:
            guard v.text==nil,v.bool==nil,let n=v.number,n.isFinite,abs(n)<=1e9 else{throw HostError.invalid("有限数字")}
            if let low=c.minimum,n<low {throw HostError.invalid("数字小于最小值")}
            if let high=c.maximum,n>high {throw HostError.invalid("数字大于最大值")}
            if let step=c.step {
                let steps=(n-(c.minimum ?? 0))/step
                guard abs(steps-steps.rounded()) <= max(0.000001,abs(steps)*0.00000001) else{throw HostError.invalid("数字不满足步进")}
            }
        case .boolean:
            guard v.text==nil,v.number==nil,v.bool != nil else{throw HostError.invalid("布尔值")}
        default:
            guard let s=v.text,v.number==nil,v.bool==nil,s.utf8.count<=1024,
                  !s.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else{throw HostError.invalid("文本格式或长度")}
            if c.required==true,s.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {throw HostError.invalid("必填文本")}
            if s.count>(c.maxLength ?? 160) {throw HostError.invalid("文本长度")}
            if v.type == .date && !date(s) {throw HostError.invalid("日期必须为有效 YYYY-MM-DD")}
            if v.type == .color && !hex(s) {throw HostError.invalid("色值必须为 #RRGGBB 或 #RRGGBBAA")}
            if v.type == .option, let allowed=c.options, !allowed.contains(s) {throw HostError.invalid("非法选项")}
        }
    }
    static func definition(_ d:ParameterDefinition,custom:Bool=false)throws {
        guard key(d.id),key(d.key),cleanName(d.label,max:40) else{throw HostError.invalid("参数ID、键或名称")}
        if custom {
            guard d.id=="instance.custom."+d.key,!d.allowsGlobal else{throw HostError.invalid("实例自定义命名空间")}
        } else {
            guard !d.id.hasPrefix("instance.custom.") else{throw HostError.invalid("组件参数使用保留ID")}
        }
        let c=d.constraint
        if let length=c.maxLength, !(0...160).contains(length) {throw HostError.invalid("参数长度约束")}
        for n in [c.minimum,c.maximum,c.step].compactMap({$0}) {
            guard n.isFinite,abs(n)<=1e9 else{throw HostError.invalid("数字约束")}
        }
        if let a=c.minimum,let b=c.maximum,a>b {throw HostError.invalid("最小值高于最大值")}
        if let step=c.step,step<=0 {throw HostError.invalid("步进必须为正数")}
        if d.type != .number && [c.minimum,c.maximum,c.step].contains(where:{$0 != nil}) {throw HostError.invalid("非数字字段不能有数字约束")}
        if d.type == .option {
            guard let opts=c.options,(1...24).contains(opts.count),Set(opts).count==opts.count,opts.allSatisfy({cleanName($0,max:40)}) else{throw HostError.invalid("选项集合")}
        } else if c.options != nil {throw HostError.invalid("非选项字段不能有候选项")}
        try value(d.defaultValue,definition:d)
    }
    static func image(_ bytes:Data?)throws {
        guard let bytes else{return}
        guard !bytes.isEmpty,bytes.count<=HostLimits.imageBytes else{throw HostError.invalid("图片超过 256 KiB")}
        guard let source=CGImageSourceCreateWithData(bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source)==1,
              let t=CGImageSourceGetType(source) as String?,
              [UTType.png.identifier,UTType.jpeg.identifier].contains(t),
              let p=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(p[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h=(p[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...HostLimits.maxImageDimension).contains(w),(1...HostLimits.maxImageDimension).contains(h),
              w*h<=HostLimits.maxImagePixels else{throw HostError.invalid("图片须为受限单帧PNG/JPEG")}
    }
    static func package(_ p:ComponentPackage)throws {
        guard p.schemaVersion==1,(1...999_999).contains(p.version),
              cleanName(p.name,max:48),cleanText(p.summary,max:160),
              p.parameters.count<=HostLimits.maxParameters,
              Set(p.parameters.map(\.id)).count==p.parameters.count,
              Set(p.parameters.map(\.key)).count==p.parameters.count else{throw HostError.invalid("包版本、名称、参数数量或重复ID")}
        for d in p.parameters {try definition(d)}
        try image(p.poster)
        let map=Dictionary(uniqueKeysWithValues:p.parameters.map{($0.id,$0)})
        let t=p.template
        if let titleID=t.title.parameterID,let definition=map[titleID],definition.allowsGlobal {
            throw HostError.invalid("标题字段只能在组件或实例层设置")
        }
        for b in [t.title,t.metric,t.subtitle,t.footer,t.accent,t.background,t.intensity,t.animated]{
            try value(b.fallback)
            if let id=b.parameterID {
                guard key(id) else{throw HostError.invalid("绑定ID")}
                if let def=map[id] {
                    guard def.type==b.fallback.type else{throw HostError.invalid("绑定类型不一致："+id)}
                } else if !id.hasPrefix("instance.custom.") {throw HostError.invalid("未声明绑定："+id)}
            }
        }
        guard t.accent.fallback.type == .color,t.background.fallback.type == .color,
              t.animated.fallback.type == .boolean,
              [ParameterType.option,.text].contains(t.intensity.fallback.type),
              ["light","medium","heavy"].contains(t.intensity.fallback.text ?? "")
        else{throw HostError.invalid("主题、雨量或动画字段类型")}
        if let bytes=try? WidgetCodec.encoder().encode(p),bytes.count<=HostLimits.packageBytes {return}
        throw HostError.invalid("声明式包超过1MiB")
    }
    static func plan(_ p:RenderPlan)throws {
        guard p.schemaVersion==1,(1...999_999).contains(p.revision),(1...999_999).contains(p.packageVersion),
              cleanName(p.instanceName,max:48),cleanName(p.packageName,max:48),
              cleanText(p.title,max:80),cleanText(p.metric,max:36),cleanText(p.subtitle,max:100),cleanText(p.footer,max:100),
              p.createdAt.timeIntervalSince1970.isFinite,
              hex(p.accent),hex(p.background),["light","medium","heavy"].contains(p.intensity)
        else{throw HostError.invalid("渲染计划字段或版本")}
        try image(p.poster)
        if p.kind == .metric {
            guard p.frames.isEmpty else{throw HostError.invalid("图文卡不接受雨帧")}
        } else {
            let required=p.animationRequested && p.poster==nil ? 16:1
            guard p.frames.count==required else{throw HostError.invalid("要求完整雨帧")}
            for (i,frame) in p.frames.enumerated(){
                guard frame.index==i,(1...HostLimits.maxStrokes).contains(frame.drops.count) else{throw HostError.invalid("帧索引或数量")}
                for d in frame.drops{
                    guard d.x.isFinite,d.y.isFinite,d.length.isFinite,d.opacity.isFinite,
                          (0...1).contains(d.x),(-0.25...1.25).contains(d.y),
                          (0.01...0.25).contains(d.length),(0...1).contains(d.opacity) else{throw HostError.invalid("雨滴坐标/不透明度")}
                }
            }
        }
    }
}

// Bounds recursive structure and rejects escape-equivalent duplicate keys before
// Foundation's permissive JSON parser. Swift Codable still validates syntax/types.
private struct SharedJSONGate {
    let bytes:[UInt8]
    let maxNodes:Int
    var cursor=0
    var nodes=0
    mutating func whitespace(){
        while cursor<bytes.count && [UInt8(9),10,13,32].contains(bytes[cursor]){cursor+=1}
    }
    mutating func consume(_ byte:UInt8)->Bool{
        whitespace()
        if cursor<bytes.count,bytes[cursor]==byte{cursor+=1;return true}
        return false
    }
    mutating func stringToken()throws->Range<Int>{
        whitespace()
        guard cursor<bytes.count,bytes[cursor]==34 else{throw HostError.invalid("JSON字符串")}
        let start=cursor;cursor+=1
        while cursor<bytes.count {
            let b=bytes[cursor];cursor+=1
            if b==34{return start..<cursor}
            if b==92{
                guard cursor<bytes.count else{throw HostError.invalid("JSON转义")}
                cursor+=1
            }else if b<32{throw HostError.invalid("JSON控制字符")}
        }
        throw HostError.invalid("JSON字符串未结束")
    }
    mutating func value(_ depth:Int)throws{
        guard depth<=24,nodes<maxNodes else{throw HostError.invalid("JSON深度或节点超限")}
        nodes+=1;whitespace()
        guard cursor<bytes.count else{throw HostError.invalid("JSON不完整")}
        switch bytes[cursor]{
        case 123:
            cursor+=1
            if consume(125){return}
            var keys=Set<String>()
            while true{
                let range=try stringToken()
                guard range.count<=512,let key=try? JSONDecoder().decode(String.self,from:Data(bytes[range])),
                      keys.insert(key).inserted,consume(58) else{throw HostError.invalid("JSON重复键或对象字段")}
                try value(depth+1)
                if consume(125){return}
                guard consume(44) else{throw HostError.invalid("JSON对象分隔符")}
            }
        case 91:
            cursor+=1
            if consume(93){return}
            while true{
                try value(depth+1)
                if consume(93){return}
                guard consume(44) else{throw HostError.invalid("JSON数组分隔符")}
            }
        case 34:
            _=try stringToken()
        default:
            let start=cursor
            while cursor<bytes.count && ![UInt8(9),10,13,32,44,93,125].contains(bytes[cursor]){cursor+=1}
            guard cursor>start else{throw HostError.invalid("JSON值")}
        }
    }
    mutating func inspect()throws{
        try value(0);whitespace()
        guard cursor==bytes.count else{throw HostError.invalid("JSON多余数据")}
    }
}
enum WidgetCodec {
    static func inspectJSON(_ data:Data,maxNodes:Int=20_000)throws{
        var gate=SharedJSONGate(bytes:Array(data),maxNodes:maxNodes)
        try gate.inspect()
    }
    static func encoder()->JSONEncoder {
        let e=JSONEncoder();e.outputFormatting=[.sortedKeys,.withoutEscapingSlashes];e.dateEncodingStrategy = .secondsSince1970
        return e
    }
    static func decoder()->JSONDecoder {
        let d=JSONDecoder();d.dateDecodingStrategy = .secondsSince1970;return d
    }
    static func sha256(_ bytes:Data)->String { SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined() }
    static func validSHA(_ s:String)->Bool {
        s.utf8.count==64 && s.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)}
    }
    private static func keys(_ object:Any?, _ allowed:Set<String>)throws->[String:Any]{
        guard let d=object as? [String:Any],Set(d.keys).isSubset(of:allowed) else{throw HostError.invalid("未知或非对象JSON字段")}
        return d
    }
    private static func valueShape(_ object:Any?)throws { _=try keys(object,["type","text","number","bool"]) }
    static func decodePackage(_ data:Data)throws->ComponentPackage {
        guard !data.isEmpty,data.count<=HostLimits.packageBytes else{throw HostError.invalid("声明式包1MiB上限")}
        try inspectJSON(data)
        let p=try keys(JSONSerialization.jsonObject(with:data),["schemaVersion","id","version","name","summary","parameters","template","poster"])
        guard let defs=p["parameters"] as? [Any] else{throw HostError.invalid("参数数组")}
        for item in defs{
            let d=try keys(item,["id","key","label","type","defaultValue","allowsGlobal","constraint"])
            try valueShape(d["defaultValue"])
            _=try keys(d["constraint"],["required","maxLength","minimum","maximum","step","options"])
        }
        let t=try keys(p["template"],["kind","title","metric","subtitle","footer","accent","background","intensity","animated"])
        for name in ["title","metric","subtitle","footer","accent","background","intensity","animated"] {
            let b=try keys(t[name],["parameterID","fallback"]);try valueShape(b["fallback"])
        }
        let result=try decoder().decode(ComponentPackage.self,from:data);try SchemaValidator.package(result)
        return result
    }
    static func encodePackage(_ p:ComponentPackage)throws->Data {
        try SchemaValidator.package(p);return try encoder().encode(p)
    }
    static func encodePlan(_ plan:RenderPlan)throws->Data {
        try SchemaValidator.plan(plan)
        let data=try encoder().encode(plan)
        guard data.count<=HostLimits.publicationBytes else{throw HostError.invalid("发布计划超过1MiB")}
        return data
    }
    static func decodePlan(_ data:Data)throws->RenderPlan {
        guard !data.isEmpty,data.count<=HostLimits.publicationBytes else{throw HostError.invalid("RenderPlan传输范围")}
        try inspectJSON(data)
        let p=try keys(JSONSerialization.jsonObject(with:data),["schemaVersion","instanceID","packageID","packageVersion","publicationID","revision","createdAt","instanceName","packageName","title","metric","subtitle","footer","accent","background","kind","intensity","animationRequested","frames","poster"])
        guard let frames=p["frames"] as? [Any] else{throw HostError.invalid("帧数组")}
        for f in frames{
            let d=try keys(f,["index","drops"])
            guard let s=d["drops"] as? [Any] else{throw HostError.invalid("雨滴列表")}
            for item in s { _=try keys(item,["x","y","length","opacity"]) }
        }
        let plan=try decoder().decode(RenderPlan.self,from:data);try SchemaValidator.plan(plan);return plan
    }
}

enum WidgetCompiler {
    static func resolve(package:ComponentPackage,instance:InstanceRecord,globals:[String:ParameterValue],component:[String:ParameterValue])->[ResolvedParameter] {
        (package.parameters+instance.customDefinitions).map{ def in
            if let v=instance.overrides[def.id],(try? SchemaValidator.value(v,definition:def)) != nil {
                return .init(definition:def,value:v,source:.instance)
            }
            if !def.id.hasPrefix("instance.custom."),let v=component[def.id],(try? SchemaValidator.value(v,definition:def)) != nil{
                return .init(definition:def,value:v,source:.component)
            }
            if def.allowsGlobal,let v=globals[def.id],(try? SchemaValidator.value(v,definition:def)) != nil{
                return .init(definition:def,value:v,source:.global)
            }
            return .init(definition:def,value:def.defaultValue,source:.schema)
        }
    }
    static func compile(package p:ComponentPackage,instance i:InstanceRecord,globals:[String:ParameterValue],
                        component:[String:ParameterValue],revision:Int,publicationID:UUID,createdAt:Date)throws->RenderPlan {
        try SchemaValidator.package(p)
        guard i.packageID==p.id else{throw HostError.invalid("实例组件关系")}
        let fields=resolve(package:p,instance:i,globals:globals,component:component)
        guard Set(fields.map(\.id)).count==fields.count else{throw HostError.invalid("重复参数ID")}
        let resolved=Dictionary(uniqueKeysWithValues:fields.map{($0.id,$0.value)})
        func binding(_ b:BindingSpec)->ParameterValue {
            guard let id=b.parameterID,let v=resolved[id],v.type==b.fallback.type else{return b.fallback}
            return v
        }
        let t=p.template
        guard let mode=binding(t.intensity).text,["light","medium","heavy"].contains(mode) else{throw HostError.invalid("雨量仅支持light/medium/heavy")}
        let animation=binding(t.animated).bool==true
        let count=t.kind == .rainWindow ? ((animation && p.poster==nil) ? 16:1):0
        let plan=RenderPlan(schemaVersion:1,instanceID:i.id,packageID:p.id,packageVersion:p.version,publicationID:publicationID,
                            revision:revision,createdAt:createdAt,instanceName:i.name,packageName:p.name,
                            title:binding(t.title).display,metric:binding(t.metric).display,
                            subtitle:binding(t.subtitle).display,footer:binding(t.footer).display,
                            accent:binding(t.accent).text ?? "#84D3E4",background:binding(t.background).text ?? "#182C37",
                            kind:t.kind,intensity:mode,animationRequested:animation,
                            frames:(0..<count).map{frame(index:$0,intensity:mode)},poster:p.poster)
        try SchemaValidator.plan(plan);return plan
    }
    // Every frame contains its complete set of visible rain strokes. Each
    // column wraps individually after precisely 16 phases instead of moving
    // any screenshot or erasing a batch of rain.
    static func frame(index:Int,intensity:String)->RenderFrame {
        let cols=intensity=="light" ? 11 : intensity=="heavy" ? 27:18
        let period=intensity=="light" ? 0.80 : intensity=="heavy" ? 0.56:0.68
        let length=intensity=="light" ? 0.055 : intensity=="heavy" ? 0.13:0.09
        var drops:[RainStroke]=[]
        for c in 0..<cols {
            let j=Double(c)
            let x=(j+0.35+Double((13*c)%11)*0.025)/Double(cols)
            let offset=(j*0.6180339887).truncatingRemainder(dividingBy:1)*period
            let phase=(index%16+16)%16
            let y0=(offset+Double(phase)*period/16).truncatingRemainder(dividingBy:period)
            let len=length*(0.8+Double(c%4)*0.12)
            for k in -1...3 {
                let y=y0+Double(k)*period
                if y>=(-0.02) && y-len<=1.02 {
                    drops.append(.init(x:x,y:y,length:len,opacity:0.42+Double(c%5)*0.09))
                }
            }
        }
        return RenderFrame(index:index,drops:drops)
    }
    static func example()->ComponentPackage {
        let defs:[ParameterDefinition]=[
            .init(id:"common.headline",key:"headline",label:"标题",type:.text,defaultValue:.string("窗边听雨"),allowsGlobal:false,constraint:.init(required:true,maxLength:40)),
            .init(id:"rain.temperature",key:"temperature",label:"显示温度（手动）",type:.text,defaultValue:.string("18°"),allowsGlobal:false,constraint:.init(required:true,maxLength:16)),
            .init(id:"rain.mood",key:"mood",label:"日记",type:.text,defaultValue:.string("今天，慢一点。"),allowsGlobal:false,constraint:.init(maxLength:80)),
            .init(id:"common.accent",key:"accent",label:"强调色",type:.color,defaultValue:.hexColor("#365E66"),allowsGlobal:true,constraint:.init()),
            .init(id:"common.background",key:"background",label:"底色",type:.color,defaultValue:.hexColor("#E7F1EF"),allowsGlobal:true,constraint:.init()),
            .init(id:"rain.intensity",key:"intensity",label:"雨量",type:.option,defaultValue:.choice("medium"),allowsGlobal:false,constraint:.init(options:["light","medium","heavy"])),
            .init(id:"rain.animated",key:"animated",label:"尝试计时雨帧",type:.boolean,defaultValue:.flag(true),allowsGlobal:false,constraint:.init())
        ]
        func b(_ id:String)->BindingSpec {
            let d=defs.first{$0.id==id}!
            return .init(parameterID:id,fallback:d.defaultValue)
        }
        return ComponentPackage(schemaVersion:1,id:UUID(),version:1,name:"窗边听雨",summary:"完整雨帧 · 手动日记 · 本地组件",parameters:defs,
                                template:.init(kind:.rainWindow,title:b("common.headline"),metric:b("rain.temperature"),subtitle:b("rain.mood"),
                                    footer:.init(parameterID:"instance.custom.note",fallback:.string("手动数据 · 本地")),
                                    accent:b("common.accent"),background:b("common.background"),intensity:b("rain.intensity"),animated:b("rain.animated")))
    }
}

// Read-only bundled examples have their own reserved, stable UUIDs. They
// never share identities with editable/imported host instances, even when
// names and visual designs match. No user data or mutable default fallback.
struct CatalogRecord:Equatable {
    let packageID:UUID
    let packageName:String
    let instanceID:UUID
    let instanceName:String
}
struct BuiltinExample {
    let package:ComponentPackage
    let instance:InstanceRecord
    var catalog:CatalogRecord {
        .init(packageID:package.id,packageName:package.name+"（内置示例）",
              instanceID:instance.id,instanceName:"默认示例（只读）")
    }
    func render()throws->RenderPlan {
        try WidgetCompiler.compile(package:package,instance:instance,globals:[:],component:[:],
                                   revision:1,publicationID:instance.id,createdAt:Date(timeIntervalSince1970:0))
    }
}
enum BuiltinCatalog {
    // Fixed explicit UUIDs, not encoding data, hashes or secrets.
    private static let identities:[(String,UUID,UUID)] = [
        ("Rain",UUID(uuidString:"B7200000-0000-4000-8000-000000000001")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000101")!),
        ("Piggy",UUID(uuidString:"B7200000-0000-4000-8000-000000000002")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000102")!),
        ("Penguin",UUID(uuidString:"B7200000-0000-4000-8000-000000000003")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000103")!),
        ("Otter",UUID(uuidString:"B7200000-0000-4000-8000-000000000004")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000104")!)
    ]
    static func isReservedPackage(_ id:UUID)->Bool {identities.contains{$0.1==id}}
    static func isReservedInstance(_ id:UUID)->Bool {identities.contains{$0.2==id}}
    static func examples(resourceDirectory:URL?=nil,bundle:Bundle = .main)throws->[BuiltinExample] {
        try identities.compactMap {name,pid,iid in
            var p:ComponentPackage
            if name=="Rain" { p=WidgetCompiler.example() }
            else {
                let url=resourceDirectory?.appendingPathComponent(name+".wpack") ?? bundle.url(forResource:name,withExtension:"wpack")
                guard let url else {return nil}
                let bytes=try AtomicFiles.read(url,maxBytes:HostLimits.packageBytes)
                p=try WidgetCodec.decodePackage(bytes)
            }
            p.id=pid
            try SchemaValidator.package(p)
            let i=InstanceRecord(id:iid,packageID:pid,name:"默认示例（只读）",overrides:[:],customDefinitions:[],revision:0)
            return BuiltinExample(package:p,instance:i)
        }
    }
    static func example(_ id:UUID)throws->BuiltinExample? {
        guard isReservedInstance(id) else{return nil}
        return try examples().first{$0.instance.id==id}
    }
}
