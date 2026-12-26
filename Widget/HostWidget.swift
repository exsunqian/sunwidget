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
    var plan:RenderPlan? {state?.plan ?? builtin}
    func at(_ newDate:Date)->Self{
        var copy=Self(date:newDate,id:id,componentID:componentID,state:state,builtin:builtin,message:message,canSync:canSync)
        copy.ordinaryColor=ordinaryColor;copy.petMotion=petMotion;return copy
    }
}
struct HostTimelineProvider:AppIntentTimelineProvider {
    func placeholder(in context:Context)->HostEntry{.init()}
    private func entry(_ config:HostWidgetConfiguration)->HostEntry{
        var result=selectedEntry(config)
        result.ordinaryColor=config.resolvedDesktopColor
        result.petMotion=config.resolvedPetMotion
        return result
    }
    private func selectedEntry(_ config:HostWidgetConfiguration)->HostEntry{
        let componentID=config.component.flatMap{UUID(uuidString:$0.id)}
        if config.component != nil && componentID==nil {return .init(message:"组件身份无效，请重选")}
        let raw=config.instance?.id ?? config.fallbackID?.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let raw,raw.utf8.count==36,let id=UUID(uuidString:raw) else {
            return .init(componentID:componentID,message:componentID==nil ? "长按编辑，先选择组件":"然后选择该组件的实例")
        }
        // Read-only bundled examples never impersonate an editable instance.
        if BuiltinCatalog.isReservedInstance(id) {
            do {
                guard let example=try BuiltinCatalog.example(id),componentID==nil || componentID==example.package.id else{
                    return .init(id:id,componentID:componentID,message:"该示例不属于所选组件，请重选")
                }
                return .init(id:id,componentID:example.package.id,builtin:try example.render())
            } catch {
                return .init(id:id,componentID:componentID,message:"本机内置示例不可用")
            }
        }
        if let componentID,BuiltinCatalog.isReservedPackage(componentID) {
            return .init(id:id,componentID:componentID,message:"此组件只显示内置只读示例，请重选实例")
        }
        do{
            let cached=try WidgetRepository.display(id)
            if let cached,let componentID,componentID != cached.plan.packageID{
                return .init(id:id,componentID:componentID,message:"该实例不属于所选组件，请重新选择")
            }
            // Legacy configuration selected only an instance. Its verified
            // existing cache remains visible with no selection migration.
            return .init(id:id,componentID:componentID ?? cached?.plan.packageID,state:cached,
                         message:WidgetRepository.error(id),canSync:true)
        }catch{
            return .init(id:id,componentID:componentID,message:(error as? HostError)?.errorDescription ?? "快照不可用",canSync:true)
        }
    }
    func snapshot(for configuration:HostWidgetConfiguration,in context:Context) async->HostEntry{entry(configuration)}
    func timeline(for configuration:HostWidgetConfiguration,in context:Context) async->Timeline<HostEntry>{
        // No polling, no private API, no unauthorized host container access.
        let current=entry(configuration)
        if let c=current.plan?.composition,c.layout == .petScene,c.modules.count==2,
           c.modules[0].kind == .offDutyCountdown,
           NativePetSpecies.curatedImage(c.modules[1].image) == .penguin,
           current.petMotion != .still,let readout=c.workReadout {
            let boundaries=NativePetTimeline.upcoming(readout,after:current.date)
            if !boundaries.isEmpty {
                // Future entries use the same authenticated snapshot and
                // exact compiled work schedule. WidgetKit chooses delivery.
                return Timeline(entries:[current]+boundaries.map{current.at($0)},policy:.atEnd)
            }
        }
        if let c=current.plan?.composition,let refresh=CompositionClock.nextRefresh(c,after:current.date){
            // A public request, not an entitlement to exact-time reloads.
            return Timeline(entries:[current],policy:.after(refresh))
        }
        return Timeline(entries:[current],policy:.never)
    }
}
struct HostEntryView:View {
    let entry:HostEntry
    let requested:DesktopMaterial
    private var material:DesktopMaterial {DesktopGlassGate.effective(requested)}
    private var color:String? {material == .ordinary ? entry.ordinaryColor:nil}
    private var displayPlan:RenderPlan? {entry.plan?.withDesktopBackground(color)}
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetContentMargins) private var systemMargins
    private var secondary:Color{
        guard material == .ordinary,let plan=displayPlan,renderingMode == .fullColor else{return .secondary}
        return ThemeColor.foreground(plan.background).opacity(0.80)
    }
    private var usesNativeCanvas:Bool {
        guard let plan=displayPlan else{return false}
        if NativePetSpecies.legacyPoster(plan.poster) != nil{return true}
        if let c=plan.composition,c.layout == .petScene,c.modules.count==2,
           let pet=NativePetSpecies.curatedImage(c.modules[1].image) {
            return (pet == .pig && c.modules[0].kind == .earnedToday) ||
                   (pet == .penguin && c.modules[0].kind == .offDutyCountdown)
        }
        return false
    }
    private var canvasFooter:CGFloat {
        let hasControls=entry.state != nil && entry.id != nil &&
            (entry.canSync || (entry.state?.hasPrevious == true && family != .systemSmall))
        return NativePetChrome.footerInset(wide:family == .systemMedium,hasControls:hasControls,hasIssue:entry.message != nil)
    }
    private func renderer(_ plan:RenderPlan)->some View{
        NativeRenderView(plan:plan,mode:.widget,renderedAt:entry.date)
            .environment(\.desktopMaterial,material)
            .environment(\.desktopCustomSurface,color != nil)
            .environment(\.desktopPetMotion,entry.petMotion)
            .environment(\.desktopArtworkFooterInset,usesNativeCanvas ? canvasFooter:0)
            .environment(\.desktopNativeCanvas,usesNativeCanvas)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    @ViewBuilder private var statusFooter:some View {
        VStack(alignment:.trailing,spacing:1){
            if let msg=entry.message {
                Text(msg).font(.system(size:8)).foregroundStyle(.red).lineLimit(1).minimumScaleFactor(0.6)
            }
            if let state=entry.state {
                HStack(spacing:3){
                    Text((state.isFallback ? "回退 " : "R")+String(state.receipt.revision)+" · "+state.receipt.sha256.prefix(8))
                        .font(.system(size:8,design:.monospaced)).foregroundStyle(secondary).lineLimit(1).minimumScaleFactor(0.5)
                        .accessibilityLabel("已接收校验 SHA 256 "+state.receipt.sha256)
                    Spacer(minLength:1)
                    if state.hasPrevious,let id=entry.id,family != .systemSmall{
                        Button(intent:RollbackPublishedIntent(instanceID:id)){
                            Image(systemName:"arrow.uturn.backward").font(.system(size:10,weight:.medium))
                        }.buttonStyle(.bordered).controlSize(.mini).accessibilityLabel("回退上一个已验证版本")
                    }
                    // Optional refresh after host edits, not a required
                    // publish step every time a cached instance is selected.
                    if let id=entry.id,entry.canSync{
                        Button(intent:StageAndPublishIntent(instanceID:id,componentID:entry.componentID)){
                            Image(systemName:"arrow.trianglehead.clockwise").font(.system(size:10,weight:.medium))
                        }.buttonStyle(.bordered).controlSize(.mini).accessibilityLabel("同步此实例的当前已保存版本")
                    }
                }
            }else{
                Text(entry.petMotion == .preview ? "动作预览 · 不代表状态":"内置示例 · 只读").foregroundStyle(secondary).font(.system(size:8)).lineLimit(1)
            }
        }
    }
    var body:some View{
        Group {
            if let plan=displayPlan,usesNativeCanvas{
                GeometryReader{g in
                    ZStack(alignment:.bottomTrailing){
                        renderer(plan).frame(width:g.size.width,height:g.size.height)
                        // Keep controls at the card's outer edge, not below a
                        // separately inset renderer. Wide cards put receipts
                        // under the left data column, away from the animal.
                        statusFooter
                            .frame(width:entry.state != nil && g.size.width>=g.size.height*1.38 ? g.size.width*0.44:g.size.width-18,
                                   alignment:entry.state != nil ? .leading:.trailing)
                            .padding(.horizontal,9).padding(.bottom,3)
                            .frame(maxWidth:.infinity,maxHeight:.infinity,
                                   alignment:entry.state != nil && g.size.width>=g.size.height*1.38 ? .bottomLeading:.bottomTrailing)
                            .shadow(color:.black.opacity(0.22),radius:1)
                    }.frame(width:g.size.width,height:g.size.height)
                }
            }else{
                // contentMarginsDisabled enables the known native canvas.
                // Unknown/custom modules receive the original system insets
                // manually; they do not become edge-to-edge by accident.
                VStack(alignment:.leading,spacing:2){
                    if let plan=displayPlan{
                        renderer(plan)
                        statusFooter
                    }else{
                        Spacer(minLength:0)
                        VStack(alignment:.leading,spacing:6){
                            Image(systemName:"square.grid.2x2.fill").font(.title3).foregroundStyle(.teal)
                            Text(entry.id==nil ? "选择组件和实例" : entry.canSync ? "首次同步" : "请重新选择").font(.headline)
                            Text(entry.message ?? "尚未收到该实例。点击一次同步其当前已保存版本。").font(.caption).foregroundStyle(.secondary).lineLimit(3)
                            if let id=entry.id,entry.canSync{
                                Button(intent:StageAndPublishIntent(instanceID:id,componentID:entry.componentID)){
                                    Label("同步一次",systemImage:"arrow.trianglehead.clockwise")
                                }.font(.system(size:12,weight:.medium)).buttonStyle(.borderedProminent)
                            }else{Text("长按 → 编辑小组件").font(.caption2).foregroundStyle(.secondary)}
                        }
                        Spacer(minLength:0)
                    }
                }
                .padding(systemMargins)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        .containerBackground(for:.widget){
            if material != .ordinary {Color.clear}
            else if let plan=displayPlan {ThemeColor.color(plan.background)}
            else {Color(uiColor:.secondarySystemBackground)}
        }
    }
}
enum DesktopGlassGate {
    static func effective(_ requested:DesktopMaterial)->DesktopMaterial {
        #if DEBUG && SUNWIDGET_GLASS_CANDIDATE && !targetEnvironment(simulator)
        let os=ProcessInfo.processInfo.operatingSystemVersion
        guard requested != .ordinary, os.majorVersion==27,os.minorVersion==3,os.patchVersion==0,
              Bundle.main.bundleIdentifier=="com.example.sunwidget.materialcandidate.20261226.widget",
              ProcessIdentity.widgetKind=="com.example.sunwidget.materialcandidate.20261226.render",
              let build=Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String,
              UserDefaults.standard.bool(forKey:"MaterialABIReady."+build),
              UserDefaults.standard.integer(forKey:"MaterialVerified."+build+"."+String(requested.rawValue))==requested.rawValue
        else{return .ordinary}
        return requested
        #else
        return .ordinary
        #endif
    }
}

struct HostRenderWidget:Widget{
    var requested:DesktopMaterial = .ordinary
    private var galleryPrefix:String {
        #if DEBUG && SUNWIDGET_GLASS_CANDIDATE
        if Bundle.main.bundleIdentifier=="com.example.sunwidget.materialcandidate.20261226.widget" &&
            ProcessIdentity.widgetKind=="com.example.sunwidget.materialcandidate.20261226.render" {
            return "验收版"
        }
        #endif
        return "SunWidget"
    }
    var body:some WidgetConfiguration{
        // Retain exact old kind and identifier for safe in-place migration.
        AppIntentConfiguration(kind:requested.kind(base:ProcessIdentity.widgetKind),intent:HostWidgetConfiguration.self,provider:HostTimelineProvider()){entry in HostEntryView(entry:entry,requested:requested)}
            .configurationDisplayName(Text(verbatim:galleryPrefix+" · "+requested.title))
            .description(Text(verbatim:requested == .ordinary ? "先选组件和实例。可用预设色或输入 #RRGGBB，单独改变这个桌面位置。":"先选组件和实例。保持系统图标外观不变；不支持时使用普通背景。"))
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
        HostRenderWidget(requested:.clear)
        HostRenderWidget(requested:.refractive)
        #else
        ConfigFileProbeWidget()
        #endif
        #endif
    }
}
