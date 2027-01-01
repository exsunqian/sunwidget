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
    static let packageBytes=4*1_048_576
    static let publicationBytes=4*1_048_576
    static let imageBytes=1_048_576
    static let maxPackages=59 // previous 56 user components + three permanent built-ins
    static let maxInstances=59
    static let maxParameters=32
    static let maxCustom=16
    static let maxStrokes=96
    static let maxCacheBytes=24*1_048_576
    static let maxHostStateBytes=84*1_048_576 // preserve old 80 MiB state plus fixed defaults
    static let maxImageDimension=1024
    static let maxImagePixels=1_048_576
    static let maxDecodedCompositionPixels=2_000_000
}

enum ParameterType:String,Codable,CaseIterable,Identifiable,Sendable {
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
struct ParameterValue:Codable,Equatable,Sendable {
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
struct ParameterConstraint:Codable,Equatable,Sendable {
    var required:Bool?=nil
    var maxLength:Int?=nil
    var minimum:Double?=nil
    var maximum:Double?=nil
    var step:Double?=nil
    var options:[String]?=nil
}
struct ParameterDefinition:Codable,Equatable,Identifiable,Sendable {
    var id:String
    var key:String
    var label:String
    var type:ParameterType
    var defaultValue:ParameterValue
    var allowsGlobal:Bool
    var constraint:ParameterConstraint
}
struct BindingSpec:Codable,Equatable,Sendable {
    var parameterID:String?
    var fallback:ParameterValue
}
enum SceneKind:String,Codable,CaseIterable,Identifiable,Sendable {
    case rainWindow,metric,composition,aiWeather
    var id:String{rawValue}
}
struct RenderTemplate:Codable,Equatable,Sendable {
    var kind:SceneKind
    var title:BindingSpec
    var metric:BindingSpec
    var subtitle:BindingSpec
    var footer:BindingSpec
    var accent:BindingSpec
    var background:BindingSpec
    var intensity:BindingSpec
    var animated:BindingSpec
    var composition:CompositionSpec?=nil
}
struct ComponentPackage:Codable,Equatable,Identifiable,Sendable {
    var schemaVersion:Int
    var id:UUID
    var version:Int
    var name:String
    var summary:String
    var parameters:[ParameterDefinition]
    var template:RenderTemplate
    var poster:Data?=nil
}
struct InstanceRecord:Codable,Equatable,Identifiable,Sendable {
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
struct PublicationRequest:Codable,Equatable,Sendable {
    let instanceID:UUID
    let revision:Int
    let publicationID:UUID
    let byteCount:Int
    let sha256:String
    let stagedAt:Date
}
struct PublicationReceipt:Codable,Equatable,Sendable {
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
    var composition:ResolvedComposition?=nil
    var appearance:ComponentAppearance?=nil
    var legacyPackageID:UUID?=nil
    var weatherStation:WeatherStation?=nil
    // CompositionNativeView renders modules, never the legacy weather surface.
    // Preserve the user's city for a later switch back, including in old plans.
    var activeWeatherStation:WeatherStation? {kind == .composition ? nil : weatherStation}
    var id:UUID{publicationID}
    var animationAvailable:Bool {
        animationRequested && kind == .rainWindow && poster == nil && frames.count==16
    }
}


// Desktop presentation policy, deliberately outside persisted WPACK/RenderPlan.
enum DesktopMaterial:Int,CaseIterable {
    case ordinary=0, clear=1, refractive=2
    func kind(base:String)->String {
        switch self {case .ordinary:return base;case .clear:return base+".clear";case .refractive:return base+".refractive"}
    }
    var title:String { switch self {case .ordinary:return "普通";case .clear:return "透明玻璃";case .refractive:return "折射玻璃"} }
    static func rgb(_ raw:String?)->String? {
        guard let raw else{return nil}
        let t=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        let body=t.hasPrefix("#") ? String(t.dropFirst()):t
        guard body.utf8.count==6,body.utf8.allSatisfy({(48...57).contains($0)||(65...70).contains($0)||(97...102).contains($0)}) else{return nil}
        return "#"+body.uppercased()
    }
}

// Portable policy only; no private descriptor calls or runtime lookups.
// The opt-in signed target applies this policy to the actual process.
enum PersonalGlassPolicy{
    static let host="com.example.glassdescriptorlab.device20261226"
    static let baseKind=host+".sunwidget07.render"
    static func identity(hostID:String,kind:String,processID:String,widget:Bool)->Bool{
        hostID==host && kind==baseKind && processID==(widget ? host+".widget":host)
    }
    static func authorized(hostID:String,kind:String,processID:String,widget:Bool,os:OperatingSystemVersion,optIn:Bool)->Bool{
        optIn && identity(hostID:hostID,kind:kind,processID:processID,widget:widget) &&
        testedOS(os)
    }
    static func testedOS(_ os:OperatingSystemVersion)->Bool{
        os.majorVersion==27 && os.minorVersion==3 && os.patchVersion==0
    }
    static func formalIdentity(hostID:String,kind:String,uti:String,processID:String,widget:Bool,build:String,approval:String)->Bool{
        func valid(_ value:String)->Bool {
            !value.isEmpty && value.utf8.count<=255 && value.utf8.allSatisfy{(48...57).contains($0)||(65...90).contains($0)||(97...122).contains($0)||$0==45||$0==46}
        }
        guard [hostID,kind,uti,build].allSatisfy(valid),hostID != host,
              !hostID.hasPrefix("com.example."),!kind.hasPrefix("com.example."),!uti.hasPrefix("com.example."),
              kind != hostID,uti != kind,uti != hostID,
              processID==(widget ? hostID+".widget":hostID) else{return false}
        // Explicit proof emitted by the private build tool after checking the prior signed .app.
        // No private API compiled into normal Debug or Release.
        return approval==["personal-formal-v1",hostID,kind,uti,build].joined(separator:"|")
    }
    static func verified(_ requested:DesktopMaterial,authorized:Bool,abi:Bool,readback:Int)->DesktopMaterial{
        guard requested != .ordinary,authorized,abi,readback==requested.rawValue else{return .ordinary}
        return requested
    }
    static func ordinaryPreference(explicit:ComponentMaterialPreference?,component:ComponentMaterialPreference?,personalThreeKinds:Bool)->ComponentMaterialPreference{
        // A personal three-kind placement has a fixed native material.
        // Ignore ALL legacy material selections (even explicit .system)
        // so a hidden build23 option cannot suppress the current App color.
        personalThreeKinds ? .ordinary:(explicit ?? component ?? .ordinary)
    }
}

/// Shared ordinary background computation for the real desktop and host
/// samples; glass never uses a fabricated ordinary background.
enum DesktopSurfacePolicy {
    static func ordinaryColor(material:DesktopMaterial,preference:ComponentMaterialPreference,customColor:String?,fullColor:Bool,dark:Bool)->String?{
        guard material == .ordinary else{return nil}
        if preference == .system && fullColor{return dark ? "#1C1C1E":"#F2F2F7"}
        return DesktopMaterial.rgb(customColor)
    }
}

// User-facing appearance belongs to the single logical component, not the
// system kind. Independent system glass remains isolated by the existing gate.
enum ComponentMaterialPreference:String,Codable,CaseIterable,Identifiable,Sendable{
    case ordinary,system
    var id:String{rawValue}
    var title:String{self == .ordinary ? "普通":"跟随系统外观"}
}
enum ComponentAnimalPreference:String,Codable,CaseIterable,Identifiable,Sendable{
    case inherit,rat,ox,tiger,rabbit,dragon,snake,horse,goat,monkey,rooster,dog,pig,penguin,otter
    var id:String{rawValue}
    var title:String{species?.label ?? "沿用组件"}
    var species:NativePetSpecies?{NativePetSpecies(rawValue:rawValue)}
}
enum ComponentMotionPreference:String,Codable,CaseIterable,Identifiable,Sendable {
    // The two legacy preview values remain decodable, but are not new role scenes.
    case automatic,still,preview,attentionPreview,workPreview,gamingPreview
    var id:String{rawValue}
    var title:String{
        switch self{
        case .automatic:return "自动"
        case .still:return "静态"
        case .workPreview:return "上班动作预览"
        case .gamingPreview:return "下班打游戏预览"
        case .preview,.attentionPreview:return "旧动作预览（兼容）"
        }
    }
    var motion:DesktopPetMotion{DesktopPetMotion(rawValue:rawValue) ?? .automatic}
}

enum AICompanionCharacter:String,Codable,CaseIterable,Identifiable,Sendable {
    case gptDragon,claudeLady,grok,deepseekFish,gemini,glm,qwen,kimi,minimax,doubao
    var id:String{rawValue}
    var title:String{
        switch self {
        case .gptDragon:return "GPT 龙娘"
        case .claudeLady:return "Claude 大小姐"
        case .grok:return "Grok"
        case .deepseekFish:return "DeepSeek 金鱼"
        case .gemini:return "Gemini"
        case .glm:return "GLM"
        case .qwen:return "千问"
        case .kimi:return "Kimi"
        case .minimax:return "MiniMax"
        case .doubao:return "豆包"
        }
    }
}

enum AICompanionScene:String,Codable,CaseIterable,Identifiable,Sendable {
    case work,gaming,rest,sleep,rain,idle
    var id:String{rawValue}
    var title:String{
        switch self{
        case .work:return "上班"
        case .gaming:return "下班打游戏"
        case .rest:return "休息"
        case .sleep:return "睡觉"
        case .rain:return "雨天"
        case .idle:return "日常待机"
        }
    }
    /// The actual work schedule, never an illustration/old animal name or widget text.
    /// Unknown configuration does not invent work or leisure activity.
    static func automatic(phase:WorkPhase?,weather:WeatherScene?=nil)->Self {
        switch phase {
        case .working:return .work
        case .afterWork,.dayOff:return .gaming
        case .onBreak:return .rest
        case .beforeWork:return .idle
        case .unknown,.none:return weather == .rain ? .rain:.idle
        }
    }
    static func selected(phase:WorkPhase?,weather:WeatherScene?=nil,motion:DesktopPetMotion)->Self {
        switch motion{
        case .workPreview:return .work
        case .gamingPreview:return .gaming
        case .attentionPreview:return .idle
        case .automatic,.still,.preview:return automatic(phase:phase,weather:weather)
        }
    }
}
struct ComponentAppearance:Codable,Equatable,Sendable {
    var background:String?=nil
    var material:ComponentMaterialPreference = .ordinary
    // Retain the legacy key/values for saved plans, backups and existing desktop configurations.
    // New artwork never uses this to substitute an animal.
    var animal:ComponentAnimalPreference = .inherit
    var motion:ComponentMotionPreference = .automatic
    private var selectedCharacter:AICompanionCharacter?=nil
    var character:AICompanionCharacter {
        get{selectedCharacter ?? .gptDragon}
        set{selectedCharacter=newValue}
    }
    var hasExplicitAICharacter:Bool{selectedCharacter != nil}
    init(background:String?=nil,material:ComponentMaterialPreference = .ordinary,
         animal:ComponentAnimalPreference = .inherit,motion:ComponentMotionPreference = .automatic,
         character:AICompanionCharacter?=nil) {
        self.background=background;self.material=material;self.animal=animal;self.motion=motion
        self.selectedCharacter=character
    }
    private enum CodingKeys:String,CodingKey{case background,material,animal,motion,character}
    init(from decoder:Decoder)throws{
        let c=try decoder.container(keyedBy:CodingKeys.self)
        background=try c.decodeIfPresent(String.self,forKey:.background)
        material=try c.decodeIfPresent(ComponentMaterialPreference.self,forKey:.material) ?? .ordinary
        animal=try c.decodeIfPresent(ComponentAnimalPreference.self,forKey:.animal) ?? .inherit
        motion=try c.decodeIfPresent(ComponentMotionPreference.self,forKey:.motion) ?? .automatic
        // Old animal settings become the initial GPT companion for recognized legacy scenes.
        // Do not mutate or remove user image bytes or force unrelated custom artwork to change.
        selectedCharacter=try c.decodeIfPresent(AICompanionCharacter.self,forKey:.character)
    }
    func encode(to encoder:Encoder)throws{
        var c=encoder.container(keyedBy:CodingKeys.self)
        try c.encodeIfPresent(background,forKey:.background);try c.encode(material,forKey:.material)
        try c.encode(animal,forKey:.animal);try c.encode(motion,forKey:.motion)
        try c.encodeIfPresent(selectedCharacter,forKey:.character)
    }
    func validate()throws{
        if let background,DesktopMaterial.rgb(background) != background{throw HostError.invalid("组件背景色")}
    }
}

/// One rule for host and widget: legacy stock illustrations migrate, but
/// custom user-supplied art does not get replaced unless the user explicitly
/// chooses a character. Newly authored AI scenes need no image placeholder.
enum AICompanionSceneEligibility {
    static func work(_ c:ResolvedComposition,explicit:Bool)->Bool {
        if c.layout == .aiScene{return c.modules.count==1 && c.modules[0].kind.isWork}
        guard c.layout == .petScene,c.modules.count==2,c.modules[0].kind.isWork,c.modules[1].kind == .image else{return false}
        return explicit || NativeCompanionCatalog.identify(c.modules[1].image) != nil
    }
    static func poster(_ p:RenderPlan,explicit:Bool)->Bool{
        p.kind != .composition && (p.kind == .aiWeather || explicit || NativePetSpecies.legacyPoster(p.poster) != nil || BuiltinCatalog.isFeaturedPackage(p.packageID))
    }
}

enum AICompanionAssetStatus:Equatable,Sendable {
    case unavailable,ready
    var title:String{self == .ready ? "已导入真实2D素材":"素材待导入"}
}

/// The render plan only carries a character ID, never external paths or media.
/// A private pack is installed in a folder copied into both app and widget bundles.
/// No downloaded artwork or fabricated animation is part of this public source change.
struct AICompanionAssetManifest:Codable,Equatable,Sendable {
    struct File:Codable,Equatable,Sendable {let name:String;let sha256:String}
    struct WidgetFont:Codable,Equatable,Sendable {let file:File;let postScriptName:String}
    let schemaVersion:Int
    let character:AICompanionCharacter
    let scene:AICompanionScene
    let sourceURL:String
    let author:String
    let license:String
    let authorization:String
    let fps:Int
    let poster:File
    let frames:[File]
    let widgetFont:WidgetFont?
}
struct AICompanionClip:Sendable {
    let manifest:AICompanionAssetManifest
    let folder:URL
    var hasAnimation:Bool{Set(manifest.frames.map(\.sha256)).count>=2}
    func read(_ file:AICompanionAssetManifest.File,maxBytes:Int=HostLimits.imageBytes)->Data? {
        guard WidgetCodec.validSHA(file.sha256),file.name == URL(fileURLWithPath:file.name).lastPathComponent,
              file.name != ".",file.name != "..",!file.name.contains("/") && !file.name.contains("\\") else{return nil}
        let u=folder.appendingPathComponent(file.name,isDirectory:false)
        guard let values=try? u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              values.isRegularFile==true,values.isSymbolicLink != true,let n=values.fileSize,(1...maxBytes).contains(n),
              let data=try? Data(contentsOf:u,options:.mappedIfSafe),data.count==n,WidgetCodec.sha256(data)==file.sha256 else{return nil}
        return data
    }
    func frame(at elapsed:TimeInterval)->AICompanionAssetManifest.File? {
        guard !manifest.frames.isEmpty,(1...24).contains(manifest.fps),elapsed.isFinite,elapsed>=0 else{return nil}
        let span=Double(manifest.frames.count)/Double(manifest.fps)
        let t=elapsed.truncatingRemainder(dividingBy:span)
        return manifest.frames[min(manifest.frames.count-1,Int(t*Double(manifest.fps)))]
    }
    var widgetFontURL:URL?{
        guard let f=manifest.widgetFont else{return nil}
        return folder.appendingPathComponent(f.file.name,isDirectory:false)
    }
}
enum AICompanionAssetCatalog {
    private static let lock=NSLock()
    private static var cache:[String:AICompanionClip]=[:]
    static func expectedFontName(character:AICompanionCharacter,scene:AICompanionScene)->String {
        "AICompanion"+character.rawValue+scene.rawValue+"-Regular"
    }
    static func clip(character:AICompanionCharacter,scene:AICompanionScene,
                     root:URL?=nil,bundle:Bundle = .main)->AICompanionClip? {
        guard let base=root ?? bundle.resourceURL?.appendingPathComponent("AICompanions",isDirectory:true) else{return nil}
        let folder=base.appendingPathComponent("PrivatePacks",isDirectory:true)
            .appendingPathComponent(character.rawValue,isDirectory:true).appendingPathComponent(scene.rawValue,isDirectory:true)
        let key=folder.path
        if root==nil{lock.lock();let old=cache[key];lock.unlock();if let old{return old}}
        let manifestURL=folder.appendingPathComponent("manifest.json",isDirectory:false)
        guard let rv=try? manifestURL.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),
              rv.isRegularFile==true,rv.isSymbolicLink != true,let n=rv.fileSize,(1...65_536).contains(n),
              let bytes=try? Data(contentsOf:manifestURL),bytes.count==n,
              let m=try? JSONDecoder().decode(AICompanionAssetManifest.self,from:bytes),
              m.schemaVersion==1,m.character==character,m.scene==scene,
              (1...24).contains(m.fps),(2...180).contains(m.frames.count),
              m.authorization=="owner-local-approved",!m.author.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              m.author.count<=200,!m.license.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,m.license.count<=500,
              !["unknown","unverified","pending"].contains(m.license.lowercased()),
              let url=URL(string:m.sourceURL),url.scheme=="https",url.host?.isEmpty==false,m.sourceURL.count<=1500,
              m.poster.name=="poster.png",
              Set(m.frames.map(\.name)).count==m.frames.count,
              Set(m.frames.map(\.sha256)).count>=2 else{return nil}
        let clip=AICompanionClip(manifest:m,folder:folder)
        var total=0,canvas:[Int]?=nil
        // The complete approved sequence is integrity checked once, not just a poster.
        for (i,file) in m.frames.enumerated() {
            guard file.name==String(format:"frame-%04d.png",i) else{return nil}
        }
        for file in [m.poster]+m.frames {
            guard let data=clip.read(file),data.starts(with:[137,80,78,71,13,10,26,10]),
                  (try? SchemaValidator.image(data)) != nil,
                  let imageSource=CGImageSourceCreateWithData(data as CFData,nil),
                  let props=CGImageSourceCopyPropertiesAtIndex(imageSource,0,nil) as? [CFString:Any],
                  let width=(props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
                  let height=(props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else{return nil}
            let shape=[width,height]
            if let canvas,canvas != shape{return nil};canvas=shape
            total+=data.count;if total>32*1_048_576{return nil}
        }
        if let font=m.widgetFont {
            guard font.file.name=="widget.ttf",
                  font.postScriptName==expectedFontName(character:character,scene:scene),
                  clip.read(font.file,maxBytes:8*1_048_576) != nil else{return nil}
        }
        if root==nil{lock.lock();cache[key]=clip;lock.unlock()}
        return clip
    }
    static func status(character:AICompanionCharacter,scene:AICompanionScene)->AICompanionAssetStatus {
        clip(character:character,scene:scene)==nil ? .unavailable:.ready
    }
    static func posterData(character:AICompanionCharacter,scene:AICompanionScene)->Data? {
        guard let clip=clip(character:character,scene:scene) else{return nil}
        return clip.read(clip.manifest.poster)
    }
}

/// The closed stock illustration catalog used by both the host and extension.
/// Recognize exact approved bytes, never the component title or an imported
/// path. Only an explicit choice of one of the three supported companions
/// replaces an image; all other original stock/unknown images stay intact.
enum AnimalFinish:String,CaseIterable,Identifiable{
    case plush="Plush",pixel="Pixel",anime="Anime"
    var id:Self{self}
    var label:String{switch self{case .plush:return "毛绒";case .pixel:return "像素";case .anime:return "动漫"}}
}

struct NativeCompanionArt:Equatable {
    let name:String
    let finish:AnimalFinish
    var species:NativePetSpecies?{NativePetSpecies(rawValue:name.lowercased())}
}
struct NativeCompanionChoice:Equatable {
    let replacement:NativeCompanionArt?
    let motionSpecies:NativePetSpecies?
}
enum NativeCompanionCatalog {
    private static let originals:[String:NativeCompanionArt]=[
        "bd469c65ccf0811f2f63ab7adfd07bdbe16432a0e7488acf98e5d1b4e6426bd2":.init(name:"Rat",finish:.anime),
        "e2a3924a0220f91d578add05c03a7c90e27a04e0fa084b9c9b758a310813c2d5":.init(name:"Ox",finish:.anime),
        "dfe31b89a225c2ad781dab9375311f8f11c39038bd6f2402e7018ffe13c39ae3":.init(name:"Tiger",finish:.anime),
        "e4924ed63c74a8400e17a3221bf47f202e6bc9a8587b2e1e3b2ab7e9ecab49f0":.init(name:"Rabbit",finish:.anime),
        "38278ad84618b5bffcc83ef29a038f8f8a393ec0c52bcda94d411c7f25b959c5":.init(name:"Dragon",finish:.anime),
        "12e5fc63fa902f921e54a2377372c25cadac6c7ce25c93ce92bde2ea41451361":.init(name:"Snake",finish:.anime),
        "ee7560014286a6dfc72b70f2eb33939d2d876c07256128128f3ac5a419cee6d5":.init(name:"Horse",finish:.anime),
        "593331f42030cfdc2341f94b4cb2fbf4cac9b5a940de084353f8c1af470eb38a":.init(name:"Goat",finish:.anime),
        "7b2bd03cb81d3ff9ef77c6c979929dc205f2828fd196060e2f39cdcc876b04d7":.init(name:"Monkey",finish:.anime),
        "9711963ae686510ec3654525679de56605ee912d0533475800177fa8762cae3a":.init(name:"Rooster",finish:.anime),
        "de354da0390fb2f3da5b76dca180dfb5a74e80924e40eb38c6cb297531960e6c":.init(name:"Dog",finish:.anime),
        "cf8e9e73ff6527b4804ef8128123b9a2188a5d74e457a591f005767fb96f838c":.init(name:"Pig",finish:.anime),
        "d85262f37bd5b98473ee10dde98f54db9e3ad373e899fad162f9d1b32888a3e5":.init(name:"Penguin",finish:.anime),
        "ff1c595afc7375eca7e91daf74e7fd1307ee82cc356f22996e087da5d15961f6":.init(name:"Otter",finish:.anime),
        "e73fa169db215a53529515750ea7f6536f0d811729eb684e0f67c42c4912d690":.init(name:"Rat",finish:.pixel),
        "967ccc9911f7e437a0345d5979627a5adc53c67d3edbab9999bff63d808d6f77":.init(name:"Ox",finish:.pixel),
        "0f99ccf473c5efd7cf61eef136cb4607692ac948dcb11681cd69b33b9905074f":.init(name:"Tiger",finish:.pixel),
        "78ebc099eeef0b0920494e2eb38393f03b9c0978dd6afa6b384ae7f6916649b6":.init(name:"Rabbit",finish:.pixel),
        "7eefd4ec58e051894d49846b3964b84f1a455891886a183284034bfb0b3dab9b":.init(name:"Dragon",finish:.pixel),
        "8e0db21b2bf4f9156195864c875fb7d684a35b34f2e8ccf4cf7b52631afe18dc":.init(name:"Snake",finish:.pixel),
        "2c917c59262a9f8670d36943bea3ccb5e1f41232ffed6770866584860bede167":.init(name:"Horse",finish:.pixel),
        "b3937dbab78a6d774853301538a16e3bbeb3948fbd639128d2577047b7d32232":.init(name:"Goat",finish:.pixel),
        "ec3d699324e1c9a446911230950813366fc0e905f4f69809b183602ec8ae11db":.init(name:"Monkey",finish:.pixel),
        "5f1acf5c7a9ff0961bc1cb0a242c39fe3d366f6eb0c26292aa4ae54599eb5463":.init(name:"Rooster",finish:.pixel),
        "838b95c695bc071e43f744da63920544f026f31f959a5f81d7e82d344ea31c71":.init(name:"Dog",finish:.pixel),
        "de83479bce582e513d0d59e2e3db3bde0dc9fa5911e2ac698a44c2d91b5ac0ac":.init(name:"Pig",finish:.pixel),
        "c5bffec3ee25c7598b5995fa62d76a271bbfab15df5329f00e8fcf6a8f1b4ccb":.init(name:"Penguin",finish:.pixel),
        "c561f10ccd40cdc971ba4a0d3974a1512aaffc8e38268a6a3915f0c6a4003ccb":.init(name:"Otter",finish:.pixel),
        "5f95a153328e4ce7eceeeb100359ffd1bbc26396a785596c2165b97aa9f6f7d0":.init(name:"Dog",finish:.anime),
        "8debee0ae68b7557b25cef7350d2312bf053d635aa1462cef4e3eef699ab4038":.init(name:"Dragon",finish:.anime),
        "50511f9fb8d4d2ab8da483f43a024c3896040a2758cf434abe2565c193a1daf1":.init(name:"Goat",finish:.anime),
        "abe217eb7d2187cfc725e66080320879f986ec2a94b24968184468906d38484a":.init(name:"Horse",finish:.anime),
        "0653ae4717c4eb861628deb0ff75f9cf61d13290ede7af8783529e1accbe91e1":.init(name:"Monkey",finish:.anime),
        "d86a25819c085823aa1809c8744f4d6631f42d90b51646b6a20eb7b5b10172fc":.init(name:"Otter",finish:.anime),
        "552788712d063fdfed1e2d62045ce01338331ee6fd676c666f63f882c331f963":.init(name:"Ox",finish:.anime),
        "76511f9983ce597980a735d78926de293120c030364c669e19ba4f08501912a5":.init(name:"Penguin",finish:.anime),
        "0bbe0dfcf3eda6b760814dc7d671a2992542ae9bf26ac1bc947096ca728d109d":.init(name:"Pig",finish:.anime),
        "52f2bb33318d5fda5d9d1d35e0df16eb4740cfed25967b454c25f08bcb12d77b":.init(name:"Rabbit",finish:.anime),
        "f2819968e66d78e1489581a3190f2074aa73de2d33bd55f5e282b42a05df4e08":.init(name:"Rat",finish:.anime),
        "6b95489fe9c8210a612f29c615d497d96c82cacdddadd567647b7da99a3335c2":.init(name:"Rooster",finish:.anime),
        "8ee9e292865dd89a1670743001664c24f543a1ba67587b963eed4a3a5309367b":.init(name:"Snake",finish:.anime),
        "5c0b85072ee4ea41e7323024ed8469e15b1097499977bde1b193fdd2b53c4b3b":.init(name:"Tiger",finish:.anime),
        "b04ac856a006f73267088f2a147ce9b07d8eb77d23ee4567600a721259158f0d":.init(name:"Dog",finish:.pixel),
        "b765632daafa207c983f5c5345b409b9a0a525faaa25da8dad3e5f4188f882c2":.init(name:"Dragon",finish:.pixel),
        "7cf4da0a89a9b081960d398cbd2b7530a1763b2eab99f3ed07e7a6bd716f3d3d":.init(name:"Goat",finish:.pixel),
        "2a807399793cd9d0aa9d3e645453aa630f910f863fb4db72249eff8af4054ef7":.init(name:"Horse",finish:.pixel),
        "d2c6eba91c0dfffdb9a78af5980d70518b177c50983703bf5da21dc01b96610c":.init(name:"Monkey",finish:.pixel),
        "12fe15939633749483e7213d6445b21e5c306720d842182bec4a56d0d07ce9fd":.init(name:"Otter",finish:.pixel),
        "a1963bdc332712fe6567945d005b718c428fb1e28a80d51ab9f07bac2df4dafe":.init(name:"Ox",finish:.pixel),
        "b5b1d79bf3a5f642c33d13f108cdeaa55a508b13c3a10fe429b055e4a077829a":.init(name:"Penguin",finish:.pixel),
        "7626d93dd051e6840fd1e3e9413f97b9a8092ae7642c59de9c4ed8f1c2a2c735":.init(name:"Pig",finish:.pixel),
        "7f3aa238dac0f980663a08960d8d53963390944242b996897074cb4b0307d02b":.init(name:"Rabbit",finish:.pixel),
        "44082c4cfbdd132ba961cdd17e6e6f92d7f3890aab9eb5ba80f9d3dc122a5909":.init(name:"Rat",finish:.pixel),
        "a4931285ddbdd47eb0e83fae8bc3b4b9d332368accb47080cec31e3b9f99b14b":.init(name:"Rooster",finish:.pixel),
        "550f178c8666046b51c3b65c82dd6f307d8504eb8c6f34f66bbcd09bb93d79e7":.init(name:"Snake",finish:.pixel),
        "2b7ff5dc49d47f86c5cb5d37d893b54ebe0b0b060f6010693e8e89e3fc1ecf4c":.init(name:"Tiger",finish:.pixel),
        "9b38795ff37b24f53f2cdb01a15c3ca327159f13ccb71cf8f6d6c82d863a5191":.init(name:"Dog",finish:.plush),
        "51c493b053ad75a7e01f3bb1d8792f47b94c9c35e591f9095d0132a7a1794c75":.init(name:"Dragon",finish:.plush),
        "a5aeef10ac4eb982e2106a8c54d6148503fe88ee056bab3ca1d8c45e313e39fd":.init(name:"Goat",finish:.plush),
        "e8b031a50525f7d272e42989a65cab11302dbff1f627f891771f1ab94500e967":.init(name:"Horse",finish:.plush),
        "71cc6a89df9ea10851280f6ca5b5adf1a4191f168604a9cb73e410fcf4221ae1":.init(name:"Monkey",finish:.plush),
        "7774cbcb67723efa74077f312d3b7bbb0ad34042c08e2b3c9c7a6d23c294a76a":.init(name:"Otter",finish:.plush),
        "c909468ec19124c0f41526b36493b8d49276a7359c0167f17600178f6714adfb":.init(name:"Ox",finish:.plush),
        "01e331fcf3fb7ad429cc7d654ffe82aa84321720fd09b597eea4a50415558b41":.init(name:"Penguin",finish:.plush),
        "c7a8f9e2b8b33adc38e9b0877956fabb34f83c5cb0e360345b2d0b1b8858bfbc":.init(name:"Pig",finish:.plush),
        "d90a255366344e5f5a595806b5607c246008bf7224ab4fc3d8db35834c43fd41":.init(name:"Rabbit",finish:.plush),
        "907fe5dd8fb903e5508fba0e71d8d1b14d6469dc28f2d026d81464f26178d923":.init(name:"Rat",finish:.plush),
        "92541c4d267a9331cb2668c59fc7875566b5406872f2fba7ea14557b55665ce8":.init(name:"Rooster",finish:.plush),
        "b66ee051622fc4114bfd8203c9a2e70009e271ed0788b2217107fa609a28abcf":.init(name:"Snake",finish:.plush),
        "04ca67f7941a5a486808f3219e34de3d39863f2fc660f7382319f3720d43928c":.init(name:"Tiger",finish:.plush),
    ]
    static func identify(_ bytes:Data?)->NativeCompanionArt?{
        guard let bytes else{return nil}
        return originals[WidgetCodec.sha256(bytes)]
    }
    static func choice(image:Data?,requested:NativePetSpecies?)->NativeCompanionChoice{
        guard let original=identify(image) else{return .init(replacement:nil,motionSpecies:nil)}
        let replacement=requested.flatMap{target -> NativeCompanionArt? in
            target==original.species ? nil:.init(name:target.rawValue.capitalized,finish:original.finish)
        }
        let species=original.finish == .plush ? (requested ?? original.species):nil
        return .init(replacement:replacement,motionSpecies:species)
    }
    static func legacyReplacement(poster:Data?,requested:NativePetSpecies?)->NativeCompanionArt?{
        guard let original=NativePetSpecies.legacyPoster(poster),let requested,requested != original else{return nil}
        return .init(name:requested.rawValue.capitalized,finish:.plush)
    }
    static func url(for art:NativeCompanionArt,bundle:Bundle = .main)->URL?{
        // Only the supported destination species are allowed lookup keys.
        guard art.species != nil else{return nil}
        if let url=bundle.url(forResource:art.name,withExtension:"png",subdirectory:"AnimalAssets/"+art.finish.rawValue){return url}
        // The original widget extension copies the three approved plush
        // images at its root. Pixel/Anime never fall back to plush.
        guard art.finish == .plush else{return nil}
        return bundle.url(forResource:art.name,withExtension:"png")
    }
}

// Recognize only approved original illustration bytes; package titles and
// user-supplied text are never an asset identifier. Animation is a
// presentation choice, outside the persisted RenderPlan/WPACK schema.
enum NativePetSpecies:String,CaseIterable {
    case rat,ox,tiger,rabbit,dragon,snake,horse,goat,monkey,rooster,dog,pig,penguin,otter
    var label:String {switch self {case .rat:return "小鼠";case .ox:return "小牛";case .tiger:return "老虎";case .rabbit:return "小兔";case .dragon:return "小龙";case .snake:return "小蛇";case .horse:return "小马";case .goat:return "小羊";case .monkey:return "小猴";case .rooster:return "公鸡";case .dog:return "小狗";case .pig:return "小猪";case .penguin:return "企鹅";case .otter:return "水獭"}}
    var font:String {"PetPose"+rawValue.capitalized+"-Regular"}
    static func legacyPoster(_ bytes:Data?)->Self? {
        guard let bytes else{return nil}
        switch WidgetCodec.sha256(bytes) {
        case "1ed887c2572a9f9bd701dec4a077b80352915fdbdfcd42cd3683b7eae00a77d5":return .pig
        case "053d01466218dc1e8e59a0f03f4de53c3358c248f9c93e114b62fe7ee839046a":return .penguin
        case "daa6005f77a2aa109c445f7d70d28b39838a1e4293cfcb7a25ea613ae13f6497":return .otter
        default:return nil
        }
    }
    static func curatedImage(_ bytes:Data?)->Self?{
        guard let bytes else{return nil}
        switch WidgetCodec.sha256(bytes) {
        case "c7a8f9e2b8b33adc38e9b0877956fabb34f83c5cb0e360345b2d0b1b8858bfbc":return .pig
        case "01e331fcf3fb7ad429cc7d654ffe82aa84321720fd09b597eea4a50415558b41":return .penguin
        case "7774cbcb67723efa74077f312d3b7bbb0ad34042c08e2b3c9c7a6d23c294a76a":return .otter
        default:return nil
        }
    }
    func weatherIsRain(_ text:String)->Bool {
        // Legacy weather is a user-editable illustration, NOT a live weather
        // feed. Never put a rain scene behind an explicit non-rain condition.
        self != .otter || (text.contains("雨") && !["无雨","未下雨","不下雨","非雨"].contains(where:text.contains))
    }
    func legacyAction(title:String,metric:String,subtitle:String)->NativePetAction?{
        let status=title+" "+metric+" "+subtitle
        switch self {
        case .pig:
            return !["已下班","下班啦","睡觉","休息日","休息中"].contains(where:status.contains)
                && ["工作","上班","累计","工资","预估","估算"].contains(where:status.contains) ? .pig:nil
        case .penguin:
            if ["睡觉","睡眠","已睡"].contains(where:status.contains){return nil}
            if ["已下班","下班啦","放松","游戏","休息","周末","午休"].contains(where:status.contains){return .penguinRest}
            return ["距下班","距离下班","工作中","上班中","快下班"].contains(where:status.contains) ? .penguinStep:nil
        case .otter:return weatherIsRain(subtitle) ? .otter:nil
        default:return nil
        }
    }
    func legacyMotion(title:String,metric:String,subtitle:String)->Bool{
        legacyAction(title:title,metric:metric,subtitle:subtitle) != nil
    }
    func workAction(kind:ModuleKind,phase:WorkPhase?)->NativePetAction?{
        switch (self,kind,phase){
        case (.pig,.earnedToday,.working):return .pig
        case (.penguin,.offDutyCountdown,.working):return .penguinStep
        case (.penguin,.offDutyCountdown,.onBreak),(.penguin,.offDutyCountdown,.beforeWork),
             (.penguin,.offDutyCountdown,.afterWork),(.penguin,.offDutyCountdown,.dayOff):return .penguinRest
        default:return nil
        }
    }
    func workMotion(kind:ModuleKind,working:Bool,resting:Bool)->Bool{
        workAction(kind:kind,phase:working ? .working : resting ? .onBreak : nil) != nil
    }
    var defaultAction:NativePetAction?{
        switch self{case .pig:return .pig;case .penguin:return .penguinRest;case .otter:return .otter;default:return nil}
    }

}
// Geometry uses measured 160×160 source alpha union, not the opaque
// allocation rectangle. The highest coin and lowest hoof are included.
struct NativePoseBounds:Equatable {
    let left:Double,top:Double,right:Double,bottom:Double
    var width:Double{right-left}
    var height:Double{bottom-top}
    var centerX:Double{(left+right)/2}
}
// Pre-plan a small number of valid cached shift boundaries for the
// recognized penguin countdown only. No extra reads of the user's calendar
// and no changes to financial update cadence.
enum NativePetTimeline {
    static func upcoming(_ readout:WorkReadout,after date:Date)->[Date] {
        var cursor=date,result:[Date]=[]
        let horizon=date.addingTimeInterval(36*3600)
        // A 36-hour horizon touches at most three civil days; each
        // validated day has up to eight work segments (16 boundaries)
        // plus midnight. Walk every boundary before merging/entry capping.
        // Do not truncate early and then append a much later sleep entry.
        for _ in 0..<(3*(8*2+1)) {
            guard let boundary=readout.reading(at:cursor)?.nextBoundary,
                  boundary>cursor,boundary<=horizon else{break}
            result.append(boundary);cursor=boundary
        }
        return result
    }
}
enum NativePetChrome {
    static func footerInset(wide:Bool,hasControls:Bool,hasIssue:Bool)->Double {
        // The medium controls are confined to the left data column.
        if wide{return 12}
        if hasIssue{return hasControls ? 38:25}
        return hasControls ? 26:12
    }
}
struct NativePetStagePlacement:Equatable {
    let stage:Double,centerX:Double,centerY:Double,baseline:Double,visible:NativePoseBounds
    // Regions exclude text: same full alpha geometry per size regardless of
    // material or phase. Only transparent outer allocation can be clipped.
    static func fit(_ action:NativePetAction,canvasW:Double,canvasH:Double,regionW:Double,regionH:Double,bottomInset:Double)->Self?{
        guard [canvasW,canvasH,regionW,regionH,bottomInset].allSatisfy(\.isFinite),
              min(canvasW,canvasH,regionW,regionH)>25,bottomInset>=0,bottomInset<regionH-10 else{return nil}
        let bounds=action.fullBounds,body=action.bodyBounds
        let baseline=regionH-bottomInset
        let target=min(178,min(canvasW,canvasH)*0.60)
        let scale=min(1.5,target/max(body.width,body.height),(regionW-8)/bounds.width,
                      (baseline-3)/(bounds.bottom-bounds.top))
        guard scale>0 else{return nil}
        let cx=regionW/2-(bounds.centerX-80)*scale
        let cy=baseline-(bounds.bottom-80)*scale
        let mapped=NativePoseBounds(left:cx+(bounds.left-80)*scale,top:cy+(bounds.top-80)*scale,
                                    right:cx+(bounds.right-80)*scale,bottom:cy+(bounds.bottom-80)*scale)
        return .init(stage:160*scale,centerX:cx,centerY:cy,baseline:baseline,visible:mapped)
    }
}

/// A single permission gate for both the known animal glyph path and legacy
/// procedural rain. It does not alter desktop material, motion preference, or
/// the existing low-power behavior of an explicitly playing App preview.
enum VisualMotionPermission {
    static func permits(allowed:Bool,available:Bool,reduced:Bool,lowPower:Bool,appPreview:Bool)->Bool{
        allowed && available && !reduced && (appPreview || !lowPower)
    }
}

enum DesktopPetMotion:String,CaseIterable,Sendable {
    case automatic,preview,still,attentionPreview,workPreview,gamingPreview
    var isExplicitPreview:Bool {self != .automatic && self != .still}
    var previewLabel:String {
        switch self {
        case .workPreview:return "上班预览 · 非实时状态"
        case .gamingPreview:return "打游戏预览 · 非实时状态"
        case .attentionPreview:return "旧注意动作预览 · 非实时状态"
        default:return "动作预览 · 非实时状态"
        }
    }
    // Kept for legacy compatibility tests. The new scene renderer never asks
    // the animal motion library to stand in for an AI character.
    func selectedAction(species:NativePetSpecies?,scene:NativePetAction?,automatic:NativePetAction?) -> NativePetAction? {
        switch self {
        case .still,.workPreview,.gamingPreview:return nil
        case .automatic:return automatic
        case .preview:return scene ?? automatic
        case .attentionPreview:return species?.explicitAttentionPreview
        }
    }
}

extension RenderPlan {
    func withDesktopBackground(_ color:String?)->RenderPlan {
        guard let hex=DesktopMaterial.rgb(color) else{return self}
        return RenderPlan(schemaVersion:schemaVersion,instanceID:instanceID,packageID:packageID,
            packageVersion:packageVersion,publicationID:publicationID,revision:revision,createdAt:createdAt,
            instanceName:instanceName,packageName:packageName,title:title,metric:metric,subtitle:subtitle,
            footer:footer,accent:accent,background:hex,kind:kind,intensity:intensity,animationRequested:animationRequested,
            frames:frames,poster:poster,composition:composition,appearance:appearance,legacyPackageID:legacyPackageID,weatherStation:weatherStation)
    }
}

// A flat, ordered, bounded layout IR. Each module has a stable UUID and no
// executable code, file path, URL, remote asset, or recursive child tree.
enum CompositionLayout:String,Codable,CaseIterable,Identifiable,Sendable {
    case vertical,horizontal,grid,petScene,aiScene
    var id:String{rawValue}
    var label:String{
        switch self{case .vertical:return "纵向";case .horizontal:return "横向（自动换行）";case .grid:return "双列";case .petScene:return "旧伙伴场景";case .aiScene:return "AI 角色场景"}
    }
}
enum ModuleScale:String,Codable,CaseIterable,Identifiable,Sendable {
    case small,medium,large
    var id:String{rawValue}
    var label:String{switch self{case .small:return "小";case .medium:return "中";case .large:return "大"}}
}
/// Alignment inside an existing layout cell, not absolute position or z-order.
/// Missing field preserves the original per-kind alignment in legacy packages.
enum ModuleAlignment:String,Codable,CaseIterable,Sendable {
    case leading,center,trailing
    var label:String{switch self{case .leading:return "靠左";case .center:return "居中";case .trailing:return "靠右"}}
}
enum ModuleKind:String,Codable,CaseIterable,Identifiable,Sendable {
    case title,text,symbol,image,divider,space,linearProgress,ringProgress,date,weekday,clock,countdown
    case monthGrid,weekStrip,monthDots,sparkline,barChart,offDutyCountdown,earnedToday
    var id:String{rawValue}
    var label:String{
        switch self{
        case .title:return "标题";case .text:return "文本";case .symbol:return "系统图标";case .image:return "本地图像"
        case .divider:return "分隔";case .space:return "间距";case .linearProgress:return "线形进度";case .ringProgress:return "环形进度"
        case .monthGrid:return "公历月历";case .weekStrip:return "本周日期";case .monthDots:return "月度日期点阵"
        case .sparkline:return "手动趋势线";case .barChart:return "正负柱图"
        case .offDutyCountdown:return "下班倒计时";case .earnedToday:return "今日工资估算"
        case .date:return "日期";case .weekday:return "星期";case .clock:return "刷新时刻";case .countdown:return "倒计时"
        }
    }
    var valueType:ParameterType?{
        switch self{
        case .title,.text,.symbol,.countdown:return .text
        case .linearProgress,.ringProgress:return .number
        default:return nil
        }
    }
    var isWork:Bool{self == .offDutyCountdown || self == .earnedToday}
    var isChart:Bool{self == .sparkline || self == .barChart}
    var isCalendar:Bool{self == .monthGrid || self == .weekStrip || self == .monthDots}
    var supportsCaption:Bool{self == .linearProgress || self == .ringProgress || self == .countdown || isChart}
    var defaultCellAlignment:ModuleAlignment?{
        switch self {case .title,.text:return .leading;case .symbol,.date,.weekday,.clock:return .center;default:return nil}
    }
    var supportsTint:Bool{self != .space && self != .image}
}
struct CompositionAppearance:Codable,Equatable,Sendable {
    var gradient:[BindingSpec]?=nil
    var cornerRadius:Double=20
}
struct ModuleSpec:Codable,Equatable,Identifiable,Sendable {
    var id:UUID=UUID()
    var kind:ModuleKind
    var value:BindingSpec?=nil
    var caption:BindingSpec?=nil
    var tint:BindingSpec?=nil
    var image:Data?=nil
    var scale:ModuleScale = .medium
    var samples:[Double]?=nil
    var alignment:ModuleAlignment?=nil
    static let allowedSymbols:[String]=[
        "sun.max.fill","moon.stars.fill","cloud.rain.fill","cloud.sun.fill","heart.fill","star.fill",
        "leaf.fill","clock","calendar","timer","bolt.fill","checkmark.circle.fill","book.fill",
        "cup.and.saucer.fill","gamecontroller.fill","pawprint.fill","mountain.2.fill","house.fill",
        "figure.walk","drop.fill","wind","snowflake","chart.bar.fill","bell.fill","battery.100percent","circle.fill"
    ]
    static var sampleImage:Data?{Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAaklEQVR42mM49+whTRHDqAVD3oJvFxqQEZUtQDMdqx0M1DUd045RC4ayBTRPRfTIB6Nl0agFyBaE93dTgvBZQKHRBC2jvgVoNtHQAgjCboF5ejp5CJ8FZBuK3zIGWhiNjBhoavqoBYPCAgBjLTm6/XhW7AAAAABJRU5ErkJggg==")}
    static func example(kind:ModuleKind)->ModuleSpec{
        func b(_ v:ParameterValue)->BindingSpec{.init(parameterID:nil,fallback:v)}
        switch kind{
        case .title:return .init(kind:kind,value:b(.string("我的标题")))
        case .text:return .init(kind:kind,value:b(.string("今天也慢一点")))
        case .symbol:return .init(kind:kind,value:b(.string("sun.max.fill")))
        case .image:return .init(kind:kind,image:sampleImage)
        case .linearProgress,.ringProgress:return .init(kind:kind,value:b(.numeric(0.65)),caption:b(.string("手动进度")))
        case .sparkline:return .init(kind:kind,caption:b(.string("示例 · 手动趋势")),samples:[4,7,6,10,8,12,11])
        case .barChart:return .init(kind:kind,caption:b(.string("示例 · 手动比较")),samples:[-3,4,-1,6,2])
        case .countdown:
            let target=CompositionClock.utcString(Date().addingTimeInterval(86_400))
            return .init(kind:kind,value:b(.string(target)),caption:b(.string("目标倒计时")))
        default:return .init(kind:kind)
        }
    }
}
struct CompositionSpec:Codable,Equatable,Sendable {
    var layout:CompositionLayout = .vertical
    var spacing:Double = 6
    var appearance:CompositionAppearance?=nil
    var modules:[ModuleSpec]
}
struct ResolvedModule:Codable,Equatable,Identifiable {
    let id:UUID
    let kind:ModuleKind
    var value:ParameterValue?=nil
    var caption:String?=nil
    var tint:String?=nil
    var image:Data?=nil
    let scale:ModuleScale
    var samples:[Double]?=nil
    var alignment:ModuleAlignment?=nil
}
struct ResolvedComposition:Codable,Equatable {
    let layout:CompositionLayout
    let spacing:Double
    let gradient:[String]?
    let cornerRadius:Double
    let modules:[ResolvedModule]
    var workReadout:WorkReadout?=nil
}
// Public, offline display math shared by previews and WidgetKit.
// A civil day is not necessarily 86,400 seconds. Honor the user's preferred
// first weekday and zone, while rendering the explicitly Gregorian grid.
struct CivilMonth {
    let year:Int, month:Int, today:Int, days:Int, leading:Int
    let week:[Int], weekdays:[String]
    var rowCount:Int{(leading+days+6)/7}
    var currentColumn:Int{(leading+today-1)%7}
    var title:String{"\(year)年\(month)月"}
    static func make(_ instant:Date,calendar source:Calendar = .autoupdatingCurrent)->Self?{
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=source.timeZone;cal.firstWeekday=source.firstWeekday
        let parts=cal.dateComponents([.year,.month,.day,.weekday],from:instant)
        guard let y=parts.year,let m=parts.month,let d=parts.day,let w=parts.weekday,
              let interval=cal.dateInterval(of:.month,for:instant),
              let range=cal.range(of:.day,in:.month,for:instant) else{return nil}
        let first=cal.firstWeekday
        let leading=(cal.component(.weekday,from:interval.start)-first+7)%7
        let offset=(w-first+7)%7
        let week=(0..<7).compactMap{i in cal.date(byAdding:.day,value:i-offset,to:instant).map{cal.component(.day,from:$0)}}
        guard week.count==7 else{return nil}
        let names=["日","一","二","三","四","五","六"]
        return .init(year:y,month:m,today:d,days:range.count,leading:leading,week:week,
                     weekdays:(0..<7).map{names[(first-1+$0)%7]})
    }
}
enum ChartSeries {
    static let countLimit=31
    static let magnitudeLimit=1_000_000_000_000.0
    static func valid(_ values:[Double])->Bool{
        (1...countLimit).contains(values.count) && values.allSatisfy{$0.isFinite && abs($0)<=magnitudeLimit}
    }
    struct Plot:Equatable {
        // Unit interval, 0 at bottom and 1 at top. A single sample sits in the middle.
        let levels:[Double]
        let zero:Double?
    }
    static func plot(_ values:[Double],bars:Bool)->Plot?{
        guard valid(values),let low=values.min(),let high=values.max() else{return nil}
        let lo=bars ? min(low,0):low,hi=bars ? max(high,0):high
        if lo==hi {return Plot(levels:values.map{_ in 0.5},zero:bars ? 0.5:nil)}
        let span=hi-lo
        func level(_ value:Double)->Double{min(1,max(0,(value-lo)/span))}
        return .init(levels:values.map(level),zero:bars ? level(0):nil)
    }
}


enum CompositionClock {
    // Canonical explicit UTC seconds; never interpret a user-local string as UTC.
    // Restrict to years 1900…2100, no arbitrary time zone, leap-second or fraction.
    static func target(_ text:String)->Date?{
        let bytes=Array(text.utf8)
        guard bytes.count==20,bytes[4]==45,bytes[7]==45,bytes[10]==84,
              bytes[13]==58,bytes[16]==58,bytes[19]==90 else{return nil}
        for i in [0,1,2,3,5,6,8,9,11,12,14,15,17,18] where !(48...57).contains(bytes[i]) {return nil}
        let f=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime];f.timeZone=TimeZone(secondsFromGMT:0)!
        guard let y=Int(text.prefix(4)),(1900...2100).contains(y),let d=f.date(from:text),f.string(from:d)==text else{return nil}
        return d
    }
    static func utcString(_ date:Date)->String{
        let f=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime];f.timeZone=TimeZone(secondsFromGMT:0)!
        return f.string(from:date)
    }
    static func display(_ kind:ModuleKind,at date:Date,calendar:Calendar = .autoupdatingCurrent,locale:Locale = .autoupdatingCurrent)->String{
        let f=DateFormatter();f.calendar=calendar;f.timeZone=calendar.timeZone;f.locale=locale
        switch kind{
        case .date:f.setLocalizedDateFormatFromTemplate("MMMd")
        case .weekday:f.dateFormat="EEEE"
        case .clock:f.setLocalizedDateFormatFromTemplate("jmm")
        default:return ""
        }
        return f.string(from:date)
    }
    static func remaining(_ target:Date,at date:Date)->TimeInterval{max(0,target.timeIntervalSince(date))}
    // Requested deadlines only; WidgetKit decides actual refresh time.
    // No per-second timeline pumping. Dynamic timer text is separate.
    static func nextRefresh(_ c:ResolvedComposition,after now:Date,calendar:Calendar = .autoupdatingCurrent)->Date?{
        var deadlines:[Date]=[]
        let kinds=Set(c.modules.map(\.kind))
        if kinds.contains(.date) || kinds.contains(.weekday) || kinds.contains(where:{$0.isCalendar}),
           let midnight=calendar.dateInterval(of:.day,for:now)?.end,midnight>now{
            deadlines.append(midnight)
        }
        if kinds.contains(.clock){
            deadlines.append(now.addingTimeInterval(900))
        }
        for m in c.modules where m.kind == .countdown{
            if let text=m.value?.text,let end=target(text),end>now{
                // The system timer itself handles the zero point; avoid
                // scheduling near-immediate refreshes for every countdown.
                deadlines.append(max(end,now.addingTimeInterval(300)))
            }
        }
        if let w=c.workReadout,let boundary=w.nextRefresh(after:now,needsPay:kinds.contains(.earnedToday)){deadlines.append(boundary)}
        return deadlines.min()
    }
}
enum CompositionValidator {
    private static func value(_ v:ParameterValue,for kind:ModuleKind)throws{
        guard let expected=kind.valueType,v.type==expected else{throw HostError.invalid("模块值类型："+kind.label)}
        try SchemaValidator.value(v)
        switch kind{
        case .title,.text:
            guard let text=v.text,SchemaValidator.cleanText(text,max:kind == .title ? 80:120) else{throw HostError.invalid("模块文本长度")}
        case .symbol:
            guard let symbol=v.text,ModuleSpec.allowedSymbols.contains(symbol) else{throw HostError.invalid("系统图标不在白名单")}
        case .linearProgress,.ringProgress:
            guard let n=v.number,n.isFinite,(0...1).contains(n) else{throw HostError.invalid("进度值必须在0到1之间")}
        case .countdown:
            guard let t=v.text,CompositionClock.target(t) != nil else{throw HostError.invalid("倒计时目标必须为有效UTC YYYY-MM-DDTHH:mm:ssZ")}
        default:throw HostError.invalid("模块不接受值")
        }
    }
    private static func samples(_ items:[Double]?,kind:ModuleKind)throws{
        if kind.isChart{
            guard let items,ChartSeries.valid(items) else{throw HostError.invalid("图表需要1–31个有限数值，每个绝对值最多1万亿")}
        }else if items != nil{throw HostError.invalid("非图表模块不可含数列")}
    }
    private static func caption(_ s:String)throws{
        guard SchemaValidator.cleanText(s,max:48,bytes:256) else{throw HostError.invalid("模块说明超限")}
    }
    private static func tint(_ s:String)throws{
        guard SchemaValidator.hex(s) else{throw HostError.invalid("模块颜色")}
    }
    private static func binding(_ b:BindingSpec,definitions:[String:ParameterDefinition],type:ParameterType,
                                title:Bool=false,check:(ParameterValue)throws->Void)throws{
        guard b.fallback.type==type else{throw HostError.invalid("模块绑定类型")}
        try SchemaValidator.value(b.fallback);try check(b.fallback)
        if let id=b.parameterID{
            guard SchemaValidator.key(id) else{throw HostError.invalid("模块绑定ID")}
            if let d=definitions[id]{
                guard d.type==type,!title || !d.allowsGlobal else{throw HostError.invalid("模块绑定类型或标题作用域")}
                try check(d.defaultValue)
            }else if !id.hasPrefix("instance.custom.") {throw HostError.invalid("未声明模块绑定："+id)}
        }
    }
    private static func layout(_ spacing:Double,_ radius:Double,_ count:Int,_ ids:[UUID])throws{
        guard spacing.isFinite,(2...16).contains(spacing),radius.isFinite,(0...32).contains(radius),
              (1...12).contains(count),Set(ids).count==count else{throw HostError.invalid("组合模块数量、重复ID、间距或圆角")}
    }
    private static func checkPair(_ layout:CompositionLayout,_ kinds:[ModuleKind])throws{
        if layout == .aiScene {
            guard kinds.count==1,kinds[0].isWork else{throw HostError.invalid("AI角色场景仅包含一个真实班表数据模块")}
        }else if layout == .petScene{
            guard kinds.count==2,kinds[0].isWork,kinds[1] == .image else{throw HostError.invalid("旧伙伴场景需要一个班表模块和一个本地图像")}
        }
    }
    static func spec(_ c:CompositionSpec,definitions:[String:ParameterDefinition])throws{
        try layout(c.spacing,c.appearance?.cornerRadius ?? 20,c.modules.count,c.modules.map(\.id))
        try checkPair(c.layout,c.modules.map(\.kind))
        if let colors=c.appearance?.gradient{
            guard (2...3).contains(colors.count) else{throw HostError.invalid("渐变只接受2–3个颜色")}
            for b in colors{try binding(b,definitions:definitions,type:.color){try tint($0.text ?? "")}}
        }
        var pixelBudget=0
        for m in c.modules{
            guard m.alignment == nil || m.kind.defaultCellAlignment != nil else{throw HostError.invalid("此模块不支持单元格对齐："+m.kind.label)}
            try samples(m.samples,kind:m.kind)
            if let type=m.kind.valueType{
                guard let b=m.value else{throw HostError.invalid("模块缺少值："+m.kind.label)}
                try binding(b,definitions:definitions,type:type,title:m.kind == .title){try value($0,for:m.kind)}
            }else if m.value != nil{throw HostError.invalid("模块不接受值："+m.kind.label)}
            if let b=m.caption{
                guard m.kind.supportsCaption else{throw HostError.invalid("模块不接受说明")}
                try binding(b,definitions:definitions,type:.text){try caption($0.text ?? "")}
            }
            if let b=m.tint{
                guard m.kind.supportsTint else{throw HostError.invalid("模块不接受色值")}
                try binding(b,definitions:definitions,type:.color){try tint($0.text ?? "")}
            }
            if m.kind == .image{
                guard let image=m.image else{throw HostError.invalid("图像模块缺少本地图像")}
                pixelBudget += try SchemaValidator.image(image)
                guard pixelBudget<=HostLimits.maxDecodedCompositionPixels else{throw HostError.invalid("组合图片解码像素预算超限")}
            }else if m.image != nil{throw HostError.invalid("非图像模块不可含图像")}
        }
    }
    static func resolved(_ c:ResolvedComposition)throws{
        if let w=c.workReadout{
            guard c.modules.contains(where:{$0.kind.isWork}) else{throw HostError.invalid("无班次模块的快照不可含班表")}
            try w.validate(needsPay:c.modules.contains(where:{$0.kind == .earnedToday}))
        }
        try layout(c.spacing,c.cornerRadius,c.modules.count,c.modules.map(\.id))
        try checkPair(c.layout,c.modules.map(\.kind))
        if let colors=c.gradient{
            guard (2...3).contains(colors.count) else{throw HostError.invalid("渐变数量")}
            for color in colors{try tint(color)}
        }
        var pixelBudget=0
        for m in c.modules{
            guard m.alignment == nil || m.kind.defaultCellAlignment != nil else{throw HostError.invalid("此模块不支持单元格对齐："+m.kind.label)}
            try samples(m.samples,kind:m.kind)
            if m.kind.valueType != nil{
                guard let v=m.value else{throw HostError.invalid("模块缺少已解析值")}
                try value(v,for:m.kind)
            }else if m.value != nil{throw HostError.invalid("模块不接受已解析值")}
            if let v=m.caption{
                guard m.kind.supportsCaption else{throw HostError.invalid("模块不接受说明")}
                try caption(v)
            }
            if let v=m.tint{
                guard m.kind.supportsTint else{throw HostError.invalid("模块不接受色值")}
                try tint(v)
            }
            if m.kind == .image{
                guard let image=m.image else{throw HostError.invalid("图像模块缺少已解析图像")}
                pixelBudget += try SchemaValidator.image(image)
                guard pixelBudget<=HostLimits.maxDecodedCompositionPixels else{throw HostError.invalid("组合图片解码像素预算超限")}
            }else if m.image != nil{throw HostError.invalid("非图像模块不可含图像")}
        }
    }
    static func compile(_ c:CompositionSpec,values:[String:ParameterValue])throws->ResolvedComposition{
        func resolve(_ b:BindingSpec)throws->ParameterValue{
            guard let id=b.parameterID,let actual=values[id] else{return b.fallback}
            guard actual.type==b.fallback.type else{throw HostError.invalid("实例的模块绑定类型不匹配："+id)}
            return actual
        }
        let modules=try c.modules.map{m in
            ResolvedModule(id:m.id,kind:m.kind,value:try m.value.map(resolve),
                           caption:try m.caption.map{try resolve($0).display},
                           tint:try m.tint.map{try resolve($0).display},
                           image:m.image,scale:m.scale,samples:m.samples,alignment:m.alignment)
        }
        let colors:[String]?
        if let bindings=c.appearance?.gradient {colors=try bindings.map{try resolve($0).display}}
        else{colors=nil}
        let out=ResolvedComposition(layout:c.layout,spacing:c.spacing,gradient:colors,cornerRadius:c.appearance?.cornerRadius ?? 20,modules:modules)
        try resolved(out);return out
    }
}
// Coordinates are in the same local card space in app previews and on the Home Screen.
struct PetSceneGeometry:Equatable {
    struct Slot:Equatable{let x:Double,y:Double,width:Double,height:Double}
    let wide:Bool,data:Slot,illustration:Slot
    static func fit(width w:Double,height h:Double,nativeMotion:Bool=false,compactCompanionHeader:Bool=false)->Self?{
        guard w.isFinite,h.isFinite,(82...10_000).contains(w),(75...10_000).contains(h) else{return nil}
        let wide=w>=h*1.38
        let inset=min(21,max(6,min(w,h)*0.077))
        if wide {
            let split=min(w*0.57,max(w*0.50,w-h*1.02))
            return .init(wide:true,data:.init(x:inset,y:inset,width:split-1.35*inset,height:h-2*inset),
                         illustration:.init(x:split,y:0,width:w-split,height:h))
        }
        let originalSplit=nativeMotion ? min(h*0.40,max(44,min(h*0.30,76))):min(h*0.47,max(47,min(h*0.40,106)))
        // Only the small role-independent salary card uses the compact two-line
        // header. Recover its wasted vertical whitespace for complete scenes;
        // never apply this to countdowns, legacy animals or wide layouts.
        let compact=compactCompanionHeader && w<=230 && h>=125
        let split=compact ? min(originalSplit,max(40,h*0.238)):originalSplit
        let dataY=compact ? 4:inset*0.76
        return .init(wide:false,data:.init(x:inset,y:dataY,width:w-2*inset,height:split-dataY),
                     illustration:.init(x:0,y:split,width:w,height:h-split))
    }
}
// Size-specific layout with explicit overflow rather than hiding modules.
struct CompositionGeometry:Equatable {
    let rows:[[Int]]
    let cellWidth:Double
    let rowHeights:[Double]
    /// Native widget canvas uses exactly 4 points on all four sides;
    /// the special pet scene receives the full canvas, not a double inset.
    static let desktopInset:Double=4
    static func fitsDesktop(_ c:ResolvedComposition,width:Double,height:Double)->Bool{
        guard width.isFinite,height.isFinite,width>0,height>0 else{return false}
        if c.layout == .petScene{
            return c.modules.count==2 && c.modules[0].kind.isWork && c.modules[1].kind == .image
                && PetSceneGeometry.fit(width:width,height:height,nativeMotion:true) != nil
        }
        if c.layout == .aiScene{
            return c.modules.count==1 && c.modules[0].kind.isWork
                && PetSceneGeometry.fit(width:width,height:height,nativeMotion:true) != nil
        }
        return fit(c,width:max(1,width-2*desktopInset),height:max(1,height-2*desktopInset)) != nil
    }
    static func fit(_ c:ResolvedComposition,width:Double,height:Double)->CompositionGeometry?{
        guard width.isFinite,height.isFinite,(1...10_000).contains(width),(1...10_000).contains(height),
              c.spacing.isFinite,(2...16).contains(c.spacing),(1...12).contains(c.modules.count) else{return nil}
        let spacing=c.spacing
        let columns:Int
        switch c.layout{
        case .aiScene:
            guard c.modules.count==1,c.modules[0].kind.isWork,
                  let scene=PetSceneGeometry.fit(width:width,height:height) else{return nil}
            return .init(rows:[[0]],cellWidth:scene.data.width,rowHeights:[scene.data.height])
        case .petScene:
            // Geometry here conveys fit to workbench callers; the renderer uses the
            // same data/art slots directly (they need not be the same width).
            guard c.modules.count==2,c.modules[0].kind.isWork,c.modules[1].kind == .image,
                  let scene=PetSceneGeometry.fit(width:width,height:height) else{return nil}
            return .init(rows:scene.wide ? [[0,1]]:[[0],[1]],cellWidth:scene.wide ? width/2:width,
                         rowHeights:scene.wide ? [height]:[scene.data.height,scene.illustration.height])
        case .vertical:columns=1
        case .grid:columns=2
        case .horizontal:columns=max(1,min(c.modules.count,Int((width+spacing)/(68+spacing))))
        }
        let availableWidth=(width-spacing*Double(columns-1))/Double(columns)
        guard availableWidth>=42 else{return nil}
        let rows=stride(from:0,to:c.modules.count,by:columns).map{Array($0..<min($0+columns,c.modules.count))}
        func minimum(_ m:ResolvedModule)->Double{
            let base:Double
            switch m.kind{
            case .monthGrid:base=availableWidth<112 ? 31:106
            case .weekStrip:base=availableWidth<90 ? 28:41
            case .monthDots:base=34
            case .sparkline,.barChart:base=m.caption == nil ? 36:51
            case .space:base=5
            case .divider:base=4
            case .image:base=36
            case .ringProgress:base=m.caption == nil ? 44:60
            case .linearProgress:base=m.caption == nil ? 20:34
            case .offDutyCountdown,.earnedToday:base=44
            case .clock:base=30
            case .countdown:base=m.caption == nil ? 24:36
            case .title:base=22
            case .symbol:base=20
            default:base=18
            }
            return base*(m.scale == .small ? 0.85:m.scale == .large ? 1.13:1)
        }
        let minimums=rows.map{r in r.map{minimum(c.modules[$0])}.max() ?? 0}
        let availableHeight=height-spacing*Double(max(0,rows.count-1))
        let total=minimums.reduce(0,+)
        guard availableHeight>=total else{return nil}
        let expands=rows.map{row in
            row.contains{c.modules[$0].kind == .image || c.modules[$0].kind == .ringProgress} ? 2.0:1.0
        }
        let sum=expands.reduce(0,+)
        let heights=minimums.enumerated().map{$0.element+(availableHeight-total)*expands[$0.offset]/sum}
        return .init(rows:rows,cellWidth:availableWidth,rowHeights:heights)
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
    @discardableResult static func image(_ bytes:Data?)throws -> Int {
        guard let bytes else{return 0}
        guard !bytes.isEmpty,bytes.count<=HostLimits.imageBytes else{throw HostError.invalid("图片超过 1 MiB")}
        guard let source=CGImageSourceCreateWithData(bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source)==1,
              let t=CGImageSourceGetType(source) as String?,
              [UTType.png.identifier,UTType.jpeg.identifier].contains(t),
              let p=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(p[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h=(p[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...HostLimits.maxImageDimension).contains(w),(1...HostLimits.maxImageDimension).contains(h),
              w*h<=HostLimits.maxImagePixels else{throw HostError.invalid("图片须为受限单帧PNG/JPEG")}
        return w*h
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
        if t.kind == .composition{
            guard let c=t.composition,p.poster==nil else{throw HostError.invalid("组合须有模块且不能使用场景海报")}
            try CompositionValidator.spec(c,definitions:map)
        }else if t.composition != nil {throw HostError.invalid("仅组合场景接受模块")}
        if let bytes=try? WidgetCodec.encoder().encode(p),bytes.count<=HostLimits.packageBytes {return}
        throw HostError.invalid("声明式包超过4MiB")
    }
    static func plan(_ p:RenderPlan)throws {
        guard p.schemaVersion==1,(1...999_999).contains(p.revision),(1...999_999).contains(p.packageVersion),
              cleanName(p.instanceName,max:48),cleanName(p.packageName,max:48),
              cleanText(p.title,max:80),cleanText(p.metric,max:36),cleanText(p.subtitle,max:100),cleanText(p.footer,max:100),
              p.createdAt.timeIntervalSince1970.isFinite,
              hex(p.accent),hex(p.background),["light","medium","heavy"].contains(p.intensity)
        else{throw HostError.invalid("渲染计划字段或版本")}
        try image(p.poster)
        try p.appearance?.validate()
        if let station=p.weatherStation {guard station.isValid else{throw HostError.invalid("天气站")}}
        if p.kind == .composition{
            guard let c=p.composition,p.poster==nil,p.frames.isEmpty,!p.animationRequested else{
                throw HostError.invalid("组合RenderPlan禁止海报、雨帧或循环动画")
            }
            try CompositionValidator.resolved(c)
        }else if p.kind == .metric || p.kind == .aiWeather {
            guard p.frames.isEmpty,p.composition==nil else{throw HostError.invalid("图文卡不接受雨帧或组合")}
        } else {
            guard p.composition==nil else{throw HostError.invalid("雨窗不接受组合")}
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
    @discardableResult static func inspectJSON(_ data:Data,maxNodes:Int=20_000)throws->Int{
        var gate=SharedJSONGate(bytes:Array(data),maxNodes:maxNodes)
        try gate.inspect()
        return gate.nodes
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
    private static func bindingShape(_ object:Any?)throws{
        let b=try keys(object,["parameterID","fallback"]);try valueShape(b["fallback"])
    }
    private static func nonNull(_ object:Any?)->Any?{
        guard let object,!(object is NSNull) else{return nil};return object
    }
    private static func compositionShape(_ object:Any?,resolved:Bool)throws {
        guard let object=nonNull(object) else{return}
        let c=try keys(object,resolved ? ["layout","spacing","gradient","cornerRadius","modules","workReadout"]:["layout","spacing","appearance","modules"])
        guard let ms=c["modules"] as? [Any],(1...12).contains(ms.count) else{throw HostError.invalid("组合模块数组或数量")}
        if resolved,let incoming=nonNull(c["workReadout"]){
            let w=try keys(incoming,["start","days","salaryEnabled"])
            guard let days=w["days"] as? [Any], days.count<=WorkReadout.limit else{throw HostError.invalid("班次缓存超过14日")}
            for anyDay in days{
                let day=try keys(anyDay,["date","shifts","dailyEstimate","monthBefore","paySegments","estimateUnavailable"])
                guard let shifts=day["shifts"] as? [Any],shifts.count<=8 else{throw HostError.invalid("班次片段上限")}
                for shift in shifts{_=try keys(shift,["start","end"])}
                if let incoming=nonNull(day["paySegments"]){guard let pay=incoming as? [Any],pay.count<=8 else{throw HostError.invalid("工资时段数量")}
                    for item in pay{_=try keys(item,["start","end","amount","isOvertime"])}
                }
            }
        }
        if !resolved,let appearance=nonNull(c["appearance"]){
            let a=try keys(appearance,["gradient","cornerRadius"])
            if let g=nonNull(a["gradient"]){
                guard let colors=g as? [Any],(2...3).contains(colors.count) else{throw HostError.invalid("组合渐变数组")}
                for b in colors{try bindingShape(b)}
            }
        }
        for item in ms{
            let m=try keys(item,["id","kind","value","caption","tint","image","scale","samples","alignment"])
            if m.keys.contains("samples"){
                guard let name=m["kind"] as? String,ModuleKind(rawValue:name)?.isChart==true,
                      let list=m["samples"] as? [Any],(1...ChartSeries.countLimit).contains(list.count)
                else{throw HostError.invalid("非法图表数列")}
            }
            if resolved{
                if let v=nonNull(m["value"]){try valueShape(v)}
            }else{
                for field in ["value","caption","tint"]{
                    if let b=nonNull(m[field]){try bindingShape(b)}
                }
            }
        }
    }
    static func decodePackage(_ data:Data)throws->ComponentPackage {
        guard !data.isEmpty,data.count<=HostLimits.packageBytes else{throw HostError.invalid("声明式包4MiB上限")}
        try inspectJSON(data)
        let p=try keys(JSONSerialization.jsonObject(with:data),["schemaVersion","id","version","name","summary","parameters","template","poster"])
        guard let defs=p["parameters"] as? [Any] else{throw HostError.invalid("参数数组")}
        for item in defs{
            let d=try keys(item,["id","key","label","type","defaultValue","allowsGlobal","constraint"])
            try valueShape(d["defaultValue"])
            _=try keys(d["constraint"],["required","maxLength","minimum","maximum","step","options"])
        }
        let t=try keys(p["template"],["kind","title","metric","subtitle","footer","accent","background","intensity","animated","composition"])
        for name in ["title","metric","subtitle","footer","accent","background","intensity","animated"] {
            try bindingShape(t[name])
        }
        try compositionShape(t["composition"],resolved:false)
        let result=try decoder().decode(ComponentPackage.self,from:data);try SchemaValidator.package(result)
        return result
    }
    static func encodePackage(_ p:ComponentPackage)throws->Data {
        try SchemaValidator.package(p);return try encoder().encode(p)
    }
    static func encodePlan(_ plan:RenderPlan)throws->Data {
        try SchemaValidator.plan(plan)
        let data=try encoder().encode(plan)
        guard data.count<=HostLimits.publicationBytes else{throw HostError.invalid("发布计划超过4MiB")}
        return data
    }
    static func decodePlan(_ data:Data)throws->RenderPlan {
        guard !data.isEmpty,data.count<=HostLimits.publicationBytes else{throw HostError.invalid("RenderPlan传输范围")}
        try inspectJSON(data)
        let p=try keys(JSONSerialization.jsonObject(with:data),["schemaVersion","instanceID","packageID","packageVersion","publicationID","revision","createdAt","instanceName","packageName","title","metric","subtitle","footer","accent","background","kind","intensity","animationRequested","frames","poster","composition","appearance","legacyPackageID","weatherStation"])
        if let appearance=nonNull(p["appearance"]){_=try keys(appearance,["background","material","animal","motion","character"])}
        if let station=nonNull(p["weatherStation"]){_=try keys(station,["code","province","city"])}
        guard let frames=p["frames"] as? [Any] else{throw HostError.invalid("帧数组")}
        for f in frames{
            let d=try keys(f,["index","drops"])
            guard let s=d["drops"] as? [Any] else{throw HostError.invalid("雨滴列表")}
            for item in s { _=try keys(item,["x","y","length","opacity"]) }
        }
        try compositionShape(p["composition"],resolved:true)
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
                        component:[String:ParameterValue],revision:Int,publicationID:UUID,createdAt:Date,
                        workProfile:LocalWorkProfile?=nil,monthlyPay:String?=nil,workDate:Date?=nil)throws->RenderPlan {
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
        let animation=t.kind != .composition && t.kind != .aiWeather && binding(t.animated).bool==true
        let count=t.kind == .rainWindow ? ((animation && p.poster==nil) ? 16:1):0
        let plan=RenderPlan(schemaVersion:1,instanceID:i.id,packageID:p.id,packageVersion:p.version,publicationID:publicationID,
                            revision:revision,createdAt:createdAt,instanceName:i.name,packageName:p.name,
                            title:binding(t.title).display,metric:binding(t.metric).display,
                            subtitle:binding(t.subtitle).display,footer:binding(t.footer).display,
                            accent:binding(t.accent).text ?? "#84D3E4",background:binding(t.background).text ?? "#182C37",
                            kind:t.kind,intensity:mode,animationRequested:animation,
                            frames:(0..<count).map{frame(index:$0,intensity:mode)},poster:p.poster,
                            composition:try t.composition.map{definition in
                                let displayed=PracticalTheme.match(p)?.composition(name:p.name,values:resolved,at:workDate ?? createdAt) ?? definition
                                var out=try CompositionValidator.compile(displayed,values:resolved)
                                if out.modules.contains(where:{$0.kind.isWork}){
                                    out.workReadout=try WorkReadout.make(profile:workProfile,monthlyPay:monthlyPay,
                                        needsPay:out.modules.contains(where:{$0.kind == .earnedToday}),at:workDate ?? createdAt)
                                }
                                return out
                            })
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
struct CatalogRecord:Codable,Equatable,Sendable {
    let packageID:UUID
    let packageName:String
    let instanceID:UUID
    let instanceName:String
}
struct BuiltinExample:Sendable {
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
enum FeaturedComponent:String,CaseIterable,Identifiable{
    case pig,penguin,otter
    var id:Self{self}
    var title:String{switch self{
        case .pig:return "上班的一天"
        case .penguin:return "GPT 龙娘 · 下班倒计时"
        case .otter:return "GPT 龙娘 · 天气"
    }}
    var description:String{switch self{case .pig:return "真实工资累计";case .penguin:return "真实下班倒计时";case .otter:return "自选城市天气"}}
    // Only a compatibility lookup name, never used as new AI-role artwork.
    var thumbnail:String{""}
    var color:String{switch self{case .pig:return "#F5E4EA";case .penguin:return "#E1EBF5";case .otter:return "#294054"}}
}
enum BuiltinCatalog {
    // Fixed explicit UUIDs, not encoding data, hashes or secrets.
    private static let identities:[(String,UUID,UUID)] = [
        ("Rain",UUID(uuidString:"B7200000-0000-4000-8000-000000000001")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000101")!),
        ("Piggy",UUID(uuidString:"B7200000-0000-4000-8000-000000000002")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000102")!),
        ("Penguin",UUID(uuidString:"B7200000-0000-4000-8000-000000000003")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000103")!),
        ("Otter",UUID(uuidString:"B7200000-0000-4000-8000-000000000004")!,UUID(uuidString:"B7200000-0000-4000-8000-000000000104")!)
    ]
    static func foregroundAsset(_ id:UUID)->String?{
        switch identities.first(where:{$0.1==id})?.0 {
        case "Piggy":return "Pig";case "Penguin":return "Penguin";case "Otter":return "Otter";default:return nil
        }
    }
    static func isReservedPackage(_ id:UUID)->Bool {identities.contains{$0.1==id}}
    static func isReservedInstance(_ id:UUID)->Bool {identities.contains{$0.2==id}}
    private static func identity(_ item:FeaturedComponent)->(String,UUID,UUID){
        identities[item == .pig ? 1 : item == .penguin ? 2 : 3]
    }
    static func featuredPackageID(_ item:FeaturedComponent)->UUID {identity(item).1}
    static func featuredInstanceID(_ item:FeaturedComponent)->UUID {identity(item).2}
    static func isFeaturedPackage(_ id:UUID)->Bool {FeaturedComponent.allCases.contains{featuredPackageID($0)==id}}
    static func isFeaturedInstance(_ id:UUID)->Bool {FeaturedComponent.allCases.contains{featuredInstanceID($0)==id}}
    static func isEditablePair(packageID:UUID,instanceID:UUID)->Bool {
        if !isReservedPackage(packageID) && !isReservedInstance(instanceID){return true}
        // Never allow a foreign/user ID to impersonate one of the three.
        return FeaturedComponent.allCases.contains{featuredPackageID($0)==packageID && featuredInstanceID($0)==instanceID}
    }
    static func canPublish(_ id:UUID)->Bool {!isReservedInstance(id) || isFeaturedInstance(id)}
    static var featuredRecords:[CatalogRecord] {
        FeaturedComponent.allCases.map{item in
            .init(packageID:featuredPackageID(item),packageName:item.title,instanceID:featuredInstanceID(item),instanceName:item.title)
        }
    }
    // Shared directory rows contain names/UUIDs only. Before host migration
    // completes the extension may still show the fixed choices; no fake
    // salary or weather snapshot is rendered. Never list obsolete read-only
    // examples in a new desktop chooser.
    static func selectableRecords(_ actual:[CatalogRecord])->[CatalogRecord]{
        var used=Set<UUID>()
        return (actual+featuredRecords).filter{
            isEditablePair(packageID:$0.packageID,instanceID:$0.instanceID) && used.insert($0.instanceID).inserted
        }
    }
    static func editableDefaults(resourceDirectory:URL?=nil,bundle:Bundle = .main)throws->[BuiltinExample]{
        try FeaturedComponent.allCases.map{try editableDefault($0,resourceDirectory:resourceDirectory,bundle:bundle)}
    }
    static func editableDefault(_ item:FeaturedComponent,resourceDirectory:URL?=nil,bundle:Bundle = .main)throws->BuiltinExample{
        let (_,pid,iid)=identity(item)
        var p:ComponentPackage
        switch item{
        case .pig,.penguin:
            let kind:ModuleKind=item == .pig ? .earnedToday:.offDutyCountdown
            let accent=item == .pig ? "#753F51":"#344A76"
            let paper=ParameterDefinition(id:"pet.paper",key:"paper",label:"场景底色",type:.color,defaultValue:.hexColor(item.color),allowsGlobal:false,constraint:.init())
            let ink=ParameterDefinition(id:"pet.ink",key:"ink",label:"场景强调色",type:.color,defaultValue:.hexColor(accent),allowsGlobal:false,constraint:.init())
            let empty=BindingSpec(parameterID:nil,fallback:.string(""))
            // Stable module IDs make a reset deterministic; they are local to
            // a declaration, and independent copies still have fresh package IDs.
            let prefix=item == .pig ? "B7200000-0000-4000-8000-0000000002":"B7200000-0000-4000-8000-0000000003"
            let work=ModuleSpec(id:UUID(uuidString:prefix+"01")!,kind:kind,scale:.large)
            let template=RenderTemplate(kind:.composition,title:.init(parameterID:nil,fallback:.string(item == .pig ? item.title:"GPT 龙娘")),
                metric:empty,subtitle:empty,footer:empty,accent:.init(parameterID:ink.id,fallback:ink.defaultValue),
                background:.init(parameterID:paper.id,fallback:paper.defaultValue),intensity:.init(parameterID:nil,fallback:.choice("medium")),
                animated:.init(parameterID:nil,fallback:.flag(false)),
                composition:.init(layout:.aiScene,spacing:6,appearance:.init(cornerRadius:20),modules:[work]))
            p = .init(schemaVersion:1,id:pid,version:1,name:item.title,summary:"真实"+kind.label+" · AI角色素材仅从本机批准的2D资源加载。",parameters:[paper,ink],template:template)
        case .otter:
            guard let source=try examples(resourceDirectory:resourceDirectory,bundle:bundle).first(where:{$0.package.id==pid})
            else{throw HostError.unavailable("本机水獭素材暂不可用")}
            p=source.package;p.id=pid;p.version=1;p.name=item.title;p.poster=nil;p.template.kind = .aiWeather
            p.summary="自选城市天气；AI角色素材仅从本机批准的2D资源加载。"
            let values:[String:ParameterValue]=[
                "scene.title":.string("GPT 龙娘 · 天气"),"scene.metric":.string("未选择城市"),
                "scene.subtitle":.string("请先设置天气"),"scene.footer":.string("天气未配置 · 不联网")
            ]
            for j in p.parameters.indices{
                p.parameters[j].allowsGlobal=false
                if let value=values[p.parameters[j].id]{p.parameters[j].defaultValue=value}
            }
            p.template.title.fallback=values["scene.title"]!
            p.template.metric.fallback=values["scene.metric"]!
            p.template.subtitle.fallback=values["scene.subtitle"]!
            p.template.footer.fallback=values["scene.footer"]!
        }
        try SchemaValidator.package(p)
        let row=InstanceRecord(id:iid,packageID:pid,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        return .init(package:p,instance:row)
    }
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

// Practical themes are opt-in declarations. User activity is stored in the
// existing per-component backing record, never in the exported definition.
enum PracticalTheme:String,CaseIterable,Identifiable {
    case counter, checklist, habit
    var id:String{rawValue}
    var label:String { switch self {case .counter:return "随手计数";case .checklist:return "口袋清单";case .habit:return "每日打卡"} }
    var hint:String { switch self {case .counter:return "为一件事累计次数，可随时减回。";case .checklist:return "记下五件以内的小事，逐项勾选。";case .habit:return "每天留一个印记，回看近一周。"} }
    var icon:String { switch self {case .counter:return "plus.forwardslash.minus";case .checklist:return "checklist";case .habit:return "calendar.badge.checkmark"} }
    var palette:(String,String) { switch self {case .counter:return ("#D8EBED","#163E49");case .checklist:return ("#F5EADA","#64452C");case .habit:return ("#E6ECD9","#354C31")} }
    var prefix:String{"practical.v1."+rawValue+"."}
    func key(_ suffix:String)->String{prefix+suffix}
    var defs:[ParameterDefinition] {
        func field(_ s:String,_ label:String,_ value:ParameterValue,_ constraint:ParameterConstraint)->ParameterDefinition {
            .init(id:key(s),key:key(s),label:label,type:value.type,defaultValue:value,allowsGlobal:false,constraint:constraint)
        }
        switch self {
        case .counter:return [field("count","计数",.numeric(0),.init(minimum:0,maximum:999_999,step:1))]
        case .habit:return [field("days","最近打卡日",.string(""),.init(maxLength:153))]
        case .checklist:return (0..<5).flatMap{n in [field("item\(n)","事项 \(n+1)",.string(""),.init(maxLength:32)),field("done\(n)","完成 \(n+1)",.flag(false),.init())]}
        }
    }
    static func match(_ p:ComponentPackage)->Self? {
        guard p.template.kind == .composition, p.template.composition?.modules.first?.id == marker else{return nil}
        return allCases.first{theme in theme.defs.allSatisfy{d in p.parameters.contains(d)}}
    }
    private static let marker=UUID(uuidString:"502321F0-AD2A-4F19-ABCE-000000000001")!
    static func headerID(_ n:Int)->UUID{UUID(uuidString:String(format:"502321F0-AD2A-4F19-ABCE-%012d",n+1))!}
    func names(_ values:[String:ParameterValue])->[(Int,String,Bool)] {
        (0..<5).compactMap{i in guard let s=values[key("item\(i)")]?.text,!s.isEmpty else{return nil};return (i,s,values[key("done\(i)")]?.bool==true)}
    }
    static func dateKey(_ at:Date,zone:TimeZone = .current)->String {
        var cal=Calendar(identifier:.gregorian);cal.timeZone=zone
        let c=cal.dateComponents([.year,.month,.day],from:at)
        return String(format:"%04d-%02d-%02d",c.year ?? 0,c.month ?? 0,c.day ?? 0)
    }
    func days(_ values:[String:ParameterValue])->[String] {
        Array(Set((values[key("days")]?.text ?? "").split(separator:",").map(String.init).filter(SchemaValidator.date))).sorted()
    }
    func lastWeek(_ values:[String:ParameterValue],at:Date,zone:TimeZone = .current)->[Bool] {
        var c=Calendar(identifier:.gregorian);c.timeZone=zone
        let saved=Set(days(values))
        return (-6...0).map{d in c.date(byAdding:.day,value:d,to:at).map{saved.contains(Self.dateKey($0,zone:zone))} ?? false}
    }
    enum Action:Sendable {case step(Int), add(String), toggle(Int), remove(Int), markToday}
    func delta(_ action:Action,values:[String:ParameterValue],at:Date,zone:TimeZone = .current)throws->[String:ParameterValue] {
        switch (self,action){
        case (.counter,.step(let s)):
            let n=Int(values[key("count")]?.number ?? 0)
            guard [-1,1].contains(s),(0...999_999).contains(n+s) else{throw HostError.invalid("已到计数边界")}
            return [key("count"):.numeric(Double(n+s))]
        case (.checklist,.add(let raw)):
            let name=raw.trimmingCharacters(in:.whitespacesAndNewlines)
            guard SchemaValidator.cleanName(name,max:32) else{throw HostError.invalid("请输入 1 至 32 个字")}
            let occupied=Set(names(values).map{$0.0})
            guard let i=(0..<5).first(where:{!occupied.contains($0)}) else{throw HostError.invalid("清单最多五项")}
            return [key("item\(i)"):.string(name),key("done\(i)"):.flag(false)]
        case (.checklist,.toggle(let i)),(.checklist,.remove(let i)):
            guard let row=names(values).first(where:{$0.0==i}) else{throw HostError.invalid("事项已移除")}
            if case .remove=action{return [key("item\(i)"):.string(""),key("done\(i)"):.flag(false)]}
            return [key("done\(i)"):.flag(!row.2)]
        case (.habit,.markToday):
            let today=Self.dateKey(at,zone:zone),previous=days(values)
            guard SchemaValidator.date(today) else{throw HostError.invalid("日期无效")}
            if previous.contains(today){return [:]}
            return [key("days"):.string((previous+[today]).sorted().suffix(14).joined(separator:","))]
        default:throw HostError.invalid("操作不属于这个模板")
        }
    }
    func composition(name:String,values:[String:ParameterValue],at:Date)->CompositionSpec {
        func txt(_ k:ModuleKind,_ text:String,_ size:ModuleScale,_ pos:Int)->ModuleSpec {
            .init(id:Self.headerID(pos),kind:k,value:.init(parameterID:nil,fallback:.string(text)),scale:size)
        }
        var m=[txt(.title,name,.medium,0)]
        switch self {
        case .counter:
            m += [txt(.text,String(Int(values[key("count")]?.number ?? 0)),.large,1),txt(.text,"累计次数",.small,2)]
        case .checklist:
            let items=names(values),open=items.filter{!$0.2}
            if items.isEmpty{m.append(txt(.text,"还没有事项",.medium,1))}
            else {
                m.append(.init(id:Self.headerID(1),kind:.linearProgress,value:.init(parameterID:nil,fallback:.numeric(Double(items.count-open.count)/Double(items.count))),caption:.init(parameterID:nil,fallback:.string("已完成 \(items.count-open.count)/\(items.count)"))))
                if let next=open.first{m.append(txt(.text,"下一项 · "+next.1,.small,2))}else{m.append(txt(.text,"清单已完成",.small,2))}
            }
        case .habit:
            let saved=days(values)
            if let last=saved.last {
                let week=lastWeek(values,at:at)
                m.append(txt(.text,"近七日 \(week.filter{$0}.count)/7",.large,1))
                m.append(txt(.text,"截至 \(Self.dateKey(at).suffix(5)) · 上次 \(last.suffix(5))",.small,2))
            }else{m += [txt(.text,"尚未打卡",.medium,1),txt(.text,"每天一个印记",.small,2)]}
        }
        return .init(layout:.vertical,spacing:5,modules:m)
    }
    func make(name:String)->ComponentPackage {
        func b(_ v:ParameterValue)->BindingSpec{.init(parameterID:nil,fallback:v)}
        let e=b(.string("")),p=palette
        return .init(schemaVersion:1,id:UUID(),version:1,name:name,summary:hint,parameters:defs,template:.init(kind:.composition,title:b(.string(name)),metric:e,subtitle:e,footer:e,accent:b(.hexColor(p.1)),background:b(.hexColor(p.0)),intensity:b(.choice("medium")),animated:b(.flag(false)),composition:composition(name:name,values:[:],at:Date())))
    }
}

/// The owner and base revision are captured from the component that opened
/// the editor; JSON can never grant authority to write another component.
struct WorkshopSaveAuthority: Equatable,Sendable {
    let componentID: UUID
    let instanceID: UUID
    let baseVersion: Int
    let baseDeclarationSHA:String

    init(package:ComponentPackage,instanceID:UUID)throws{
        self.init(componentID:package.id,instanceID:instanceID,baseVersion:package.version,
            baseDeclarationSHA:WidgetCodec.sha256(try WidgetCodec.encodePackage(package)))
    }
    init(componentID:UUID,instanceID:UUID,baseVersion:Int,baseDeclarationSHA:String){
        self.componentID=componentID;self.instanceID=instanceID;self.baseVersion=baseVersion
        self.baseDeclarationSHA=baseDeclarationSHA
    }
    func checkDeclaration(_ proposed: ComponentPackage) throws {
        guard proposed.id == componentID, proposed.version == baseVersion else {
            throw HostError.conflict("编辑时不能更改组件 ID 或版本；草稿仍保留。")
        }
    }

    // A draft can contain an invalid proposed edit, so validate only the
    // editor's captured base against real durable state, never the draft JSON.
    func validateDraftBase(in current:HostState)throws{
        guard let package=current.package(componentID),package.version==baseVersion,
              current.instance(instanceID)?.packageID==componentID else{
            throw HostError.conflict("组件已删除、重新导入或版本已变化；请重开工作台，草稿不会覆盖。")
        }
        guard WidgetCodec.validSHA(baseDeclarationSHA),
              WidgetCodec.sha256(try WidgetCodec.encodePackage(package))==baseDeclarationSHA else{
            throw HostError.conflict("原始声明已变化，请重新打开工作台；草稿不会覆盖。")
        }
    }

    // Pure candidate. Call inside HostRepository.update on its freshly
    // loaded state, not on the preview snapshot. The instance ID also
    // prevents a deleted package re-imported with the same UUID and V1
    // from accepting an earlier editor's draft (ABA).
    func applying(_ proposed: ComponentPackage, to current: HostState) throws -> HostState {
        try checkDeclaration(proposed)
        try SchemaValidator.package(proposed)
        guard let j = current.packages.firstIndex(where: { $0.id == componentID }),
              current.packages[j].version == baseVersion, baseVersion < 999_999,
              let i = current.instances.firstIndex(where: { $0.id == instanceID && $0.packageID == componentID })
        else { throw HostError.conflict("组件已删除、重新导入或版本已变化；请重开工作台，草稿仍保留。") }
        guard WidgetCodec.validSHA(baseDeclarationSHA),
              WidgetCodec.sha256(try WidgetCodec.encodePackage(current.packages[j])) == baseDeclarationSHA
        else{throw HostError.conflict("原始声明已变化，请重新打开工作台；草稿仍保留。")}
        if current.packages[j] == proposed { return current }
        guard current.availableName(proposed.name, except: componentID) == proposed.name else {
            throw HostError.conflict("组件名称重复")
        }
        var candidate = current
        var next = proposed
        next.version = baseVersion + 1
        candidate.packages[j] = next
        candidate.instances[i].name = next.name
        candidate.pending = nil
        // Keep existing work/privacy semantics: a declaration that would
        // orphan local settings is rejected rather than deleting data.
        try candidate.validate()
        return candidate
    }
}
