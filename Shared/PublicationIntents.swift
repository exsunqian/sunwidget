import Foundation
import AppIntents
import UniformTypeIdentifiers
import WidgetKit
import OSLog

// A public two-stage chooser, modeled after Apple's dependent BusStop/
// Route query. IDs contain only UUIDs. Host and extension use their own
// lawful catalog storage; no arbitrary data is encoded in an entity.
private enum ConfigurationCatalog {
    static let log=Logger(subsystem:ProcessIdentity.hostBundleID,category:"WidgetSelection")
    static func records()throws->[CatalogRecord] {
        if ProcessIdentity.isHost{
            do{return BuiltinCatalog.selectableRecords(try HostRepository.configurationCatalog())}
            catch{
                log.notice("query host catalog read failed")
                if let shared=try? LocalSnapshotBridge.catalog(){return BuiltinCatalog.selectableRecords(shared)}
                throw HostError.unavailable("桌面组件目录暂不可用")
            }
        }
        if ProcessIdentity.isWidget {
            return BuiltinCatalog.selectableRecords((try? LocalSnapshotBridge.catalog()) ?? (try? WidgetRepository.catalog()) ?? [])
        }
        return BuiltinCatalog.featuredRecords
    }
    // A configuration query remains immutable and independent of the
    // mutation queue; a large same-inode catalog read never blocks MainActor.
    static func recordsAsync()async throws->[CatalogRecord]{
        try await Task.detached(priority:.userInitiated){try records()}.value
    }
    static func components(_ records:[CatalogRecord])->[HostComponentEntity] {
        var seen=Set<UUID>()
        return records.filter{seen.insert($0.packageID).inserted}.map{
            .init(id:$0.packageID.uuidString,title:$0.packageName)
        }
    }
}
struct HostComponentEntity:AppEntity {
    let id:String
    let title:String
    static let typeDisplayRepresentation:TypeDisplayRepresentation="组件"
    static let defaultQuery=HostComponentQuery()
    var displayRepresentation:DisplayRepresentation{.init(title:"\(title)")}
}
struct HostComponentQuery:EntityQuery {
    static var allowedExecutionTargets:IntentExecutionTargets{.main}
    func suggestedEntities() async throws->[HostComponentEntity] {
        ConfigurationCatalog.components(try await ConfigurationCatalog.recordsAsync())
    }
    func entities(for identifiers:[String]) async throws->[HostComponentEntity] {
        let available=ConfigurationCatalog.components((try? await ConfigurationCatalog.recordsAsync()) ?? [])
        return identifiers.compactMap{s in
            guard let id=UUID(uuidString:s) else{return nil}
            return available.first{$0.id==id.uuidString} ?? .init(id:id.uuidString,title:"未同步组件")
        }
    }
    func defaultResult() async->HostComponentEntity?{nil}
}
struct HostInstanceEntity:AppEntity {
    let id:String
    let title:String
    static let typeDisplayRepresentation:TypeDisplayRepresentation="小组件实例"
    static let defaultQuery=HostInstanceQuery()
    var displayRepresentation:DisplayRepresentation{.init(title:"\(title)")}
}
struct HostInstanceQuery:EntityQuery {
    static var allowedExecutionTargets:IntentExecutionTargets{.main}
    @IntentParameterDependency<HostWidgetConfiguration>(\.$component) var configuration
    func suggestedEntities() async throws->[HostInstanceEntity] {
        // No flat list when the upstream component has not been chosen.
        guard let parent=configuration?.component.id,let packageID=UUID(uuidString:parent) else{return []}
        return try await ConfigurationCatalog.recordsAsync().filter{$0.packageID==packageID}.map{
            .init(id:$0.instanceID.uuidString,title:$0.instanceName)
        }
    }
    func entities(for identifiers:[String]) async throws->[HostInstanceEntity] {
        let available=(try? await ConfigurationCatalog.recordsAsync()) ?? []
        return identifiers.compactMap{s in
            guard let id=UUID(uuidString:s) else{return nil}
            // Keep old configured UUIDs even if their host data has not been
            // handed off. The provider independently validates group identity.
            let title=available.first{$0.instanceID==id}?.instanceName ?? "未同步实例"
            return .init(id:id.uuidString,title:title)
        }
    }
    func defaultResult() async->HostInstanceEntity?{nil}
}
// The user sees one component. Its entity identity is the original internal
// instance UUID, preserving every existing desktop placement.
struct SingleComponentEntity:AppEntity{
    let id:String
    let title:String
    static let typeDisplayRepresentation:TypeDisplayRepresentation="组件"
    static let defaultQuery=SingleComponentQuery()
    var displayRepresentation:DisplayRepresentation{.init(title:"\(title)")}
}
struct SingleComponentQuery:EntityQuery{
    static var allowedExecutionTargets:IntentExecutionTargets{.main}
    func suggestedEntities() async throws->[SingleComponentEntity]{
        let entries=try await ConfigurationCatalog.recordsAsync().map(WidgetEntityRecovery.entry)
        ConfigurationCatalog.log.notice("query suggestions available")
        return entries.map{.init(id:$0.id,title:$0.title)}
    }
    func entities(for identifiers:[String]) async throws->[SingleComponentEntity]{
        // Rehydrate by an exact identifier, even if a concurrent migration,
        // missing catalog or read failure temporarily hides the title.
        // Prefer the small mirrored catalog for known UUIDs; no queue writes.
        let lookup=await Task.detached(priority:.userInitiated){
            WidgetEntityRecovery.resolve(identifiers){
                let ids=identifiers.compactMap(WidgetSelectionIdentity.uuid)
                if let shared=try? LocalSnapshotBridge.catalog(){
                    let records=BuiltinCatalog.selectableRecords(shared)
                    if ids.allSatisfy({id in records.contains{$0.instanceID==id}}){return records}
                }
                return try ConfigurationCatalog.records()
            }
        }.value
        ConfigurationCatalog.log.notice("query rehydrate requested=\(!identifiers.isEmpty,privacy:.public) valid=\(!lookup.entries.isEmpty,privacy:.public) catalog=\(lookup.catalogAvailable,privacy:.public) fallback=\(lookup.usedFallback,privacy:.public)")
        return lookup.entries.map{.init(id:$0.id,title:$0.title)}
    }
}
extension ComponentAnimalPreference:AppEnum{
    static let typeDisplayRepresentation:TypeDisplayRepresentation="动物"
    static let caseDisplayRepresentations:[Self:DisplayRepresentation]=[
        .inherit:"沿用组件",.rat:"小鼠",.ox:"小牛",.tiger:"老虎",.rabbit:"小兔",.dragon:"小龙",.snake:"小蛇",.horse:"小马",.goat:"小羊",.monkey:"小猴",.rooster:"公鸡",.dog:"小狗",.pig:"小猪",.penguin:"企鹅",.otter:"水獭"]
}
extension AICompanionCharacter:AppEnum {
    static let typeDisplayRepresentation:TypeDisplayRepresentation="AI 角色"
    static let caseDisplayRepresentations:[Self:DisplayRepresentation]=[
        .gptDragon:"GPT 龙娘",.claudeLady:"Claude 大小姐",.grok:"Grok",.deepseekFish:"DeepSeek 金鱼",
        .gemini:"Gemini",.glm:"GLM",.qwen:"千问",.kimi:"Kimi",.minimax:"MiniMax",.doubao:"豆包"]
}
enum DesktopMaterialChoice:String,AppEnum{
    case inherit,ordinary,system
    static let typeDisplayRepresentation:TypeDisplayRepresentation="材质"
    #if DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL)
    static let caseDisplayRepresentations:[Self:DisplayRepresentation]=[.inherit:"沿用普通配色",.ordinary:"普通（仅普通入口）",.system:"跟随系统（仅普通入口）"]
    #else
    static let caseDisplayRepresentations:[Self:DisplayRepresentation]=[.inherit:"沿用组件",.ordinary:"普通",.system:"跟随系统外观"]
    #endif
    var preference:ComponentMaterialPreference?{switch self{case .inherit:return nil;case .ordinary:return .ordinary;case .system:return .system}}
}
enum DesktopColorPreset:String,AppEnum {
    case theme,cream,peach,mist,forest,midnight
    static var typeDisplayRepresentation:TypeDisplayRepresentation = "普通背景色"
    static var caseDisplayRepresentations:[Self:DisplayRepresentation] = [
        .theme:"沿用组件",.cream:"奶油白",.peach:"蜜桃粉",.mist:"雾蓝",.forest:"森林绿",.midnight:"午夜蓝"]
    var hex:String?{switch self{case .theme:return nil;case .cream:return "#FFF2DD";case .peach:return "#F5DFE6";case .mist:return "#DBEAF8";case .forest:return "#2A5042";case .midnight:return "#223344"}}
}
extension DesktopPetMotion:AppEnum {
    static var typeDisplayRepresentation:TypeDisplayRepresentation = "角色场景动作"
    static var caseDisplayRepresentations:[Self:DisplayRepresentation] = [
        .automatic:"自动（按真实班表）",.still:"静态",.workPreview:"上班预览",
        .gamingPreview:"下班打游戏预览",.preview:"旧动作预览（兼容）",.attentionPreview:"旧注意动作（兼容）"]
}
struct HostWidgetConfiguration:WidgetConfigurationIntent {
    static let title:LocalizedStringResource="选择组件"
    #if DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL)
    static let description=IntentDescription("选择一个独立组件。普通、透明与折射在添加时选择独立入口；普通颜色在App内修改。")
    #else
    static let description=IntentDescription("选择一个独立组件。独立透明与折射玻璃仍需验证；普通颜色在App设置。")
    #endif
    @Parameter(title:"组件") var selectedComponent:SingleComponentEntity?
    // Retain the old parameter for already placed widgets; hide it from new selections.
    @Parameter(title:"旧伙伴（兼容）") var animal:ComponentAnimalPreference?
    @Parameter(title:"AI 角色") var character:AICompanionCharacter?
    @Parameter(title:"材质") var materialChoice:DesktopMaterialChoice?
    // Preserve existing parameter names and types for 0.1.0 widgets.
    @Parameter(title:"组件") var component:HostComponentEntity?
    @Parameter(title:"实例") var instance:HostInstanceEntity?
    @Parameter(title:"备用实例ID（选不到时）") var fallbackID:String?
    @Parameter(title:"普通背景 · 预设色") var ordinaryPreset:DesktopColorPreset?
    @Parameter(title:"普通背景 · 自定义色（如 #30465A）") var ordinaryHex:String?
    @Parameter(title:"动画") var petMotion:DesktopPetMotion?
    var resolvedPetMotion:DesktopPetMotion{petMotion ?? .automatic}
    var resolvedDesktopColor:String?{DesktopMaterial.rgb(ordinaryHex) ?? ordinaryPreset?.hex}
    static var parameterSummary:some ParameterSummary {
        Summary("显示 \(\.$selectedComponent)") {
            \.$character
            \.$petMotion
            #if !(DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL))
            \.$materialChoice
            #endif
        }
    }
    init(){}
}

extension Notification.Name {
    static let widgetHostPublicationChanged=Notification.Name("WidgetHostMVP.publicationChanged")
}

struct ReceiveRenderPlanIntent:AppIntent {
    static let title:LocalizedStringResource="接收已审核组件快照"
    static var allowedExecutionTargets:IntentExecutionTargets{.widgetKitExtension}
    static let openAppWhenRun=false
    static var isDiscoverable:Bool{false}
    @Parameter(title:"RenderPlan",supportedContentTypes:[.data]) var file:IntentFile
    @Parameter(title:"字节数") var byteCount:Int
    @Parameter(title:"SHA256") var sha256:String
    @Parameter(title:"实例") var instanceID:String
    @Parameter(title:"修订号") var revision:Int
    @Parameter(title:"发布ID") var publicationID:String
    init(){}
    init(file:IntentFile,request:PublicationRequest){
        self.file=file;byteCount=request.byteCount;sha256=request.sha256;instanceID=request.instanceID.uuidString
        revision=request.revision;publicationID=request.publicationID.uuidString
    }
    func perform() async throws->some IntentResult {
        guard ProcessIdentity.isWidget else{throw HostError.unavailable("系统未路由至本组件扩展")}
        guard let id=UUID(uuidString:instanceID),let publication=UUID(uuidString:publicationID),
              (1...HostLimits.publicationBytes).contains(byteCount),WidgetCodec.validSHA(sha256)
        else{throw HostError.invalid("发布参数")}
        do{
            try await file.withFile(contentType:.data,allowOpenInPlace:false){url,openedInPlace in
                guard !openedInPlace else{throw HostError.invalid("拒绝原地文件访问")}
                let data=try AtomicFiles.read(url,maxBytes:HostLimits.publicationBytes,exact:byteCount)
                try WidgetRepository.commit(data,sha:sha256,instance:id,revision:revision,publication:publication)
            }
            for material in DesktopMaterial.allCases {WidgetCenter.shared.reloadTimelines(ofKind:material.kind(base:ProcessIdentity.widgetKind))}
            return .result()
        }catch{
            let safe=(error as? HostError)?.errorDescription ?? "文件接力或写入失败"
            WidgetRepository.noteError(id,safe)
            for material in DesktopMaterial.allCases {WidgetCenter.shared.reloadTimelines(ofKind:material.kind(base:ProcessIdentity.widgetKind))}
            throw HostError.io("接收失败，保留已验证版本")
        }
    }
}

struct PublishPendingIntent:AppIntent {
    static let title:LocalizedStringResource="发布该实例的待处理快照"
    static var allowedExecutionTargets:IntentExecutionTargets{.main}
    static let openAppWhenRun=false
    static var isDiscoverable:Bool{false}
    @Parameter(title:"实例ID") var instanceID:String
    init(){}
    init(instanceID:UUID){self.instanceID=instanceID.uuidString}
    func perform() async throws->some IntentResult & OpensIntent{
        guard ProcessIdentity.isHost,let id=UUID(uuidString:instanceID) else{throw HostError.unavailable("主应用身份或实例")}
        let pending=try await HostRepository.requestPublicationAsync(instanceID:id)
        guard pending.data.count<=HostLimits.publicationBytes,
              WidgetCodec.sha256(pending.data)==pending.request.sha256 else{throw HostError.invalid("宿主暂存快照")}
        let file=IntentFile(data:pending.data,filename:"widgethost-renderplan.json",type:.data)
        // Real system continuation: never call receiver.perform() ourselves.
        // Same data-backed public handoff as successful P4/P6.
        return .result(opensIntent:ReceiveRenderPlanIntent(file:file,request:pending.request))
    }
}
// One intentional action is sufficient to stage AND request the proved
// file relay. The same public app intent can be attached to a SwiftUI Button
// in the App or the widget; only the system may perform the continuation.
// The App-button origin remains subject to actual device verification.
struct StageAndPublishIntent:AppIntent {
    static let title:LocalizedStringResource="同步选中的实例"
    static var allowedExecutionTargets:IntentExecutionTargets{.main}
    static let openAppWhenRun=false
    static var isDiscoverable:Bool{false}
    @Parameter(title:"实例ID") var instanceID:String
    @Parameter(title:"组件ID") var componentID:String?
    init(){}
    init(instanceID:UUID,componentID:UUID?=nil){
        self.instanceID=instanceID.uuidString;self.componentID=componentID?.uuidString
    }
    func perform() async throws->some IntentResult & OpensIntent {
        guard ProcessIdentity.isHost,let id=UUID(uuidString:instanceID),
              BuiltinCatalog.canPublish(id) else{throw HostError.unavailable("主应用身份或实例")}
        let startedAt=Date(),attemptID=UUID()
        HostPublicationDiagnostics.record(.init(attemptID:attemptID,instanceID:id,startedAt:startedAt,updatedAt:startedAt,phase:.preparing))
        // A host-side failure cannot write into the extension's sandbox. Keep
        // an explicit local diagnostic even when preparing the file throws.
        defer{NotificationCenter.default.post(name:.widgetHostPublicationChanged,object:nil)}
        do{
            let expected:UUID?
            if let componentID {
                guard let parsed=UUID(uuidString:componentID) else{throw HostError.invalid("组件ID")}
                expected=parsed
            }else{expected=nil}
            let pending=try await HostRepository.stageAndRequestAsync(instanceID:id,expectedPackageID:expected)
            guard pending.data.count<=HostLimits.publicationBytes,WidgetCodec.sha256(pending.data)==pending.request.sha256 else{throw HostError.invalid("宿主暂存快照")}
            let file=IntentFile(data:pending.data,filename:"widgethost-renderplan.json",type:.data)
            HostPublicationDiagnostics.record(.init(attemptID:attemptID,instanceID:id,startedAt:startedAt,updatedAt:Date(),phase:.relayRequested,revision:pending.request.revision))
            return .result(opensIntent:ReceiveRenderPlanIntent(file:file,request:pending.request))
        }catch{
            HostPublicationDiagnostics.record(.init(attemptID:attemptID,instanceID:id,startedAt:startedAt,updatedAt:Date(),phase:.failure(error)))
            throw error
        }
    }
}
struct RollbackPublishedIntent:AppIntent {
    static let title:LocalizedStringResource="回退此实例的上个已验证版本"
    static var allowedExecutionTargets:IntentExecutionTargets{.widgetKitExtension}
    static let openAppWhenRun=false
    static var isDiscoverable:Bool{false}
    @Parameter(title:"实例ID") var instanceID:String
    init(){}
    init(instanceID:UUID){self.instanceID=instanceID.uuidString}
    func perform() async throws->some IntentResult{
        guard ProcessIdentity.isWidget,let id=UUID(uuidString:instanceID) else{throw HostError.unavailable("扩展身份或实例")}
        try WidgetRepository.rollback(id)
        for material in DesktopMaterial.allCases {WidgetCenter.shared.reloadTimelines(ofKind:material.kind(base:ProcessIdentity.widgetKind))}
        return .result()
    }
}
