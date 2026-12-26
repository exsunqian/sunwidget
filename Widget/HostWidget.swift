import SwiftUI
import WidgetKit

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
    var ordinaryColor:String? = nil
    var petMotion:DesktopPetMotion = .automatic
    var animal:ComponentAnimalPreference = .inherit
    var weather:WeatherReadout?=nil
    var materialPreference:ComponentMaterialPreference = .ordinary
    var plan:RenderPlan? {state?.plan ?? builtin}
    func at(_ newDate:Date)->Self{
        var copy=Self(date:newDate,id:id,componentID:componentID,state:state,builtin:builtin,message:message,canSync:canSync)
        copy.ordinaryColor=ordinaryColor;copy.petMotion=petMotion;copy.animal=animal;copy.weather=weather;copy.materialPreference=materialPreference;return copy
    }
}
struct HostTimelineProvider:AppIntentTimelineProvider {
    func placeholder(in context:Context)->HostEntry{.init()}
    private func entry(_ config:HostWidgetConfiguration)->HostEntry{
        var result=selectedEntry(config)
        let app=result.plan?.appearance
        result.ordinaryColor=app != nil ? app?.background:config.resolvedDesktopColor
        result.petMotion=config.petMotion ?? app?.motion.motion ?? .automatic
        result.animal=config.animal.flatMap{$0 == .inherit ? nil:$0} ?? app?.animal ?? .inherit
        result.materialPreference=PersonalGlassPolicy.ordinaryPreference(explicit:config.materialChoice?.preference,component:app?.material,personalThreeKinds:PersonalGlassDeployment.isThreeKindBuild)
        return result
    }
    private func selectedEntry(_ config:HostWidgetConfiguration)->HostEntry{
        let componentID=config.selectedComponent==nil ? config.component.flatMap{UUID(uuidString:$0.id)}:nil
        if config.selectedComponent==nil && config.component != nil && componentID==nil {return .init(message:"组件身份无效，请重选")}
        let raw=config.selectedComponent?.id ?? config.instance?.id ?? config.fallbackID?.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let raw,raw.utf8.count==36,let id=UUID(uuidString:raw) else {
            return .init(componentID:componentID,message:"长按编辑，选择组件")
        }
        // Old Rain keeps its already-placed compatibility rendering. The
        // three former static animal examples now use the exact same durable
        // UUIDs as their editable installed records via the ordinary bridge.
        if BuiltinCatalog.isReservedInstance(id) && !BuiltinCatalog.isFeaturedInstance(id) {
            do {
                guard let example=try BuiltinCatalog.example(id),componentID==nil || componentID==example.package.id else{
                    return .init(id:id,componentID:componentID,message:"该示例不属于所选组件，请重选")
                }
                return .init(id:id,componentID:example.package.id,builtin:try example.render())
            } catch {
                return .init(id:id,componentID:componentID,message:"本机内置示例不可用")
            }
        }
        if let componentID,(BuiltinCatalog.isReservedPackage(componentID) || BuiltinCatalog.isReservedInstance(id)),
           !BuiltinCatalog.isEditablePair(packageID:componentID,instanceID:id) {
            return .init(id:id,componentID:componentID,message:"所选组件身份不匹配，请重选组件")
        }
        do{
            try? WidgetRepository.receiveLocalBridge(id)
            if WidgetRepository.isDeleted(id){return .init(id:id,componentID:componentID,message:"组件已删除，请长按重新选择")}
            let cached=try WidgetRepository.display(id)
            if let cached,let componentID,componentID != cached.plan.packageID,cached.plan.legacyPackageID != componentID{
                return .init(id:id,componentID:componentID,message:"旧桌面配置与所选组件不匹配，请重新选择")
            }
            // Legacy configuration selected only an instance. Its verified
            // existing cache remains visible with no selection migration.
            return .init(id:id,componentID:componentID ?? cached?.plan.packageID,state:cached,
                         message:WidgetRepository.error(id) ?? (cached==nil && BuiltinCatalog.isFeaturedInstance(id) ? "请打开 SunWidget 完成内置组件首次自动更新":nil),canSync:true)
        }catch{
            return .init(id:id,componentID:componentID,message:(error as? HostError)?.errorDescription ?? "快照不可用",canSync:true)
        }
    }
    func snapshot(for configuration:HostWidgetConfiguration,in context:Context) async->HostEntry{
        var e=entry(configuration)
        if let station=e.plan?.weatherStation,!context.isPreview{e.weather=await WeatherService.shared.cached(station:station)}
        return e
    }
    func timeline(for configuration:HostWidgetConfiguration,in context:Context) async->Timeline<HostEntry>{
        // No polling, no private API, no unauthorized host container access.
        var current=entry(configuration)
        if let station=current.plan?.weatherStation {
            current.weather=await WeatherService.shared.read(station:station)
            let next=current.weather?.recommendedRefresh(at:current.date) ?? current.date.addingTimeInterval(15*60)
            return Timeline(entries:[current],policy:.after(next))
        }
        if let c=current.plan?.composition,c.layout == .petScene,c.modules.count==2,
           let animal=NativeCompanionCatalog.choice(image:c.modules[1].image,requested:current.animal.species).motionSpecies,
           ((animal == .penguin && c.modules[0].kind == .offDutyCountdown) || (animal == .pig && c.modules[0].kind == .earnedToday)),
           let readout=c.workReadout{
            let boundaries=NativePetStateTimeline.upcoming(readout,after:current.date)
            if c.modules[0].kind == .earnedToday,let refresh=CompositionClock.nextRefresh(c,after:current.date){
                let safe=boundaries.filter{$0<refresh}
                return Timeline(entries:[current]+safe.map{current.at($0)},policy:.after(refresh))
            }
            if !boundaries.isEmpty{return Timeline(entries:[current]+boundaries.map{current.at($0)},policy:.atEnd)}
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
        guard material == .ordinary else{return nil}
        if entry.materialPreference == .system && renderingMode == .fullColor{
            return colorScheme == .dark ? "#1C1C1E":"#F2F2F7"
        }
        return entry.ordinaryColor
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
        AppIntentConfiguration(kind:requested.kind(base:ProcessIdentity.widgetKind),intent:HostWidgetConfiguration.self,provider:HostTimelineProvider()){entry in HostEntryView(entry:entry,requested:requested)}
            .configurationDisplayName(Text(verbatim:requested == .ordinary && galleryPrefix == "SunWidget" ? "SunWidget":requested.title+" · "+galleryPrefix))
            .description(Text(verbatim:galleryDescription))
            .containerBackgroundRemovable(true)
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
            .contentMarginsDisabled()
    }
}
@main struct HostWidgetBundle:WidgetBundle{
    var body:some Widget{
        HostRenderWidget()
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
