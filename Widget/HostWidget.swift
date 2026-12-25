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
    var plan:RenderPlan? {state?.plan ?? builtin}
}
struct HostTimelineProvider:AppIntentTimelineProvider {
    func placeholder(in context:Context)->HostEntry{.init()}
    private func entry(_ config:HostWidgetConfiguration)->HostEntry{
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
        if let c=current.plan?.composition,let refresh=CompositionClock.nextRefresh(c,after:current.date){
            // A public request, not an entitlement to exact-time reloads.
            return Timeline(entries:[current],policy:.after(refresh))
        }
        return Timeline(entries:[current],policy:.never)
    }
}
struct HostEntryView:View {
    let entry:HostEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var secondary:Color{
        guard let plan=entry.plan,renderingMode == .fullColor else{return .secondary}
        return ThemeColor.foreground(plan.background).opacity(0.80)
    }
    var body:some View{
        VStack(alignment:.leading,spacing:2){
            if let plan=entry.plan {
                NativeRenderView(plan:plan,mode:.widget,renderedAt:entry.date)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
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
                    Text("内置示例 · 只读").foregroundStyle(secondary).font(.system(size:8)).lineLimit(1)
                }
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
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        .containerBackground(for:.widget){
            if let plan=entry.plan {ThemeColor.color(plan.background)}
            else {Color(uiColor:.secondarySystemBackground)}
        }
    }
}
struct HostRenderWidget:Widget{
    var body:some WidgetConfiguration{
        // Retain exact old kind and identifier for safe in-place migration.
        AppIntentConfiguration(kind:ProcessIdentity.widgetKind,intent:HostWidgetConfiguration.self,provider:HostTimelineProvider()){entry in HostEntryView(entry:entry)}
            .configurationDisplayName("SunWidget")
            .description("先选组件，再选实例；已同步的实例与内置示例即刻显示。")
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
    }
}
@main struct HostWidgetBundle:WidgetBundle{
    var body:some Widget{
        HostRenderWidget()
        #if DEBUG
        ConfigFileProbeWidget()
        #endif
        #if DEBUG && SUNWIDGET_GLASS_B
        IndependentGlassProbeWidget<GlassControlVariant>()
        IndependentGlassProbeWidget<GlassEffectVariant>()
        IndependentGlassProbeWidget<GlassMaterialVariant>()
        #endif
    }
}
