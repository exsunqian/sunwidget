import SwiftUI
import WidgetKit
import OSLog

struct HostEntry:TimelineEntry{
    let date:Date
    let id:UUID?
    let componentID:UUID?
    let state:PublishedDisplay?
    let builtin:RenderPlan?
    let message:String?
    let canSync:Bool
    init(date:Date=Date(),id:UUID?=nil,componentID:UUID?=nil,state:PublishedDisplay?=nil,builtin:RenderPlan?=nil,message:String?=nil,canSync:Bool=false) {
        self.date=date;self.id=id;self.componentID=componentID;self.state=state;self.builtin=builtin;self.message=message;self.canSync=canSync
    }
    var selectionReason:WidgetSelectionIdentity.Reason = .missing
    var deliveryReason:DeliveryReason = .notAttempted
    enum DeliveryReason:String {case notAttempted,builtin,deleted,identityMismatch,noEnvelope,acknowledged,receiveFailed,cacheFailed}
    func recoveryReason(isPreview:Bool)->WidgetRecoveryWindow.Reason?{
        WidgetRecoveryWindow.reason(selection:selectionReason,hasPlan:plan != nil,hasID:id != nil,canSync:canSync,isPreview:isPreview,
            deliveryFailed:deliveryReason == .receiveFailed || deliveryReason == .cacheFailed)
    }
    var ordinaryColor:String? = nil
    var petMotion:DesktopPetMotion = .automatic
    var animal:ComponentAnimalPreference = .inherit
    var weather:WeatherReadout?=nil
    var materialPreference:ComponentMaterialPreference = .ordinary
    var plan:RenderPlan? {state?.plan ?? builtin}
    func at(_ newDate:Date)->Self{
        var copy=Self(date:newDate,id:id,componentID:componentID,state:state,builtin:builtin,message:message,canSync:canSync)
        copy.ordinaryColor=ordinaryColor;copy.petMotion=petMotion;copy.animal=animal;copy.weather=weather;copy.materialPreference=materialPreference;copy.selectionReason=selectionReason;copy.deliveryReason=deliveryReason;return copy
    }
}
struct HostTimelineProvider:AppIntentTimelineProvider {
    let material:DesktopMaterial
    init(material:DesktopMaterial = .ordinary){self.material=material}
    private static let log=Logger(subsystem:ProcessIdentity.hostBundleID,category:"WidgetSelection")
    private static let budgetLock=NSLock()
    func placeholder(in context:Context)->HostEntry{
        Self.log.notice("provider placeholder")
        return .init(message:"正在生成组件预览")
    }
    private func identity(_ config:HostWidgetConfiguration)->WidgetSelectionIdentity{
        WidgetSelectionIdentity.resolve(selected:config.selectedComponent?.id,parent:config.component?.id,
                                        instance:config.instance?.id,fallback:config.fallbackID)
    }
    private func entry(_ config:HostWidgetConfiguration,isPreview:Bool)->HostEntry{
        // Any real provider invocation can consume bounded verified deletion
        // work, even when the removed widget no longer has a configuration.
        if !isPreview{try? WidgetRepository.consumePendingDeletions()}
        let chosen=identity(config)
        var result=selectedEntry(chosen,consume:!isPreview)
        result.selectionReason=chosen.reason
        let app=result.plan?.appearance
        result.ordinaryColor=app != nil ? app?.background:config.resolvedDesktopColor
        result.petMotion=config.petMotion ?? app?.motion.motion ?? .automatic
        result.animal=config.animal.flatMap{$0 == .inherit ? nil:$0} ?? app?.animal ?? .inherit
        result.materialPreference=PersonalGlassPolicy.ordinaryPreference(explicit:config.materialChoice?.preference,component:app?.material,personalThreeKinds:PersonalGlassDeployment.isThreeKindBuild)
        return result
    }
    private func selectedEntry(_ chosen:WidgetSelectionIdentity,consume:Bool)->HostEntry{
        let componentID=chosen.packageID
        if chosen.reason == .invalidLegacyParent{return .init(message:"组件身份无效，请重选")}
        guard let id=chosen.instanceID else {
            return .init(componentID:componentID,message:chosen.reason == .malformed ? "配置身份无效，请长按重新选择组件":"长按编辑，选择组件")
        }
        func outcome(_ result:HostEntry,_ delivery:HostEntry.DeliveryReason)->HostEntry{
            var e=result;e.deliveryReason=delivery;return e
        }
        // Old Rain keeps its already-placed compatibility rendering. The
        // three former static animal examples now use the exact same durable
        // UUIDs as their editable installed records via the ordinary bridge.
        if BuiltinCatalog.isReservedInstance(id) && !BuiltinCatalog.isFeaturedInstance(id) {
            do {
                guard let example=try BuiltinCatalog.example(id),componentID==nil || componentID==example.package.id else{
                    return outcome(.init(id:id,componentID:componentID,message:"该示例不属于所选组件，请重选"),.identityMismatch)
                }
                return outcome(.init(id:id,componentID:example.package.id,builtin:try example.render()),.builtin)
            } catch {
                return .init(id:id,componentID:componentID,message:"本机内置示例不可用")
            }
        }
        if let componentID,(BuiltinCatalog.isReservedPackage(componentID) || BuiltinCatalog.isReservedInstance(id)),
           !BuiltinCatalog.isEditablePair(packageID:componentID,instanceID:id) {
            return outcome(.init(id:id,componentID:componentID,message:"所选组件身份不匹配，请重选组件"),.identityMismatch)
        }
        let delivery:HostEntry.DeliveryReason
        if consume{
            do{delivery=try WidgetRepository.receiveLocalBridge(id) ? .acknowledged:.noEnvelope}
            catch{delivery = .receiveFailed}
        }else{delivery = .notAttempted}
        do{
            if WidgetRepository.isDeleted(id){return outcome(.init(id:id,componentID:componentID,message:"组件已删除，请长按重新选择"),.deleted)}
            let cached=try WidgetRepository.display(id)
            if let cached,let componentID,componentID != cached.plan.packageID,cached.plan.legacyPackageID != componentID{
                return outcome(.init(id:id,componentID:componentID,message:"旧桌面配置与所选组件不匹配，请重新选择"),.identityMismatch)
            }
            // Preserve the last verified cache even when receiving a new plan fails.
            let waiting=cached==nil && delivery == .receiveFailed ? "本地快照接收失败，等待重试" : nil
            return outcome(.init(id:id,componentID:componentID ?? cached?.plan.packageID,state:cached,
                           message:waiting ?? WidgetRepository.error(id) ?? (cached==nil && BuiltinCatalog.isFeaturedInstance(id) ? "请打开 SunWidget 完成内置组件首次自动更新":nil),canSync:true),delivery)
        }catch{
            return outcome(.init(id:id,componentID:componentID,message:"读取桌面缓存失败，等待重试",canSync:true),.cacheFailed)
        }
    }
    // Provider logs contain no component IDs, titles, user values, or raw
    // errors. Recovery budgets are shared by kind/family/reason (not by user
    // data); never issue another global reload from the extension.
    private func report(_ phase:String,_ entry:HostEntry){
        Self.log.notice("provider \(phase,privacy:.public) selection=\(entry.selectionReason.rawValue,privacy:.public) delivery=\(entry.deliveryReason.rawValue,privacy:.public) plan=\(entry.plan != nil,privacy:.public)")
    }
    private func recoveryDate(_ entry:HostEntry,family:WidgetFamily,isPreview:Bool)->Date?{
        guard let reason=entry.recoveryReason(isPreview:isPreview) else{return nil}
        let size:String
        switch family{case .systemSmall:size="small";case .systemMedium:size="medium";case .systemLarge:size="large";default:size="other"}
        let key="WidgetSelectionRecovery.v1.\(material.rawValue).\(size).\(reason.rawValue)"
        Self.budgetLock.lock();defer{Self.budgetLock.unlock()}
        let d=UserDefaults.standard
        let stored=d.object(forKey:key)
        let old=(stored as? Data).flatMap{try? JSONDecoder().decode(WidgetRecoveryWindow.self,from:$0)}
        let window=WidgetRecoveryWindow.advance(previous:old,now:entry.date,persistedUnreadable:stored != nil && old == nil)
        if let bytes=try? JSONEncoder().encode(window),window != old{d.set(bytes,forKey:key)}
        Self.log.notice("provider recovery reason=\(reason.rawValue,privacy:.public) scheduled=\(window.due != nil,privacy:.public)")
        return window.due
    }
    func snapshot(for configuration:HostWidgetConfiguration,in context:Context) async->HostEntry{
        var e=entry(configuration,isPreview:context.isPreview)
        report(context.isPreview ? "preview":"snapshot",e)
        if let station=e.plan?.activeWeatherStation,!context.isPreview{e.weather=await WeatherService.shared.cached(station:station)}
        return e
    }
    func timeline(for configuration:HostWidgetConfiguration,in context:Context) async->Timeline<HostEntry>{
        // No polling, no private API, no unauthorized host container access.
        var current=entry(configuration,isPreview:context.isPreview)
        report("timeline",current)
        if let next=recoveryDate(current,family:context.family,isPreview:context.isPreview){
            return Timeline(entries:[current],policy:.after(next))
        }
        if let station=current.plan?.activeWeatherStation {
            current.weather=await WeatherService.shared.read(station:station)
            let next=current.weather?.recommendedRefresh(at:current.date) ?? current.date.addingTimeInterval(15*60)
            return Timeline(entries:[current],policy:.after(next))
        }
        if let c=current.plan?.composition,c.layout == .petScene,c.modules.count==2,
           let animal=NativeCompanionCatalog.choice(image:c.modules[1].image,requested:current.animal.species).motionSpecies,
           ((animal == .penguin && c.modules[0].kind == .offDutyCountdown) ||
            (animal == .pig && c.modules[0].kind == .earnedToday) ||
            (animal == .rabbit && [.offDutyCountdown,.earnedToday].contains(c.modules[0].kind)) ||
            (animal == .ox && c.modules[0].kind == .earnedToday)) {
            guard let readout=c.workReadout else{
                if animal == .rabbit && current.petMotion == .automatic {
                    let boundaries=NativePetStateTimeline.restBoundaries(after:current.date)
                    // Idle rabbit is not a substitute schedule. Just wake at
                    // sleep/wake boundaries, without polling or minting pay.
                    return Timeline(entries:[current]+boundaries.map{current.at($0)},policy:.atEnd)
                }
                return Timeline(entries:[current],policy:.never)
            }
            let schedule=NativePetStateTimeline.schedule(readout,after:current.date,
                rabbitCountdown:animal == .rabbit && c.modules[0].kind == .offDutyCountdown)
            let boundaries=schedule.boundaries
            if c.modules[0].kind == .earnedToday,let refresh=CompositionClock.nextRefresh(c,after:current.date){
                let window=schedule.salaryWindow(refresh:refresh)
                return Timeline(entries:[current]+window.boundaries.map{current.at($0)},policy:.after(window.refreshAfter))
            }
            if !boundaries.isEmpty{
                let policy:TimelineReloadPolicy=schedule.refreshAfter.map{.after($0)} ?? .atEnd
                return Timeline(entries:[current]+boundaries.map{current.at($0)},policy:policy)
            }
        }
        if let c=current.plan?.composition,let refresh=CompositionClock.nextRefresh(c,after:current.date){
            // A public request, not an entitlement to exact-time reloads.
            return Timeline(entries:[current],policy:.after(refresh))
        }
        if let plan=current.plan,let pet=NativePetSpecies.legacyPoster(plan.poster),pet != .otter,
           NativeCompanionCatalog.legacyReplacement(poster:plan.poster,requested:current.animal.species)==nil {
            let currentAction=pet.stateAction(title:plan.title,metric:plan.metric,subtitle:plan.subtitle,at:current.date,weather:nil)
            let boundaries=NativePetStateTimeline.restBoundaries(after:current.date)
            var previous=currentAction
            let changes=boundaries.filter{next in
                let action=pet.stateAction(title:plan.title,metric:plan.metric,subtitle:plan.subtitle,at:next,weather:nil)
                defer{previous=action}
                return action != previous
            }
            if !changes.isEmpty{return Timeline(entries:[current]+changes.map{current.at($0)},policy:.atEnd)}
        }
        return Timeline(entries:[current],policy:.never)
    }
}
struct HostEntryView:View {
    let entry:HostEntry
    let requested:DesktopMaterial
    private var material:DesktopMaterial {DesktopGlassGate.effective(requested)}
    private var awaitingGlass:Bool {requested != .ordinary && material != requested}
    private var color:String? {
        DesktopSurfacePolicy.ordinaryColor(material:material,preference:entry.materialPreference,customColor:entry.ordinaryColor,
            fullColor:renderingMode == .fullColor,dark:colorScheme == .dark)
    }
    @Environment(\.colorScheme) private var colorScheme
    private var displayPlan:RenderPlan? {entry.plan?.withDesktopBackground(color)}
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetContentMargins) private var systemMargins
    private var secondary:Color{
        guard material == .ordinary,let plan=displayPlan,renderingMode == .fullColor else{return .secondary}
        return ThemeColor.foreground(plan.background).opacity(0.80)
    }
    private var usesNativeCanvas:Bool {displayPlan != nil}
    private var canvasFooter:CGFloat {0}
    private func renderer(_ plan:RenderPlan)->some View{
        NativeRenderView(plan:plan,mode:.widget,renderedAt:entry.date)
            .environment(\.desktopMaterial,material)
            .environment(\.desktopCustomSurface,color != nil)
            .environment(\.desktopPetMotion,entry.petMotion)
            .environment(\.desktopPetSelection,entry.animal)
            .environment(\.desktopWeather,entry.weather)
            .environment(\.desktopArtworkFooterInset,usesNativeCanvas ? canvasFooter:0)
            .environment(\.desktopNativeCanvas,usesNativeCanvas)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var body:some View{
        Group{
            if awaitingGlass{
                // A system descriptor can arrive after the placeholder/snapshot.
                // Never flash an unrelated opaque ordinary card during this wait:
                // this conservative placeholder claims no glass was verified.
                VStack(alignment:.leading,spacing:6){
                    Image(systemName:"circle.lefthalf.filled").font(.title3).foregroundStyle(.primary)
                    Text("玻璃材质待确认").font(.headline)
                    Text("尚未读到系统材质，可使用普通入口或稍后重新打开小组件。")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }.padding(systemMargins).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
            }else if let plan=displayPlan{
                GeometryReader{g in
                    ZStack{
                        renderer(plan).frame(width:g.size.width,height:g.size.height)
                        // Error/preview status only in accessibility; technical receipts
                        // are handled in App diagnostics. The full visual is never shrunk.
                        if let message=entry.message {
                            Color.clear.accessibilityLabel(message)
                        }
                    }.frame(width:g.size.width,height:g.size.height)
                }
                .widgetURL(entry.id.flatMap{URL(string:ProcessIdentity.hostBundleID+"://component/"+$0.uuidString)})
            }else{
                VStack(alignment:.leading,spacing:6){
                    Image(systemName:"square.grid.2x2.fill").font(.title3).foregroundStyle(.teal)
                    Text(entry.id==nil ? "选择组件":(entry.canSync ? "组件待更新":"请选择组件")).font(.headline)
                    Text(entry.message ?? "请打开 SunWidget 检查自动更新").font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    // Only when no usable bridge/cached plan exists; retain the
                    // proved explicit action instead of showing a broken blank.
                    if let id=entry.id,entry.canSync,!LocalSnapshotBridge.canAttempt{
                        Button(intent:StageAndPublishIntent(instanceID:id,componentID:entry.componentID)){
                            Label("同步一次",systemImage:"arrow.trianglehead.clockwise")
                        }.font(.system(size:12,weight:.medium)).buttonStyle(.borderedProminent)
                    }else{Text("长按 → 编辑小组件").font(.caption2).foregroundStyle(.secondary)}
                }.padding(systemMargins).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                .widgetURL(entry.id.flatMap{URL(string:ProcessIdentity.hostBundleID+"://component/"+$0.uuidString)})
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        .containerBackground(for:.widget){
            if requested != .ordinary || material != .ordinary || displayPlan == nil {Color.clear}
            else if let plan=displayPlan {ThemeColor.color(plan.background)}
            else {Color(uiColor:.secondarySystemBackground)}
        }
    }
}
enum DesktopGlassGate {
    static func effective(_ requested:DesktopMaterial)->DesktopMaterial {
        #if DEBUG && SUNWIDGET_GLASS_CANDIDATE && !targetEnvironment(simulator)
        guard PersonalGlassDeployment.authorized,ProcessIdentity.isWidget,
              let build=Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String,!build.isEmpty else{return .ordinary}
        return PersonalGlassPolicy.verified(requested,authorized:true,
            abi:UserDefaults.standard.bool(forKey:"MaterialABIReady."+build),
            readback:UserDefaults.standard.integer(forKey:"MaterialVerified."+build+"."+String(requested.rawValue)))
        #else
        return .ordinary
        #endif
    }
}

struct HostRenderWidget:Widget{
    var requested:DesktopMaterial = .ordinary
    private var galleryPrefix:String {
        #if DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_ACCEPTANCE)
        if Bundle.main.bundleIdentifier=="com.example.glassdescriptorlab.device20261226.widget" &&
            ProcessIdentity.widgetKind=="com.example.glassdescriptorlab.device20261226.sunwidget07.render" {
            return "0.7 验收"
        }
        if Bundle.main.bundleIdentifier=="com.example.sunwidget.materialcandidate.20261226.widget" &&
            ProcessIdentity.widgetKind=="com.example.sunwidget.materialcandidate.20261226.render" {
            return "验收版"
        }
        #endif
        return "SunWidget"
    }
    private var galleryDescription:String{
        #if DEBUG && SUNWIDGET_GLASS_CANDIDATE
        switch requested{
        case .ordinary:return "普通背景；颜色在 App 内设置。玻璃请从对应独立入口添加。"
        case .clear:return "系统原生透明玻璃；选择同一组件库。普通配色仅适用于普通入口。"
        case .refractive:return "系统原生折射玻璃；选择同一组件库。普通配色仅适用于普通入口。"
        }
        #else
        return "选择组件、动物、动画和材质。普通背景颜色在 App 内设置。"
        #endif
    }
    var body:some WidgetConfiguration{
        // Retain exact old kind and identifier for safe in-place migration.
        AppIntentConfiguration(kind:requested.kind(base:ProcessIdentity.widgetKind),intent:HostWidgetConfiguration.self,provider:HostTimelineProvider(material:requested)){entry in HostEntryView(entry:entry,requested:requested)}
            .configurationDisplayName(Text(verbatim:requested == .ordinary && galleryPrefix == "SunWidget" ? "SunWidget":requested.title+" · "+galleryPrefix))
            .description(Text(verbatim:galleryDescription))
            .containerBackgroundRemovable(true)
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
            .contentMarginsDisabled()
    }
}
#if DEBUG && SUNWIDGET_LOCAL_OFFICE_SCENE
private struct LocalOfficeEntry: TimelineEntry {
    let date: Date
    let live: Bool
}
private struct LocalOfficeProvider: TimelineProvider {
    func placeholder(in context: Context) -> LocalOfficeEntry { .init(date: Date(), live: false) }
    func getSnapshot(in context: Context, completion: @escaping (LocalOfficeEntry) -> Void) {
        completion(.init(date: Date(), live: false))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LocalOfficeEntry>) -> Void) {
        let now = Date()
        let next = Calendar.current.startOfDay(for: now).addingTimeInterval(86400)
        // A daily entry only changes the date label. Native stopwatch text drives motion, not reloads.
        completion(Timeline(entries: [.init(date: now, live: true)], policy: .after(max(now.addingTimeInterval(60), next))))
    }
}
private struct LocalOfficeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ProcessIdentity.widgetKind + ".ai.whiteDragon.office",
                            provider: LocalOfficeProvider()) { entry in
            GeometryReader { geometry in
                let w = geometry.size.width, h = geometry.size.height
                let side = min(w, h)
                // Offset stays positive, giving the stopwatch a two-digit seconds field even at midnight.
                let anchor = Calendar(identifier: .gregorian).startOfDay(for: entry.date).addingTimeInterval(-60)
                HStack(spacing: 0) {
                    if w > 1.5 * h {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("办公桌前").font(.system(.headline, design: .rounded))
                            Text(entry.date, format: .dateTime.month().day()).font(.caption)
                        }
                        .foregroundStyle(Color(white: 0.21))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
                    }
                    OfficeSceneMotionTile(side: side, anchor: anchor, live: entry.live)
                }.frame(width: w, height: h)
            }
            .containerBackground(for: .widget) { Color(red: 0.80, green: 0.78, blue: 0.81) }
        }
        .configurationDisplayName("办公桌前 · 私有试验")
        .description("普通背景的办公场景。预览和减少动态效果时显示静帧。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .containerBackgroundRemovable(false)
        .contentMarginsDisabled()
    }
}
#endif

@main struct HostWidgetBundle:WidgetBundle{
    var body:some Widget{
        HostRenderWidget()
        #if DEBUG && SUNWIDGET_LOCAL_OFFICE_SCENE
        LocalOfficeWidget()
        #endif
        #if DEBUG
        #if SUNWIDGET_GLASS_CANDIDATE
        // WidgetBundleBuilder does not support arbitrary runtime conditionals.
        // The Xcode preflight strictly rejects opt-in builds for a wrong
        // bundle/configuration/SDK; descriptors still require runtime proof.
        HostRenderWidget(requested:.clear)
        HostRenderWidget(requested:.refractive)
        #elseif SUNWIDGET_CONFIG_PROBE
        ConfigFileProbeWidget()
        #endif
        #endif
    }
}
