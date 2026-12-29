import SwiftUI
import AppIntents
import Combine
import UniformTypeIdentifiers
import UIKit
import ImageIO

private enum HostTab: String, Hashable {
    case library, parameters, settings
}
// In the isolated DEBUG iOS Simulator only, choose a page for screenshot
// verification without UI automation. No physical-device build has this path.
private enum SimulatorPreviewSelection {
    static var page: String {
        #if DEBUG && targetEnvironment(simulator)
        let args=ProcessInfo.processInfo.arguments
        if args.contains("--preview-settings") {return "settings"}
        if args.contains("--preview-capabilities") {return "capabilities"}
        if args.contains("--preview-data") {return "data"}
        if args.contains("--preview-component-parameters") {return "component"}
        if args.contains("--preview-color") {return "color"}
        if args.contains("--preview-custom") {return "custom"}
        if args.contains("--preview-instance-parameters") {return "instance"}
        if args.contains("--preview-parameters") {return "global"}
        if args.contains("--preview-instance") {return "detail"}
        if args.contains("--preview-import") {return "import"}
        if args.contains("--preview-curated-template") {return "curated"}
        if args.contains("--preview-theme-gallery") {return "themeGallery"}
        #endif
        return ""
    }
}
private enum ParamScope: String, CaseIterable, Identifiable {
    case global, component, instance
    var id: String { rawValue }
    var title: String {
        switch self { case .global: "全局参数"; case .component: "此组件"; case .instance: "此组件参数" }
    }
    var description: String {
        switch self {
        case .global: "统一设置允许继承的属性。已单独设置的组件保持原值。"
        case .component: "选择组件并修改它的独立参数。"
        case .instance: "每个组件都有独立参数。需要另一组设置时，复制为新组件。"
        }
    }
}

private func chineseSource(_ s: ParameterSource) -> String {
    switch s { case .instance: "此组件参数"; case .component: "组件设置"; case .global: "通用设置"; case .schema: "默认值" }
}
private func chineseType(_ t: ParameterType) -> String {
    switch t { case .text: "文本"; case .number: "数字"; case .boolean: "开关"; case .option: "选项"; case .date: "日期"; case .color: "颜色" }
}
private let hostAccent = Color(red:0.13,green:0.37,blue:0.58)

// Shared App-only motion language. Reduce Motion disables our optional
// depth/scale/glide and feedback; system navigation/accessibility remains native.
// No WidgetKit animations, draw/capture loops, global implicit transactions, or
// per-scroll haptics here. Call feedback only on a confirmed discrete action.
enum AppMotion {
    static func selection(_ reduced:Bool)->Animation? {
        reduced ? nil : .smooth(duration:0.26,extraBounce:0.03)
    }
    static func navigation(_ reduced:Bool)->Animation? {
        reduced ? nil : .spring(response:0.44,dampingFraction:0.86,blendDuration:0.08)
    }
    static func press(_ reduced:Bool)->Animation? {
        reduced ? nil : .easeOut(duration:0.13)
    }
    static func release(_ reduced:Bool)->Animation? {
        reduced ? nil : .spring(response:0.32,dampingFraction:0.84)
    }
    @MainActor static func feedback(_ reduced:Bool,_ style:UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard !reduced else{return}
        UIImpactFeedbackGenerator(style:style).impactOccurred()
    }
}


private struct HostPageTitle: View {
    let title:String
    let subtitle:String
    @Environment(\.colorScheme) private var colorScheme
    private var titleInk:Color {
        colorScheme == .dark ? Color(red:0.79,green:0.86,blue:0.91) : Color(red:0.19,green:0.29,blue:0.36)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            // Use the built-in Chinese regular face directly; SF Rounded's
            // Chinese fallback looked almost like the old heavy black title.
            Text(title).font(.custom("PingFangSC-Regular",size:30,relativeTo:.largeTitle)).tracking(0.25)
                .foregroundStyle(titleInk).accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {Text(subtitle).font(.subheadline).foregroundStyle(.secondary)}
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
private func isWidePackage(_ p:ComponentPackage)->Bool {
    if p.template.kind == .rainWindow {return true}
    if let composition=p.template.composition {return composition.layout != .vertical && composition.layout != .petScene}
    guard let data=p.poster,
          let src=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
          let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
          let w=(props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
          let h=(props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,h>0 else{return false}
    return w/h>=1.4
}
// Host-only sample: WidgetKit provides the real size and margins at runtime.
@MainActor
struct HostCompositionSample:View {
    let plan:RenderPlan
    let logicalSize:CGSize
    var material:DesktopMaterial = .ordinary
    var customSurface:Bool = false
    var forceStill:Bool = false
    var refreshWeather:Bool = true
    @ObservedObject private var weather=HostWeatherPreview.shared
    @Environment(\.colorScheme) private var colorScheme
    var body:some View{
        let preference=PersonalGlassPolicy.ordinaryPreference(
            explicit:nil,component:plan.appearance?.material,personalThreeKinds:PersonalGlassDeployment.isThreeKindBuild)
        let color=DesktopSurfacePolicy.ordinaryColor(material:material,preference:preference,
            customColor:plan.appearance?.background,fullColor:true,dark:colorScheme == .dark)
        let displayPlan=plan.withDesktopBackground(color)
        let w=logicalSize.width,h=logicalSize.height
        Color.clear.aspectRatio(w/h,contentMode:.fit)
            .overlay{GeometryReader{g in
                let scale=min(g.size.width/w,g.size.height/h)
                NativeRenderView(plan:displayPlan,mode:displayPlan.composition?.media?.gif != nil && !forceStill ? .appPreview : .widget)
                    .environment(\.desktopNativeCanvas,true)
                    .environment(\.desktopArtworkFooterInset,0)
                    .environment(\.desktopMaterial,material)
                    .environment(\.desktopCustomSurface,color != nil || (material == .ordinary && customSurface))
                    .environment(\.desktopPetMotion,forceStill ? .still:(plan.appearance?.motion.motion ?? .automatic))
                    .environment(\.desktopVisualMotionAllowed,!forceStill)
                    .environment(\.desktopPetSelection,plan.appearance?.animal ?? .inherit)
                    .environment(\.desktopWeather,weather.reading(for:plan.activeWeatherStation))
                    .frame(width:w,height:h)
                    .background(material == .ordinary ? ThemeColor.color(displayPlan.background):Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius:24))
                    .scaleEffect(scale,anchor:.topLeading)
            }}
            .frame(maxWidth:w)
            .clipped()
            .allowsHitTesting(false)
            .task(id:refreshWeather ? plan.activeWeatherStation:nil){
                if refreshWeather,let station=plan.activeWeatherStation{await weather.refresh(station)}
            }
    }
}
private func hostSampleSize(wide:Bool)->CGSize{CGSize(width:wide ? 338:158,height:158)}

/// An App-only viewing size. Packages don't declare a desktop WidgetKit
/// family; "designed" therefore preserves the original square/wide inference.
/// Explicit S/M/L is a temporary inspection canvas, never a deployed size.
private enum LibraryPreviewFamily:String,CaseIterable,Identifiable,Hashable{
    case designed,small,medium,large
    var id:Self{self}
    var title:String{switch self{
        case .designed:"按设计尺寸"
        case .small:"小号"
        case .medium:"中号"
        case .large:"大号"
    }}
    func logicalSize(wide:Bool)->CGSize{switch self{
        case .designed:hostSampleSize(wide:wide)
        case .small:CGSize(width:158,height:158)
        case .medium:CGSize(width:338,height:158)
        case .large:CGSize(width:338,height:354)
    }}
}

// BEGIN_LIBRARY_MOTION_GEOMETRY
/// The presentation is driven by measured physical displacement, not scroll
/// index changes or springing each gesture event. This pure math is tested
/// against different families, viewports, cancellation and Reduce Motion.
private enum LibraryMotionGeometry {
    struct Transform {
        let scale:CGFloat
        let yaw:Double
        let x:CGFloat
        let y:CGFloat
        let opacity:Double
    }
    static func magnification(viewport:CGSize,maximumLogicalHeight:CGFloat)->CGFloat{
        max(0.40,min(viewport.width*0.88/338,500/338,viewport.height*0.48/max(158,maximumLogicalHeight)))
    }
    static func slotWidth(viewportWidth:CGFloat)->CGFloat{
        max(150,min(420,viewportWidth*0.76))
    }
    // In the accessible, untransformed deck each target owns its actual art
    // width. A fixed shorter stride overlaps two medium/large cards.
    static func slotWidth(viewportWidth:CGFloat,artWidth:CGFloat,reduced:Bool)->CGFloat{
        reduced ? artWidth:slotWidth(viewportWidth:viewportWidth)
    }
    static func endInset(viewportWidth:CGFloat,slotWidth:CGFloat)->CGFloat{
        max(0,(viewportWidth-slotWidth)/2)
    }
    static func spacing(reduced:Bool)->CGFloat{reduced ? 4:8}
    /// Absolute content offsets relative to the first centered card. With
    /// actual edge spacers the physical center lies at viewport/2+offset.
    static func accessibleOffset(index:Int,widths:[CGFloat],spacing:CGFloat)->CGFloat?{
        guard widths.indices.contains(index),widths.allSatisfy({$0.isFinite && $0>0}) else{return nil}
        if index==0{return 0}
        return widths[..<index].reduce(0,+)-widths[0]/2+widths[index]/2+CGFloat(index)*spacing
    }
    // Exhausted recovery always releases stale requests, but never makes a
    // guessed selection editable. A fresh user action can re-arm the retry.
    struct RecoveryOutcome {
        let requested:UUID?
        let exhausted:Bool
    }
    static func recoveryAfterTimeout(physical:UUID?,nearest:UUID?,order:[UUID])->RecoveryOutcome{
        let proven=physical.map{order.contains($0) && $0==nearest} ?? false
        return .init(requested:nil,exhausted:!proven)
    }
    static func canSnap(mounted:Bool,scrolling:Bool,requested:UUID?,physical:UUID?,
                        nearest:UUID?,order:[UUID],exhausted:Bool)->Bool{
        mounted && !scrolling && requested==nil && physical==nil && !exhausted
            && (nearest.map{order.contains($0)} ?? false)
    }
    static func canEdit(mounted:Bool,scrolling:Bool,requested:UUID?,selection:UUID?,physical:UUID?,nearest:UUID?)->Bool{
        mounted && !scrolling && requested==nil && selection != nil && physical==selection && nearest==selection
    }
    static func transform(raw:CGFloat,stride:CGFloat,artWidth:CGFloat,
                          neighboringWidth:CGFloat,viewportWidth:CGFloat,reduced:Bool)->Transform{
        // Accessible mode is a plain scroll: no parallax, perspective or
        // scale, including no hidden center-compression translation.
        guard !reduced else{return Transform(scale:1,yaw:0,x:0,y:0,opacity:1)}
        let distance=max(-1.25,min(1.25,raw))
        let progress=min(1,abs(distance))
        let projected=artWidth*0.86*0.961
        // A medium center nearly fills the viewport. Let its neighbor just
        // peek behind it; avoid crushing the smaller card or rotating it 43°.
        let overlap=min(24,max(0,(neighboringWidth-viewportWidth*0.64)*0.24))
        let desired=neighboringWidth/2+projected/2+8-overlap
        let inward=max(0,stride-desired)
        return Transform(scale:1-0.14*progress,
                         yaw:-Double(distance.sign == .minus ? -progress:progress)*16,
                         x:-distance*inward,y:progress*12,opacity:1-0.10*Double(progress))
    }
    static func focusAfterDeletion(removed:UUID,previous:UUID?,old:[UUID],remaining:[UUID])->UUID?{
        if let previous,remaining.contains(previous){return previous}
        guard !remaining.isEmpty else{return nil}
        if let index=old.firstIndex(of:removed){
            // Prefer the next surviving card by old order, then the former
            // left neighbor. Filtering/sorting can change on deletion.
            if index+1<old.count,let next=old[(index+1)...].first(where:remaining.contains){return next}
            if index>0,let prior=old[..<index].reversed().first(where:remaining.contains){return prior}
        }
        return remaining.first
    }
}
// END_LIBRARY_MOTION_GEOMETRY
private enum LibraryFilter:String,CaseIterable,Identifiable {
    case all,small,medium
    var id:String{rawValue}
    var title:String{switch self{case .all:"全部";case .small:"方形";case .medium:"横向"}}
}
@MainActor
private struct PackageThumb: View {
    @ObservedObject var store:HostStore
    let package:ComponentPackage
    var instanceID:UUID? = nil
    var size:CGFloat = 66
    @Environment(\.colorScheme) private var colorScheme
    var body:some View {
        let wide=isWidePackage(package)
        ZStack {
            RoundedRectangle(cornerRadius:12).fill(Color(uiColor:.secondarySystemGroupedBackground))
            if let i=instanceID ?? store.instances.first(where:{$0.packageID==package.id})?.id,
               let plan=store.renderPlan(for:i) {
                // Lay out at the renderer's real logical widget dimensions,
                // then downscale the entire resolved card. Text participates in
                // the same scale, so a small preview cannot clip its layout.
                if plan.kind == .composition || plan.weatherStation != nil || NativePetSpecies.legacyPoster(plan.poster) != nil {
                    HostCompositionSample(plan:thumbnailPlan(plan),logicalSize:hostSampleSize(wide:wide),forceStill:true)
                        .frame(width:size)
                } else {
                let preference=PersonalGlassPolicy.ordinaryPreference(explicit:nil,component:plan.appearance?.material,
                    personalThreeKinds:PersonalGlassDeployment.isThreeKindBuild)
                let color=DesktopSurfacePolicy.ordinaryColor(material:.ordinary,preference:preference,
                    customColor:plan.appearance?.background,fullColor:true,dark:colorScheme == .dark)
                NativeRenderView(plan:thumbnailPlan(plan).withDesktopBackground(color),mode:.appPreview)
                    .environment(\.desktopCustomSurface,color != nil)
                    .environment(\.desktopVisualMotionAllowed,false)
                    .frame(width:wide ? 316:158,height:158)
                    .scaleEffect(size/(wide ? 316:158))
                    .frame(width:size,height:wide ? size/2:size)
                    .clipShape(RoundedRectangle(cornerRadius:8))
                }
            } else {Image(systemName:"square.dashed").foregroundStyle(.secondary)}
        }.frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:12)).accessibilityHidden(true)
    }
    // A single-frame preview uses the same real resolved scene but does not
    // run every thumbnail clock. Never publish or persist this display copy.
    private func thumbnailPlan(_ p:RenderPlan)->RenderPlan {
        RenderPlan(schemaVersion:p.schemaVersion,instanceID:p.instanceID,packageID:p.packageID,packageVersion:p.packageVersion,
                   publicationID:p.publicationID,revision:p.revision,createdAt:p.createdAt,instanceName:p.instanceName,packageName:p.packageName,
                   title:p.title,metric:p.metric,subtitle:p.subtitle,footer:p.footer,accent:p.accent,background:p.background,
                   kind:p.kind,intensity:p.intensity,animationRequested:false,frames:p.frames,poster:p.poster,composition:p.composition,appearance:p.appearance,legacyPackageID:p.legacyPackageID,weatherStation:p.weatherStation)
    }
}
@MainActor
private struct PackageChooser: View {
    @ObservedObject var store:HostStore
    let selected:UUID?
    let onSelect:(UUID)->Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body:some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing:12) {
                ForEach(store.packages) { p in
                    let active=selected==p.id
                    Button {withAnimation(reducedMotion ? nil:.smooth(duration:0.24)){onSelect(p.id)}} label:{
                        VStack(alignment:.leading,spacing:7) {
                            PackageThumb(store:store,package:p,size:104)
                            Text(p.name).font(.footnote.weight(active ? .semibold:.medium)).lineLimit(1)
                                .foregroundStyle(active ? hostAccent:.primary)
                            Text("独立组件").font(.caption2).foregroundStyle(.secondary)
                        }.padding(8).frame(width:124,alignment:.leading)
                            .background(.background,in:RoundedRectangle(cornerRadius:18))
                            .overlay(alignment:.topTrailing){if active{Image(systemName:"checkmark.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white,hostAccent).padding(4)}}
                            .overlay{RoundedRectangle(cornerRadius:18).strokeBorder(active ? hostAccent.opacity(0.8):Color.clear,lineWidth:1.5)}
                    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[]).id(p.id)
                }
                }.padding(.vertical,3)
            }.scrollIndicators(.hidden)
            .onAppear {if let selected {proxy.scrollTo(selected,anchor:.center)}}
            .onChange(of:selected){_,id in
                if let id{withAnimation(reducedMotion ? nil:.smooth(duration:0.22)){proxy.scrollTo(id,anchor:.center)}}
            }
        }
    }
}

private extension View {
    func hostPanel(_ radius: CGFloat = 22) -> some View {
        self.padding(16).background(.background, in: RoundedRectangle(cornerRadius:radius,style:.continuous))
    }
    func hostCommitInteraction(_ active:Bool)->some View{
        self.disabled(active).interactiveDismissDisabled(active)
            .overlay(alignment:.topTrailing){if active{ProgressView().padding(12).accessibilityLabel("正在处理本机组件")}}
    }
    func hostPageBackground() -> some View {
        self.background {
            ZStack {
                Color(uiColor:.systemGroupedBackground)
                LinearGradient(colors:[Color(red:0.91,green:0.86,blue:0.80).opacity(0.19),Color(red:0.63,green:0.80,blue:0.94).opacity(0.18),Color.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
            }.ignoresSafeArea()
        }
    }
}

@MainActor
struct HostUI: View {
    @ObservedObject var store: HostStore
    @State private var openedComponent:UUID?
    @State private var linkPresented=false
    @State private var tab: HostTab = ["global","instance","component","custom","color"].contains(SimulatorPreviewSelection.page) ? .parameters : (["settings","capabilities","data"].contains(SimulatorPreviewSelection.page) ? .settings:.library)
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body: some View {
        Group{
        if !store.hasLoaded{
            VStack(spacing:16){
                if store.isRefreshing || store.error==nil {ProgressView("正在加载本机组件…")}
                else{ContentUnavailableView("暂时无法加载组件",systemImage:"exclamationmark.triangle",description:Text(store.error ?? "请重试"))}
                if !store.isRefreshing && store.error != nil{Button("重新加载"){Task{await store.refresh()}}.buttonStyle(.glassProminent)}
            }.frame(maxWidth:.infinity,maxHeight:.infinity).hostPageBackground()
        }else{
        TabView(selection:$tab) {
            NavigationStack { LibraryPage(store:store) }
                .tabItem { Label("组件",systemImage:"square.grid.2x2") }.tag(HostTab.library)
            NavigationStack { ParameterCenterPage(store:store) }
                .tabItem { Label("参数",systemImage:"slider.horizontal.3") }.tag(HostTab.parameters)
            NavigationStack { SettingsPage(store:store) }
                .tabItem { Label("设置",systemImage:"gearshape") }.tag(HostTab.settings)
        }
        .tint(hostAccent)
        // Keep the system's compact, continuously selecting Liquid Glass
        // tab bar; no duplicate custom dock and no global view animation.
        .tabBarMinimizeBehavior(.never)
        .onChange(of:tab){_,_ in AppMotion.feedback(reducedMotion)}
        .disabled(store.isCommitting)
        .overlay(alignment:.topTrailing){if store.isCommitting{ProgressView().padding(12).accessibilityLabel("正在保存本机组件")}}
        }
        }
        .onOpenURL{url in
            guard url.scheme==ProcessIdentity.hostBundleID,url.host=="component",let id=UUID(uuidString:String(url.path.dropFirst())) else{return}
            openedComponent=id
            if store.hasLoaded{linkPresented=store.instances.contains(where:{$0.id==id})}
        }
        .onChange(of:store.hasLoaded){_,loaded in
            if loaded,let id=openedComponent{linkPresented=store.instances.contains(where:{$0.id==id})}
        }
        .sheet(isPresented:$linkPresented){if let id=openedComponent{NavigationStack{InstanceDetailPage(store:store,instanceID:id)}}}
        .onReceive(NotificationCenter.default.publisher(for:.widgetHostPublicationChanged).receive(on:DispatchQueue.main)){_ in Task{await store.refresh()}}
    }
}

private enum LibrarySort:String,CaseIterable,Identifiable{
    case featuredFirst,recent,name,size
    var id:Self{self}
    var title:String{switch self{
        case .featuredFirst:return "内置优先"
        case .recent:return "最近添加"
        case .name:return "名称排序"
        case .size:return "按尺寸"
    }}
}

private let componentDeletionMessage = "删除会先发送安全墓碑，再移除本机定义和私人配置。若本地共享无法发送则保留原组件。iOS 可能暂存已归档画面；请移除桌面旧组件，扩展完成清理后记录实际回执。"
private struct LibraryConfirmedTarget{
    let package:ComponentPackage
    let owner:HostCommandOwner
    var name:String{package.name}
}
private let featuredResetMessage = "恢复此内置组件的默认声明、外观与自定义参数。保留当前名称、原桌面身份、本机月薪、班表、已选城市及全局值；不影响其他组件。"

private enum LibraryDragEvent {
    case began(CGPoint), moved(CGPoint), ended(CGPoint), cancelled
}

/// Dedicated transparent UIKit touch surface for self-made cards. The
/// native tap and long press share the same hit area; a swipe before the hold
/// threshold lets the ancestor UIScrollView pan win normally.
private struct LibraryHoldDrag:UIViewRepresentable{
    let onTap:()->Void
    let onEvent:(LibraryDragEvent)->Void
    func makeCoordinator()->Coordinator{Coordinator(self)}
    func makeUIView(context:Context)->UIView{
        let surface=UIView()
        surface.backgroundColor = .clear
        surface.isAccessibilityElement=false
        surface.accessibilityElementsHidden=true
        let hold=UILongPressGestureRecognizer(target:context.coordinator,action:#selector(Coordinator.hold(_:)))
        hold.minimumPressDuration=0.38;hold.allowableMovement=10 // pan wins if movement starts before the hold
        hold.numberOfTouchesRequired=1
        hold.cancelsTouchesInView=true
        let tap=UITapGestureRecognizer(target:context.coordinator,action:#selector(Coordinator.tap(_:)))
        tap.require(toFail:hold)
        surface.addGestureRecognizer(hold);surface.addGestureRecognizer(tap)
        return surface
    }
    func updateUIView(_ uiView:UIView,context:Context){context.coordinator.owner=self}
    final class Coordinator:NSObject{
        var owner:LibraryHoldDrag
        init(_ owner:LibraryHoldDrag){self.owner=owner}
        @objc func tap(_ gesture:UITapGestureRecognizer){if gesture.state == .ended{owner.onTap()}}
        @objc func hold(_ gesture:UILongPressGestureRecognizer){
            let point=gesture.location(in:nil)
            switch gesture.state{
            case .began:owner.onEvent(.began(point))
            case .changed:owner.onEvent(.moved(point))
            case .ended:owner.onEvent(.ended(point))
            case .cancelled,.failed:owner.onEvent(.cancelled)
            default:break
            }
        }
    }
}
private struct LibraryDeckMount:Equatable{
    let epoch:UUID
    let order:[UUID]
    let preview:LibraryPreviewFamily
}
private struct LibraryDeckIdentity:Hashable{
    let order:[UUID]
    let preview:LibraryPreviewFamily
}
private struct LibraryDeleteDrag {
    let id:UUID
    let name:String
    // Snapshot the actual ordered set, not an index or just membership.
    let order:[UUID]
    let filter:LibraryFilter
    let sort:LibrarySort
    let search:String
    let preview:LibraryPreviewFamily
    let logicalSize:CGSize
    var point:CGPoint
    let origin:CGPoint
    var movedAway=false
    var overTarget:Bool
}

private struct LibraryManageEntry:Identifiable {let id=UUID();let initial:UUID?}
private struct FrozenLibrarySelection:Identifiable {let id=UUID();let owners:[HostCommandOwner]}

@MainActor
private struct LibraryManageSheet:View {
    @ObservedObject var store:HostStore
    @Environment(\.dismiss) private var dismiss
    @State private var selected:Set<UUID>
    @State private var confirm:FrozenLibrarySelection?
    @State private var resultMessage:String?
    @State private var busy=false
    let finished:(String)->Void
    init(store:HostStore,initial:UUID?,finished:@escaping(String)->Void) {
        self.store=store;self.finished=finished
        _selected=State(initialValue:initial.map{[$0]} ?? [])
    }
    // One coherent grid, independent of the search field on the main shelf.
    private var packages:[ComponentPackage]{store.packages}
    private var custom:Set<UUID>{Set(packages.filter{!store.isFeatured(packageID:$0.id)}.map(\.id))}
    private var chosen:Set<UUID>{selected.intersection(custom)}
    private func prepare(){
        let targets=packages.filter{chosen.contains($0.id)}
        let owners=targets.compactMap{store.confirmedOwner(for:$0)}
        guard !owners.isEmpty,owners.count==targets.count else{resultMessage="组件已变化，请重新选择。";return}
        confirm = .init(owners:owners)
    }
    private func execute(_ selection:FrozenLibrarySelection){
        guard !busy else{return};busy=true
        Task{@MainActor in
            defer{busy=false}
            do{
                let result=try await store.deleteSelection(selection.owners)
                selected.subtract(result.removed)
                let summary="已删除 \(result.removed.count) 个自建组件。"
                if let failure=result.failure{
                    let name=selection.owners.first{$0.packageID==result.stoppedAt}?.packageName ?? "组件"
                    resultMessage=summary+"「"+name+"」未删除："+failure+"。其余未处理项已保留。"
                    if let warning=result.cleanupWarnings.first{resultMessage=(resultMessage ?? "")+" "+warning}
                }else{
                    finished(summary+(result.cleanupWarnings.first.map{" "+$0} ?? ""));dismiss()
                }
            }catch{resultMessage="没有删除任何组件。"+error.localizedDescription}
        }
    }
    var body:some View {
        NavigationStack{
            VStack(alignment:.leading,spacing:10){
                HStack {
                    Text("横划勾选，竖划浏览").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button(chosen==custom && !custom.isEmpty ? "取消全选":"全选自建"){
                        selected = chosen==custom ? []:custom;resultMessage=nil
                    }.disabled(custom.isEmpty || busy).accessibilityIdentifier("bulk.selectAll")
                }.padding(.horizontal,20)
                if let message=resultMessage{
                    Text(message).font(.footnote).foregroundStyle(.primary).padding(.horizontal,20)
                        .accessibilityIdentifier("bulk.result")
                }
                LibrarySelectionGrid(store:store,packages:packages,selected:$selected)
                    .disabled(busy)
                HStack{
                    Text(busy ? "正在删除…" : "已选 \(chosen.count) 个").font(.callout).monospacedDigit()
                        .accessibilityIdentifier("bulk.count")
                    Spacer()
                    Button(role:.destructive,action:prepare){Label("删除",systemImage:"trash")}
                        .buttonStyle(.borderedProminent).tint(.red).disabled(busy || chosen.isEmpty)
                        .accessibilityIdentifier("bulk.delete")
                }.padding(.horizontal,20).padding(.vertical,10)
            }
            .navigationTitle("管理组件").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}.disabled(busy).accessibilityIdentifier("bulk.cancel")}}
            .interactiveDismissDisabled(busy)
            .confirmationDialog("删除所选自建组件？",isPresented:Binding(get:{confirm != nil},set:{if !$0{confirm=nil}}),
                                titleVisibility:.visible,presenting:confirm){plan in
                Button("确认删除 \(plan.owners.count) 个",role:.destructive){execute(plan)}
                Button("取消",role:.cancel){}
            }message:{plan in
                let names=plan.owners.prefix(3).compactMap(\.packageName).joined(separator:"、")
                Text(names+(plan.owners.count>3 ? " 等 \(plan.owners.count) 项":"")+"。内置精选和其他组件不会删除。")
            }
        }
    }
}

// Native vertical scrolling and horizontal selection have separate recognizers.
// UIHostingConfiguration reuses actual widget thumbnails; selection never changes a package.
@MainActor
private struct LibrarySelectionGrid:UIViewRepresentable{
    let store:HostStore
    let packages:[ComponentPackage]
    @Binding var selected:Set<UUID>
    func makeCoordinator()->Coordinator{Coordinator(self)}
    func makeUIView(context:Context)->UICollectionView{
        let layout=UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing=8;layout.minimumLineSpacing=10
        layout.sectionInset=UIEdgeInsets(top:6,left:16,bottom:16,right:16)
        let v=UICollectionView(frame:.zero,collectionViewLayout:layout)
        v.backgroundColor = .clear;v.alwaysBounceVertical=true
        v.register(UICollectionViewCell.self,forCellWithReuseIdentifier:"cell")
        let c=context.coordinator;v.dataSource=c;v.delegate=c;c.view=v
        let pan=UIPanGestureRecognizer(target:c,action:#selector(Coordinator.sweep(_:)))
        pan.maximumNumberOfTouches=1;pan.delegate=c;v.addGestureRecognizer(pan)
        v.panGestureRecognizer.require(toFail:pan)
        v.accessibilityIdentifier="bulk.grid"
        return v
    }
    func updateUIView(_ view:UICollectionView,context:Context){
        let c=context.coordinator
        let changed=c.owner.packages.map(\.id) != packages.map(\.id) || c.owner.packages.map(\.version) != packages.map(\.version)
        c.owner=self
        if changed{c.finishSweep();view.reloadData()}else{c.updateVisible()}
    }
    static func dismantleUIView(_ u:UICollectionView,coordinator:Coordinator){coordinator.finishSweep()}
    @MainActor final class Coordinator:NSObject,UICollectionViewDelegateFlowLayout,UICollectionViewDataSource,UIGestureRecognizerDelegate{
        var owner:LibrarySelectionGrid;weak var view:UICollectionView?
        private var mode:Bool?,lastTouch:CGPoint?,visited=Set<UUID>()
        private var scrollTimer:Timer?,lastScreenPoint:CGPoint?
        init(_ owner:LibrarySelectionGrid){self.owner=owner}
        func collectionView(_ cv:UICollectionView,numberOfItemsInSection s:Int)->Int{owner.packages.count}
        func collectionView(_ cv:UICollectionView,layout:UICollectionViewLayout,sizeForItemAt path:IndexPath)->CGSize{
            let cols:CGFloat=cv.traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 2:(cv.bounds.width<320 ? 2:3)
            return CGSize(width:floor((cv.bounds.width-32-(cols-1)*8)/cols),height:cv.traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 132:110)
        }
        func collectionView(_ cv:UICollectionView,cellForItemAt path:IndexPath)->UICollectionViewCell{
            let cell=cv.dequeueReusableCell(withReuseIdentifier:"cell",for:path)
            configure(cell,path);return cell
        }
        func configure(_ cell:UICollectionViewCell,_ path:IndexPath){
            guard owner.packages.indices.contains(path.item) else{return}
            let p=owner.packages[path.item],built=owner.store.isFeatured(packageID:p.id),on=owner.selected.contains(p.id)
            let sig=p.id.uuidString+"|"+String(p.version)+(on ? "+":"-")
            if cell.accessibilityValue != nil,cell.layer.name==sig{return};cell.layer.name=sig
            let host=owner.store
            cell.contentConfiguration=UIHostingConfiguration{
                VStack(spacing:3){
                    ZStack(alignment:.topTrailing){
                        PackageThumb(store:host,package:p,size:62)
                        Image(systemName:built ? "lock.fill":on ? "checkmark.circle.fill":"circle")
                            .font(.system(size:17,weight:.semibold)).symbolRenderingMode(.palette)
                            .foregroundStyle(built ? Color.secondary:on ? Color.accentColor:Color.secondary,Color(uiColor:.systemBackground))
                            .background(Circle().fill(Color(uiColor:.systemBackground)))
                            .offset(x:5,y:-2)
                    }
                    Text(p.name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }.margins(.all,2)
            cell.isAccessibilityElement=true;cell.accessibilityLabel=p.name;cell.accessibilityValue=built ? "内置精选，不可选择":on ? "已选":"未选"
            cell.accessibilityTraits=built ? [.notEnabled]:on ? [.button,.selected]:[.button]
            cell.accessibilityIdentifier="bulk.card."+p.name
        }
        func updateVisible(){guard let v=view else{return};for p in v.indexPathsForVisibleItems{if let cell=v.cellForItem(at:p){configure(cell,p)}}}
        func collectionView(_ cv:UICollectionView,didSelectItemAt path:IndexPath){
            cv.deselectItem(at:path,animated:false)
            guard owner.packages.indices.contains(path.item) else{return}
            let id=owner.packages[path.item].id
            guard !owner.store.isFeatured(packageID:id) else{return}
            if owner.selected.contains(id){owner.selected.remove(id)}else{owner.selected.insert(id)}
        }
        func gestureRecognizerShouldBegin(_ g:UIGestureRecognizer)->Bool{
            guard let pan=g as? UIPanGestureRecognizer,let v=view else{return false}
            let velocity=pan.velocity(in:v),point=pan.location(in:v),delta=pan.translation(in:v)
            let initial=CGPoint(x:point.x-delta.x,y:point.y-delta.y)
            guard abs(velocity.x)>1.15*abs(velocity.y),let i=v.indexPathForItem(at:initial)?.item,
                  owner.packages.indices.contains(i),!owner.store.isFeatured(packageID:owner.packages[i].id) else{return false}
            return true
        }
        func follow(_ point:CGPoint){
            guard let mode,let v=view else{return}
            let start=lastTouch ?? point,dx=point.x-start.x,dy=point.y-start.y
            // Test the actual travelled segment. Jumping to another row must not
            // select unrelated cells just because their model indices fall in between.
            let steps=max(1,Int(ceil(hypot(dx,dy)/7)))
            var ids=owner.selected
            for step in 0...steps{
                let t=CGFloat(step)/CGFloat(steps)
                guard let i=v.indexPathForItem(at:CGPoint(x:start.x+t*dx,y:start.y+t*dy))?.item,
                      owner.packages.indices.contains(i) else{continue}
                let id=owner.packages[i].id
                if !owner.store.isFeatured(packageID:id),visited.insert(id).inserted{if mode{ids.insert(id)}else{ids.remove(id)}}
            }
            lastTouch=point;if ids != owner.selected{owner.selected=ids}
        }
        func finishSweep(){scrollTimer?.invalidate();scrollTimer=nil;mode=nil;lastTouch=nil;visited.removeAll();lastScreenPoint=nil}
        @objc func sweep(_ pan:UIPanGestureRecognizer){
            guard let v=view else{return}
            let point=pan.location(in:v)
            switch pan.state{
            case .began:
                finishSweep()
                let d=pan.translation(in:v)
                guard let i=v.indexPathForItem(at:CGPoint(x:point.x-d.x,y:point.y-d.y))?.item,owner.packages.indices.contains(i) else{return}
                mode = !owner.selected.contains(owner.packages[i].id);follow(CGPoint(x:point.x-d.x,y:point.y-d.y))
                let timer=Timer(timeInterval:0.04,target:self,selector:#selector(edgeScroll),userInfo:nil,repeats:true)
                RunLoop.main.add(timer,forMode:.common);scrollTimer=timer
                fallthrough
            case .changed:
                lastScreenPoint=v.convert(point,to:nil)
                follow(point)
            case .ended:
                follow(point);finishSweep()
            default:finishSweep()
            }
        }
        @objc func edgeScroll(){
            guard let v=view,let point=lastScreenPoint,mode != nil else{return}
            let p=v.convert(point,from:nil),y=p.y-v.bounds.minY,h=v.bounds.height
            let delta:CGFloat=y<40 ? -7:y>h-40 ? 7:0
            let maxY=max(-v.adjustedContentInset.top,v.contentSize.height-h+v.adjustedContentInset.bottom)
            let pos=min(maxY,max(-v.adjustedContentInset.top,v.contentOffset.y+delta))
            guard delta != 0,pos != v.contentOffset.y else{return}
            v.setContentOffset(CGPoint(x:v.contentOffset.x,y:pos),animated:false)
            let new=v.convert(point,from:nil)
            follow(CGPoint(x:new.x,y:max(v.bounds.minY+4,min(v.bounds.maxY-4,new.y))))
        }
    }
}

@MainActor
private struct LibraryPage:View{
    @ObservedObject var store:HostStore
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.colorScheme) private var shelfScheme
    private var shelfControlInk:Color{
        shelfScheme == .dark ? Color(red:0.62,green:0.79,blue:0.93):hostAccent
    }
    @State private var search=""
    @State private var grid=false
    @State private var centeredID:UUID?
    @State private var deckMoving=true
    // Only the currently mounted, actually measured carousel may publish
    // focus or interaction state back into this owner.
    @State private var activeDeckMount:LibraryDeckMount?
    @State private var openedPackageID:UUID?
    // Only the optional grid has a stable, genuinely rendered zoom source.
    // The scroll deck retains native push: physical touch takes priority.
    @Namespace private var editZoom
    @State private var zoomOpenID:UUID?
    @State private var previewFamily:LibraryPreviewFamily = .designed
    @FocusState private var searching:Bool
    @State private var showAdd=["import","curated","themeGallery"].contains(SimulatorPreviewSelection.page)
    @State private var previewDetail=false
    @State private var filter:LibraryFilter = .all
    @State private var sort:LibrarySort = .featuredFirst
    @State private var pendingCreation:(packageID:UUID,advanced:Bool)?
    @State private var newEditor:ComponentPackage?
    @State private var createdInstanceID:UUID?
    @State private var notice:String?
    @State private var noticeCreatedID:UUID?
    @State private var dragging:LibraryDeleteDrag?
    @State private var management:LibraryManageEntry?
    @State private var pendingDeletion:LibraryConfirmedTarget?
    @State private var deletionPresented=false
    @State private var pendingReset:LibraryConfirmedTarget?
    @State private var resetPresented=false
    @Environment(\.scenePhase) private var scenePhase
    private let top="library-list-top"

    init(store:HostStore){
        self.store=store
        _centeredID=State(initialValue:store.featuredComponents.first?.id ?? store.packages.last?.id)
        _deckMoving=State(initialValue:!store.packages.isEmpty)
    }
    // The fixed featured identities already live in the actual package list.
    // The defensive unique intersection never renders a second copy of them.
    private var allPackages:[ComponentPackage]{
        var seen=Set<UUID>()
        return (store.featuredComponents+store.packages).filter{seen.insert($0.id).inserted}
    }
    private var visiblePackages:[ComponentPackage]{
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        let matching=allPackages.filter{p in
            (q.isEmpty || (p.name+" "+p.summary).localizedCaseInsensitiveContains(q)) &&
            (filter == .all || (filter == .medium ? isWidePackage(p):!isWidePackage(p)))
        }
        func byName(_ a:ComponentPackage,_ b:ComponentPackage)->Bool{
            let cmp=a.name.localizedStandardCompare(b.name)
            return cmp == .orderedSame ? a.id.uuidString<b.id.uuidString:cmp == .orderedAscending
        }
        switch sort{
        case .featuredFirst:
            let builtins=matching.filter{store.isFeatured(packageID:$0.id)}
            let custom=matching.filter{!store.isFeatured(packageID:$0.id)}
            return builtins+Array(custom.reversed())
        case .recent:return Array(matching.reversed())
        case .name:return matching.sorted(by:byName)
        case .size:return matching.sorted{a,b in
            let aw=isWidePackage(a),bw=isWidePackage(b)
            return aw==bw ? byName(a,b):!aw
        }
        }
    }
    private var visibleIDs:[UUID]{visiblePackages.map(\.id)}
    private var deckMounted:Bool{activeDeckMount?.order==visibleIDs && activeDeckMount?.preview==previewFamily}
    private var transitionAnimation:Animation?{AppMotion.selection(reducedMotion)}
    private func normalizeFocus(){
        let ids=visibleIDs
        if let centeredID,ids.contains(centeredID){return}
        centeredID=ids.first
        deckMoving = !grid && !ids.isEmpty
    }
    // Side-card navigation is driven by the child scroll proxy, not by
    // changing a selected flag and hoping that SwiftUI scrolls to it.
    // A single visible management action at a time; do not present a
    // second dialog or start another navigation from an old action closure.
    private var libraryDialogIdle:Bool{
        management==nil && !store.isCommitting && !deletionPresented && !resetPresented && pendingDeletion==nil && pendingReset==nil &&
        !showAdd && pendingCreation==nil && newEditor==nil && openedPackageID==nil &&
        !previewDetail && scenePhase == .active
    }
    private func prepareFlowNavigation(){
        guard dragging==nil,libraryDialogIdle else{return}
        searching=false
        zoomOpenID=nil
        deckMoving=true
    }
    private func open(_ p:ComponentPackage){
        guard dragging==nil,libraryDialogIdle,visibleIDs.contains(p.id),
              store.package(for:p.id) != nil,grid || (deckMounted && !deckMoving && centeredID==p.id) else{return}
        searching=false
        // The continuous deck always uses the reliable system push. Zoom
        // is reserved for the grid's real, untransformed artwork.
        let hasArtwork=store.instances.first(where:{$0.packageID==p.id})
            .flatMap{store.renderPlan(for:$0.id)} != nil
        zoomOpenID = grid && !reducedMotion && previewFamily == .designed && hasArtwork ? p.id:nil
        AppMotion.feedback(reducedMotion)
        openedPackageID=p.id
    }
    private var focusedStyle:LibraryEdition?{
        guard let id=centeredID,let p=store.package(for:id) else{return nil}
        return LibraryEdition(package:p,store:store)
    }
    private var shelfCount:String{
        let total=allPackages.count,featured=allPackages.filter{store.isFeatured(packageID:$0.id)}.count
        let own=total-featured
        return own>0 ? "\(featured) 款内置 · \(own) 款自建" : (featured>0 ? "\(featured) 款内置组件" : "")
    }
    // All drag calculations and the displayed target use one global space.
    // Keeping the target in an overlay avoids resizing or snapping the deck.
    private func deleteTarget(_ viewport:CGRect)->CGRect{
        CGRect(x:viewport.minX+18,y:max(viewport.minY,viewport.maxY-84),
               width:max(0,viewport.width-36),height:68)
    }
    private func dismissDrag(){
        withAnimation(AppMotion.release(reducedMotion)){dragging=nil}
    }
    private func actionTarget(_ p:ComponentPackage,featured:Bool)->ComponentPackage?{
        // Carousel callers also verify the actual physical center in the
        // child; grid callers carry the explicit named row's UUID.
        guard dragging==nil,libraryDialogIdle,visibleIDs.contains(p.id),
              grid || (deckMounted && !deckMoving && centeredID==p.id),
              store.isFeatured(packageID:p.id)==featured,
              let live=store.package(for:p.id) else{return nil}
        return live
    }
    private func askDelete(_ p:ComponentPackage){
        guard let live=actionTarget(p,featured:false),let owner=store.confirmedOwner(for:live) else{return}
        pendingDeletion = .init(package:live,owner:owner)
        deletionPresented=true
    }
    private func confirmDeletion(_ target:LibraryConfirmedTarget){
        let p=target.package
        // The dialog explicitly names a live identity. If a different
        // name/state appears before confirmation, don't commit old intent.
        guard !store.isFeatured(packageID:p.id),let live=store.package(for:p.id),
              live.id==p.id,live.name==p.name,live.version==p.version,
              store.instances.contains(where:{$0.id==target.owner.instanceID && $0.packageID==p.id}) else{
            store.error="组件已变化或不可删除，请返回组件库重新确认。";return
        }
        let oldOrder=visibleIDs,previous=centeredID
        guard !store.isCommitting else{return}
        Task{do{
            try await store.deletePackage(live.id,expectedOwner:target.owner)
            // Commit only after the existing tombstone/deletion succeeded.
            // A failed send retains the original component and focus.
            let remaining=visibleIDs
            zoomOpenID=nil
            centeredID=LibraryMotionGeometry.focusAfterDeletion(removed:live.id,previous:previous,old:oldOrder,remaining:remaining)
            deckMoving = !grid && !remaining.isEmpty
            if let mount=activeDeckMount,mount.order != remaining{activeDeckMount=nil}
            noticeCreatedID=nil
            notice="已删除「"+live.name+"」。"
            AppMotion.feedback(reducedMotion,.medium)
        }catch{store.error=error.localizedDescription}}
    }
    private func askReset(_ p:ComponentPackage){
        guard let live=actionTarget(p,featured:true),let owner=store.confirmedOwner(for:live) else{return}
        pendingReset = .init(package:live,owner:owner);resetPresented=true
    }
    private func confirmReset(_ target:LibraryConfirmedTarget){
        let p=target.package
        guard store.isFeatured(packageID:p.id),let live=store.package(for:p.id),
              live.id==p.id,live.name==p.name,live.version==p.version,
              store.instances.contains(where:{$0.id==target.owner.instanceID && $0.packageID==p.id}) else{
            store.error="组件已变化或不可重置，请返回组件库重新确认。";return
        }
        guard !store.isCommitting else{return}
        Task{do{try await store.resetFeatured(packageID:live.id,expectedOwner:target.owner)}catch{store.error=error.localizedDescription}}
    }
    private func validDrag(_ drag:LibraryDeleteDrag)->Bool{
        // Re-check on every event so a data refresh or a second touch
        // cannot race a delayed SwiftUI onChange cancellation callback.
        libraryDialogIdle && !grid && deckMounted && !deckMoving && centeredID==drag.id &&
        visibleIDs==drag.order && filter==drag.filter && sort==drag.sort && search==drag.search &&
        previewFamily==drag.preview &&
        !store.isFeatured(packageID:drag.id) && store.package(for:drag.id)?.name==drag.name
    }
    private func handleDrag(_ p:ComponentPackage,event:LibraryDragEvent,viewport:CGRect){
        let target=deleteTarget(viewport)
        switch event{
        case .began(let point):
            guard dragging==nil,libraryDialogIdle,!grid,deckMounted,!deckMoving,centeredID==p.id,
                  visibleIDs.contains(p.id),!store.isFeatured(packageID:p.id),
                  let live=store.package(for:p.id) else{return}
            searching=false
            zoomOpenID=nil
            AppMotion.feedback(reducedMotion)
            withAnimation(AppMotion.press(reducedMotion)){
                dragging=LibraryDeleteDrag(id:live.id,name:live.name,order:visibleIDs,
                    filter:filter,sort:sort,search:search,preview:previewFamily,
                    logicalSize:previewFamily.logicalSize(wide:isWidePackage(live)),point:point,origin:point,overTarget:false)
            }
        case .moved(let point):
            guard var current=dragging,current.id==p.id else{return}
            guard validDrag(current) else{dismissDrag();return}
            let over=target.contains(point)
            if over != current.overTarget, !reducedMotion{UISelectionFeedbackGenerator().selectionChanged()}
            current.point=point;current.overTarget=over
            current.movedAway = current.movedAway || hypot(point.x-current.origin.x,point.y-current.origin.y)>14
            // Keep the preview directly under the gesture without spring
            // lag or interpolation. Only hover state has a visual accent.
            dragging=current
        case .ended(let point):
            guard let current=dragging,current.id==p.id else{return}
            let dropped=validDrag(current) && target.contains(point)
            dismissDrag()
            if dropped{askDelete(p)}
            else if !current.movedAway,hypot(point.x-current.origin.x,point.y-current.origin.y)<=14,
                    let live=actionTarget(p,featured:false){management = .init(initial:live.id)}
        case .cancelled:
            if dragging?.id==p.id{dismissDrag()}
        }
    }
    @ViewBuilder private func deletionOverlay(viewport:CGRect)->some View{
        if let drag=dragging,let p=store.package(for:drag.id){
            let target=deleteTarget(viewport)
            let local=CGPoint(x:drag.point.x-viewport.minX,y:drag.point.y-viewport.minY)
            // Lift a readable snapshot of the real selected family, not
            // a tiny square substitute; the ghost never mutates its plan.
            let pitch=min(0.68,max(0.40,(viewport.width-56)/338*0.82))
            let w=drag.logicalSize.width*pitch
            let h=drag.logicalSize.height*pitch
            let ink=drag.overTarget ? Color.white:Color.red
            ZStack{
                // The destination is intentionally in the visible safe
                // area above the tab bar, independent of scroll position.
                HStack(spacing:10){
                    Image(systemName:drag.overTarget ? "trash.fill":"trash").font(.title2.weight(.medium))
                    VStack(alignment:.leading,spacing:3){
                        Text(drag.overTarget ? "松手，确认删除":"拖到这里删除")
                            .font(.callout.weight(.semibold))
                        Text("拖出此区域可取消").font(.caption)
                    }
                }.foregroundStyle(ink)
                    .frame(width:target.width,height:target.height)
                    .background(drag.overTarget ? Color.red:Color(uiColor:.systemBackground),in:RoundedRectangle(cornerRadius:22))
                    .overlay{RoundedRectangle(cornerRadius:22).strokeBorder(Color.red.opacity(drag.overTarget ? 0:0.45),style:StrokeStyle(lineWidth:1.5,dash:[5,4]))}
                    .shadow(color:.black.opacity(0.13),radius:12,y:4)
                    .position(x:target.midX-viewport.minX,y:target.midY-viewport.minY)
                    .animation(AppMotion.press(reducedMotion),value:drag.overTarget)
                    .accessibilityIdentifier("library.deleteTarget")
                // The lifted, genuine still preview retains its own family
                // ratio. No new shell and no mutable render/publication.
                LibraryFlowArtwork(store:store,package:p,logicalSize:drag.logicalSize,
                                   artSize:CGSize(width:w,height:h),refreshWeather:false)
                    .equatable().frame(width:w,height:h)
                    .opacity(drag.overTarget ? 0.85:1)
                    .shadow(color:.black.opacity(0.24),radius:11,y:7)
                    .position(x:max(w/2,min(viewport.width-w/2,local.x)),
                              y:max(h/2,min(viewport.height-h/2,local.y-h/2-13)))
                    .accessibilityHidden(true)
            }
            .transition(reducedMotion ? .identity:.opacity)
            .allowsHitTesting(false)
        }
    }
    var body:some View{
        GeometryReader{screen in
        let viewport=screen.frame(in:.global)
        VStack(spacing:0){
            header.disabled(dragging != nil).allowsHitTesting(dragging==nil)
            ScrollViewReader{proxy in
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:10){
                        Color.clear.frame(height:1).id(top).accessibilityHidden(true)
                        if let message=store.error{ErrorBanner(message:message,dismiss:{store.error=nil})}
                        if let notice,(noticeCreatedID.map{store.package(for:$0) != nil} ?? true){noticeRow(notice)}
                        if visiblePackages.isEmpty{
                            ContentUnavailableView(allPackages.isEmpty ? "还没有组件":"没有匹配的组件",
                                                   systemImage:allPackages.isEmpty ? "square.grid.2x2":"magnifyingglass",
                                                   description:Text(allPackages.isEmpty ? "使用右上角＋创建或导入组件。":"改变关键词或筛选试试。"))
                            if !allPackages.isEmpty{
                                Button{withAnimation(transitionAnimation){filter = .all;search=""}}label:{Text("清除筛选").frame(maxWidth:.infinity)}
                                    .buttonStyle(.glass).controlSize(.regular)
                            }
                        }else{
                            collection(visiblePackages,viewport:viewport)
                            if !grid,let edition=focusedStyle{
                                LibraryEditionNote(edition:edition)
                                    .padding(.top,max(22,min(45,screen.size.height*0.048)))
                                    .padding(.horizontal,5)
                            }
                        }
                    }.padding(.horizontal,18).padding(.top,grid ? 12:3).padding(.bottom,grid ? 90:28)
                }.scrollDismissesKeyboard(.interactively)
                    .onChange(of:filter){_,_ in if dragging != nil{dismissDrag()};zoomOpenID=nil;normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                    .onChange(of:sort){_,_ in if dragging != nil{dismissDrag()};zoomOpenID=nil;normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                    .onChange(of:search){_,_ in if dragging != nil{dismissDrag()};zoomOpenID=nil;normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                    .onChange(of:previewFamily){_,_ in
                        if dragging != nil{dismissDrag()};zoomOpenID=nil
                        // Don't invalidate a newly mounted epoch if SwiftUI
                        // installs the new preview before this callback.
                        if let mount=activeDeckMount,mount.preview != previewFamily{
                            activeDeckMount=nil;deckMoving = !grid && !visibleIDs.isEmpty
                        }else if activeDeckMount==nil{deckMoving = !grid && !visibleIDs.isEmpty}
                        normalizeFocus()
                    }
                    .onChange(of:visibleIDs){_,_ in normalizeFocus()}
            }
        }
        .overlay{deletionOverlay(viewport:viewport)}
        }
        .onDisappear{dismissDrag()}
        .onChange(of:scenePhase){_,phase in if phase != .active{dismissDrag()}}
        .onChange(of:store.packages.map(\.id)){_,ids in
            if let id=noticeCreatedID,!ids.contains(id){notice=nil;noticeCreatedID=nil}
            if let id=zoomOpenID,!ids.contains(id){zoomOpenID=nil}
        }
        .onChange(of:visibleIDs){_,ids in
            if dragging != nil{dismissDrag()}
            // Ignore the old mounting if the new view has not installed
            // its matching epoch yet. Don't invalidate an already new mount.
            if let mount=activeDeckMount,mount.order != ids || mount.preview != previewFamily{
                activeDeckMount=nil;deckMoving = !grid && !ids.isEmpty
            }
        }
        .onChange(of:centeredID){_,_ in if dragging != nil{dismissDrag()}}
        .onChange(of:deckMoving){_,moving in if moving,dragging != nil{dismissDrag()}}
        .onChange(of:activeDeckMount){_,_ in if dragging != nil{dismissDrag()}}
        .onChange(of:grid){_,_ in if dragging != nil{dismissDrag()}}
        .onChange(of:libraryDialogIdle){_,idle in if !idle,dragging != nil{dismissDrag()}}
        .confirmationDialog("删除组件？",isPresented:$deletionPresented,titleVisibility:.visible,presenting:pendingDeletion){p in
            Button("删除",role:.destructive){confirmDeletion(p)}
            Button("取消",role:.cancel){}
        }message:{p in Text("「"+p.name+"」\n"+componentDeletionMessage)}
        .onChange(of:deletionPresented){_,open in if !open{pendingDeletion=nil}}
        .confirmationDialog("恢复内置组件的默认设计？",isPresented:$resetPresented,titleVisibility:.visible,presenting:pendingReset){p in
            Button("重置为默认设计",role:.destructive){confirmReset(p)}
            Button("取消",role:.cancel){}
        }message:{p in Text("「"+p.name+"」\n"+featuredResetMessage)}
        .onChange(of:resetPresented){_,open in if !open{pendingReset=nil}}
        .background{LibraryPagePaper(edition:focusedStyle).ignoresSafeArea()}
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden,for:.navigationBar)
        .sheet(item:$management){entry in
            LibraryManageSheet(store:store,initial:entry.initial){text in
                noticeCreatedID=nil;notice=text;normalizeFocus();AppMotion.feedback(reducedMotion,.medium)
            }.presentationDragIndicator(.visible)
        }
        .sheet(isPresented:$showAdd,onDismiss:{
            guard let creation=pendingCreation else{return}
            pendingCreation=nil;openCreated(creation.packageID,advanced:creation.advanced)
        }){AddPackageSheet(store:store,onCreated:{id,advanced in pendingCreation=(id,advanced)})}
        .sheet(item:$newEditor){p in WorkshopEditorView(store:store,componentID:p.id)}
        .onAppear{
            normalizeFocus()
            if SimulatorPreviewSelection.page=="detail",!store.instances.isEmpty{previewDetail=true}
        }
        .navigationDestination(item:$openedPackageID){id in
            if let p=store.package(for:id){destination(p)}
        }
        .navigationDestination(isPresented:$previewDetail){
            if let id=createdInstanceID ?? store.selectedInstanceID ?? store.instances.first?.id{
                InstanceDetailPage(store:store,instanceID:id)
            }
        }
    }

    private var header:some View{
        VStack(alignment:.leading,spacing:12){
            HStack(alignment:.center,spacing:8){
                HostPageTitle(title:"组件库",subtitle:shelfCount + (previewFamily == .designed ? "":" · "+previewFamily.title+"预览"))
                if !allPackages.isEmpty{
                    Button("管理"){
                        guard dragging==nil,libraryDialogIdle else{return}
                        searching=false;management = .init(initial:nil)
                    }.buttonStyle(.glass).accessibilityIdentifier("library.manage")
                }
                Button{
                    guard dragging==nil,libraryDialogIdle else{return}
                    searching=false
                    zoomOpenID=nil
                    withAnimation(transitionAnimation){
                        grid.toggle()
                        normalizeFocus();deckMoving = !grid && !visibleIDs.isEmpty
                    }
                    AppMotion.feedback(reducedMotion)
                }label:{
                    Image(systemName:grid ? "rectangle.on.rectangle.angled":"square.grid.2x2")
                        .font(.body.weight(.medium)).foregroundStyle(shelfControlInk).frame(width:24,height:24)
                }.buttonStyle(.glass).frame(minWidth:44,minHeight:44)
                    .accessibilityIdentifier("library.viewMode").accessibilityLabel(grid ? "卡片视图":"网格视图")
                Button{
                    guard dragging==nil,libraryDialogIdle else{return}
                    searching=false;showAdd=true
                }label:{
                    Image(systemName:"plus").font(.title3.weight(.medium)).foregroundStyle(shelfControlInk).frame(width:28,height:28)
                }.buttonStyle(.glass).controlSize(.regular).frame(minWidth:44,minHeight:44)
                    .accessibilityLabel("新建或导入组件")
            }
            if !allPackages.isEmpty{
                ViewThatFits(in:.horizontal){
                    HStack(spacing:7){searchBar;sizeMenu;sortMenu}
                    VStack(alignment:.leading,spacing:3){searchBar;HStack{sizeMenu;sortMenu;Spacer(minLength:0)}}
                }
            }
        }.padding(.horizontal,18).padding(.top,3).padding(.bottom,8)
    }
    private var searchBar:some View{
        HStack(spacing:8){
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索组件",text:$search).focused($searching)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).accessibilityIdentifier("library.search")
            if !search.isEmpty{
                Button{if dragging==nil,libraryDialogIdle{search=""}}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary).frame(width:34,height:34)}
                    .buttonStyle(.plain).accessibilityLabel("清空搜索")
            }
        }.padding(.horizontal,12).frame(minWidth:120,minHeight:44)
            .background(Color(uiColor:.secondarySystemGroupedBackground),in:Capsule())
    }
    private var sizeMenu:some View{
        Menu{
            Section("筛选组件"){
                ForEach(LibraryFilter.allCases){f in
                    Button{
                        guard dragging==nil,libraryDialogIdle else{return}
                        searching=false;withAnimation(transitionAnimation){filter=f}
                    }label:{
                        if filter==f{Label(f.title,systemImage:"checkmark")}
                        else{Text(f.title)}
                    }
                }
            }
            Section("临时预览尺寸"){
                ForEach(LibraryPreviewFamily.allCases){family in
                    Button{
                        guard dragging==nil,libraryDialogIdle else{return}
                        searching=false;zoomOpenID=nil
                        withAnimation(transitionAnimation){previewFamily=family}
                        AppMotion.feedback(reducedMotion)
                    }label:{
                        if family==previewFamily{Label(family.title,systemImage:"checkmark")}
                        else{Text(family.title)}
                    }.accessibilityIdentifier("library.previewSize."+family.rawValue)
                }
            }
        }label:{
            Image(systemName:filter == .all && previewFamily == .designed ? "line.3.horizontal.decrease":"line.3.horizontal.decrease.circle.fill")
                .font(.subheadline.weight(.medium)).foregroundStyle(shelfControlInk).frame(width:21,height:21)
        }.buttonStyle(.glass).controlSize(.small).frame(minWidth:44,minHeight:44)
            .accessibilityLabel("组件尺寸").accessibilityValue(filter.title)
            .accessibilityHint(previewFamily.title+"预览；可筛选或调整临时预览尺寸")
            .accessibilityIdentifier("library.sizeMenu")
    }
    private var sortMenu:some View{
        Menu{
            ForEach(LibrarySort.allCases){value in
                Button{
                    guard dragging==nil,libraryDialogIdle else{return}
                    searching=false;withAnimation(transitionAnimation){sort=value}
                }label:{
                    if value==sort{Label(value.title,systemImage:"checkmark")}
                    else{Text(value.title)}
                }
            }
        }label:{
            Image(systemName:"arrow.up.arrow.down").font(.subheadline.weight(.medium)).foregroundStyle(shelfControlInk)
        }.buttonStyle(.glass).controlSize(.small).frame(minWidth:44,minHeight:44)
            .accessibilityLabel("组件排序").accessibilityValue(sort.title)
    }
    private func noticeRow(_ text:String)->some View{
        HStack(spacing:9){
            Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)
            Text(text).font(.footnote);Spacer(minLength:4)
            Button{if dragging==nil{notice=nil;noticeCreatedID=nil}}label:{Image(systemName:"xmark").font(.caption).frame(minWidth:44,minHeight:44)}
                .buttonStyle(.plain).accessibilityLabel("关闭提示")
        }.padding(.leading,12).background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:15))
    }
    @ViewBuilder private func collection(_ packages:[ComponentPackage],viewport:CGRect)->some View{
        if grid{
            LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:14,alignment:.top)],spacing:17){
                ForEach(packages){p in
                    Button{
                        guard dragging==nil,libraryDialogIdle else{return}
                        centeredID=p.id;open(p)
                    }label:{
                        LibraryBareCard(store:store,package:p,width:156,height:previewFamily == .large ? 211:148,
                                        selected:false,focused:true,compact:true,previewFamily:previewFamily,
                                        zoomNamespace:!reducedMotion && previewFamily == .designed ? editZoom:nil)
                            .accessibilityHidden(true)
                    }.buttonStyle(.plain)
                        .accessibilityElement(children:.ignore).accessibilityLabel(p.name)
                        .accessibilityHint("打开组件详情")
                        .accessibilityValue(libraryIdentityDescription(store:store,package:p))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityActions{
                            if store.isFeatured(packageID:p.id){
                                Button("重置「"+p.name+"」为默认设计"){askReset(p)}
                            }else{Button("删除「"+p.name+"」"){askDelete(p)}}
                        }
                        .contextMenu{
                            if store.isFeatured(packageID:p.id){
                                Button("重置为默认设计",systemImage:"arrow.counterclockwise"){askReset(p)}
                            }else{
                                Button("选择多个",systemImage:"checkmark.circle"){management = .init(initial:p.id)}
                                Button("删除组件",systemImage:"trash",role:.destructive){askDelete(p)}
                            }
                        }
                        .frame(maxWidth:.infinity)
                }
            }.padding(.top,10).transition(reducedMotion ? .identity:.opacity)
        }else{
            let order=packages.map(\.id),family=previewFamily
            LibraryCoverFlow(store:store,packages:packages,previewFamily:family,
                             selection:Binding(get:{centeredID},set:{id in
                                guard visibleIDs==order,previewFamily==family,activeDeckMount?.order==order,activeDeckMount?.preview==family else{return}
                                centeredID=id
                             }),
                             moving:Binding(get:{deckMoving},set:{value in
                                guard visibleIDs==order,previewFamily==family else{return}
                                deckMoving=value
                             }),
                             activeMount:Binding(get:{activeDeckMount},set:{next in
                                guard visibleIDs==order,previewFamily==family else{return}
                                if let next,next.order != order || next.preview != family{return}
                                if next==nil, activeDeckMount?.order != order || activeDeckMount?.preview != family{return}
                                activeDeckMount=next
                             }),
                             viewport:viewport.size,draggingID:dragging?.id,
                             onBeginNavigation:prepareFlowNavigation,onOpen:open,
                             onDrag:{p,event in handleDrag(p,event:event,viewport:viewport)},onDelete:askDelete,onReset:askReset)
                .id(LibraryDeckIdentity(order:order,preview:family))
                .padding(.horizontal,-18)
        }
    }
    private func openCreated(_ packageID:UUID,advanced:Bool){
        guard let p=store.package(for:packageID) else{return}
        noticeCreatedID=p.id
        notice="已创建「"+p.name+"」。"
        searching=false
        withAnimation(transitionAnimation){
            filter = .all;search="";sort = .recent;centeredID=packageID
            deckMoving = !grid
        }
        if advanced{newEditor=p}
        else if let instance=store.instances.first(where:{$0.packageID==p.id && $0.id==store.selectedInstanceID}) ?? store.instances.first(where:{$0.packageID==p.id}){
            createdInstanceID=instance.id;previewDetail=true
        }
    }
    @ViewBuilder private func destination(_ p:ComponentPackage)->some View{
        // Only the untransformed actual artwork, not a scroll layer or a
        // transparent perspective composite, is a native zoom source.
        if grid,!reducedMotion,zoomOpenID==p.id,previewFamily == .designed{
            PackageDetailPage(store:store,packageID:p.id)
                .navigationTransition(.zoom(sourceID:p.id,in:editZoom))
        }else{
            PackageDetailPage(store:store,packageID:p.id)
        }
    }
}

/// Read only the palette bindings and the declaration; no publication, live
/// weather, inferred usage, or user-entered salary is needed for this page.
private struct LibraryEdition {
    let paper:String
    let ink:String
    let symbol:String
    let headline:String
    let detail:String

    @MainActor init(package:ComponentPackage,store:HostStore){
        let row=store.instances.first{$0.packageID==package.id}
        let parameters=row.map{store.resolvedParameters(for:$0.id)} ?? []
        func hex(_ spec:BindingSpec,_ fallback:String)->String{
            let value=spec.parameterID.flatMap{id in parameters.first{$0.id==id}?.value.text}
            return value ?? spec.fallback.text ?? fallback
        }
        paper=row.flatMap{store.appearance(for:$0.id).background} ?? hex(package.template.background,"#E4EAF0")
        ink=hex(package.template.accent,"#415C71")
        let modules=package.template.composition?.modules ?? []
        if let theme=PracticalTheme.match(package){
            symbol=theme.icon;headline=theme.label;detail=theme.hint
        }else if modules.contains(where:{$0.kind == .earnedToday}){
            symbol="sun.and.horizon";headline="收入跟着工作时间走"
            detail="按当月工作日折算，只累计班表中的工作时段。"
        }else if modules.contains(where:{$0.kind == .offDutyCountdown}){
            symbol="clock";headline="看看还有多久下班"
            detail="按班表区分工作、午休和下班，到点切换状态。"
        }else if package.id == BuiltinCatalog.featuredPackageID(.otter) || row.flatMap({store.weatherStation(for:$0.id)}) != nil{
            symbol="cloud.rain";headline="把当地天气放在桌面"
            detail="先选择地区，再查看当地的天气和降雨变化。"
        }else if package.template.kind == .rainWindow{
            symbol="drop";headline="窗前的雨景"
            detail="按组件设定的雨量呈现雨景。"
        }else{
            let kinds=modules.compactMap{module->String? in
                [.space,.divider].contains(module.kind) ? nil:module.kind.label}
            var seen=Set<String>()
            let labels=kinds.filter{seen.insert($0).inserted}
            symbol=package.template.kind == .metric ? "number":"square.grid.2x2"
            headline=package.template.kind == .metric ? "一眼读懂指标":(labels.isEmpty ? "留白画布":"组合画布")
            detail = !labels.isEmpty ? "包含"+labels.prefix(5).joined(separator:"、")+(labels.count>5 ? "等内容。":"。")
                : (package.summary.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "在编辑器中配置组件内容和配色。" : package.summary)
        }
    }
}

/// Full-bleed printed-paper wash. Not a widget shell, snapshot or imitation
/// of the system glass. Contrast stays independent of arbitrary user colors.
private struct LibraryPagePaper:View{
    let edition:LibraryEdition?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body:some View{
        let dark=scheme == .dark
        let paper=edition?.paper ?? "#D6E2E3"
        let tint=ThemeColor.color(paper)
        // A midnight widget must not turn the light navigation area slate
        // grey or drown the page title and its system controls.
        let wash=0.27+0.73*ThemeColor.luminance(paper)
        let accent=ThemeColor.color(edition?.ink ?? "#617A80")
        ZStack{
            (dark ? Color(red:0.083,green:0.093,blue:0.106):Color(red:0.979,green:0.969,blue:0.945))
            LinearGradient(stops:[
                .init(color:tint.opacity(dark ? 0.10:0.56*wash),location:0),
                .init(color:tint.opacity(dark ? 0.21:0.70*wash),location:0.37),
                .init(color:accent.opacity(dark ? 0.10:0.12),location:0.70),
                .init(color:.clear,location:1)],startPoint:.topTrailing,endPoint:.bottomLeading)
        }.animation(AppMotion.selection(reduce),value:edition?.paper)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A single, noninteractive colophon. No duplicate gallery, page control
/// or edit action. The color swatches are the actual declared paper and ink.
private struct LibraryEditionNote:View{
    let edition:LibraryEdition
    var body:some View{
        VStack(alignment:.leading,spacing:9){
            Rectangle().fill(Color.primary.opacity(0.17)).frame(height:1)
                .accessibilityHidden(true)
            HStack(spacing:6){
                Image(systemName:edition.symbol).font(.footnote)
                Text("场景速览").font(.footnote.weight(.medium))
                Spacer(minLength:8)
                Text("主题配色").font(.caption)
                HStack(spacing:4){
                    ForEach(Array([edition.paper,edition.ink].enumerated()),id:\.offset){_,hex in
                        Circle().fill(ThemeColor.color(hex)).frame(width:16,height:16)
                            .overlay{Circle().strokeBorder(Color.primary.opacity(0.22),lineWidth:0.8)}
                    }
                }.accessibilityLabel("底色与强调色")
            }.foregroundStyle(.secondary).padding(.top,4)
            Text(edition.headline)
                .font(.custom("PingFangSC-Medium",size:19,relativeTo:.headline))
                .foregroundStyle(.primary).fixedSize(horizontal:false,vertical:true)
            Text(edition.detail).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
            .accessibilityElement(children:.combine)
            .accessibilityIdentifier("library.editionNote")
    }
}

@MainActor
private func libraryIdentityDescription(store:HostStore,package:ComponentPackage)->String{
    [store.isFeatured(packageID:package.id) ? "内置":nil,
     store.isCurrentlyPlaced(packageID:package.id) ? "当前使用":nil].compactMap{$0}.joined(separator:"，")
}

/// A fixed outer slot, before any 3D transform, reports its real center
/// relative to the same global stage center. The ordered inventory and the
/// mounted epoch make stale preference deliveries unusable as identity proof.
private struct LibrarySlotSample:Equatable,Sendable{
    let id:UUID
    let index:Int
    let order:[UUID]
    let epoch:UUID
    let distance:CGFloat
}
private struct LibrarySlotCenterPreference:PreferenceKey{
    static let defaultValue:[LibrarySlotSample]=[]
    static func reduce(value:inout [LibrarySlotSample],nextValue:()->[LibrarySlotSample]){
        value.append(contentsOf:nextValue())
    }
}

/// The artwork follows the real scroll displacement instead of the old
/// scrollTransition visibility phase (a wholly visible neighbor could have an
/// identity phase). The editor is still guarded by an independent physical
/// center, an idle scroll phase, and the UUID actually rendered.
private struct LibraryDeckPosition:ViewModifier{
    let reduced:Bool
    @Binding var normalID:UUID?
    @Binding var accessible:ScrollPosition
    @ViewBuilder func body(content:Content)->some View{
        if reduced{
            // Variable-width slots broke the native alwaysByOne id-anchor
            // snap for square→wide on actual iOS 27.3. Use point position,
            // native free deceleration, and our physical nearest correction.
            content.scrollPosition($accessible)
        }else{
            content.scrollTargetBehavior(.viewAligned(limitBehavior:.alwaysByOne,anchor:.center))
                .scrollPosition(id:$normalID,anchor:.center)
        }
    }
}

@MainActor
private struct LibraryCoverFlow:View{
    @ObservedObject var store:HostStore
    let packages:[ComponentPackage]
    let previewFamily:LibraryPreviewFamily
    @Binding var selection:UUID?
    @Binding var moving:Bool
    @Binding var activeMount:LibraryDeckMount?
    let viewport:CGSize
    let draggingID:UUID?
    let onBeginNavigation:()->Void
    let onOpen:(ComponentPackage)->Void
    let onDrag:(ComponentPackage,LibraryDragEvent)->Void
    let onDelete:(ComponentPackage)->Void
    let onReset:(ComponentPackage)->Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.colorScheme) private var colorScheme
    // Native scroll-position writes are deliberately local. On iPhone the
    // old ScrollView can re-emit a position while being rebuilt or reordered;
    // it must never directly change the parent's confirmed selection.
    @State private var scrollID:UUID?
    @State private var accessiblePosition=ScrollPosition(x:0)
    @State private var layoutEpoch=UUID()
    @State private var physicalID:UUID?
    @State private var nearestID:UUID?
    @State private var requestedID:UUID?
    @State private var scrolling=false
    @State private var revealedTitleID:UUID?
    @State private var userSelectionPending=false
    @State private var recoveryExhausted=false

    private struct Alignment:Equatable{
        let epoch:UUID
        let selected:UUID?
        let physical:UUID?
        let requested:UUID?
        let scrolling:Bool
    }
    private struct RecoveryGate:Equatable{
        let epoch:UUID
        let requested:UUID?
        let scrolling:Bool
    }
    private struct SnapGate:Equatable{
        let epoch:UUID
        let nearest:UUID?
        let physical:UUID?
        let requested:UUID?
        let scrolling:Bool
        let exhausted:Bool
    }
    private var mounted:Bool{
        activeMount?.epoch==layoutEpoch && activeMount?.order==packages.map(\.id) && activeMount?.preview==previewFamily
    }
    private var alignment:Alignment{.init(epoch:layoutEpoch,selected:selection,physical:physicalID,requested:requestedID,scrolling:scrolling)}
    private var recoveryGate:RecoveryGate{.init(epoch:layoutEpoch,requested:requestedID,scrolling:scrolling)}
    private var snapGate:SnapGate{.init(epoch:layoutEpoch,nearest:nearestID,physical:physicalID,requested:requestedID,scrolling:scrolling,exhausted:recoveryExhausted)}
    private var ready:Bool{LibraryMotionGeometry.canEdit(mounted:mounted,scrolling:scrolling,requested:requestedID,
                                                        selection:selection,physical:physicalID,nearest:nearestID)}
    private func confirmedCenter(_ p:ComponentPackage)->Bool{
        ready && !moving && physicalID==p.id && selection==p.id
    }
    private func dispatchDrag(_ p:ComponentPackage,_ event:LibraryDragEvent){
        switch event{
        case .began,.moved,.ended:
            guard confirmedCenter(p) else{onDrag(p,.cancelled);return}
            onDrag(p,event)
        case .cancelled:onDrag(p,.cancelled)
        }
    }
    private func receiveSlotSamples(_ samples:[LibrarySlotSample],order:[UUID]){
        guard mounted else{return}
        // Both the ordered IDs and measured index must agree. A reorder or
        // a previous view's callback cannot resurrect an old slot.
        let valid=samples.filter{sample in
            sample.epoch==layoutEpoch && sample.order==order && order.indices.contains(sample.index) &&
            order[sample.index]==sample.id && sample.distance.isFinite
        }
        let closest=valid.min{
            let a=abs($0.distance),b=abs($1.distance)
            return a==b ? $0.index<$1.index:a<b
        }
        let nearest=closest?.id
        let centered=closest.flatMap{abs($0.distance)<=3 ? $0.id:nil}
        // Geometry is emitted throughout the scroll; update SwiftUI state
        // only when the actual nearest/aligned identities change.
        guard nearestID != nearest || physicalID != centered else{return}
        nearestID=nearest;physicalID=centered;updateInteraction()
    }
    private func restoreFocus(order:[UUID]){
        let target=selection.flatMap{order.contains($0) ? $0:nil} ?? order.first
        let epoch=UUID()
        var tx=Transaction(animation:nil);tx.disablesAnimations=true
        withTransaction(tx){
            layoutEpoch=epoch;activeMount=LibraryDeckMount(epoch:epoch,order:order,preview:previewFamily)
            nearestID=nil;physicalID=nil;revealedTitleID=nil;userSelectionPending=false;recoveryExhausted=false
            scrolling=false;requestedID=target;scrollID=target
            if reducedMotion,let target,let offset=accessibleOffset(target){
                accessiblePosition=ScrollPosition(x:offset)
            }
            if selection != target{selection=target}
            moving=target != nil
        }
        // A new epoch forces even geometrically unchanged slots to report
        // actual measurements, including one matching result and detail pop.
    }
    private func detachFocus(){
        guard mounted else{return}
        activeMount=nil
        moving=true
    }
    private func accessibleOffset(_ target:UUID)->CGFloat?{
        guard let index=packages.firstIndex(where:{$0.id==target}) else{return nil}
        let widths:[CGFloat]=packages.map{CGFloat(previewFamily.logicalSize(wide:isWidePackage($0)).width*previewScale)}
        return LibraryMotionGeometry.accessibleOffset(index:index,widths:widths,spacing:slotSpacing)
    }
    private func positionTarget(_ target:UUID,with proxy:ScrollViewProxy){
        if reducedMotion,let offset=accessibleOffset(target){
            // Explicit in-content edge spacers, no content-inset ambiguity
            // and no simultaneous ScrollViewReader id anchor in this mode.
            accessiblePosition=ScrollPosition(x:offset)
        }else{
            proxy.scrollTo(target,anchor:.center)
        }
    }
    private func scrollWithoutAnimation(_ target:UUID,with proxy:ScrollViewProxy){
        var tx=Transaction(animation:nil);tx.disablesAnimations=true
        withTransaction(tx){positionTarget(target,with:proxy)}
    }
    // Names belong to the physically settled card only. The common
    // real-widget preview scale makes the stage height identical for both
    // families, so no title ever has to follow a family-dependent resize.
    private struct TitleGate:Equatable{
        let target:UUID?
        let reduce:Bool
    }
    private var titleGate:TitleGate{
        .init(target:ready && !moving ? physicalID:nil,reduce:reducedMotion)
    }
    private func hideTitle(){
        guard revealedTitleID != nil else{return}
        var tx=Transaction(animation:nil);tx.disablesAnimations=true
        withTransaction(tx){revealedTitleID=nil}
    }
    private var shownID:UUID?{
        guard mounted,let nearestID,packages.contains(where:{$0.id==nearestID}) else{return nil}
        return nearestID
    }
    private var index:Int?{shownID.flatMap{id in packages.firstIndex{$0.id==id}}}
    private var selectedPackage:ComponentPackage?{index.map{packages[$0]}}
    private func updateInteraction(){
        guard mounted else{return}
        if !scrolling,requestedID != nil,requestedID==physicalID{requestedID=nil}
        if !scrolling,let physicalID,physicalID==nearestID{recoveryExhausted=false}
        let locked = !ready
        if moving != locked{moving=locked}
        if locked{hideTitle()}
        else if physicalID==selection{userSelectionPending=false}
    }

    // One true magnification for actual representative S/M/L dimensions.
    // The default is the original design, preserving the S/M shared pitch.
    private var maximumHeight:CGFloat{previewFamily.logicalSize(wide:true).height}
    private var previewScale:CGFloat{
        LibraryMotionGeometry.magnification(viewport:viewport,maximumLogicalHeight:maximumHeight)
    }
    private var artHeight:CGFloat{maximumHeight*previewScale}
    // The invisible native slots retain a common stride for exact alignment;
    // the actual button and artwork use the genuine family size. Side cards
    // have continuous spatial compression so even a small neighbor is visible.
    // Reduce Motion uses each card's actual width, not compressed fixed slots.
    private var slotWidth:CGFloat{LibraryMotionGeometry.slotWidth(viewportWidth:viewport.width)}
    private var slotSpacing:CGFloat{LibraryMotionGeometry.spacing(reduced:reducedMotion)}
    private var stride:CGFloat{slotWidth+slotSpacing}
    private var geometryHeight:CGFloat{artHeight+66}
    private var stageTint:Color{
        guard let selected=selection,let package=packages.first(where:{$0.id==selected}),
              let row=store.instances.first(where:{$0.packageID==package.id}) else{return hostAccent}
        if let saved=store.appearance(for:row.id).background{return ThemeColor.color(saved)}
        let spec=package.template.background
        let resolved=spec.parameterID.flatMap{id in store.resolvedParameters(for:row.id).first(where:{$0.id==id})?.value.text}
        return ThemeColor.color(resolved ?? spec.fallback.text ?? "#DBEAF8")
    }
    private func navigate(_ id:UUID,with proxy:ScrollViewProxy){
        guard draggingID==nil,ready,!moving,packages.contains(where:{$0.id==id}),id != physicalID else{return}
        // Remove the old name before the first programmatic movement frame.
        hideTitle()
        onBeginNavigation()
        recoveryExhausted=false;requestedID=id;userSelectionPending=true
        // Direct native scroll motion and its velocity are retained. A side
        // tap uses the same shared, light spring; accessible mode is instant.
        withAnimation(AppMotion.navigation(reducedMotion)){positionTarget(id,with:proxy)}
    }
    private func step(_ delta:Int,with proxy:ScrollViewProxy){
        guard let index else{return};let next=index+delta
        if packages.indices.contains(next){navigate(packages[next].id,with:proxy)}
    }
    var body:some View{
        let ids=packages.map(\.id)
        let width=slotWidth,stepWidth=stride,viewWidth=viewport.width
        let reduce=reducedMotion
        let logicalSizes=packages.map{previewFamily.logicalSize(wide:isWidePackage($0))}
        let sizes=logicalSizes.map{CGSize(width:$0.width*previewScale,height:$0.height*previewScale)}
        let widths=sizes.map(\.width)
        let slotWidths=widths.map{LibraryMotionGeometry.slotWidth(viewportWidth:viewWidth,artWidth:$0,reduced:reduce)}
        ScrollViewReader{scroll in
            VStack(spacing:9){
                GeometryReader{stage in
                    // Both measurements use the same global coordinate space.
                    // ScrollView's own coordinate origin differs with content
                    // margins on iOS 27.3, which formerly skewed centered art.
                    let stageMidX=stage.frame(in:.global).midX
                    let leadingInset=LibraryMotionGeometry.endInset(viewportWidth:stage.size.width,slotWidth:slotWidths.first ?? width)
                    let trailingInset=LibraryMotionGeometry.endInset(viewportWidth:stage.size.width,slotWidth:slotWidths.last ?? width)
                    ScrollView(.horizontal){
                        LazyHStack(spacing:slotSpacing){
                            if reduce{
                                Color.clear.frame(width:max(0,leadingInset-slotSpacing),height:geometryHeight)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                            ForEach(Array(packages.enumerated()),id:\.element.id){i,p in
                                let centered=shownID==p.id
                                let artWidth=widths[i],artSize=sizes[i],logical=logicalSizes[i]
                                let leftArtWidth=i>0 ? widths[i-1]:artWidth
                                let rightArtWidth=i+1<widths.count ? widths[i+1]:artWidth
                                ZStack{
                                    Button{
                                        guard draggingID==nil else{return}
                                        if centered && ready && !moving{onOpen(p)}
                                        else{navigate(p.id,with:scroll)}
                                    }label:{
                                        // Restore the original real-artwork hit target.
                                        // A clear-label/sibling snapshot failed real
                                        // taps despite a correct center and AX state.
                                        LibraryFlowArtwork(store:store,package:p,logicalSize:logical,artSize:artSize,
                                                           refreshWeather:confirmedCenter(p))
                                            .equatable().accessibilityHidden(true)
                                    }
                                    .buttonStyle(.plain)
                                    // Hit/accessibility bounds match the actual
                                    // family art rather than an invisible wide slot.
                                    .frame(width:artWidth,height:artSize.height)
                                    .contentShape(Rectangle())
                                    .accessibilityElement(children:.ignore)
                                    .accessibilityLabel(p.name)
                                    .accessibilityValue(libraryIdentityDescription(store:store,package:p))
                                    .accessibilityHint(centered ? (store.isFeatured(packageID:p.id) ? "打开组件详情":"打开详情；长按可多选，也可拖动删除"):"移到中心")
                                    .accessibilityAddTraits(centered ? [.isSelected,.isButton]:.isButton)
                                    .accessibilityActions{
                                        if confirmedCenter(p),draggingID==nil{
                                            if store.isFeatured(packageID:p.id){
                                                Button("重置「"+p.name+"」为默认设计"){
                                                    if confirmedCenter(p),draggingID==nil{onReset(p)}
                                                }
                                            }else{
                                                Button("删除「"+p.name+"」"){
                                                    if confirmedCenter(p),draggingID==nil{onDelete(p)}
                                                }
                                            }
                                        }
                                    }
                                    .overlay{
                                        if !store.isFeatured(packageID:p.id){
                                            LibraryHoldDrag(onTap:{
                                                guard draggingID==nil else{return}
                                                if centered && ready && !moving{onOpen(p)}
                                                else{navigate(p.id,with:scroll)}
                                            },onEvent:{event in dispatchDrag(p,event)})
                                                .accessibilityHidden(true)
                                        }
                                    }
                                    .opacity(draggingID==p.id ? 0.26:1)
                                    .visualEffect{content,geometry in
                                        let raw=(geometry.frame(in:.global).midX-stageMidX)/stepWidth
                                        let adjacent=raw<0 ? rightArtWidth:leftArtWidth
                                        let m=LibraryMotionGeometry.transform(raw:raw,stride:stepWidth,artWidth:artWidth,
                                                                              neighboringWidth:adjacent,viewportWidth:viewWidth,reduced:reduce)
                                        return content.scaleEffect(m.scale)
                                            .rotation3DEffect(.degrees(m.yaw),axis:(x:0,y:1,z:0),perspective:0.45)
                                            .offset(x:m.x,y:m.y)
                                            .opacity(m.opacity)
                                    }
                                }
                                .frame(width:slotWidths[i],height:geometryHeight)
                                .background{
                                    GeometryReader{slot in
                                        Color.clear.preference(key:LibrarySlotCenterPreference.self,
                                            value:[LibrarySlotSample(id:p.id,index:i,order:ids,epoch:layoutEpoch,
                                                distance:slot.frame(in:.global).midX-stageMidX)])
                                    }.allowsHitTesting(false).accessibilityHidden(true)
                                }
                                .zIndex(centered ? 2:0)
                                .id(p.id)
                            }
                            if reduce{
                                Color.clear.frame(width:max(0,trailingInset-slotSpacing),height:geometryHeight)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }.scrollTargetLayout(isEnabled:!reduce)
                    }
                    .contentMargins(.leading,reduce ? 0:leadingInset,for:.scrollContent)
                    .contentMargins(.trailing,reduce ? 0:trailingInset,for:.scrollContent)
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .modifier(LibraryDeckPosition(reduced:reduce,normalID:$scrollID,accessible:$accessiblePosition))
                    .onPreferenceChange(LibrarySlotCenterPreference.self){samples in
                        receiveSlotSamples(samples,order:ids)
                    }
                    .onScrollPhaseChange{_,phase in
                        guard mounted else{return}
                        // An intentional user swipe supersedes an in-flight
                        // programmatic target, not the physical proof gate.
                        if phase == .interacting{
                            requestedID=nil;recoveryExhausted=false;userSelectionPending=true;onBeginNavigation()
                        }
                        scrolling=phase.isScrolling;updateInteraction()
                    }
                    .onChange(of:selection){_,_ in updateInteraction()}
                    .onAppear{restoreFocus(order:ids)}
                    .onDisappear{detachFocus()}
                    .onChange(of:stage.size.width){before,after in
                        if mounted,abs(after-before)>1{restoreFocus(order:ids)}
                    }
                    .onChange(of:reduce){_,_ in if mounted{restoreFocus(order:ids)}}
                    .task(id:layoutEpoch){
                        // Set the local native binding during restore, then
                        // make one explicit no-animation request after the
                        // new layout has had a rendering beat.
                        let epoch=layoutEpoch
                        guard mounted,let target=requestedID,ids.contains(target) else{return}
                        await Task.yield()
                        guard !Task.isCancelled,mounted,layoutEpoch==epoch,requestedID==target,!scrolling else{return}
                        scrollWithoutAnimation(target,with:scroll)
                    }
                    .task(id:recoveryGate){
                        // A real iPhone can rebuild scroll targets after
                        // insertion/filtering/return. Retry once from idle
                        // instead of leaving a stale target permanently set.
                        let gate=recoveryGate
                        guard mounted,!gate.scrolling,let target=gate.requested,ids.contains(target) else{return}
                        do{try await Task.sleep(nanoseconds:850_000_000)}catch{return}
                        guard !Task.isCancelled,mounted,recoveryGate==gate,physicalID != target else{return}
                        scrollWithoutAnimation(target,with:scroll)
                        do{try await Task.sleep(nanoseconds:550_000_000)}catch{return}
                        guard !Task.isCancelled,mounted,recoveryGate==gate else{return}
                        // If the system chose a different physically aligned
                        // slot despite the explicit request, use that measured
                        // identity. Never infer alignment from one item or
                        // the requested/selected flag, nor loosen tolerance.
                        let outcome=LibraryMotionGeometry.recoveryAfterTimeout(physical:physicalID,nearest:nearestID,order:ids)
                        recoveryExhausted=outcome.exhausted
                        requestedID=outcome.requested
                        updateInteraction()
                    }
                    .task(id:snapGate){
                        let proof=snapGate
                        // A measured nearest slot can still stop just
                        // outside alignment tolerance; ask the native
                        // scroll to finish the actual snap while idle.
                        guard LibraryMotionGeometry.canSnap(mounted:mounted,scrolling:proof.scrolling,
                                requested:proof.requested,physical:proof.physical,nearest:proof.nearest,
                                order:ids,exhausted:proof.exhausted),let nearest=proof.nearest else{return}
                        do{try await Task.sleep(nanoseconds:120_000_000)}catch{return}
                        guard !Task.isCancelled,mounted,snapGate==proof else{return}
                        requestedID=nearest;updateInteraction()
                        // Native view-aligned scroll did not settle exactly.
                        // Finish the tiny correction with the shared release
                        // spring; Reduce Motion does not animate it.
                        withAnimation(AppMotion.release(reduce)){positionTarget(nearest,with:scroll)}
                    }
                    .task(id:alignment){
                        // Native scroll writes only scrollID. Publish focus
                        // to the parent from stable, idle physical evidence,
                        // including after a user swipe or programmatic settle.
                        let proof=alignment
                        guard mounted,!proof.scrolling,proof.requested==nil,let actual=proof.physical,
                              actual != proof.selected,ids.contains(actual) else{return}
                        do{try await Task.sleep(nanoseconds:100_000_000)}catch{return}
                        guard !Task.isCancelled,mounted,alignment==proof,nearestID==actual else{return}
                        let shouldFeedback=userSelectionPending
                        var tx=Transaction(animation:nil);tx.disablesAnimations=true
                        withTransaction(tx){selection=actual}
                        userSelectionPending=false
                        if shouldFeedback{AppMotion.feedback(reduce)}
                        updateInteraction()
                    }
                    .accessibilityIdentifier("library.deck")
                }
                .frame(height:geometryHeight)

                // Reserve exactly one metadata slot regardless of whether a
                // title is currently visible. No outgoing title snapshot is
                // allowed to travel through the new, expanding artwork.
                VStack(spacing:3){
                    Text(" ")
                        .font(.custom("PingFangSC-Regular",size:22,relativeTo:.title3))
                        .lineLimit(1).frame(maxWidth:.infinity).hidden()
                    Color.clear.frame(height:15)
                }
                .overlay{
                    if let p=selectedPackage,let target=titleGate.target,
                       target==p.id,revealedTitleID==target {
                        VStack(spacing:3){
                            Text(p.name)
                                .font(.custom("PingFangSC-Regular",size:22,relativeTo:.title3))
                                .foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth:.infinity)
                            Group{
                                if store.isCurrentlyPlaced(packageID:p.id){
                                    Label("当前使用",systemImage:"checkmark.circle.fill")
                                        .font(.caption2.weight(.medium)).foregroundStyle(.teal)
                                }else{Color.clear}
                            }.frame(height:15)
                        }
                        // No retained outgoing text. Only the new, already
                        // settled title may fade in, inside this clipped slot.
                        .transition(.asymmetric(insertion:reduce ? .identity:.opacity,removal:.identity))
                    }
                }
                .clipped()
                .padding(.horizontal,28)
                .accessibilityHidden(true)
                .task(id:titleGate){
                    guard let target=titleGate.target else{hideTitle();return}
                    if revealedTitleID==target{return}
                    // Fixed stage height means no delayed wide/square
                    // resize. Wait one short rendering beat before revealing
                    // a single title, never an outgoing snapshot.
                    if !reduce{
                        do{try await Task.sleep(nanoseconds:60_000_000)}catch{return}
                    }
                    guard !Task.isCancelled,titleGate.target==target else{return}
                    withAnimation(AppMotion.press(reduce)){revealedTitleID=target}
                }

                Text(index.map{"\($0+1)/\(packages.count)"} ?? "–/\(packages.count)")
                    .font(.caption.monospacedDigit().weight(.medium)).foregroundStyle(.secondary)
                    .accessibilityIdentifier("library.pageIndicator")
                    .accessibilityLabel("第 \((index ?? -1)+1) 项，共 \(packages.count) 项")
                    .accessibilityAdjustableAction{direction in
                        switch direction{case .increment:step(1,with:scroll);case .decrement:step(-1,with:scroll);@unknown default:break}
                    }

                Button{
                    if let selectedPackage,ready,!moving,draggingID==nil,selectedPackage.id==physicalID{onOpen(selectedPackage)}
                }label:{
                    Text("编辑组件").font(.subheadline.weight(.medium))
                        .foregroundStyle(ready && !moving
                            ? (colorScheme == .dark ? Color(red:0.62,green:0.79,blue:0.93):hostAccent)
                            : Color.secondary)
                        .frame(minWidth:172,minHeight:34)
                }.buttonStyle(.glass)
                    .controlSize(.regular)
                    .accessibilityLabel(selectedPackage.map{"编辑"+$0.name} ?? "编辑组件")
                    .disabled(!ready || moving || draggingID != nil)
                if recoveryExhausted && !ready && !scrolling && draggingID==nil{
                    Button("重新对齐"){
                        // Restart the epoch, not the stale request. Until a
                        // fresh measured slot settles, the editor stays locked.
                        restoreFocus(order:ids)
                    }
                    .buttonStyle(.glass).controlSize(.small)
                    .accessibilityIdentifier("library.realign")
                    .accessibilityHint("重新对齐组件后才可打开编辑")
                }
                if let p=selectedPackage,!store.isFeatured(packageID:p.id),ready,!moving{
                    Label("长按卡片，拖动即可删除",systemImage:"hand.draw")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            // Native widget scale/stride are unchanged. Use the previously
            // empty stage margin for an editorial note outside the scroller.
            .padding(.top,max(8,min(38,(viewport.height-geometryHeight-320)*0.14)))
            // The glow is behind the entire content group, not a clipped
            // rectangular strip beneath the artwork. Its final stop is clear.
            .background{
                RadialGradient(colors:[stageTint.opacity(colorScheme == .dark ? 0.18:0.23),
                                       hostAccent.opacity(0.025),.clear],
                               center:.init(x:0.5,y:0.42),startRadius:8,
                               endRadius:min(viewWidth*0.58,geometryHeight*0.60))
                    .animation(AppMotion.selection(reduce),value:selection)
            }
        }
    }
}

/// Only the actual preview contributes to the animated deck. It receives
/// constant art sizes (not a selected flag) so a geometry transform does not
/// recompile an animal, weather or work render plan on every animation tick.
@MainActor
private struct LibraryFlowArtwork:View,Equatable{
    @ObservedObject var store:HostStore
    let package:ComponentPackage
    let logicalSize:CGSize
    let artSize:CGSize
    var refreshWeather:Bool = false
    // The parent changes nearest/active geometry during a gesture. Equal
    // preview inputs do not need another full compile. The observed HostStore
    // still invalidates the view on real data changes, and HostCompositionSample
    // independently receives actual weather preview updates.
    nonisolated static func ==(lhs:Self,rhs:Self)->Bool{
        lhs.package==rhs.package && lhs.logicalSize==rhs.logicalSize && lhs.artSize==rhs.artSize &&
        lhs.refreshWeather==rhs.refreshWeather
    }
    var body:some View{
        let plan=store.instances.first(where:{$0.packageID==package.id}).flatMap{store.renderPlan(for:$0.id)}
        LibraryBareArtwork(plan:plan,logicalSize:logicalSize,box:artSize,
                           featured:store.isFeatured(packageID:package.id),selected:true,compact:false,
                           refreshWeather:refreshWeather)
            .contentShape(Rectangle())
    }
}

@MainActor
private struct LibraryBareCard:View{
    @ObservedObject var store:HostStore
    let package:ComponentPackage
    let width:CGFloat
    let height:CGFloat
    let selected:Bool
    let focused:Bool
    let compact:Bool
    var previewFamily:LibraryPreviewFamily = .designed
    var zoomNamespace:Namespace.ID? = nil
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    private var row:InstanceRecord?{store.instances.first(where:{$0.packageID==package.id})}
    var body:some View{
        let logical=previewFamily.logicalSize(wide:isWidePackage(package))
        // The optional grid also must not repeat the old near-equal-width
        // family mistake. Limit its medium thumbnail and use the same scale
        // for both native representative sizes.
        let scale=(width-4)/hostSampleSize(wide:true).width
        let artSize=CGSize(width:logical.width*scale,height:logical.height*scale)
        VStack(spacing:compact ? 7:13){
            LibraryBareArtwork(plan:row.flatMap{store.renderPlan(for:$0.id)},logicalSize:logical,box:artSize,
                               featured:store.isFeatured(packageID:package.id),selected:selected,compact:compact,
                               refreshWeather:false,zoomNamespace:zoomNamespace,zoomID:package.id)
            VStack(spacing:5){
                Text(package.name)
                    .font(.custom("PingFangSC-Regular",size:compact ? 14:20,relativeTo:compact ? .subheadline:.title3))
                    .foregroundStyle(.primary).lineLimit(compact ? 2:1).minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                Group{
                    if store.isCurrentlyPlaced(packageID:package.id){
                        Label("当前使用",systemImage:"checkmark.circle.fill")
                            .font(.caption2.weight(.medium)).foregroundStyle(.teal)
                    }else{Color.clear.accessibilityHidden(true)}
                }.frame(height:15)
            }.opacity(focused || compact ? 1:0)
             .animation(reducedMotion ? nil:.smooth(duration:0.18),value:focused)

        }.frame(width:width)
            .contentShape(Rectangle())
            .frame(width:width,height:height)
            .animation(AppMotion.selection(reducedMotion),value:selected)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Tiny folded corner cut into the original preview's rounded silhouette.
private struct LibraryCornerTag:View{
    let side:CGFloat
    var body:some View{
        ZStack{
            Path{p in
                p.move(to:.zero);p.addLine(to:CGPoint(x:side,y:0));p.addLine(to:CGPoint(x:side,y:side));p.closeSubpath()
            }.fill(hostAccent.opacity(0.92))
            Text("内置")
                .font(.system(size:max(7.5,side*0.21),weight:.semibold)).foregroundStyle(.white)
                .rotationEffect(.degrees(45))
                .position(x:side*0.63,y:side*0.37)
        }.frame(width:side,height:side).accessibilityHidden(true).allowsHitTesting(false)
    }
}
/// A uniform scale of the actual logical widget. No shell, no faux material,
/// no padding-colored backing, and no outside border. Shadow is the only depth
/// cue apart from the Cover Flow transform and the soft stage light.
private struct LibraryBareArtwork:View{
    let plan:RenderPlan?
    let logicalSize:CGSize
    let box:CGSize
    let featured:Bool
    let selected:Bool
    let compact:Bool
    var refreshWeather:Bool = false
    var zoomNamespace:Namespace.ID? = nil
    var zoomID:UUID? = nil
    @ViewBuilder var body:some View{
        let logical=logicalSize
        let scale=min(box.width/logical.width,box.height/logical.height)
        let radius=24*scale
        let viewSize=CGSize(width:logical.width*scale,height:logical.height*scale)
        let art=Group{
            if let plan{
                HostCompositionSample(plan:plan,logicalSize:logical,forceStill:true,refreshWeather:refreshWeather)
                    .frame(width:logical.width,height:logical.height)
                    .scaleEffect(scale)
                    .frame(width:viewSize.width,height:viewSize.height)
            }else{
                VStack(spacing:7){
                    Image(systemName:"square.dashed").font(.title2)
                    Text("暂无预览").font(.caption)
                }.foregroundStyle(.secondary).frame(width:viewSize.width,height:viewSize.height)
            }
        }
        .overlay(alignment:.topTrailing){
            // The larger square card also has a larger original rounded
            // silhouette. Scale only this corner tag to keep both characters
            // inside the rounded edge; wide or compact artwork stays small.
            if featured && plan != nil{LibraryCornerTag(side:compact ? 31:max(44,min(60,radius*1.38)))}
        }
        .clipShape(RoundedRectangle(cornerRadius:radius,style:.continuous))
        .shadow(color:.black.opacity(selected ? 0.19:0.08),radius:selected ? 18:6,x:0,y:selected ? 13:5)
        .accessibilityHidden(true).allowsHitTesting(false)
        if let zoomNamespace,let zoomID,plan != nil{
            art.matchedTransitionSource(id:zoomID,in:zoomNamespace)
        }else{art}
    }
}

private struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void
    var body: some View {
        HStack(alignment:.top) {
            Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.footnote).foregroundStyle(.primary)
            Spacer(minLength:2)
            Button(action:dismiss) { Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary).font(.title3) }
                .buttonStyle(.plain).accessibilityLabel("关闭提示")
        }.hostPanel(15)
    }
}

/// Entry point for polished templates. All controls resolve to the native,
/// validated package model; the gallery never publishes, migrates or executes code.
private enum CuratedPetTheme:String,CaseIterable,Identifiable,Hashable{
    case savings,clockOut
    var id:Self{self}
    var kind:ModuleKind{self == .savings ? .earnedToday:.offDutyCountdown}
    var label:String{self == .savings ? "存钱小屋":"下班回家"}
    var explanation:String{self == .savings ? "按实际工作日和班表累计收入":"按本机班表显示距离下班的时间"}
    var animal:WorkshopAnimal{self == .savings ? .pig:.penguin}
    var palette:CuratedPetPalette{self == .savings ? .peach:.mist}
    var icon:String{self == .savings ? "yensign.circle":"clock"}
}
private enum CuratedPetPalette:String,CaseIterable,Identifiable,Hashable{
    case peach,mist,fern,night
    var id:Self{self}
    var label:String{switch self{case .peach:"蜜桃";case .mist:"雾蓝";case .fern:"青苔";case .night:"深夜"}}
    var colors:(background:String,accent:String){
        switch self{
        case .peach:return ("#F5E4EA","#753F51")
        case .mist:return ("#E1EBF5","#344A76")
        case .fern:return ("#E4EDE1","#355A47")
        case .night:return ("#253348","#B5D9F3")
        }
    }
}
@MainActor
private enum CuratedPetArt{
    // Bound the real asset gallery to 128px thumbnails; load the complete
    // selected image only through the validated package factory.
    static let cache:NSCache<NSString,UIImage> = {
        let c=NSCache<NSString,UIImage>();c.countLimit=42;c.totalCostLimit=4*1024*1024;return c
    }()
    static func image(_ animal:WorkshopAnimal,finish:AnimalFinish)->UIImage?{
        let key=(finish.rawValue+"/"+animal.rawValue) as NSString
        if let cached=cache.object(forKey:key){return cached}
        guard let url=animal.url(finish),
              let source=CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary),
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:128,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
        let image=UIImage(cgImage:cg);cache.setObject(image,forKey:key,cost:cg.bytesPerRow*cg.height);return image
    }
}
@MainActor
private enum CuratedPetPreview{
    /// Use actual current shared settings and the same compiler as import.
    /// Without a configured work schedule or salary the widget states that
    /// explicitly; never invent data merely to fill a decorative sample.
    static func build(theme:CuratedPetTheme,name:String,animal:WorkshopAnimal,finish:AnimalFinish,palette:CuratedPetPalette,store:HostStore)throws->(ComponentPackage,RenderPlan){
        let colors=palette.colors
        let package=try PackageImport.curatedPet(name:name,animal:animal,finish:finish,kind:theme.kind,background:colors.background,accent:colors.accent)
        let instance=InstanceRecord(id:UUID(),packageID:package.id,name:package.name,overrides:[:],customDefinitions:[],revision:1)
        let plan=try WidgetCompiler.compile(package:package,instance:instance,globals:store.effectiveGlobals(for:package),component:[:],revision:1,publicationID:instance.id,createdAt:Date(timeIntervalSince1970:0),workProfile:store.sharedWorkProfile(),monthlyPay:nil,workDate:Date())
        guard let composition=plan.composition,CompositionGeometry.fitsDesktop(composition,width:158,height:158) else{
            throw HostError.invalid("该模板在代表性小号桌面尺寸下放不下，请选择另一主题")
        }
        return (package,plan)
    }
}

@MainActor
private struct CuratedThemeCard:View{
    @ObservedObject var store:HostStore
    let theme:CuratedPetTheme
    @State private var plan:RenderPlan?
    @State private var failure:String?
    var body:some View{
        VStack(alignment:.leading,spacing:9){
            if let plan{
                HostCompositionSample(plan:plan,logicalSize:hostSampleSize(wide:false))
                    .frame(maxWidth:.infinity).accessibilityHidden(true)
            }else{
                RoundedRectangle(cornerRadius:20).fill(ThemeColor.color(theme.palette.colors.background))
                    .aspectRatio(1,contentMode:.fit)
                    .overlay{
                        if let image=CuratedPetArt.image(theme.animal,finish:.plush){
                            Image(uiImage:image).resizable().scaledToFit().padding(18)
                        }else{Text(failure ?? "正在读取本机素材").font(.caption).foregroundStyle(.secondary).padding(12)}
                    }.accessibilityHidden(true)
            }
            HStack(spacing:5){
                Text(theme.label).font(.headline).lineLimit(1)
                Spacer(minLength:2)
                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(theme.explanation).font(.caption).foregroundStyle(.secondary)
                .lineLimit(2,reservesSpace:true).frame(maxWidth:.infinity,alignment:.topLeading)
        }
        .padding(10)
        .frame(maxWidth:.infinity,alignment:.topLeading)
        .background(.background,in:RoundedRectangle(cornerRadius:22))
        .task(id:theme){
            do{plan=try CuratedPetPreview.build(theme:theme,name:theme.label,animal:theme.animal,finish:.plush,palette:theme.palette,store:store).1;failure=nil}
            catch{failure=error.localizedDescription}
        }
    }
}

@MainActor
private struct CuratedPetWizard:View{
    @ObservedObject var store:HostStore
    let theme:CuratedPetTheme
    let original:ComponentPackage?
    let originalAuthority:WorkshopSaveAuthority?
    let onCreated:(UUID)->Void
    @State private var name:String
    @State private var animal:WorkshopAnimal?
    @State private var finish:AnimalFinish = .plush
    @State private var palette:CuratedPetPalette?
    @State private var plan:RenderPlan?
    @State private var message:String?
    private struct PreviewKey:Hashable{
        let animal:WorkshopAnimal?
        let finish:AnimalFinish
        let palette:CuratedPetPalette?
    }
    init(store:HostStore,theme:CuratedPetTheme,original:ComponentPackage?=nil,onCreated:@escaping(UUID)->Void){
        self.store=store;self.theme=theme;self.original=original;self.onCreated=onCreated
        self.originalAuthority=original.flatMap{p in store.instances.first(where:{$0.packageID==p.id}).flatMap{
            try? WorkshopSaveAuthority(package:p,instanceID:$0.id)
        }}
        _name=State(initialValue:original?.name ?? theme.label)
        // An imported, advanced-edited theme may contain custom art or colors.
        // Do not guess their origin. Only an explicit choice replaces them.
        _animal=State(initialValue:original==nil ? theme.animal:nil)
        _palette=State(initialValue:original==nil ? theme.palette:nil)
    }
    private var trimmedName:String{name.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var key:PreviewKey{.init(animal:animal,finish:finish,palette:palette)}
    private func build(_ name:String)throws->(ComponentPackage,RenderPlan){
        if var package=original{
            guard var composition=package.template.composition,composition.layout == .petScene,
                  composition.modules.count==2,composition.modules[1].kind == .image else{throw HostError.invalid("该主题不再使用精品场景布局")}
            package.name=name
            if let animal{
                composition.modules[1].image=try animal.imageData(finish)
                package.summary=animal.label+" · "+finish.label+" · "+composition.modules[0].kind.label+"；角色为本机静态插画。"
                package.template.title = .init(parameterID:nil,fallback:.string(animal.label+"伙伴"))
                package.template.composition=composition
            }
            if let palette{
                let colors=palette.colors
                WorkshopCodec.set(&package,\.background,.hexColor(colors.background))
                WorkshopCodec.set(&package,\.accent,.hexColor(colors.accent))
            }
            try SchemaValidator.package(package)
            guard let originalAuthority else{throw HostError.unavailable("原组件已删除，请返回")}
            let plan=try store.previewWorkshopPackage(package,authority:originalAuthority)
            guard let compiled=plan.composition,CompositionGeometry.fitsDesktop(compiled,width:158,height:158) else{throw HostError.invalid("当前布局不能在代表性小号桌面显示")}
            return (package,plan)
        }
        guard let animal,let palette else{throw HostError.invalid("请选择动物和颜色")}
        return try CuratedPetPreview.build(theme:theme,name:name,animal:animal,finish:finish,palette:palette,store:store)
    }
    private func create(){
        guard !store.isCommitting else{return}
        do{
            guard SchemaValidator.cleanName(trimmedName,max:48) else{throw HostError.invalid("名称应为 1 至 48 个字，不含控制字符")}
            let (package,_)=try build(trimmedName)
            let authority=originalAuthority,editing=original != nil
            Task{do{
                if editing {
                    guard let authority else{throw HostError.unavailable("原组件已删除，请返回")}
                    try await store.replaceWorkshopPackage(package,authority:authority)
                }else{try await store.importPackage(package)}
                onCreated(package.id)
            }catch{message=error.localizedDescription}}
        }catch{message=error.localizedDescription}
    }
    private var preview:some View{
        VStack(spacing:10){
            if let plan{
                HostCompositionSample(plan:plan,logicalSize:hostSampleSize(wide:false))
                    .frame(maxWidth:.infinity)
                    .accessibilityLabel("小号桌面尺寸预览")
            }else{
                if message==nil{ProgressView().frame(width:158,height:158)}
                else{ContentUnavailableView("预览不可用",systemImage:"exclamationmark.triangle").frame(minHeight:158)}
            }
            Text("小号桌面预览 · 按实际桌面比例")
                .font(.caption2).foregroundStyle(.secondary)
            Label("真实本机数据 · 排版预览（桌面适用时播放）",systemImage:"checkmark.shield")
                .font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity)
    }
    private var animalPicker:some View{
        VStack(alignment:.leading,spacing:13){
            Text("动物和画风").font(.headline)
            if original != nil{Text(animal==nil ? "保留当前插画。选择下方动物后才会替换所有组件设置的素材。":"保存后替换组件共享插画，当前组件的独立设置与数据不变。").font(.caption).foregroundStyle(.secondary)}
            Picker("画风",selection:$finish){
                ForEach(AnimalFinish.allCases){Text($0.label).tag($0)}
            }.pickerStyle(.segmented)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:4),spacing:8){
                ForEach(WorkshopAnimal.allCases){candidate in
                    if let image=CuratedPetArt.image(candidate,finish:finish){
                        Button{animal=candidate}label:{
                            VStack(spacing:5){
                                Image(uiImage:image).interpolation(finish == .pixel ? .none:.medium)
                                    .resizable().scaledToFit().frame(height:56)
                                Text(candidate.label).font(.caption2).lineLimit(1)
                            }
                            .frame(maxWidth:.infinity).padding(.vertical,8)
                            .background(animal==candidate ? hostAccent.opacity(0.10):Color(uiColor:.secondarySystemGroupedBackground),
                                        in:RoundedRectangle(cornerRadius:13))
                            .overlay{RoundedRectangle(cornerRadius:13).strokeBorder(animal==candidate ? hostAccent:Color.clear,lineWidth:1.4)}
                            .overlay(alignment:.topTrailing){
                                if animal==candidate{Image(systemName:"checkmark.circle.fill").font(.caption2).foregroundStyle(hostAccent).padding(4)}
                            }
                        }.buttonStyle(.plain).accessibilityLabel(finish.label+" "+candidate.label)
                            .accessibilityAddTraits(animal==candidate ? .isSelected:[])
                    }
                }
            }
        }.hostPanel()
    }
    private var palettePicker:some View{
        VStack(alignment:.leading,spacing:13){
            Text("普通背景配色").font(.headline)
            Text(PersonalGlassDeployment.authorized ? "普通背景颜色在 App 的此组件外观中设置。修改颜色不会改变其他独立组件；原生玻璃入口不读普通底色。":"普通背景颜色在 App 的此组件外观中设置。修改颜色不会改变其他独立组件。")
                .font(.caption).foregroundStyle(.secondary)
            Label("动物动画",systemImage:"pawprint.fill").font(.subheadline.weight(.medium))
            Text("原小猪、企鹅、水獭使用已验证的原色逐姿态动画；精品工作主题的对应毛绒伙伴按班表自动播放：企鹅工作时踏步，下班、午休和休息日自然打游戏。其他画风保持原图；桌面编辑中可选静态或原示例的动作预览（不代表真实状态）。低电量/减少动态效果下优先完整静态。水獭启用真实天气后按中央气象台有效天气状态选择动作；未配置或无有效数据不假装下雨。")
                .font(.caption).foregroundStyle(.secondary)
            if PersonalGlassDeployment.authorized{
                Text("本次个人验收提供普通、透明玻璃、折射玻璃三个真实系统入口；都可选择同一组件。普通底色只在普通入口生效。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if original != nil{
                Text("修改组件默认配色。已有组件或组件颜色覆盖保留原值；在参数页可恢复默认。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing:10){
                ForEach(CuratedPetPalette.allCases){choice in
                    Button{palette=choice}label:{
                        VStack(spacing:7){
                            Circle().fill(ThemeColor.color(choice.colors.background)).frame(width:42,height:42)
                                .overlay{Circle().fill(ThemeColor.color(choice.colors.accent)).frame(width:17,height:17)}
                                .overlay{Circle().strokeBorder(palette==choice ? hostAccent:Color.primary.opacity(0.10),lineWidth:palette==choice ? 2:1)}
                            Text(choice.label).font(.caption).lineLimit(1)
                        }.frame(maxWidth:.infinity).frame(minHeight:64)
                    }.buttonStyle(.plain).accessibilityAddTraits(palette==choice ? .isSelected:[])
                }
            }
        }.hostPanel()
    }
    var body:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:17){
                HostPageTitle(title:original==nil ? theme.label:"主题设置",subtitle:original==nil ? theme.explanation:"修改名称、动物插画与默认配色。")
                preview
                VStack(alignment:.leading,spacing:8){
                    Text("组件名称").font(.headline)
                    TextField("输入你的组件名称",text:$name).textFieldStyle(.roundedBorder)
                    Text("名称只用于组件库和组件选择，不替换画面上的数据文字。").font(.caption).foregroundStyle(.secondary)
                }.hostPanel()
                animalPicker
                palettePicker
                VStack(alignment:.leading,spacing:8){
                    Label("数据与班表",systemImage:theme.icon).font(.headline)
                    Text(original != nil ? "班表和月薪按组件单独设置。这里不会更改任何已有组件的私有数据。" : theme == .savings ? "创建后填写当前组件的月薪与班表。未设置的值不会用示例金额代替。":"创建后核对工作日与工作时段。本机班表之外的时刻不会继续累计。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("只保存在本机，无需访问银行、日历或网络。").font(.caption).foregroundStyle(.secondary)
                }.hostPanel()
                if let message{ErrorBanner(message:message,dismiss:{self.message=nil})}
            }.padding(18)
        }
        .hostPageBackground()
        .navigationTitle("设置主题").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom){
            Button(action:create){Label(original==nil ? "创建并设置数据":"保存主题设置",systemImage:"checkmark").frame(maxWidth:.infinity)}
                .buttonStyle(.glassProminent).controlSize(.large)
                .disabled(!SchemaValidator.cleanName(trimmedName,max:48) || plan==nil)
                .padding(.horizontal,18).padding(.vertical,8).background(.regularMaterial)
        }
        .hostCommitInteraction(store.isCommitting)
        .task(id:key){
            // Publish only from the exact currently selected options.
            do{plan=try build(original?.name ?? theme.label).1;message=nil}
            catch{plan=nil;message=error.localizedDescription}
        }
    }
}

@MainActor
private struct PureMediaEditor:View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let original:ComponentPackage?
    let instanceID:UUID?
    let onSaved:(UUID)->Void
    @State private var name:String
    @State private var fit:PureMediaFit
    @State private var input:PureMediaInput?
    @State private var action:NativePetAction?
    @State private var family:Int=1
    @State private var picking=false
    @State private var busy=false
    @State private var error:String?
    @State private var preview:RenderPlan?
    init(store:HostStore,original:ComponentPackage?=nil,instanceID:UUID?=nil,onSaved:@escaping(UUID)->Void){
        self.store=store;self.original=original;self.instanceID=instanceID;self.onSaved=onSaved
        let media=original?.template.composition?.media
        _name=State(initialValue:original?.name ?? "我的动画")
        _fit=State(initialValue:media?.fit ?? .fill)
        _action=State(initialValue:media?.action)
        if let image=original?.template.composition?.modules.first?.image{
            _input=State(initialValue:PureMediaInput(image:image,gif:media?.gif))
        }
    }
    private func refresh(){
        guard let input else{preview=nil;return}
        do{
            let p=try input.package(name:"纯媒体预览",fit:fit,action:action)
            let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
            preview=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],
                revision:1,publicationID:i.id,createdAt:Date())
        }catch{self.error=error.localizedDescription;preview=nil}
    }
    private func bundled(_ a:NativePetAction){
        do{
            guard let url=Bundle.main.url(forResource:a.still,withExtension:"png") else{throw HostError.unavailable("此内置动作未安装")}
            let bytes=try AtomicFiles.readChecked(url,maxBytes:HostLimits.imageBytes)
            try SchemaValidator.image(bytes)
            input=PureMediaInput(image:bytes,gif:nil);action=a;fit = .fit;error=nil;refresh()
        }catch{self.error=error.localizedDescription}
    }
    private func save(){
        guard !busy,let input else{return}
        busy=true;error=nil
        Task{
            defer{busy=false}
            do{
                let p=try input.package(name:name.trimmingCharacters(in:.whitespacesAndNewlines),fit:fit,action:action,original:original)
                if let original,let instanceID{
                    let authority=try WorkshopSaveAuthority(package:original,instanceID:instanceID)
                    try await store.replaceWorkshopPackage(p,authority:authority)
                }else{try await store.importPackage(p)}
                onSaved(p.id);dismiss()
            }catch{self.error=error.localizedDescription}
        }
    }
    var body:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:18){
                TextField("组件名称（仅用于选择）",text:$name).textFieldStyle(.roundedBorder)
                Picker("预览大小",selection:$family){
                    Text("小号").tag(0);Text("中号").tag(1);Text("大号").tag(2)
                }.pickerStyle(.segmented)
                if let preview{
                    let size:CGSize=family == 0 ? .init(width:158,height:158):family == 1 ? .init(width:338,height:158):.init(width:338,height:354)
                    NativeRenderView(plan:preview,mode:.appPreview)
                        .frame(width:size.width,height:size.height)
                        .clipShape(RoundedRectangle(cornerRadius:24)).frame(maxWidth:.infinity)
                }
                Button{picking=true}label:{Label("从文件选择 PNG / JPEG / GIF",systemImage:"photo")}.buttonStyle(.glass)
                    .accessibilityIdentifier("media.chooseFile")
                Menu{
                    Button("小猪 · 午睡"){bundled(.pigNap)}
                    Button("企鹅 · 踏步"){bundled(.penguinStep)}
                    Button("兔子 · 游戏"){bundled(.rabbitGame)}
                    Button("狗狗 · 散步"){bundled(.dogWalk)}
                }label:{Label("选择内置桌面动作",systemImage:"play.rectangle")}.buttonStyle(.glass)
                Picker("画面比例",selection:$fit){ForEach(PureMediaFit.allCases,id:\.self){Text($0.label).tag($0)}}.pickerStyle(.segmented)
                Text("仅展示媒体，不读取工资、班表、天气。背景随桌面选择的材质；透明像素可保留。").font(.footnote).foregroundStyle(.secondary)
                if input?.gif != nil{
                    if input?.compressed == true {Text("已自动压缩 GIF 到本地安全预算，保留帧序列。").font(.footnote).foregroundStyle(.secondary)}
                    Label("GIF 在 App 内循环播放；桌面当前显示首帧，暂不支持任意 GIF 持续播放。",systemImage:"info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }else if action != nil{
                    Label("内置动作复用原生时钟字形。桌面播放仍受系统材质、低电量和减少动态效果限制。",systemImage:"info.circle").font(.footnote).foregroundStyle(.secondary)
                }
                if let error{Text(error).font(.footnote).foregroundStyle(.red)}
                Button(action:save){Label(original == nil ? "创建组件":"保存修改",systemImage:"checkmark").frame(maxWidth:.infinity)}
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .disabled(input==nil || preview==nil || !SchemaValidator.cleanName(name.trimmingCharacters(in:.whitespacesAndNewlines),max:48))
                    .accessibilityIdentifier("media.save")
            }.padding(18)
        }.navigationTitle("纯媒体展示").navigationBarTitleDisplayMode(.inline)
        .onAppear{refresh()}.onChange(of:fit){_,_ in refresh()}
        .disabled(busy).interactiveDismissDisabled(busy)
        .fileImporter(isPresented:$picking,allowedContentTypes:[.png,.jpeg,.gif]){result in
            do{
                let url=try result.get();busy=true
                Task{defer{busy=false};do{input=try await HostRepository.performFile(PureMediaReadCommand(url:url));action=nil;error=nil;refresh()}catch{self.error=error.localizedDescription}}
            }catch{self.error=error.localizedDescription}
        }
    }
}

private struct AddPackageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HostStore
    let onCreated:(UUID,Bool)->Void
    @State private var picking = false
    @State private var reading=false
    @State private var review: ComponentPackage?
    @State private var name = "我的组件"
    @State private var message: String?
    @State private var advanced=false
    @State private var legacy=false
    @State private var previewWizard=SimulatorPreviewSelection.page == "curated"
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    HostPageTitle(title:"精品主题",subtitle:"选一位桌面伙伴，或从空白记录开始使用日常工具。")
                    LazyVGrid(columns:[GridItem(.flexible(),spacing:12),GridItem(.flexible(),spacing:12)],alignment:.center,spacing:12){
                        ForEach(CuratedPetTheme.allCases){theme in
                            NavigationLink{
                                CuratedPetWizard(store:store,theme:theme,onCreated:{onCreated($0,false);dismiss()})
                            }label:{
                                CuratedThemeCard(store:store,theme:theme)
                            }.buttonStyle(.plain)
                        }
                    }
                    NavigationLink{
                        PureMediaEditor(store:store,onSaved:{onCreated($0,false);dismiss()})
                    }label:{
                        HStack{
                            Label("纯媒体展示",systemImage:"play.rectangle.on.rectangle")
                            Spacer();Image(systemName:"chevron.right").foregroundStyle(.secondary)
                        }.padding(16).hostPanel()
                    }.buttonStyle(.plain).accessibilityIdentifier("media.new")
                    Label("14 种动物 · 3 种画风 · 本机渲染",systemImage:"pawprint")
                        .font(.caption).foregroundStyle(.secondary)
                    VStack(alignment:.leading,spacing:8){
                        Text("日常工具").font(.title3.weight(.semibold))
                        Text("从空白记录开始，添加后即可使用。").font(.caption).foregroundStyle(.secondary)
                        ForEach(PracticalTheme.allCases){theme in
                            Button{
                                let p=theme.make(name:theme.label)
                                Task{do{try await store.importPackage(p);onCreated(p.id,false);dismiss()}
                                catch{message=error.localizedDescription}}
                            }label:{
                                HStack(spacing:12){
                                    Image(systemName:theme.icon).font(.title3).frame(width:42,height:42)
                                        .foregroundStyle(ThemeColor.color(theme.palette.1)).background(ThemeColor.color(theme.palette.0),in:RoundedRectangle(cornerRadius:12))
                                    VStack(alignment:.leading,spacing:3){Text(theme.label).font(.headline);Text(theme.hint).font(.caption).foregroundStyle(.secondary)}
                                    Spacer(minLength:2);Image(systemName:"plus").foregroundStyle(.secondary)
                                }.frame(minHeight:46).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("practical.create."+theme.rawValue)
                            if theme != .habit{Divider()}
                        }
                    }.hostPanel()
                    if let message { ErrorBanner(message:message,dismiss:{self.message=nil}) }
                    Button{picking=true}label:{
                        HStack(spacing:12){
                            Image(systemName:"folder.badge.plus").font(.title2).foregroundStyle(hostAccent)
                            VStack(alignment:.leading,spacing:4){
                                Text("导入已有组件").font(.headline)
                                Text("从「文件」导入 .wpack 或 .json，先校验再保存").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength:4)
                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }.frame(minHeight:54).hostPanel()
                    }.buttonStyle(.plain)
                    DisclosureGroup("高级编辑 · 自由组装与代码",isExpanded:$advanced){
                        VStack(alignment:.leading,spacing:12){
                            Text("从空白布局开始，在工作台自由添加图像、数据模块，或编辑声明式 JSON。").font(.footnote).foregroundStyle(.secondary)
                            TextField("组件名称",text:$name).textFieldStyle(.roundedBorder)
                            Button{
                                let p=PackageImport.blank(name:name.trimmingCharacters(in:.whitespacesAndNewlines))
                                Task{do{try await store.importPackage(p);onCreated(p.id,true);dismiss()}
                                catch{message=error.localizedDescription}}
                            }label:{Label("从空白进入工作台",systemImage:"hammer").frame(maxWidth:.infinity)}
                                .buttonStyle(.glass).controlSize(.large)
                                .disabled(!SchemaValidator.cleanName(name.trimmingCharacters(in:.whitespacesAndNewlines),max:48))
                            Label("不支持运行 SWT、JS 或 JSX。",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)
                        }.padding(.top,12)
                    }.font(.headline).hostPanel()
                    DisclosureGroup("雨窗演示（可选）",isExpanded:$legacy){
                        VStack(alignment:.leading,spacing:8){
                            Text("手动数据的动画演示，不会自动加入组件库。组件库中带「内置」角标的三款组件可以直接编辑。").font(.caption).foregroundStyle(.secondary)
                            Button{review=WidgetCompiler.example()}label:{
                                Label("雨窗 · 原生动画演示",systemImage:"cloud.rain").frame(maxWidth:.infinity,alignment:.leading).frame(minHeight:44)
                            }.buttonStyle(.plain)
                        }.padding(.top,12)
                    }.font(.headline).hostPanel()
                    Label("离线主题 · 不执行脚本 · 不请求额外权限",systemImage:"lock.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(18)
            }.hostPageBackground()
            .navigationTitle("添加组件").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented:$previewWizard){
                CuratedPetWizard(store:store,theme:.savings,onCreated:{onCreated($0,false);dismiss()})
            }
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("关闭") { dismiss() } } }
            .fileImporter(isPresented:$picking,allowedContentTypes:[.widgetPackage,.json,.data],allowsMultipleSelection:false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    guard !reading else{return};reading=true
                    Task{defer{reading=false};do{review=try await HostRepository.performFile(PackageReadFileCommand(url:url))}catch{message=error.localizedDescription}}
                } catch { message = error.localizedDescription }
            }
            .sheet(item:$review) { package in
                ImportReviewSheet(store:store,package:package,onAccepted:{id in onCreated(id,false);dismiss()})
            }
        }
        .disabled(reading || store.isCommitting).interactiveDismissDisabled(reading || store.isCommitting)
        .overlay(alignment:.topTrailing){if reading{ProgressView().padding(10).accessibilityLabel("正在校验组件包")}}
        .presentationDragIndicator(.visible)
    }

}

@MainActor
private struct ImportReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HostStore
    let package: ComponentPackage
    let onAccepted: (UUID) -> Void
    @State private var message:String?
    private var duplicate: Bool { store.packages.contains(where:{$0.id==package.id}) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    Label("结构检查已完成",systemImage:"checkmark.circle.fill").font(.headline).foregroundStyle(.green)
                    Text(package.name).font(.largeTitle.weight(.semibold))
                    Text(package.summary).foregroundStyle(.secondary)
                    VStack(alignment:.leading,spacing:11) {
                        LabeledContent("包格式",value:"WPACK / JSON \(package.schemaVersion)")
                        LabeledContent("版本",value:String(package.version))
                        LabeledContent("参数定义",value:"\(package.parameters.count) 项")
                        LabeledContent("渲染类型",value:package.template.kind == .composition ? "模块组合" : (package.template.kind == .metric ? "图文卡片" : "原生雨窗"))
                        let images=(package.template.composition?.modules.compactMap(\.image) ?? []) + (package.poster.map{[$0]} ?? [])
                        LabeledContent("单帧素材",value:images.isEmpty ? "无":"\(images.count) 张 · \(images.reduce(0){$0+$1.count}) B")
                    }.hostPanel()
                    Text("此步骤只检查声明式结构及资源约束，不代表已发布到桌面。保存时会再次校验字段、引用与类型。")
                        .font(.footnote).foregroundStyle(.secondary)
                    if duplicate { Label("同一项目 ID 已存在。仅允许另存为新项目，不覆盖。",systemImage:"info.circle").font(.footnote) }
                    if let message { ErrorBanner(message:message,dismiss:{self.message=nil}) }
                    Button {
                        guard !store.isCommitting else{return}
                        var p=package
                        if duplicate {p.id=UUID();p.name=String((p.name+" 副本").prefix(48))}
                        let accepted=p
                        Task{do{try await store.importPackage(accepted);dismiss();onAccepted(accepted.id)}
                        catch{message=error.localizedDescription}}
                    } label: {
                        Label(duplicate ? "另存为新项目" : "仅导入项目",systemImage:"square.and.arrow.down").frame(maxWidth:.infinity)
                    }.buttonStyle(.glassProminent).controlSize(.large)
                }.padding(20)
            }.hostPageBackground()
            .navigationTitle("导入确认").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } } }
        }.hostCommitInteraction(store.isCommitting).presentationDragIndicator(.visible)
    }
}

@MainActor
private struct PackageDetailPage:View{
    @ObservedObject var store:HostStore
    let packageID:UUID
    var body:some View{
        if let record=store.instances.first(where:{$0.packageID==packageID}){
            InstanceDetailPage(store:store,instanceID:record.id)
        }else{ContentUnavailableView("组件不存在",systemImage:"square.dashed")}
    }
}

private struct NameSheet: View {
    static let componentHelp="用于识别组件库和桌面编辑中的组件，不替换画面中的数据文字。"
    static let instanceHelp=componentHelp
    @Environment(\.dismiss) private var dismiss
    @FocusState private var fieldFocused:Bool
    let title:String,help:String
    @State private var onSave:@MainActor (String)async throws->Void
    @State private var name:String
    @State private var message:String?
    @State private var saving=false
    private var trimmed:String{name.trimmingCharacters(in:.whitespacesAndNewlines)}
    init(title:String,initial:String,help:String="用于在组件库中区分这个组件。",onSave:@escaping @MainActor (String)async throws->Void){
        self.title=title;self.help=help;_onSave=State(initialValue:onSave);_name=State(initialValue:initial)
    }
    private func save(){
        guard !saving else{return}
        guard SchemaValidator.cleanName(trimmed,max:48) else{message="请填写 1 至 48 个字，不能包含换行或控制字符。";return}
        let value=trimmed;saving=true
        Task{defer{saving=false};do{try await onSave(value);dismiss()}catch{message=error.localizedDescription}}
    }
    var body:some View{
        NavigationStack{
            Form{
                Section{
                    HStack{
                        TextField("请输入名称",text:$name).focused($fieldFocused).submitLabel(.done)
                            .onSubmit{save()}.textInputAutocapitalization(.never).autocorrectionDisabled()
                        if !name.isEmpty{Button{ name="";fieldFocused=true }label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.buttonStyle(.borderless).accessibilityLabel("清空名称")}
                    }
                }header:{Text("名称")}footer:{Text(help)}
                if let message{Text(message).font(.footnote).foregroundStyle(.red)}
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("保存",action:save).disabled(trimmed.isEmpty)}
            }
            .onAppear{fieldFocused=true}
        }.hostCommitInteraction(saving).presentationDetents([.medium,.large])
    }
}

private struct CustomFieldDeletion{
    let instanceID:UUID
    let componentName:String
    let definition:ParameterDefinition
    var title:String{"移除「"+definition.label+"」？"}
    var message:String{"从「"+componentName+"」移除此自定义字段及其值；若模板引用此字段，保留声明中的回退值。"}
}

private struct EditRequest: Identifiable {
    let id=UUID()
    let definition: ParameterDefinition
    let value: ParameterValue
    let source: ParameterSource
    let hasOverride: Bool
    let scope: ParamScope
    let ownerID:UUID?
    var capturedInstanceID:UUID?=nil
}

private func colorFromHex(_ text:String)->Color? {
    guard text.first=="#" else{return nil}
    let digits=String(text.dropFirst())
    guard [6,8].contains(digits.count),let n=UInt64(digits,radix:16) else{return nil}
    let a=digits.count==8 ? 8:0
    return Color(red:Double((n>>(16+a))&255)/255,green:Double((n>>(8+a))&255)/255,blue:Double((n>>a)&255)/255,opacity:a==8 ? Double(n&255)/255:1)
}
private struct ParameterValueRow: View {
    let definition:ParameterDefinition
    let value:ParameterValue
    let source:ParameterSource
    var displayOverride:String? = nil
    let action:()->Void
    var body:some View {
        Button(action:action) {
            HStack(alignment:.center,spacing:11) {
                VStack(alignment:.leading,spacing:4) {
                    Text(definition.label).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    Text(chineseSource(source)+" · "+chineseType(definition.type)).font(.caption).foregroundStyle(source == .schema ? Color.secondary:hostAccent)
                }
                Spacer(minLength:8)
                if definition.type == .color,displayOverride==nil,let hex=value.text,let c=colorFromHex(hex) {
                    RoundedRectangle(cornerRadius:6).fill(c).frame(width:25,height:25)
                        .overlay{RoundedRectangle(cornerRadius:6).strokeBorder(.secondary.opacity(0.32),lineWidth:0.7)}
                }
                Text(displayOverride ?? (value.display.isEmpty ? "（空文本）" : value.display)).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.trailing)
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.frame(minHeight:54).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("parameter.row."+definition.id)
    }
}

@MainActor
private struct ParameterCenterPage: View {
    @ObservedObject var store:HostStore
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var scope:ParamScope = ["instance","custom"].contains(SimulatorPreviewSelection.page) ? .instance : (SimulatorPreviewSelection.page=="component" ? .instance:.global)
    @State private var packageID:UUID?
    @State private var instancePackageID:UUID?
    @State private var instanceID:UUID?
    @State private var edit:EditRequest?
    @State private var custom=SimulatorPreviewSelection.page=="custom"
    @State private var message:String?
    @State private var pendingDelete:CustomFieldDeletion?
    @State private var confirmDelete=false
    @State private var renamePackage=false
    @State private var renameInstance=false
    @State private var createInstance=false
    @State private var didPreviewColor=false
    @State private var userGlobalSheet:GlobalSheetRoute?
    @State private var workTarget:WorkEditTarget?
    private var chosenPackage:UUID? {
        if let p=packageID,store.package(for:p) != nil{return p}
        if let selected=store.selectedInstanceID,let r=store.instances.first(where:{$0.id==selected}){return r.packageID}
        return store.packages.first?.id
    }
    private var chosenInstancePackage:UUID? {
        if let p=instancePackageID,store.package(for:p) != nil{return p}
        if let selected=store.selectedInstanceID,let r=store.instances.first(where:{$0.id==selected}){return r.packageID}
        return store.packages.first?.id
    }
    private var groupInstances:[InstanceRecord]{store.instances.filter{$0.packageID==chosenInstancePackage}}
    private var chosenInstance:UUID? {
        if let i=instanceID,groupInstances.contains(where:{$0.id==i}){return i}
        if let i=store.selectedInstanceID,groupInstances.contains(where:{$0.id==i}){return i}
        return groupInstances.first?.id
    }
    private var globalDefinitions:[ParameterDefinition] {
        var seen=Set<String>()
        return store.packages.flatMap(\.parameters).filter{$0.allowsGlobal && seen.insert($0.id).inserted}.sorted{$0.label<$1.label}
    }
    var body:some View{parameterDialogs(parameterNameSheets(parameterSheets(parameterContent)))}
    private var parameterContent:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HostPageTitle(title:"参数中心",subtitle:"全局继承与每个独立组件的设置")
                HStack(spacing:0) {
                    ForEach([ParamScope.global,.instance]){item in
                        Button {
                            withAnimation(reducedMotion ? nil:.smooth(duration:0.26)){scope=item}
                        } label:{Text(item.title).font(.subheadline.weight(scope==item ? .semibold:.regular))
                            .foregroundStyle(scope==item ? hostAccent:.secondary).frame(maxWidth:.infinity,minHeight:44)
                            .background(scope==item ? hostAccent.opacity(0.105):Color.clear,in:Capsule())}
                            .buttonStyle(.plain).accessibilityAddTraits(scope==item ? .isSelected:[])
                    }
                }.padding(4).background(.background,in:Capsule())
                Text(scope.description).font(.footnote).foregroundStyle(.secondary)
                if let message{ErrorBanner(message:message,dismiss:{self.message=nil})}
                Group {
                    switch scope {
                    case .global:globalContent
                    case .component:componentContent
                    case .instance:instanceContent
                    }
                }.id(scope).transition(reducedMotion ? .identity:.opacity.combined(with:.offset(y:5)))
                DisclosureGroup("参数继承规则") {
                    Text("此组件设置优先，其次是全局设置，最后是定义默认值。只有明确允许共享的字段才会继承全局值。恢复继承不会清空数据。")
                        .font(.footnote).foregroundStyle(.secondary).padding(.top,7)
                }.font(.subheadline).hostPanel(17)
            }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
        }.hostPageBackground().navigationTitle("").navigationBarTitleDisplayMode(.inline).toolbar(.hidden,for:.navigationBar)
    }
    private func parameterSheets<V:View>(_ content:V)->some View{
        content
        .sheet(item:$userGlobalSheet){route in
            UserGlobalSheet(store:store,entry:route.entry)
        }
        .sheet(item:$edit){r in parameterEdit(r)}
        .sheet(isPresented:$custom){if let id=chosenInstance {CustomParameterSheet{d in try await store.addCustomParameter(instanceID:id,definition:d)}}}
        .sheet(item:$workTarget){WorkSettingsSheet(store:store,target:$0)}
    }
    private func parameterNameSheets<V:View>(_ content:V)->some View{
        content
        .sheet(isPresented:$renamePackage){if let id=chosenPackage,let p=store.package(for:id),let owner=store.confirmedOwner(for:p){NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp){n in try await store.renamePackage(id,name:n,expectedOwner:owner)}}}
        .sheet(isPresented:$renameInstance){if let id=chosenInstance,let r=store.instances.first(where:{$0.id==id}),let p=store.package(for:r.packageID),let owner=store.confirmedOwner(for:p,instanceID:id){NameSheet(title:"修改组件名称",initial:r.name,help:NameSheet.instanceHelp){n in try await store.renameInstance(id,name:n,expectedOwner:owner)}}}
        .sheet(isPresented:$createInstance){if let id=chosenInstancePackage,let p=store.package(for:id),let owner=store.confirmedOwner(for:p){NameSheet(title:"新增独立组件",initial:p.name+" \(groupInstances.count+1)"){n in
            try await store.createInstance(packageID:id,name:n,expectedOwner:owner);instanceID=store.selectedInstanceID
        }}}
    }
    private func parameterDialogs<V:View>(_ content:V)->some View{
        content
        .confirmationDialog(pendingDelete?.title ?? "移除自定义字段？",isPresented:$confirmDelete,titleVisibility:.visible,presenting:pendingDelete) { target in
            Button("移除",role:.destructive){pendingDelete=nil;Task{do{try await store.removeCustomParameter(instanceID:target.instanceID,expectedDefinition:target.definition)}catch{message=error.localizedDescription}}}
            Button("取消",role:.cancel){pendingDelete=nil}
        } message:{ target in Text(target.message) }
        .onAppear {
            if SimulatorPreviewSelection.page=="color",!didPreviewColor,let d=globalDefinitions.first(where:{$0.type == .color}) {
                didPreviewColor=true
                let v=store.globalValues[d.id]
                edit=EditRequest(definition:d,value:v ?? d.defaultValue,source:v==nil ? .schema:.global,hasOverride:v != nil,scope:.global,ownerID:nil)
            }
        }
    }
    @ViewBuilder private var globalContent:some View {
        HStack{
            Text("我的全局参数").font(.headline.weight(.medium))
            Spacer()
            Button{userGlobalSheet=GlobalSheetRoute(entry:nil)}label:{Label("新增参数",systemImage:"plus")}
                .buttonStyle(.glass).accessibilityIdentifier("global.create")
        }
        if store.userGlobalParameters.isEmpty{
            Text("设置一次，让使用同一参数键的组件共享颜色、文字或其他值。")
                .font(.footnote).foregroundStyle(.secondary)
        }else{
            VStack(spacing:0){
                ForEach(store.userGlobalParameters){entry in
                    Button{userGlobalSheet=GlobalSheetRoute(entry:entry)}label:{
                        HStack(spacing:12){
                            Image(systemName:"link").foregroundStyle(hostAccent)
                            VStack(alignment:.leading,spacing:3){
                                Text(entry.label).font(.body)
                                Text(entry.key+" · "+store.globalUsage(entry).description).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer();Text(entry.value.display).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }.padding(.vertical,8).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("global.row."+entry.key)
                    if entry.id != store.userGlobalParameters.last?.id{Divider()}
                }
            }.hostPanel()
        }
        WorkSettingsLink(title:"共享工作班表",subtitle:store.sharedWorkProfile() == nil ? "未设置 · 选择工作日、工作时段与午休" : "已设置 · 按年循环，可单列请假与补班",run:{workTarget = .shared})
        if globalDefinitions.isEmpty {empty("暂无可共享的通用参数")}
        else {
            HStack{Text("组件声明的共享字段").font(.headline.weight(.medium));Spacer();Text("\(store.globalValues.count) 项已设置").font(.caption).foregroundStyle(.secondary)}
            VStack(spacing:0){
                ForEach(globalDefinitions){d in
                    let own=store.globalValues[d.id]
                    let customValue=store.userGlobalParameters.first(where:{$0.matches(d)})?.value
                    let others=store.packages.flatMap(\.parameters).filter{$0.id==d.id && $0.allowsGlobal}
                    let differs=others.contains{$0.defaultValue != d.defaultValue}
                    ParameterValueRow(definition:d,value:own ?? customValue ?? d.defaultValue,source:(own ?? customValue)==nil ? .schema:.global,displayOverride:(own ?? customValue)==nil && differs ? "各组件默认":nil){
                        edit=EditRequest(definition:d,value:own ?? customValue ?? d.defaultValue,source:(own ?? customValue)==nil ? .schema:.global,hasOverride:own != nil,scope:.global,ownerID:nil)
                    }
                    if d.id != globalDefinitions.last?.id{Divider()}
                }
            }.hostPanel()
        }
    }
    @ViewBuilder private var componentContent:some View {
        if let id=chosenPackage,let p=store.package(for:id) {
            Text("选择组件").font(.headline.weight(.medium))
            PackageChooser(store:store,selected:id){packageID=$0}
            Button{renamePackage=true}label:{HStack{Text("组件名称").font(.subheadline.weight(.medium));Spacer();Text(p.name).foregroundStyle(.secondary);Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)}.frame(minHeight:37)}.buttonStyle(.plain).hostPanel(17)
            HStack{Text("组件参数").font(.headline.weight(.medium));Spacer();Text("\(store.instances.filter{$0.packageID==id}.count) 个组件可继承").font(.caption).foregroundStyle(.secondary)}
            let overrides=store.componentOverrides(for:id)
            let internalKeys=Set(PracticalTheme.match(p)?.defs.map(\.id) ?? [])
            let fields=p.parameters.filter{!internalKeys.contains($0.id)}
            VStack(spacing:0){
                ForEach(fields){d in
                    let own=overrides[d.id]
                    let shared=store.effectiveGlobals(for:p)[d.id]
                    let source:ParameterSource=own != nil ? .component:(shared != nil ? .global:.schema)
                    ParameterValueRow(definition:d,value:own ?? shared ?? d.defaultValue,source:source){
                        edit=EditRequest(definition:d,value:own ?? shared ?? d.defaultValue,source:source,hasOverride:own != nil,scope:.component,ownerID:id,capturedInstanceID:store.instances.first(where:{$0.packageID==id})?.id)
                    }
                    if d.id != fields.last?.id{Divider()}
                }
                if fields.isEmpty{Text(internalKeys.isEmpty ? "当前组件未声明参数":"日常记录请在组件详情中修改").font(.footnote).foregroundStyle(.secondary)}
            }.hostPanel()
        }else{empty("暂无组件")}
    }
    @ViewBuilder private var instanceContent:some View {
        if let package=chosenInstancePackage.flatMap({store.package(for:$0)}) {
            Text("选择组件").font(.headline.weight(.medium))
            PackageChooser(store:store,selected:package.id){id in instancePackageID=id;instanceID=store.instances.first(where:{$0.packageID==id})?.id;if let instanceID{store.selectedInstanceID=instanceID}}
            if let id=chosenInstance,let r=groupInstances.first(where:{$0.id==id}){
                if package.usesWorkSchedule || store.instanceWorkProfile(id) != nil || store.monthlyPayText(id) != nil {
                    WorkSettingsLink(title:"工作班表与收入",subtitle:"此组件 · 继承或另设班表，月薪仅本机填写",run:{workTarget = .instance(id)})
                }
                HStack{Text("此组件参数").font(.headline.weight(.medium));Spacer();Button{renameInstance=true}label:{Label("改名",systemImage:"pencil")}.buttonStyle(.glass)}
                let internalKeys=Set(PracticalTheme.match(package)?.defs.map(\.id) ?? [])
                let values=store.resolvedParameters(for:id).filter{!internalKeys.contains($0.id)}
                VStack(spacing:0){
                    ForEach(values){item in
                        HStack {
                            ParameterValueRow(definition:item.definition,value:item.value,source:item.source){edit=EditRequest(definition:item.definition,value:item.value,source:item.source,hasOverride:r.overrides[item.definition.id] != nil,scope:.instance,ownerID:id)}
                            if r.customDefinitions.contains(where:{$0.id==item.definition.id}){Button(role:.destructive){pendingDelete = .init(instanceID:id,componentName:package.name,definition:item.definition);confirmDelete=true}label:{Image(systemName:"trash").frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel("移除自定义字段")}
                        }
                        if item.id != values.last?.id {Divider()}
                    }
                    if values.isEmpty{Text("此组件尚无参数").font(.footnote).foregroundStyle(.secondary)}
                }.hostPanel()
                Button{custom=true}label:{Label("新增自定义参数",systemImage:"plus").frame(maxWidth:.infinity)}.buttonStyle(.glass).controlSize(.large)
                Text("自定义参数仅在声明式模板明确引用时生效，不会自动执行代码或申请权限。").font(.footnote).foregroundStyle(.secondary)
            }
        }else{empty("暂无组件")}
    }
    private func parameterEdit(_ request:EditRequest)->ParameterEditSheet{
        let reset:(@MainActor ()async throws->Void)?
        if request.hasOverride{reset={try await save(request,nil)}}else{reset=nil}
        return ParameterEditSheet(request:request,onSave:{v in try await save(request,v)},onReset:reset,store:store,previewInstanceID:previewInstance(for:request))
    }
    private func previewInstance(for request:EditRequest)->UUID?{
        switch request.scope{
        case .global:return nil
        case .component:return request.capturedInstanceID
        case .instance:return request.ownerID
        }
    }
    private func save(_ r:EditRequest,_ v:ParameterValue?)async throws {
        switch r.scope {
        case .global:try await store.setGlobal(r.definition.id,value:v,expectedDefinition:r.definition)
        case .component:
            guard let id=r.ownerID,let row=r.capturedInstanceID else{throw HostError.unavailable("组件身份缺失")}
            try await store.setComponent(packageID:id,id:r.definition.id,value:v,expectedDefinition:r.definition,expectedInstanceID:row)
        case .instance:
            guard let id=r.ownerID else{throw HostError.unavailable("组件身份缺失")}
            try await store.setInstance(instanceID:id,id:r.definition.id,value:v,expectedDefinition:r.definition)
        }
    }
    private func empty(_ title:String)->some View{ContentUnavailableView(title,systemImage:"slider.horizontal.3")}
}

private struct GlobalSheetRoute:Identifiable {
    let id=UUID()
    var entry:UserGlobalParameter?
}

@MainActor
private struct UserGlobalSheet:View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let entry:UserGlobalParameter?
    @State private var name:String
    @State private var key:String
    @State private var type:ParameterType
    @State private var input:String
    @State private var flag:Bool
    @State private var errorMessage:String?
    @State private var saving=false
    @State private var deleting=false
    init(store:HostStore,entry:UserGlobalParameter?){
        self.store=store;self.entry=entry
        _name=State(initialValue:entry?.label ?? "");_key=State(initialValue:entry?.key ?? "")
        _type=State(initialValue:entry?.value.type ?? .text)
        _input=State(initialValue:entry?.value.text ?? entry?.value.number.map{String($0)} ?? "")
        _flag=State(initialValue:entry?.value.bool ?? false)
    }
    private var suggested:[ParameterDefinition]{
        var seen=Set<String>()
        let existing=Set(store.userGlobalParameters.map{$0.key.lowercased()})
        return store.packages.flatMap(\.parameters).filter{
            $0.allowsGlobal && !existing.contains($0.key.lowercased()) && seen.insert($0.key).inserted
        }.sorted{$0.label.localizedStandardCompare($1.label) == .orderedAscending}
    }
    private var draft:UserGlobalParameter?{
        guard let v=try? editedValue(type,input,flag) else{return nil}
        return .init(key:key.trimmingCharacters(in:.whitespacesAndNewlines),label:name.trimmingCharacters(in:.whitespacesAndNewlines),value:v)
    }
    private func resetValue(_ t:ParameterType){
        type=t;flag=false
        switch t{
        case .number:input="0"
        case .color:input="#547E9D"
        case .date:
            let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.calendar=Calendar(identifier:.gregorian);f.dateFormat="yyyy-MM-dd";input=f.string(from:Date())
        default:input=""
        }
    }
    var body:some View{
        NavigationStack{
            Form{
                if entry==nil && !suggested.isEmpty{
                    Section{
                        Menu{
                            ForEach(suggested){d in
                                Button(d.label+" · "+d.key){
                                    name=d.label;key=d.key;type=d.type;flag=d.defaultValue.bool ?? false
                                    input=d.defaultValue.text ?? d.defaultValue.number.map{String($0)} ?? ""
                                }
                            }
                        }label:{Label("从可共享的组件字段选取",systemImage:"link.badge.plus")}
                    }
                }
                Section("参数"){
                    TextField("显示名称",text:$name).accessibilityIdentifier("global.name")
                    TextField("参数键，如 accent",text:$key).textInputAutocapitalization(.never).autocorrectionDisabled().disabled(entry != nil).accessibilityIdentifier("global.key")
                    Picker("类型",selection:Binding(get:{type},set:resetValue)){
                        ForEach(ParameterType.allCases){t in Text(t.label).tag(t)}
                    }.disabled(entry != nil)
                }
                Section("值"){
                    TypedValueInput(type:type,text:$input,flag:$flag,constraint:.init())
                }
                Section("影响范围"){
                    if let draft,!draft.key.isEmpty{Text(store.globalUsage(draft).description).font(.subheadline)}
                    Text("仅允许共享、键和类型一致且值符合约束的字段会采用。已有单独设置的组件不变；未关联的参数仅保存在本机。").font(.footnote).foregroundStyle(.secondary)
                }
                if let errorMessage{Section{Text(errorMessage).foregroundStyle(.red).accessibilityIdentifier("global.error")}}
                if entry != nil{Section{Button("删除全局参数",role:.destructive){deleting=true}.accessibilityIdentifier("global.remove")}}
            }
            .navigationTitle(entry==nil ? "新增全局参数":"编辑全局参数").navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("保存"){
                    guard !saving else{return}
                    guard let draft else{errorMessage=ValueEditError.invalidNumber.localizedDescription;return}
                    let key=entry?.key;saving=true
                    Task{defer{saving=false};do{try await store.saveUserGlobal(draft,editing:key);dismiss()}catch{errorMessage=error.localizedDescription}}
                }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || key.isEmpty).accessibilityIdentifier("global.save")}
            }
            .confirmationDialog("删除此全局参数？",isPresented:$deleting,titleVisibility:.visible){
                Button("确认删除",role:.destructive){
                    if let entry,!saving{let key=entry.key;saving=true
                        Task{defer{saving=false};do{try await store.removeUserGlobal(key);dismiss()}catch{errorMessage=error.localizedDescription}}}
                }
                Button("取消",role:.cancel){}
            }message:{Text("当前采用它的 "+String(entry.map{store.globalUsage($0).used} ?? 0)+" 个组件将回到各自默认值。组件的单独设置不受影响。")}
        }.hostCommitInteraction(saving || store.isCommitting).presentationDragIndicator(.visible)
    }
}

private enum ValueEditError:LocalizedError {
    case invalidNumber, invalidConstraint, invalidKey, invalidOptions
    var errorDescription:String? {
        switch self {case .invalidNumber:"请输入有限数字。";case .invalidConstraint:"校验范围不合法。";case .invalidKey:"Key 仅支持英文字母开头的字母、数字、下划线；不能使用保留键。";case .invalidOptions:"选项应非空、互不重复，默认值必须在选项中。"}
    }
}
private func editedValue(_ type:ParameterType,_ text:String,_ flag:Bool)throws->ParameterValue {
    switch type {
    case .text:return .string(text)
    case .number:guard let n=Double(text),n.isFinite else{throw ValueEditError.invalidNumber};return .numeric(n)
    case .boolean:return .flag(flag)
    case .option:return .choice(text)
    case .date:return .dateString(text)
    case .color:return .hexColor(text)
    }
}
private func valuePlaceholder(_ t:ParameterType)->String {
    switch t{case .text:"文本";case .number:"例如 1.0";case .boolean:"开关";case .option:"选项";case .date:"YYYY-MM-DD";case .color:"#RRGGBB 或 #RRGGBBAA"}
}

/// Native typed value controls; exact text remains editable and the schema
/// validator is authoritative. Stepper never coerces a valid 0 or false.
private struct TypedValueInput: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let type: ParameterType
    @Binding var text: String
    @Binding var flag: Bool
    let constraint: ParameterConstraint
    var body: some View {
        switch type {
        case .boolean:
            Toggle("启用",isOn:$flag)
        case .number:
            HStack(spacing:8) {
                TextField("例如 1.0",text:$text).textFieldStyle(.roundedBorder)
                    .keyboardType(.numbersAndPunctuation)
                    .font(.system(.body,design:.monospaced))
                Button { bump(-1) } label: {
                    Image(systemName:"minus").frame(minWidth:44,minHeight:40)
                }.buttonStyle(.glass).accessibilityLabel("减少数值")
                Button { bump(1) } label: {
                    Image(systemName:"plus").frame(minWidth:44,minHeight:40)
                }.buttonStyle(.glass).accessibilityLabel("增加数值")
            }
            Text("步进 \(displayNumber(constraint.step ?? 1))").font(.caption).foregroundStyle(.secondary)
        case .option:
            if let options=constraint.options,!options.isEmpty {
                Picker("选择",selection:$text){ForEach(options,id:\.self){Text($0).tag($0)}}
            } else { TextField("选项",text:$text).textFieldStyle(.roundedBorder) }
        case .date:
            DatePicker("选择日期",selection:Binding(get:{dateFormatter.date(from:text) ?? Date()},set:{text=dateFormatter.string(from:$0)}),displayedComponents:.date)
                .environment(\.timeZone,TimeZone(secondsFromGMT:0)!)
            TextField("YYYY-MM-DD",text:$text).textFieldStyle(.roundedBorder).autocorrectionDisabled()
        case .color:
            VStack(alignment:.leading,spacing:11){
                Text("推荐色板").font(.caption).foregroundStyle(.secondary)
                let presets:[(String,String)] = [("暖白","#F7F3EC"),("墨黑","#25313C"),("雾蓝","#547E9D"),("湖绿","#4E938B"),("烟紫","#8876A8"),("浅粉","#D9A0B0"),("蜜桃","#E7B58E"),("金色","#C99B46"),("奶茶","#AC927B"),("雪白","#FFFFFF"),("深海","#294054"),("森林","#55735B")]
                LazyVGrid(columns:[GridItem(.adaptive(minimum:55),spacing:8)],spacing:10){
                    ForEach(presets,id:\.1){item in
                        let chosen=text.uppercased()==item.1
                        Button{if text.uppercased() != item.1{AppMotion.feedback(reduced);text=item.1}}label:{VStack(spacing:4){
                            ZStack{Circle().fill(colorFromHex(item.1) ?? .clear).frame(width:36,height:36)
                                .overlay{Circle().strokeBorder(Color.primary.opacity(0.13),lineWidth:1)}
                                if chosen{Image(systemName:"checkmark.circle.fill").font(.system(size:17,weight:.medium)).symbolRenderingMode(.palette).foregroundStyle(Color.white,hostAccent).offset(x:12,y:12)}
                            }.frame(width:44,height:44)
                            Text(item.0).font(.caption2).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity)}.buttonStyle(AppEditorPressStyle()).animation(AppMotion.selection(reduced),value:chosen).accessibilityLabel(item.0+" "+item.1).accessibilityAddTraits(chosen ? .isSelected:[])
                    }
                }
                Divider()
                ColorPicker("自定义颜色",selection:Binding(get:{currentColor},set:{setColor($0)}),supportsOpacity:true)
                TextField("#RRGGBB 或 #RRGGBBAA",text:$text).font(.system(.body,design:.monospaced)).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.characters)
            }
        case .text:
            TextField("文本",text:$text,axis:.vertical).textFieldStyle(.roundedBorder).accessibilityIdentifier("parameter.input.text")
        }
    }
    private var dateFormatter: DateFormatter {
        let d=DateFormatter()
        d.locale=Locale(identifier:"en_US_POSIX");d.calendar=Calendar(identifier:.gregorian)
        d.timeZone=TimeZone(secondsFromGMT:0);d.dateFormat="yyyy-MM-dd";d.isLenient=false
        return d
    }
    private var currentColor: Color {
        let value=String(text.dropFirst())
        guard text.first=="#",[6,8].contains(value.count),let n=UInt64(value,radix:16) else {return hostAccent}
        let shift=value.count==8 ? 8:0
        return Color(red:Double((n>>(16+shift))&255)/255,green:Double((n>>(8+shift))&255)/255,blue:Double((n>>shift)&255)/255,opacity:shift==8 ? Double(n&255)/255:1)
    }
    private func setColor(_ color:Color){
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        guard UIColor(color).getRed(&r,green:&g,blue:&b,alpha:&a) else{return}
        let rgba=[r,g,b,a].map{Int((max(0,min(1,$0))*255).rounded())}
        text=rgba[3]==255 ? String(format:"#%02X%02X%02X",rgba[0],rgba[1],rgba[2]) : String(format:"#%02X%02X%02X%02X",rgba[0],rgba[1],rgba[2],rgba[3])
    }
    private func displayNumber(_ value:Double)->String {String(format:"%.10g",locale:Locale(identifier:"en_US_POSIX"),value)}
    private func bump(_ direction:Double){
        let step=constraint.step ?? 1
        let v=Double(text) ?? constraint.minimum ?? 0
        let proposed=v+direction*step
        guard proposed.isFinite else{return}
        text=displayNumber(max(constraint.minimum ?? -1e9,min(constraint.maximum ?? 1e9,proposed)))
    }
}

@MainActor
private struct ParameterEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    let request:EditRequest
    let onSave:@MainActor (ParameterValue)async throws->Void
    let onReset:(@MainActor ()async throws->Void)?
    let store:HostStore?
    let previewInstanceID:UUID?
    let onSaved:(()->Void)?
    @State private var text:String
    @State private var flag:Bool
    @State private var message:String?
    @State private var saving=false
    @State private var previewSize:AppEditorPreviewSize
    @State private var sheetDetent:PresentationDetent
    private struct DraftKey:Equatable{let text:String;let flag:Bool}
    private struct PreviewResult{
        let key:DraftKey;let plan:RenderPlan?;let error:String?
    }
    @State private var checkedPreview:PreviewResult?
    private var draftKey:DraftKey{.init(text:text,flag:flag)}
    init(request:EditRequest,onSave:@escaping @MainActor (ParameterValue)async throws->Void,onReset:(@MainActor ()async throws->Void)?,
         store:HostStore?=nil,previewInstanceID:UUID?=nil,onSaved:(()->Void)?=nil) {
        self.request=request;self.onSave=onSave;self.onReset=onReset
        self.store=store;self.previewInstanceID=previewInstanceID;self.onSaved=onSaved
        _text=State(initialValue:request.value.text ?? request.value.number.map{String($0)} ?? request.value.display)
        _flag=State(initialValue:request.value.bool ?? false)
        _sheetDetent=State(initialValue:(previewInstanceID != nil || request.definition.type == .color) ? .large:.medium)
        let package=previewInstanceID.flatMap{id in store?.instances.first(where:{$0.id==id})}.flatMap{store?.package(for:$0.packageID)}
        _previewSize=State(initialValue:package.map(isWidePackage)==true ? .medium:.small)
    }
    private func validatedDraft()throws->(ParameterValue,RenderPlan?){
        let value=try editedValue(request.definition.type,text,flag)
        try SchemaValidator.value(value,definition:request.definition)
        if request.scope != .global {
            guard let store,let id=previewInstanceID else{throw HostError.unavailable("组件已变化，请重新打开编辑")}
            return (value,try store.previewRenderPlan(for:id,parameterID:request.definition.id,value:value,expectedDefinition:request.definition))
        }
        return (value,nil)
    }
    // Preview caches only the current key, with a cancellable short delay
    // for typing. Color and switch choices remain immediate. Save and reset
    // always validate synchronously again; a cached preview grants no authority.
    private var draftPlan:RenderPlan?{checkedPreview?.key==draftKey ? checkedPreview?.plan:nil}
    private var draftIssue:String?{checkedPreview?.key==draftKey ? checkedPreview?.error:nil}
    private var previewPending:Bool{checkedPreview?.key != draftKey}
    private func updatePreview(_ key:DraftKey)async{
        if request.definition.type == .text || request.definition.type == .number{
            do{try await Task.sleep(nanoseconds:150_000_000)}catch{return}
        }
        guard !Task.isCancelled,key==draftKey else{return}
        do{
            let (_,plan)=try validatedDraft()
            guard !Task.isCancelled,key==draftKey else{return}
            checkedPreview = .init(key:key,plan:plan,error:nil)
        }catch{
            guard !Task.isCancelled,key==draftKey else{return}
            checkedPreview = .init(key:key,plan:nil,error:error.localizedDescription)
        }
    }
    private var savedPlan:RenderPlan?{
        guard let store,let id=previewInstanceID else{return nil}
        return store.renderPlan(for:id)
    }
    private func save(){
        guard !saving else{return}
        do{
            let (value,_)=try validatedDraft();saving=true
            Task{defer{saving=false};do{try await onSave(value);AppEditorFeedback.success(reduced);onSaved?();dismiss()}
            catch{message=error.localizedDescription;AppEditorFeedback.failure(reduced)}}
        }catch{message=error.localizedDescription;AppEditorFeedback.failure(reduced)}
    }
    private func reset(_ run:@escaping @MainActor ()async throws->Void){
        guard !saving else{return}
        do{
            if request.scope != .global{
                guard let store,let id=previewInstanceID else{throw HostError.unavailable("组件已变化，请重新打开编辑")}
                _=try store.previewRenderPlan(for:id,parameterID:request.definition.id,value:nil,expectedDefinition:request.definition)
            }
            saving=true
            Task{defer{saving=false};do{try await run();AppEditorFeedback.success(reduced);onSaved?();dismiss()}
            catch{message=error.localizedDescription;AppEditorFeedback.failure(reduced)}}
        }catch{message=error.localizedDescription;AppEditorFeedback.failure(reduced)}
    }
    var body:some View {
        NavigationStack {
            GeometryReader{g in
                VStack(spacing:0){
                    if previewInstanceID != nil,store != nil{
                        let valid=draftPlan
                        VStack(spacing:6){
                            AppEditorSizePicker(size:$previewSize)
                            AppEditorPreview(plan:valid ?? savedPlan,size:previewSize,
                                availableWidth:max(1,g.size.width-32),height:max(86,min(154,g.size.height*0.30)),
                                caption:previewPending ? "正在校验草稿 · 保留已保存预览":(valid == nil ? "输入还未通过校验 · 保留已保存预览":"仅此组件的草稿 · 尚未保存 · 参考尺寸"))
                        }.padding(.horizontal,16).padding(.top,4).padding(.bottom,9)
                        Divider()
                    }
                    ScrollView {
                        VStack(alignment:.leading,spacing:14) {
                            Text(request.definition.label).font(.title3.weight(.medium))
                            LabeledContent("当前来源",value:chineseSource(request.source))
                            VStack(alignment:.leading,spacing:12) {
                                Text("新值 · \(chineseType(request.definition.type))").font(.headline)
                                TypedValueInput(type:request.definition.type,text:$text,flag:$flag,constraint:request.definition.constraint)
                                Text("已保存值：\(request.value.display)").font(.footnote).foregroundStyle(.secondary)
                                Text(request.scope == .global ? "全局设置仅影响符合继承条件的组件。这里不会任意选取一个组件作预览。":"保存前不会修改组件或触发同步；模板未引用此参数时，画面不会改变。").font(.caption).foregroundStyle(.secondary)
                            }.hostPanel()
                            if let message{ErrorBanner(message:message,dismiss:{self.message=nil})}
                            else if let draftIssue{
                                Label(draftIssue,systemImage:"exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
                                    .accessibilityIdentifier("parameter.draftIssue")
                            }
                            if let onReset {
                                Button("恢复继承"){reset(onReset)}
                                    .buttonStyle(.glass).controlSize(.regular).frame(maxWidth:.infinity)
                                Text("移除此层覆盖，空字符串、0 与 false 本身不是继承。").font(.footnote).foregroundStyle(.secondary)
                            }
                        }.padding(16)
                    }.scrollDismissesKeyboard(.interactively)
                    .safeAreaInset(edge:.bottom){
                        Button(action:save){Text("保存参数").frame(maxWidth:.infinity)}
                            .buttonStyle(.glassProminent).controlSize(.large)
                            .frame(maxWidth:.infinity).padding(.horizontal,16).padding(.vertical,8)
                            .accessibilityIdentifier("parameter.save")
                    }
                }
            }.hostPageBackground()
            .navigationTitle("编辑参数").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}}
        }
        .hostCommitInteraction(saving)
        .task(id:draftKey){await updatePreview(draftKey)}
        .presentationDetents(request.definition.type == .color ? [.large]:[.medium,.large],selection:$sheetDetent)
        .presentationDragIndicator(.visible).presentationContentInteraction(.scrolls)
    }
}

private struct CustomParameterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var onSave:@MainActor (ParameterDefinition)async throws->Void
    @State private var name=""
    @State private var key=""
    @State private var type:ParameterType = .number
    @State private var value="1"
    @State private var flag=false
    @State private var options=""
    @State private var required=false
    @State private var maxLength=""
    @State private var minimum=""
    @State private var maximum=""
    @State private var step=""
    @State private var message:String?
    @State private var advanced=false
    @State private var saving=false
    init(onSave:@escaping @MainActor (ParameterDefinition)async throws->Void){_onSave=State(initialValue:onSave)}
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    Text("此组件字段").font(.title2.weight(.semibold))
                    Text("字段在声明式模板明确引用时才影响组件。").font(.footnote).foregroundStyle(.secondary)
                    VStack(alignment:.leading,spacing:12) {
                        TextField("显示名称",text:$name).textFieldStyle(.roundedBorder)
                        Text("唯一 Key").font(.caption).foregroundStyle(.secondary)
                        TextField("coinScale",text:$key).font(.system(.body,design:.monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                        Text("instance.custom." + key).font(.caption.monospaced()).foregroundStyle(hostAccent).lineLimit(2)
                    }.hostPanel()
                    VStack(alignment:.leading,spacing:12) {
                        Text("数据类型").font(.headline)
                        LazyVGrid(columns:[GridItem(.adaptive(minimum:90),spacing:8)],spacing:8) {
                            ForEach(ParameterType.allCases,id:\.self) { t in
                                Button {
                                    type=t
                                    switch t {case .number:value="1";case .boolean:flag=false;case .date:value="2026-12-24";case .color:value="#4477AA";default:value=""}
                                } label: {
                                    HStack(spacing:4) { if type==t { Image(systemName:"checkmark").font(.caption2.weight(.semibold)) };Text(chineseType(t)) }
                                        .frame(maxWidth:.infinity,minHeight:44)
                                }
                                    .buttonStyle(.glass)
                                    .tint(type==t ? hostAccent : Color.primary)
                                    .accessibilityAddTraits(type==t ? .isSelected : [])
                            }
                        }
                        Text("初始值").font(.subheadline.weight(.semibold))
                        TypedValueInput(type:type,text:$value,flag:$flag,constraint:ParameterConstraint(step:type == .number ? 0.1 : nil))
                        if type == .option {TextField("候选项（逗号分隔）",text:$options).textFieldStyle(.roundedBorder)}
                        DisclosureGroup("高级校验",isExpanded:$advanced) {
                            VStack(alignment:.leading,spacing:8) {
                                Toggle("必填",isOn:$required)
                                if type == .text {TextField("最大长度（可选）",text:$maxLength).keyboardType(.numberPad).textFieldStyle(.roundedBorder)}
                                if type == .number {
                                    TextField("最小值（可选）",text:$minimum).keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
                                    TextField("最大值（可选）",text:$maximum).keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
                                    TextField("步进（可选）",text:$step).keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
                                }
                            }.padding(.top,8)
                        }.font(.subheadline)
                    }.hostPanel()
                    if let message {ErrorBanner(message:message,dismiss:{self.message=nil})}
                    Button { submit() } label:{Label("新增参数",systemImage:"plus").frame(maxWidth:.infinity)}
                        .buttonStyle(.glassProminent).controlSize(.large)
                        .disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || key.isEmpty)
                }.padding(18)
            }.hostPageBackground()
            .navigationTitle("新增自定义参数").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}}
        }.hostCommitInteraction(saving).presentationDragIndicator(.visible)
    }
    private func submit(){
        guard !saving else{return}
        do {
            let k=key.trimmingCharacters(in:.whitespacesAndNewlines)
            let reserved=["__proto__","constructor","prototype"]
            guard k.range(of:"^[A-Za-z][A-Za-z0-9_]{0,47}$",options:.regularExpression) != nil,!reserved.contains(k) else{throw ValueEditError.invalidKey}
            func optionalDouble(_ s:String)throws->Double?{if s.isEmpty{return nil};guard let n=Double(s),n.isFinite else{throw ValueEditError.invalidConstraint};return n}
            let low=type == .number ? try optionalDouble(minimum) : nil
            let high=type == .number ? try optionalDouble(maximum) : nil
            let stride=type == .number ? try optionalDouble(step) : nil
            guard (low==nil || high==nil || low!<=high!), stride==nil || stride!>0 else{throw ValueEditError.invalidConstraint}
            var max:Int?=nil
            if type == .text,!maxLength.isEmpty {guard let n=Int(maxLength),(1...160).contains(n) else{throw ValueEditError.invalidConstraint};max=n}
            var choices:[String]?=nil
            if type == .option {
                let values=options.split(separator:",",omittingEmptySubsequences:false).map{String($0).trimmingCharacters(in:.whitespacesAndNewlines)}
                guard !values.isEmpty,values.allSatisfy({!$0.isEmpty}),Set(values).count==values.count,values.contains(value) else{throw ValueEditError.invalidOptions}
                choices=values
            }
            let initial=try editedValue(type,value,flag)
            let c=ParameterConstraint(required:required,maxLength:max,minimum:low,maximum:high,step:stride,options:choices)
            let d=ParameterDefinition(id:"instance.custom."+k,key:k,label:name.trimmingCharacters(in:.whitespacesAndNewlines),type:type,defaultValue:initial,allowsGlobal:false,constraint:c)
            saving=true
            Task{defer{saving=false};do{try await onSave(d);dismiss()}catch{message=error.localizedDescription}}
        }catch{message=error.localizedDescription}
    }
}

/// Preview sizes are representative WidgetKit dimensions, never a persisted
/// preference or a promise about a particular placed desktop widget.
enum AppEditorPreviewSize:Int,CaseIterable,Identifiable {
    case small,medium,large
    var id:Self{self}
    var title:String {switch self{case .small:"小号";case .medium:"中号";case .large:"大号"}}
    var logicalSize:CGSize {
        switch self{case .small:CGSize(width:158,height:158);case .medium:CGSize(width:338,height:158);case .large:CGSize(width:338,height:354)}
    }
}

struct AppEditorSizePicker:View {
    @Binding var size:AppEditorPreviewSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        Picker("参考预览尺寸",selection:$size){ForEach(AppEditorPreviewSize.allCases){Text($0.title).tag($0)}}
            .pickerStyle(.segmented).accessibilityIdentifier("editor.preview.size")
            .onChange(of:size){_,_ in AppMotion.feedback(reduced)}
    }
}

/// Real resolved artwork is fitted at one scale in a stable height slot.
/// Other content never jumps when switching preview families or choices.
@MainActor
struct AppEditorPreview:View {
    let plan:RenderPlan?
    let size:AppEditorPreviewSize
    let availableWidth:CGFloat
    let height:CGFloat
    var material:DesktopMaterial = .ordinary
    var animate:Bool = false
    var caption:String = "参考尺寸 · 不更改已添加的桌面尺寸"
    var label:String = "当前草稿预览"
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View{
        let logical=size.logicalSize
        let factor=max(0.01,min(1,max(1,availableWidth)/logical.width,max(1,height)/logical.height))
        VStack(spacing:5){
            Group{
                if let plan{
                    HostCompositionSample(plan:plan,logicalSize:logical,material:material,
                        customSurface:plan.appearance?.background != nil,forceStill:reduced || !animate,refreshWeather:false)
                        .frame(width:logical.width*factor,height:logical.height*factor)
                        .accessibilityLabel(label)
                }else{
                    Label("暂无有效预览",systemImage:"rectangle.slash").foregroundStyle(.secondary).font(.caption)
                }
            }.frame(maxWidth:.infinity).frame(height:height)
                .accessibilityIdentifier("editor.preview.artwork")
            Text(caption+" · "+String(Int((factor*100).rounded()))+"%预览")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity)
    }
}

// Match the app-wide motion tokens without replacing the native glass style
// on actual glass buttons. Used only on plain choice/setting hit targets.
struct AppEditorPressStyle:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration)->some View{
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.98:1)
            .opacity(configuration.isPressed ? 0.88:1)
            .animation(configuration.isPressed ? AppMotion.press(reduced):AppMotion.release(reduced),value:configuration.isPressed)
    }
}

@MainActor
enum AppEditorFeedback {
    static func success(_ reduced:Bool){if !reduced{UINotificationFeedbackGenerator().notificationOccurred(.success)}}
    static func failure(_ reduced:Bool){if !reduced{UINotificationFeedbackGenerator().notificationOccurred(.error)}}
}

@MainActor
private struct InstanceDetailPage:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let instanceID:UUID
    @State private var edit:EditRequest?
    @State private var custom=false
    @State private var pendingFieldDelete:CustomFieldDeletion?
    @State private var confirmFieldDelete=false
    @State private var rename=false
    @State private var delete=false
    @State private var resetFeatured=false
    @State private var workOpen=false
    @State private var appearanceOpen=false
    @State private var weatherOpen=false
    @State private var themeOpen=false
    @State private var editor=false
    @State private var duplicate=false
    @State private var confirmedDeleteOwner:HostCommandOwner?
    @State private var confirmedResetOwner:HostCommandOwner?
    @State private var confirmedDuplicateOwner:HostCommandOwner?
    @State private var includePay=false
    @State private var versions=false
    @State private var exportConfirm=false
    @State private var exporting=false
    @State private var document:WidgetPackageDocument?
    @State private var message:String?
    @State private var latestAttempt:PublicationAttempt?
    @State private var savedNotice:String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    private func requestDelete(_ p:ComponentPackage){
        guard let owner=store.confirmedOwner(for:p,instanceID:instanceID) else{return}
        confirmedDeleteOwner=owner;delete=true
    }
    private func requestReset(_ p:ComponentPackage){
        guard let owner=store.confirmedOwner(for:p,instanceID:instanceID) else{return}
        confirmedResetOwner=owner;resetFeatured=true
    }
    private func requestDuplicate(_ p:ComponentPackage){
        guard let owner=store.confirmedOwner(for:p,instanceID:instanceID) else{return}
        confirmedDuplicateOwner=owner;includePay=false;duplicate=true
    }
    private func acknowledgeSaved(_ text:String){
        withAnimation(AppMotion.selection(reduced)){savedNotice=text}
    }
    private func parameterEdit(_ request:EditRequest)->ParameterEditSheet{
        let reset:(@MainActor ()async throws->Void)?
        if request.hasOverride{reset={try await store.setInstance(instanceID:instanceID,id:request.definition.id,value:nil,expectedDefinition:request.definition)}}else{reset=nil}
        return ParameterEditSheet(request:request,onSave:{v in try await store.setInstance(instanceID:instanceID,id:request.definition.id,value:v,expectedDefinition:request.definition)},onReset:reset,store:store,previewInstanceID:instanceID,onSaved:{acknowledgeSaved("参数已保存 · 桌面等待系统更新")})
    }
    private func readAttempt(){latestAttempt=HostPublicationDiagnostics.latest(instanceID:instanceID)}
    private func run(_ action:@escaping @MainActor ()async throws->Void){
        guard !store.isCommitting else{return}
        Task{do{try await action();message=nil}catch{message=error.localizedDescription}}
    }
    var body:some View{
        if let record=store.instances.first(where:{$0.id==instanceID}),let p=store.package(for:record.packageID){
            presentedDetail(record,p)
        }else{ContentUnavailableView("组件不存在",systemImage:"square.dashed")}
    }
    private func detailContent(_ record:InstanceRecord,_ p:ComponentPackage)->some View{
                ScrollView{
                    VStack(alignment:.leading,spacing:16){
                        if let plan=store.renderPlan(for:instanceID){
                            let wide=isWidePackage(p)
                            HostCompositionSample(plan:plan,logicalSize:hostSampleSize(wide:wide)).frame(maxWidth:.infinity)
                            HStack{
                                Text("App 内预览 · 真实桌面比例").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                if store.isFeatured(packageID:p.id){
                                    Label("内置精选",systemImage:"sparkles").font(.caption.weight(.medium)).foregroundStyle(hostAccent)
                                        .padding(.horizontal,9).padding(.vertical,5).background(hostAccent.opacity(0.10),in:Capsule())
                                }
                            }
                        }else{Label("暂时无法预览，请检查组件设置。",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)}
                        if let savedNotice{
                            Label(savedNotice,systemImage:"checkmark.circle.fill").font(.footnote.weight(.medium))
                                .foregroundStyle(.green).frame(maxWidth:.infinity,alignment:.leading)
                                .transition(reduced ? .identity:.opacity)
                                .accessibilityIdentifier("detail.localSave")
                        }
                        if let message{ErrorBanner(message:message,dismiss:{self.message=nil})}
                        if let practical=PracticalTheme.match(p){PracticalControlPanel(store:store,theme:practical,instanceID:instanceID)}
                        VStack(alignment:.leading,spacing:10){
                            Button{appearanceOpen=true}label:{SettingRow(icon:"paintpalette",title:"外观与颜色",detail:"添加材质引导、普通背景、动物、动画")}.buttonStyle(AppEditorPressStyle())
                            if p.template.composition?.layout == .petScene{
                                Divider()
                                Button{themeOpen=true}label:{SettingRow(icon:"pawprint.fill",title:"主题设置",detail:"更换动物、画风及配色")}.buttonStyle(AppEditorPressStyle())
                            }
                            if p.template.kind == .rainWindow || NativePetSpecies.legacyPoster(p.poster) == .otter || store.weatherStation(for:instanceID) != nil{
                                Divider()
                                Button{weatherOpen=true}label:{SettingRow(icon:"cloud.sun.rain",title:"真实天气",detail:store.weatherStation(for:instanceID)?.city ?? "手动选择中央气象台城市")}.buttonStyle(AppEditorPressStyle())
                            }
                            if p.usesWorkSchedule{
                                Divider()
                                WorkSettingsLink(title:"班表与收入",subtitle:"继承全局班表或单独设置；金额仅本机",run:{workOpen=true})
                            }
                            Divider()
                            if p.template.composition?.media != nil{
                                Button{editor=true}label:{SettingRow(icon:"play.rectangle",title:"编辑媒体",detail:"选择图片或动画、画面比例")}.buttonStyle(AppEditorPressStyle())
                                Divider()
                            }else if PracticalTheme.match(p)==nil{
                                Button{editor=true}label:{SettingRow(icon:"hammer",title:"高级编辑",detail:"组装与 JSON 源码")}.buttonStyle(AppEditorPressStyle())
                                Divider()
                            }
                            Button{versions=true}label:{SettingRow(icon:"clock.arrow.circlepath",title:"组件版本",detail:"当前 V\(p.version) · 历史声明可恢复")}.buttonStyle(AppEditorPressStyle())
                            if store.isFeatured(packageID:p.id){
                                Divider()
                                Button{requestReset(p)}label:{SettingRow(icon:"arrow.counterclockwise",title:"重置为默认设计",detail:"保留名称、月薪、班表和已选城市")}.buttonStyle(AppEditorPressStyle())
                            }
                        }.hostPanel()
                        VStack(alignment:.leading,spacing:8){
                            Text("桌面自动更新").font(.headline)
                            let sent=store.bridgeSent(instanceID),ack=store.bridgeReceipt(instanceID)
                            let delivered=sent != nil && ack?.revision==sent?.revision && ack?.sha256==sent?.sha256 && ack?.deleted==false
                            if delivered && !store.bridgePending(instanceID){
                                Label("桌面扩展已接收最新版本",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                            }else if store.bridgePending(instanceID){
                                Label("等待自动传输",systemImage:"clock").foregroundStyle(.orange)
                                Text("如待接收的素材已占满 12 MiB 本地队列，先把已有待接收组件添加到桌面，或对当前组件使用备用接力；不会丢弃其他内容。").font(.caption).foregroundStyle(.secondary)
                                Button{run{try await store.retryAutomatic(instanceID)}}label:{Label("重试自动更新",systemImage:"arrow.clockwise")}.buttonStyle(.glass)
                            }else if let sent,let ack,ack.revision>sent.revision,!ack.deleted{
                                Label("桌面已接收较新 R\(ack.revision)；旧自动快照已过期",systemImage:"checkmark.circle").foregroundStyle(.secondary)
                            }else if sent != nil{
                                Label("自动发送成功，等待 iOS 桌面接收",systemImage:"arrow.up.circle").foregroundStyle(.secondary)
                            }else{Text("首次选择后自动显示已接收内容").font(.caption)}
                            Text("创建和保存后自动发送本地快照；iOS 决定实际刷新时间。失败时保留上次已校验内容。")
                                .font(.caption).foregroundStyle(.secondary)
                            DisclosureGroup("遇到更新问题"){
                                Button(intent:StageAndPublishIntent(instanceID:instanceID)){
                                    Label("系统文件接力（备用）",systemImage:"arrow.trianglehead.clockwise").frame(maxWidth:.infinity)
                                }.buttonStyle(.glass)
                                if let attempt=latestAttempt{LabeledContent("最近更新",value:attempt.statusText).font(.footnote)}
                            }.font(.subheadline)
                            Text("技术详情见 设置 → 桌面发布诊断。").font(.caption2).foregroundStyle(.secondary)
                        }.hostPanel()
                        Text("此组件参数").font(.title3.weight(.medium))
                        let privateKeys=Set(PracticalTheme.match(p)?.defs.map(\.id) ?? [])
                        let resolved=store.resolvedParameters(for:instanceID).filter{!privateKeys.contains($0.id)}
                        VStack(spacing:0){
                            if resolved.isEmpty{Text("可在下方添加自定义参数。").font(.footnote).foregroundStyle(.secondary)}
                            ForEach(resolved,id:\.definition.id){item in
                                HStack{
                                    ParameterValueRow(definition:item.definition,value:item.value,source:item.source){
                                        edit=EditRequest(definition:item.definition,value:item.value,source:item.source,hasOverride:record.overrides[item.definition.id] != nil,scope:.instance,ownerID:instanceID)
                                    }
                                    if record.customDefinitions.contains(where:{$0.id==item.definition.id}){
                                        Button(role:.destructive){pendingFieldDelete = .init(instanceID:instanceID,componentName:p.name,definition:item.definition);confirmFieldDelete=true}label:{Image(systemName:"trash").frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel("移除自定义字段")
                                    }
                                }
                                if item.definition.id != resolved.last?.definition.id{Divider()}
                            }
                        }.hostPanel()
                        Button{custom=true}label:{Label("新增自定义参数",systemImage:"plus").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                    }.padding(18)
                }.hostPageBackground().navigationTitle(p.name).toolbar(.visible,for:.navigationBar)
                    .toolbar{
                        ToolbarItem(placement:.primaryAction){
                            Menu{
                                Button("重命名",systemImage:"pencil"){rename=true}
                                Button("复制为独立组件",systemImage:"plus.square.on.square"){requestDuplicate(p)}
                                Button("导出定义",systemImage:"square.and.arrow.up"){exportConfirm=true}
                                if store.isFeatured(packageID:p.id){
                                    Button("重置为默认设计",systemImage:"arrow.counterclockwise"){requestReset(p)}
                                }else{
                                    Button("删除组件",systemImage:"trash",role:.destructive){requestDelete(p)}
                                }
                            }label:{Image(systemName:"ellipsis.circle")}
                            .accessibilityLabel("管理组件").accessibilityIdentifier("detail.management")
                        }
                    }
    }
    private func presentedDetail(_ record:InstanceRecord,_ p:ComponentPackage)->some View{
        detailDialogs(detailManagementSheets(detailEditorSheets(detailLifecycle(record,p),p),p),p)
    }
    private func detailLifecycle(_ record:InstanceRecord,_ p:ComponentPackage)->some View{
        detailContent(record,p)
                    .task{readAttempt();await store.refresh()}
                    .task(id:savedNotice){
                        guard savedNotice != nil else{return}
                        try? await Task.sleep(for:.seconds(4))
                        guard !Task.isCancelled else{return}
                        withAnimation(AppMotion.selection(reduced)){savedNotice=nil}
                    }
                    .onChange(of:scenePhase){_,phase in if phase == .active{readAttempt()}}
                    .onReceive(NotificationCenter.default.publisher(for:.widgetHostPublicationChanged).receive(on:DispatchQueue.main)){_ in readAttempt()}
    }
    private func detailEditorSheets<V:View>(_ content:V,_ p:ComponentPackage)->some View{
        content
                    .sheet(isPresented:$workOpen){WorkSettingsSheet(store:store,target:.instance(instanceID))}
                    .sheet(isPresented:$appearanceOpen){ComponentAppearanceSheet(store:store,instanceID:instanceID,onSaved:{acknowledgeSaved("外观已保存 · 桌面等待系统更新")})}
                    .sheet(isPresented:$weatherOpen){WeatherSettingsSheet(store:store,instanceID:instanceID)}
                     .sheet(isPresented:$editor){
                        if p.template.composition?.media != nil{
                            NavigationStack{
                                PureMediaEditor(store:store,original:p,instanceID:instanceID,onSaved:{_ in editor=false})
                                    .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){editor=false}}}
                            }
                        }else{WorkshopEditorView(store:store,componentID:p.id)}
                    }
                    .sheet(isPresented:$themeOpen){
                        if let k=p.template.composition?.modules.first?.kind,k.isWork{
                            NavigationStack{
                                CuratedPetWizard(store:store,theme:k == .earnedToday ? .savings:.clockOut,original:p,onCreated:{_ in themeOpen=false})
                                    .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){themeOpen=false}}}
                            }
                        }
                    }
    }
    private func detailManagementSheets<V:View>(_ content:V,_ p:ComponentPackage)->some View{
        content
                    .sheet(item:$edit){req in parameterEdit(req)}
                    .sheet(isPresented:$custom){CustomParameterSheet{d in try await store.addCustomParameter(instanceID:instanceID,definition:d)}}
                    .sheet(isPresented:$rename){if let owner=store.confirmedOwner(for:p,instanceID:instanceID){NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp){name in try await store.renamePackage(p.id,name:name,expectedOwner:owner)}}}
                    .sheet(isPresented:$versions){ComponentVersionSheet(store:store,componentID:p.id)}
                    .sheet(isPresented:$duplicate){
                        NavigationStack{
                            Form{
                                Text("生成一个拥有独立名称、主题、参数和班表的组件。以后对原组件的修改不会影响副本；明确继承全局的值继续继承全局。")
                                if store.monthlyPayText(instanceID) != nil{Toggle("同时复制本机月薪",isOn:$includePay)}
                                Button("复制") {guard let owner=confirmedDuplicateOwner else{return};let pay=includePay;run{try await store.duplicatePackage(p.id,includeSensitivePay:pay,expectedOwner:owner);duplicate=false;dismiss()}}
                            }.navigationTitle("复制为独立组件").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){duplicate=false}}}
                        }.hostCommitInteraction(store.isCommitting).presentationDetents([.medium,.large])
                    }
    }
    private func detailDialogs<V:View>(_ content:V,_ p:ComponentPackage)->some View{
        content
                    .confirmationDialog("恢复内置组件的默认设计？",isPresented:$resetFeatured,titleVisibility:.visible){
                        Button("重置为默认设计",role:.destructive){guard let owner=confirmedResetOwner else{return};run{try await store.resetFeatured(packageID:p.id,expectedOwner:owner)}}
                        Button("取消",role:.cancel){}
                    }message:{
                        Text(featuredResetMessage)
                    }
                    .confirmationDialog(pendingFieldDelete?.title ?? "移除自定义字段？",isPresented:$confirmFieldDelete,titleVisibility:.visible,presenting:pendingFieldDelete){target in
                        Button("移除",role:.destructive){run{try await store.removeCustomParameter(instanceID:target.instanceID,expectedDefinition:target.definition)};pendingFieldDelete=nil}
                        Button("取消",role:.cancel){pendingFieldDelete=nil}
                    }message:{target in Text(target.message)}
                    .confirmationDialog("删除组件？",isPresented:$delete,titleVisibility:.visible){
                        Button("删除",role:.destructive){guard let owner=confirmedDeleteOwner else{return};run{try await store.deletePackage(p.id,expectedOwner:owner);dismiss()}}
                        Button("取消",role:.cancel){}
                    }message:{Text(componentDeletionMessage)}
                    .confirmationDialog("导出包定义？",isPresented:$exportConfirm,titleVisibility:.visible){
                        Button("导出"){run{let bytes=try await HostRepository.performFile(PackageEncodeCommand(package:p));document=WidgetPackageDocument(data:bytes);exporting=true}}
                        Button("取消",role:.cancel){}
                    }message:{Text("仅导出声明、默认值和静态图片，不导出私人参数、班表、月薪、外观设置或历史版本，请检查固定文案和图片中的隐私。")}
                    .fileExporter(isPresented:$exporting,document:document,contentType:.widgetPackage,defaultFilename:p.name.replacingOccurrences(of:"/",with:"_")+".wpack"){result in
                        if case .failure(let error)=result{message=error.localizedDescription}
                    }
    }
}
private struct WeatherSettingsSheet:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let instanceID:UUID
    @StateObject private var locator=WeatherCityLocator()
    @State private var enabled:Bool
    @State private var province:WeatherProvince?
    @State private var station:WeatherStation?
    @State private var provinces:[WeatherProvince]=[]
    @State private var stations:[WeatherStation]=[]
    @ObservedObject private var weather=HostWeatherPreview.shared
    private var reading:WeatherReadout?{enabled ? weather.reading(for:station):nil}
    @State private var issue:String?
    @State private var saving=false
    @State private var choiceEpoch=WeatherChoiceEpoch()
    @State private var locationToken:UUID?
    @State private var loadingCities=false
    @State private var active=true
    init(store:HostStore,instanceID:UUID){
        self.store=store;self.instanceID=instanceID
        let selected=store.weatherStation(for:instanceID);_enabled=State(initialValue:selected != nil);_station=State(initialValue:selected)
    }
    var body:some View{
        NavigationStack{
            Form{
                Section("天气数据源"){
                    Toggle("启用中央气象台数据",isOn:$enabled)
                    Text("仅从中央气象台公开网页使用的城市接口获取天气，不要求账号或 API Key。默认不定位；可主动请求前台省市匹配。选择城市后保存并自动更新组件；无可靠实况时注明预报。").font(.footnote).foregroundStyle(.secondary)
                    if enabled{
                        Menu(province?.name ?? "选择省份"){
                            ForEach(provinces){p in Button(p.name){selectProvince(p)}}
                        }
                        Menu(station?.city ?? "选择城市"){
                            ForEach(stations){city in Button(city.city){
                                guard enabled,!loadingCities,stations.contains(city) else{return}
                                _=startChoice();station=city
                            }}
                        }.disabled(loadingCities || stations.isEmpty)
                        if loadingCities{ProgressView("正在加载城市")}
                        Button("选择杭州"){
                            _=startChoice();station = .hangzhou
                            province=provinces.first{normalized($0.name)==normalized(WeatherStation.hangzhou.province)}
                            stations=[]
                            if let province{let token=choiceEpoch.current;loadingCities=true;Task{await loadCities(province,token:token)}}
                        }
                        Button(locator.busy ? "正在查找城市…" : "使用当前位置查找城市"){
                            let token=startChoice();locationToken=token
                            locator.locate(requestID:token)
                        }.disabled(locator.busy)
                        Text("仅此次请求前台位置，使用 Apple 系统地理编码匹配省市；坐标不保存，不发送给中央气象台。匹配后仍由你确认保存。").font(.caption).foregroundStyle(.secondary)
                        if let issue=locator.issue{Text(issue).font(.caption).foregroundStyle(.orange)}
                        if provinces.isEmpty{Button("加载省市列表"){requestProvinces()}}
                        if let station{
                            Button(weather.isLoading(station) ? "正在查询天气…" : "查看真实天气"){Task{await weather.refresh(station)}}.disabled(weather.isLoading(station))
                        }
                    }
                }
                if let r=reading{
                    Section("最近数据"){
                        LabeledContent("城市",value:r.city);LabeledContent("温度",value:r.temperatureText(at:Date()))
                        LabeledContent("天气",value:r.conditionText(at:Date()))
                        Text(r.status(at:Date())).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if enabled,station != nil,reading==nil{
                    Section("最近数据"){
                        if weather.isLoading(station){ProgressView("正在查询中央气象台")}
                        else if weather.isUnavailable(station){Text("暂无有效天气，请稍后重试。").foregroundStyle(.secondary)}
                        else{Text("等待查询天气").foregroundStyle(.secondary)}
                    }
                }
                if let issue{Text(issue).foregroundStyle(.orange)}
            }.navigationTitle("真实天气")
                .task(id:enabled ? station:nil){
                    if enabled,let station{await weather.refresh(station)}
                }
                .onAppear{active=true;if enabled{requestProvinces()}}
                .onChange(of:enabled){_,v in
                    if v{requestProvinces()}else{_=startChoice()}
                }
                .onChange(of:locator.city){_,city in
                    if let city,city.requestID==locationToken,isCurrent(city.requestID){
                        Task{await chooseLocation(city,token:city.requestID)}
                    }
                }
                .onDisappear{active=false;_=startChoice()}
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("保存"){
                        guard !saving else{return}
                        if enabled && station==nil{issue="请先选择城市";return}
                        let requested=enabled ? station:nil;_=startChoice();saving=true
                        Task{defer{saving=false};do{try await store.setWeatherStation(instanceID,requested);active=false;_=startChoice();dismiss()}
                        catch{issue=error.localizedDescription}}
                    }}
                }
        }.hostCommitInteraction(saving || store.isCommitting)
    }
    private func normalized(_ s:String)->String{
        var t=s.trimmingCharacters(in:.whitespacesAndNewlines)
        for suffix in ["特别行政区","维吾尔自治区","壮族自治区","回族自治区","自治区","省","市","地区","自治州"] where t.hasSuffix(suffix){
            t=String(t.dropLast(suffix.count));break
        }
        return t
    }
    @MainActor @discardableResult private func startChoice()->UUID{
        let token=choiceEpoch.begin()
        locationToken=nil;locator.cancel();loadingCities=false;issue=nil
        return token
    }
    @MainActor private func isCurrent(_ token:UUID)->Bool{
        active && enabled && choiceEpoch.accepts(token)
    }
    @MainActor private func selectProvince(_ p:WeatherProvince){
        guard enabled,active,provinces.contains(p) else{return}
        let token=startChoice()
        province=p;station=nil;stations=[];loadingCities=true
        Task{await loadCities(p,token:token)}
    }
    @MainActor private func requestProvinces(){
        guard enabled,active else{return}
        let token=startChoice()
        Task{await loadProvinces(token:token)}
    }
    @MainActor private func chooseLocation(_ result:WeatherCityLocator.City,token:UUID)async{
        guard isCurrent(token),locationToken==token else{return}
        do{
            let list=try await WeatherService.shared.provinces()
            guard isCurrent(token),locationToken==token else{return}
            provinces=list
            let matching=list.filter{normalized($0.name)==normalized(result.province)}
            guard matching.count==1,let p=matching.first else{issue="无法唯一匹配省份，请手动选择";return}
            // Preserve the existing explicit selection until the candidate
            // directory arrives. Commit both province and stations together.
            loadingCities=true
            let listCities=try await WeatherService.shared.stations(in:p.code)
            guard isCurrent(token),locationToken==token else{return}
            province=p;stations=listCities;loadingCities=false
            let cities=listCities.filter{normalized($0.city)==normalized(result.city)}
            guard cities.count==1,let candidate=cities.first else{
                station=nil;issue="已找到省份；请选择城市以确认";return
            }
            station=candidate;issue="已匹配 "+candidate.city+"，请确认保存"
        }catch{
            guard isCurrent(token),locationToken==token else{return}
            loadingCities=false;issue="城市匹配失败，请手动选择"
        }
    }
    @MainActor private func loadProvinces(token:UUID)async{
        do{
            let list=try await WeatherService.shared.provinces()
            guard isCurrent(token) else{return}
            provinces=list;issue=nil
            if let station,province==nil{
                let matching=list.filter{normalized($0.name)==normalized(station.province)}
                if matching.count==1{province=matching.first}
            }
            if let province{
                stations=[];loadingCities=true
                await loadCities(province,token:token)
            }
        }catch{if isCurrent(token){loadingCities=false;issue="暂时无法加载城市目录，请重试"}}
    }
    @MainActor private func loadCities(_ p:WeatherProvince,token:UUID)async{
        guard isCurrent(token),province==p else{return}
        do{
            let list=try await WeatherService.shared.stations(in:p.code)
            guard isCurrent(token),province==p else{return}
            stations=list;loadingCities=false;issue=nil
        }catch{
            guard isCurrent(token),province==p else{return}
            stations=[];loadingCities=false;issue="暂时无法加载该省城市"
        }
    }
}
@MainActor
private struct ComponentAppearanceSheet:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var store:HostStore
    let instanceID:UUID
    let onSaved:(()->Void)?
    @State private var value:ComponentAppearance
    @State private var useColor:Bool
    @State private var custom:String
    @State private var issue:String?
    @State private var saving=false
    @State private var previewMaterial:DesktopMaterial = .ordinary
    @State private var previewSize:AppEditorPreviewSize
    @State private var sheetDetent:PresentationDetent = .large
    private enum OpenSelector {case animal,motion}
    @State private var selector:OpenSelector?
    init(store:HostStore,instanceID:UUID,onSaved:(()->Void)?=nil){
        self.store=store;self.instanceID=instanceID;self.onSaved=onSaved
        let old=store.appearance(for:instanceID);_value=State(initialValue:old);_useColor=State(initialValue:old.background != nil);_custom=State(initialValue:old.background ?? "#FFF2DD")
        let package=store.instances.first(where:{$0.id==instanceID}).flatMap{store.package(for:$0.packageID)}
        _previewSize=State(initialValue:package.map(isWidePackage)==true ? .medium:.small)
    }
    private var package:ComponentPackage?{store.instances.first(where:{$0.id==instanceID}).flatMap{store.package(for:$0.packageID)}}
    private var originalFinish:AnimalFinish?{
        guard let package else{return nil}
        if let art=package.template.composition?.modules.compactMap({NativeCompanionCatalog.identify($0.image)}).first{return art.finish}
        return NativePetSpecies.legacyPoster(package.poster) == nil ? nil:.plush
    }
    private var draftPreviewPlan:RenderPlan?{
        guard var p=store.renderPlan(for:instanceID,applyingSavedBackground:false) else{return nil}
        var draft=value
        // Invalid in-progress text keeps the last persisted ordinary colour,
        // never substitutes a fake glass or makes an invalid edit saveable.
        draft.background=useColor ? (DesktopMaterial.rgb(custom) ?? value.background):nil
        p.appearance=draft
        return p.withDesktopBackground(draft.background)
    }
    private var shownMaterial:DesktopMaterial{PersonalGlassDeployment.isThreeKindBuild ? previewMaterial:.ordinary}
    private var previewCaption:String{
        if useColor,DesktopMaterial.rgb(custom)==nil{return "颜色尚未通过校验 · 仅已保存颜色示意"}
        if PersonalGlassDeployment.isThreeKindBuild,previewMaterial != .ordinary{return "仅前景示意 · 真实壁纸效果由 iOS 桌面渲染"}
        if !PersonalGlassDeployment.isThreeKindBuild,value.material == .system{
            return "普通底色按 App 明暗外观示意 · iOS 主屏着色由系统控制"
        }
        return "App 草稿 · 动画以桌面支持为准"
    }
    private func show(_ next:OpenSelector){
        AppMotion.feedback(reduced)
        withAnimation(AppMotion.selection(reduced)){selector=selector==next ? nil:next}
    }
    private func selectorRow(_ title:String,current:String,type:OpenSelector)->some View{
        Button{show(type)}label:{
            HStack{Text(title).foregroundStyle(.primary);Spacer()
                Text(current).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Image(systemName:selector==type ? "chevron.up":"chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(AppEditorPressStyle())
            .accessibilityLabel(title+"、"+current)
            .accessibilityIdentifier(type == .animal ? "appearance.animals":"appearance.motions")
            .accessibilityHint("展开选择，下方选项即时更新上方草稿预览")
    }
    private func pickAnimal(_ option:ComponentAnimalPreference){
        guard value.animal != option else{return}
        value.animal=option;AppMotion.feedback(reduced)
    }
    private func pickMotion(_ option:ComponentMotionPreference){
        guard value.motion != option else{return}
        value.motion=option;AppMotion.feedback(reduced)
    }
    @ViewBuilder private func animalTile(_ option:ComponentAnimalPreference)->some View{
        let active=value.animal==option
        Button{pickAnimal(option)}label:{
            VStack(spacing:4){
                if let finish=originalFinish,let species=option.species,
                   let animal=WorkshopAnimal(rawValue:species.rawValue.capitalized),let image=CuratedPetArt.image(animal,finish:finish){
                    Image(uiImage:image).interpolation(finish == .pixel ? .none:.medium)
                        .resizable().scaledToFit().frame(height:45)
                }else{
                    Image(systemName:option == .inherit ? "arrow.uturn.backward.circle":"pawprint")
                        .font(.title2).foregroundStyle(.secondary).frame(height:45)
                }
                Text(option.title).font(.caption2.weight(active ? .semibold:.regular)).lineLimit(2)
                    .foregroundStyle(.primary).multilineTextAlignment(.center)
            }.frame(maxWidth:.infinity,minHeight:68).padding(.vertical,4)
                .background(active ? hostAccent.opacity(0.11):Color(uiColor:.tertiarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:13))
                .overlay{RoundedRectangle(cornerRadius:13).strokeBorder(active ? hostAccent.opacity(0.8):Color.clear,lineWidth:1.3)}
                .overlay(alignment:.topTrailing){if active{Image(systemName:"checkmark.circle.fill").font(.caption2).foregroundStyle(hostAccent).padding(4)}}
                .contentShape(Rectangle())
        }.buttonStyle(AppEditorPressStyle()).animation(AppMotion.selection(reduced),value:active)
            .accessibilityLabel(option.title).accessibilityIdentifier("appearance.animal."+option.rawValue)
            .accessibilityAddTraits(active ? .isSelected:[])
    }
    @ViewBuilder private func motionTile(_ option:ComponentMotionPreference)->some View{
        let active=value.motion==option
        Button{pickMotion(option)}label:{
            HStack{
                if active{Image(systemName:"checkmark.circle.fill").foregroundStyle(hostAccent)}
                Text(option.title).font(.caption.weight(active ? .semibold:.regular)).multilineTextAlignment(.leading)
                Spacer(minLength:0)
            }.padding(.horizontal,9).frame(maxWidth:.infinity,minHeight:48)
                .background(active ? hostAccent.opacity(0.11):Color(uiColor:.tertiarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:12))
                .overlay{RoundedRectangle(cornerRadius:12).strokeBorder(active ? hostAccent.opacity(0.7):Color.clear,lineWidth:1.2)}
                .foregroundStyle(.primary)
        }.buttonStyle(AppEditorPressStyle()).animation(AppMotion.selection(reduced),value:active)
            .accessibilityLabel(option.title).accessibilityIdentifier("appearance.motion."+option.rawValue)
            .accessibilityAddTraits(active ? .isSelected:[])
    }
    private func save(){
        guard !saving else{return}
        do{
            var next=value
            if useColor{
                guard let hex=DesktopMaterial.rgb(custom) else{throw HostError.invalid("请输入六位十六进制颜色")}
                next.background=hex
            }else{next.background=nil}
            let frozen=next;saving=true
            Task{defer{saving=false};do{try await store.setAppearance(instanceID,frozen);AppEditorFeedback.success(reduced);onSaved?();dismiss()}
            catch{issue=error.localizedDescription;AppEditorFeedback.failure(reduced)}}
        }catch{issue=error.localizedDescription;AppEditorFeedback.failure(reduced)}
    }
    var body:some View{
        NavigationStack{
            GeometryReader{g in
                VStack(spacing:0){
                    VStack(spacing:6){
                        AppEditorSizePicker(size:$previewSize)
                        AppEditorPreview(plan:draftPreviewPlan,size:previewSize,availableWidth:max(1,g.size.width-32),
                            height:max(86,min(160,g.size.height*0.30)),material:shownMaterial,
                            animate:value.motion != .still,caption:previewCaption)
                    }.padding(.horizontal,16).padding(.top,4).padding(.bottom,8)
                    Divider()
                    Form{
                        Section("材质与添加"){
                            if PersonalGlassDeployment.isThreeKindBuild{
                                Picker("仅预览内容",selection:$previewMaterial){
                                    ForEach(DesktopMaterial.allCases,id:\.self){Text($0.title).tag($0)}
                                }.pickerStyle(.segmented).accessibilityIdentifier("appearance.previewMaterial")
                                    .onChange(of:previewMaterial){_,_ in AppMotion.feedback(reduced)}
                                Text("这里只预览内容，不能切换已经添加到桌面的材质。")
                                    .font(.caption.weight(.medium)).foregroundStyle(.primary)
                                DisclosureGroup("如何添加此材质"){
                                    Text("长按主屏空白处 → 添加小组件 → SunWidget 0.7 验收 → 选择「"+previewMaterial.title+" · 0.7 验收」，再长按小组件选中此组件。三个入口共享数据；换材质需重新添加对应入口，不必复制组件。")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                if !PersonalGlassDeployment.authorized{
                                    Text("当前系统不符合独立玻璃门槛，请使用普通入口。").font(.caption).foregroundStyle(.orange)
                                }
                            }else{
                                Picker("系统材质",selection:$value.material){ForEach(ComponentMaterialPreference.allCases){Text($0.title).tag($0)}}
                                    .accessibilityIdentifier("appearance.systemMaterial")
                                    .onChange(of:value.material){_,_ in AppMotion.feedback(reduced)}
                                Text("跟随系统仅遵循 iOS 主屏当前外观；独立透明与折射玻璃仅隔离实验通过，App 不伪造壁纸折射。").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Section("普通背景颜色"){
                            Toggle("自定义背景",isOn:$useColor)
                            if useColor{
                                LazyVGrid(columns:[GridItem(.adaptive(minimum:44),spacing:6)],spacing:7){
                                    ForEach(["#FFF2DD","#F5DFE6","#DBEAF8","#2A5042","#223344","#EDE2F8","#E4EDE1","#F7F3EC"],id:\.self){hex in
                                        let active=DesktopMaterial.rgb(custom)==hex
                                        Button{if !active{custom=hex;AppMotion.feedback(reduced)}}label:{
                                            Circle().fill(ThemeColor.color(hex)).frame(width:35,height:35)
                                                .overlay{Circle().strokeBorder(active ? Color.primary:Color.secondary.opacity(0.2),lineWidth:active ? 2:1)}
                                                .overlay(alignment:.bottomTrailing){if active{Image(systemName:"checkmark.circle.fill").font(.caption).foregroundStyle(hostAccent).background(.background,in:Circle())}}
                                                .frame(minWidth:44,minHeight:44)
                                        }.buttonStyle(AppEditorPressStyle()).animation(AppMotion.selection(reduced),value:active)
                                            .accessibilityLabel(hex).accessibilityAddTraits(active ? .isSelected:[])
                                    }
                                }
                                ColorPicker("精细选色",selection:Binding(get:{ThemeColor.color(DesktopMaterial.rgb(custom) ?? "#FFF2DD")},set:{newColor in
                                    var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
                                    if UIColor(newColor).getRed(&r,green:&g,blue:&b,alpha:&a){custom=String(format:"#%02X%02X%02X",Int((r*255).rounded()),Int((g*255).rounded()),Int((b*255).rounded()))}
                                }),supportsOpacity:false)
                                TextField("#RRGGBB",text:$custom).textInputAutocapitalization(.characters).autocorrectionDisabled()
                            }
                            Text(PersonalGlassDeployment.isThreeKindBuild ? "普通入口保存后自动收到该颜色；两种玻璃忽略普通底色。":"仅用于全彩普通背景。系统清透/着色由 iOS 控制。").font(.caption).foregroundStyle(.secondary)
                        }
                        Section("伙伴外观"){
                            selectorRow("动物",current:value.animal.title,type:.animal)
                            if selector == .animal{
                                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:4),spacing:7){
                                    ForEach(ComponentAnimalPreference.allCases){animalTile($0)}
                                }.padding(.vertical,4).transition(reduced ? .identity:.opacity)
                                Text(originalFinish.map{"沿用原组件的"+$0.label+"画风，只替换已识别的内置伙伴。"} ?? "当前组件没有已识别的内置伙伴素材；选择不会覆盖自定义图像。")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            selectorRow("动画",current:value.motion.title,type:.motion)
                            if selector == .motion{
                                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:7),count:2),spacing:7){
                                    ForEach(ComponentMotionPreference.allCases){motionTile($0)}
                                }.padding(.vertical,4).transition(reduced ? .identity:.opacity)
                            }
                            Text("仅毛绒风的已验收场景播放对应动作；其他风格及未适配场景保持静态。通用注意/探察和动作预览不代表实际业务状态。").font(.caption).foregroundStyle(.secondary)
                        }
                        if let issue{Section{Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(.orange).accessibilityIdentifier("appearance.error")}}
                    }.scrollDismissesKeyboard(.interactively)
                }
            }.navigationTitle("外观与颜色").navigationBarTitleDisplayMode(.inline)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("保存",action:save).accessibilityIdentifier("appearance.save")}
                }
        }.hostCommitInteraction(saving || store.isCommitting).presentationDetents([.medium,.large],selection:$sheetDetent).presentationDragIndicator(.visible).presentationContentInteraction(.scrolls)
    }
}

private struct ComponentVersionSheet:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let componentID:UUID
    @State private var selected:ComponentVersionRecord?
    @State private var selectedOwner:HostCommandOwner?
    @State private var issue:String?
    var body:some View{
        NavigationStack{
            List{
                Section("当前声明"){Text("V\(store.package(for:componentID)?.version ?? 0)")}
                Section("历史声明"){
                    ForEach(store.revisions(for:componentID)){version in
                        Button{if let p=store.package(for:componentID),let owner=store.confirmedOwner(for:p){selectedOwner=owner;selected=version}}label:{VStack(alignment:.leading){Text("V\(version.id) · "+version.package.name);Text(version.savedAt.formatted()).font(.caption).foregroundStyle(.secondary)}}
                    }
                    if store.revisions(for:componentID).isEmpty{Text("尚无历史版本").foregroundStyle(.secondary)}
                }
                Text("每个组件最多 5 条历史，全局 8 MiB。恢复生成新的版本，不更换组件身份，不还原私人参数、班表或月薪。若声明不兼容现有设置，恢复会拒绝，不删除配置。").font(.footnote).foregroundStyle(.secondary)
                if let issue{Text(issue).foregroundStyle(.orange)}
            }.navigationTitle("组件版本")
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("完成"){dismiss()}}}
                .confirmationDialog("恢复历史声明？",isPresented:Binding(get:{selected != nil},set:{if !$0{selected=nil}}),titleVisibility:.visible){
                    Button("恢复"){if let old=selected,let owner=selectedOwner{let version=old.id;selected=nil;Task{do{try await store.restoreVersion(componentID:componentID,version:version,expectedOwner:owner)}catch{issue=error.localizedDescription}}}}
                    Button("取消",role:.cancel){selected=nil}
                }message:{Text("原组件 UUID 和独立参数将保留，该操作创建新版本。")}
        }.hostCommitInteraction(store.isCommitting)
    }
}
private struct SettingRow: View {
    let icon:String
    let title:String
    let detail:String
    var body:some View {
        HStack(spacing:13){
            Image(systemName:icon).font(.system(size:18,weight:.medium)).foregroundStyle(hostAccent)
                .frame(width:38,height:38).background(hostAccent.opacity(0.075),in:RoundedRectangle(cornerRadius:12))
            VStack(alignment:.leading,spacing:4){Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary);Text(detail).font(.caption).foregroundStyle(.secondary)}
            Spacer(minLength:6)
            Image(systemName:"chevron.right").font(.caption.weight(.medium)).foregroundStyle(.tertiary)
        }.frame(minHeight:54).contentShape(Rectangle())
    }
}
@MainActor
private struct SettingsPage:View {
    @ObservedObject var store:HostStore
    @State private var capabilities=SimulatorPreviewSelection.page=="capabilities"
    @State private var localData=SimulatorPreviewSelection.page=="data"
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:19) {
                HostPageTitle(title:"设置",subtitle:"应用功能、数据与桌面同步")
                VStack(alignment:.leading,spacing:12){
                    HStack(spacing:13){
                        ZStack {RoundedRectangle(cornerRadius:17).fill(hostAccent.gradient).frame(width:54,height:54);Image(systemName:"square.grid.2x2.fill").font(.title2.weight(.medium)).foregroundStyle(.white)}
                        VStack(alignment:.leading,spacing:5){Text("SunWidget").font(.title3.weight(.medium));Text("版本 "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "未知")).font(.caption).foregroundStyle(.secondary)}
                        Spacer()
                    }
                    Label("本地保存 · 不需要账号",systemImage:"iphone").font(.caption).foregroundStyle(.secondary)
                }.hostPanel()
                VStack(alignment:.leading,spacing:5){
                    Text("功能与隐私").font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.leading,4)
                    VStack(spacing:0){
                        NavigationLink{CapabilityPage()}label:{SettingRow(icon:"checkmark.shield",title:"能力与权限",detail:"支持的功能、权限与限制")}.buttonStyle(.plain)
                        Divider().padding(.leading,50)
                        NavigationLink{DataManagementPage(store:store)}label:{SettingRow(icon:"externaldrive",title:"本地数据管理",detail:"\(store.packages.count) 个组件；导出与管理")}.buttonStyle(.plain)
                    }.hostPanel(18)
                }
                VStack(alignment:.leading,spacing:5){
                    Text("高级").font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.leading,4)
                    NavigationLink{PublicationDiagnosticsPage(store:store)}label:{SettingRow(icon:"waveform.path.ecg",title:"桌面发布诊断",detail:"遇到同步问题时查看记录")}.buttonStyle(.plain).hostPanel(18)
                }
                Text("应用不上传本地组件和配置，不使用云端账号或第三方遥测。").font(.footnote).foregroundStyle(.secondary).padding(.horizontal,4)
            }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
        }.hostPageBackground().navigationTitle("").toolbar(.hidden,for:.navigationBar)
        .navigationDestination(isPresented:$capabilities){CapabilityPage()}
        .navigationDestination(isPresented:$localData){DataManagementPage(store:store)}
    }
}
private struct CapabilityPage:View {
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16){
                Text("由系统提供的能力和当前版本实际支持范围。这里不会请求或模拟权限状态。").font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment:.leading,spacing:0){
                    capability("本地文件导入","可用","公开文件选择器 · .wpack/.json，选择单个文件后校验；不需要读取整盘权限。","folder",.green)
                    Divider()
                    capability("声明式渲染","可用","处理已校验的文本、图文、色彩、图片和原生雨窗；不执行任意脚本。","square.stack",.green)
                    Divider()
                    capability("动态雨窗","受系统限制","App预览支持多相动画。真机此前验证原型8fps，本App长期桌面效果仍需验证；减少动态效果时静态回退。","cloud.rain",.orange)
                    Divider()
                    if PersonalGlassDeployment.authorized{
                        capability("系统玻璃与材质","个人验收","三个独立入口；透明、折射使用原生描述符，需核实系统读回。普通背景可自定义。独立玻璃非公开发行能力。","circle.lefthalf.filled",.orange)
                    }else{
                        capability("系统玻璃与材质","受系统限制","App使用系统Liquid Glass；桌面由iOS外观决定，不能强制复刻Dock折射。","circle.lefthalf.filled",.orange)
                    }
                    Divider()
                    capability("组件与桌面文件接力","受系统限制","保存后通过签名的本地钥匙串组自动发送，扩展验证后回执；无App Group，刷新时间由系统决定。必要时可使用原系统文件接力。","square.and.arrow.up",.orange)
                }.hostPanel()
                Text("数据接入与权限").font(.headline.weight(.medium))
                VStack(alignment:.leading,spacing:0){
                    capability("日历与提醒事项","未接入","尚未请求 EventKit 权限，也不读取日历和提醒事项。","calendar",.secondary)
                    Divider()
                    capability("位置与天气","按需启用","可手选中央气象台城市；仅主动选择当前位置时请求前台定位，定位坐标不保存。","location",hostAccent)
                    capability("班表与工资估算","本机配置","班表可共享或自定义；月薪由组件单独设置。估算不等于入账，不读取银行或工资单。","yensign.circle",.green)
                    Divider()
                    capability("健康数据","未接入","尚未请求 HealthKit 权限或读取健康信息。","heart",.secondary)
                    Divider()
                    capability("脚本执行 / SWT","未开放","本版编辑声明式JSON，不执行JS、JSX或任意SWT。","lock.shield",.secondary)
                }.hostPanel()
                Label("未接入的能力不会在设置中展示虚假的授权开关。",systemImage:"info.circle").font(.footnote).foregroundStyle(.secondary)
            }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
        }.hostPageBackground().navigationTitle("能力与权限").navigationBarTitleDisplayMode(.inline).toolbar(.visible,for:.navigationBar)
    }
    private func capability(_ title:String,_ status:String,_ detail:String,_ icon:String,_ tint:Color)->some View{
        HStack(alignment:.top,spacing:12){
            Image(systemName:icon).foregroundStyle(hostAccent).frame(width:25)
            VStack(alignment:.leading,spacing:7){
                HStack{Text(title).font(.subheadline.weight(.medium));Spacer();Text(status).font(.caption2.weight(.medium)).foregroundStyle(tint).padding(.horizontal,7).padding(.vertical,4).background(tint.opacity(0.10),in:Capsule())}
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }.padding(.vertical,10)
    }
}
@MainActor
private struct DataManagementPage:View {
    @ObservedObject var store:HostStore
    @State private var stateBytes:Int?
    private var imageBytes:Int{store.packages.reduce(0){ total,p in total+(p.poster?.count ?? 0)+(p.template.composition?.modules.reduce(0){$0+($1.image?.count ?? 0)} ?? 0)}}
    private func sizeLabel(_ n:Int)->String{ByteCountFormatter.string(fromByteCount:Int64(n),countStyle:.file)}
    private func measure(){
        stateBytes=nil
        if let root=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first {
            let file=root.appendingPathComponent("WidgetHostMVP/host-state.json")
            if let attributes=try? file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),attributes.isRegularFile==true,attributes.isSymbolicLink != true {stateBytes=attributes.fileSize}
        }
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16){
                Text("组件定义、素材、各级参数和组件保存在这台设备。可以按组件导出定义或管理独立组件；不会自动上传。") .font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment:.leading,spacing:12){
                    LabeledContent("组件",value:"\(store.packages.count) 个")

                    LabeledContent("宿主状态文件",value:stateBytes.map(sizeLabel) ?? "暂不可读")
                    LabeledContent("其中图片素材（原始压缩文件）",value:sizeLabel(imageBytes))
                    Button{Task{await store.refresh();measure()}}label:{Label("重新检查本地数据",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                }.hostPanel()
                NavigationLink{BackupCenter(store:store)}label:{SettingRow(icon:"externaldrive.badge.timemachine",title:"备份与恢复",detail:"设计文件、本机私密备份与脱敏诊断")}.buttonStyle(.plain).hostPanel(18).accessibilityIdentifier("data.backup")
                Text("管理组件").font(.headline.weight(.medium))
                VStack(spacing:0){
                    ForEach(store.packages){p in
                        NavigationLink{PackageDetailPage(store:store,packageID:p.id)}label:{
                            HStack(spacing:12){PackageThumb(store:store,package:p,size:46);VStack(alignment:.leading,spacing:4){Text(p.name).font(.subheadline.weight(.medium));Text("可导出定义、重命名或删除").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)}.frame(minHeight:58)
                        }.buttonStyle(.plain)
                        if p.id != store.packages.last?.id{Divider()}
                    }
                    if store.packages.isEmpty{Text("还没有组件").font(.footnote).foregroundStyle(.secondary)}
                }.hostPanel()
                Text("导出的是组件定义、默认值及素材，不包含组件覆盖。桌面扩展有独立缓存，宿主不能读取其磁盘用量，删除本地项目不会自动擦除旧桌面快照。请先移除或重新配置对应桌面小组件。") .font(.footnote).foregroundStyle(.secondary)
            }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
        }.hostPageBackground().navigationTitle("本地数据管理").navigationBarTitleDisplayMode(.inline).toolbar(.visible,for:.navigationBar).task{measure()}
    }
}
@MainActor
private struct PublicationDiagnosticsPage:View {
    @ObservedObject var store:HostStore
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16){
                Text("仅用于排查更新问题。已发送不等于已接收；以扩展真实回执为准。").font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment:.leading,spacing:10){
                    Text("自动发送及接收").font(.headline)
                    if store.catalogSendFailed{Text("组件目录未能自动发送，请重新打开 App 重试；已接收的桌面内容保留。").font(.caption).foregroundStyle(.orange)}
                    ForEach(store.instances){r in
                        let out=store.bridgeSent(r.id),ack=store.bridgeReceipt(r.id)
                        VStack(alignment:.leading,spacing:3){
                            Text(r.name).font(.subheadline)
                            if let out{Text("发送 R\(out.revision) · "+String(out.sha256.prefix(8))).font(.caption.monospaced())}
                            if let ack{Text("接收 R\(ack.revision) · "+String(ack.sha256.prefix(8))).font(.caption.monospaced())}
                            if store.bridgePending(r.id){Text("有待更新内容").font(.caption).foregroundStyle(.orange)}
                        }
                    }
                    if store.componentDeletionPending()>0{Text("待扩展确认的删除：\(store.componentDeletionPending()) 项").font(.caption).foregroundStyle(.orange)}
                }.hostPanel()
                VStack(alignment:.leading,spacing:10){
                    Text("暂存").font(.headline)
                    if let p=store.pendingPublication{
                        Label("已准备 R\(p.revision) · \(p.byteCount) B",systemImage:"doc.badge.arrow.up")
                        Text(p.instanceID.uuidString).font(.caption2.monospaced()).textSelection(.enabled)
                        Text(p.sha256).font(.caption2.monospaced()).textSelection(.enabled).foregroundStyle(.secondary)
                    }else{Text("暂无待发布包").foregroundStyle(.secondary)}
                }.hostPanel()
                VStack(alignment:.leading,spacing:10){
                    Text("最近发送请求").font(.headline)
                    if let p=store.lastRequest{
                        Label("HOST REQUESTED · R\(p.revision)",systemImage:"arrow.up.circle")
                        Text(p.instanceID.uuidString).font(.caption2.monospaced()).textSelection(.enabled)
                        Text(p.sha256).font(.caption2.monospaced()).textSelection(.enabled).foregroundStyle(.secondary)
                        Text("宿主请求："+p.requestedAt.formatted(date:.abbreviated,time:.standard)).font(.caption).foregroundStyle(.secondary)
                    }else{Text("暂无发起记录").foregroundStyle(.secondary)}
                }.hostPanel()
                Button{Task{await store.refresh()}}label:{Label("刷新诊断",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                Text("本地自动共享和系统文件接力均不需要 App Group。扩展完整校验后才产生实际回执；iOS 刷新可能延迟。") .font(.footnote).foregroundStyle(.secondary)
            }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
        }.hostPageBackground().navigationTitle("桌面发布诊断").navigationBarTitleDisplayMode(.inline).toolbar(.visible,for:.navigationBar)
    }
}

private extension ComponentPackage {
    var usesWorkSchedule:Bool { template.composition?.modules.contains{$0.kind == .offDutyCountdown || $0.kind == .earnedToday} == true }
    var usesEarnedToday:Bool { template.composition?.modules.contains{$0.kind == .earnedToday} == true }
}
private enum WorkEditTarget:Identifiable {
    case shared,instance(UUID)
    var instanceID:UUID? { if case let .instance(id)=self{return id};return nil }
    var id:String{instanceID?.uuidString ?? "shared"}
}
private struct WorkSettingsLink:View {
    let title:String,subtitle:String
    let run:()->Void
    var body:some View {
        Button(action:run){HStack(spacing:12){
            Image(systemName:"clock.badge.checkmark").font(.title3).foregroundStyle(hostAccent)
            VStack(alignment:.leading,spacing:4){Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary);Text(subtitle).font(.caption).foregroundStyle(.secondary)}
            Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.frame(minHeight:44).contentShape(Rectangle())}.buttonStyle(.plain).hostPanel(17)
    }
}
@MainActor
private struct WorkSettingsSheet:View {
    @ObservedObject var store:HostStore
    let target:WorkEditTarget
    @Environment(\.dismiss) private var dismiss
    @State private var custom:Bool
    @State private var weekdays:Set<Int>
    @State private var seasons:[WorkSeasonDraft]
    @State private var exceptions:[WorkExceptionDraft]
    @State private var payEnabled:Bool
    @State private var salary:String
    @State private var message:String?
    @State private var saving=false
    @State private var confirmClear=false
    @State private var confirmPreset=false
    private let originalLocal:Bool
    private let originalPay:Bool
    private let allowPay:Bool
    init(store:HostStore,target:WorkEditTarget){
        self.store=store;self.target=target
        let local:LocalWorkProfile?
        if let id=target.instanceID{local=store.instanceWorkProfile(id)}else{local=store.sharedWorkProfile()}
        // A shared profile may seed an explicitly enabled instance override. It is not saved on opening.
        let displayed=local ?? (target.instanceID != nil ? store.sharedWorkProfile():nil)
        let pay=target.instanceID.flatMap{store.monthlyPayText($0)}
        if let id=target.instanceID,let record=store.instances.first(where:{$0.id==id}) {allowPay=store.package(for:record.packageID)?.usesEarnedToday == true || pay != nil} else {allowPay=false}
        originalPay=pay != nil;originalLocal=local != nil
        _custom=State(initialValue:local != nil);_weekdays=State(initialValue:Set(displayed?.weekdays ?? []))
        _seasons=State(initialValue:displayed?.seasons.map(WorkSeasonDraft.init) ?? [WorkSeasonDraft()])
        _exceptions=State(initialValue:displayed?.overrides.map(WorkExceptionDraft.init) ?? [])
        _payEnabled=State(initialValue:pay != nil);_salary=State(initialValue:pay ?? "")
    }
    var body:some View{
        NavigationStack{
            Form{
                if let message{Section{Label(message,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)}}
                Section{
                    Toggle(target.instanceID == nil ? "配置共享班表":"单独设置这个组件的班表",isOn:$custom)
                    if !custom, target.instanceID != nil{Text(store.sharedWorkProfile()==nil ? "继承通用设置：共享班表尚未设置。":"继承通用设置：已配置共享班表。").font(.footnote).foregroundStyle(.secondary)}
                }header:{Text("班表来源")}footer:{Text("北京时间。使用 2026–2027 年中国大陆官方节假日、补班安排；超出年份显示未收录，不猜测。")}
                if custom{
                    Section("通常上班的星期"){
                        HStack(spacing:4){ForEach(1...7,id:\.self){d in
                            let active=weekdays.contains(d)
                            Button{if active{weekdays.remove(d)}else{weekdays.insert(d)}}label:{
                                Text(["一","二","三","四","五","六","日"][d-1])
                                    .font(.subheadline.weight(active ? .semibold:.regular)).frame(maxWidth:.infinity,minHeight:44)
                                    .foregroundStyle(active ? hostAccent:Color.secondary).background(active ? hostAccent.opacity(0.12):Color.clear,in:Capsule())
                            }.buttonStyle(.plain).accessibilityLabel("周"+["一","二","三","四","五","六","日"][d-1]).accessibilityAddTraits(active ? .isSelected:[])
                        }}
                        Button("选周一至周五"){weekdays=Set(1...5)}.font(.footnote)
                    }
                    Button("填入冬夏作息（8:30上班）"){confirmPreset=true}.font(.footnote)
                    ForEach($seasons){$season in
                        WorkSeasonEditor(season:$season,mayRemove:seasons.count>1){seasons.removeAll{$0.id==season.id}}
                    }
                    Section{
                        Button{let next=(1...12).first{m in !seasons.contains{$0.month==m}} ?? 1;seasons.append(.init(month:next))}label:{Label("增加季节班次",systemImage:"plus")}.disabled(seasons.count>=12)
                    }footer:{Text("每组从所选月日开始，至下一组起始日之前，自动跨年循环。午休留空：上午、下午分别填一段，不填午休时段。")}
                    Section{
                        ForEach($exceptions){$e in
                            VStack(alignment:.leading,spacing:12){
                                DatePicker("例外日期",selection:$e.date,in:WorkExceptionDraft.range,displayedComponents:.date)
                                    .environment(\.calendar,WorkExceptionDraft.calendar).environment(\.timeZone,WorkExceptionDraft.zone)
                                Picker("常规安排",selection:$e.working){Text("整日休息").tag(false);Text("上班 / 部分工作").tag(true)}.pickerStyle(.segmented)
                                if e.working{
                                    Toggle("半日假 / 自定义实际常规时段",isOn:$e.customRegular)
                                    if e.customRegular{
                                        ForEach($e.regular){$segment in
                                            WorkTimePair(session:$segment){e.regular.removeAll{$0.id==segment.id}}
                                        }
                                        Button("增加保留的工作时段"){e.regular.append(WorkSessionDraft(.init(start:510,end:690)))}.disabled(e.regular.count>=8)
                                    }
                                }
                                Text("加班（独立估算）").font(.subheadline.weight(.medium))
                                ForEach($e.overtime){$segment in WorkTimePair(session:$segment){e.overtime.removeAll{$0.id==segment.id}}}
                                Button("增加加班时段"){e.overtime.append(WorkSessionDraft(.init(start:1080,end:1140)))}.disabled(e.overtime.count>=8)
                                if !e.overtime.isEmpty{
                                    TextField("加班估算倍率，如 1.5",text:$e.multiplier).keyboardType(.decimalPad)
                                    Text("加班按普通工作分钟的估算单价 × 自定义倍率。默认1倍；非实际工资单或法定结算。").font(.caption).foregroundStyle(.secondary)
                                }
                                Button("删除日期例外",role:.destructive){exceptions.removeAll{$0.id==e.id}}.font(.caption)
                            }
                        }
                        Button{exceptions.append(.init())}label:{Label("添加请假、补班或加班日期",systemImage:"plus")}.disabled(exceptions.count>=732)
                    }header:{Text("例外日期")}footer:{Text("常规段可按当天实际保留时间设置；加班不得与常规段重合。跨午夜仍不支持。")}
                }
                if allowPay{
                    Section{
                        Toggle("启用此组件的工资估算",isOn:$payEnabled)
                        if payEnabled{
                            HStack{Text("月薪（元）");Spacer();SecureField("未设置",text:$salary).keyboardType(.decimalPad).multilineTextAlignment(.trailing).privacySensitive()}
                        }
                    }header:{Text("本机月薪")}footer:{Text("按当月常规有效工作日估算：部分工作日按实际常规时长加权；加班额独立估算。午休不计。今日及本月累计均非实际收入。")}
                }
                Section("隐私与桌面"){
                    Text("班表和月薪保存在本机，不随普通模板、素材包导出；这不是加密存储的承诺。同步桌面会发送近期日期与工作时段。开启工资估算时，扩展还会收到日薪估计；结合本月工作日可能反推出月薪。").font(.footnote)
                    Text("清空保存后自动发送；失败才在组件详情重试。扩展成功接收后不保留上一个含班表或工资的版本，也不提供回退。iOS 仍可能暂时显示之前的画面；要先停止展示，请移除桌面小组件。").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(target.instanceID==nil ? "共享工作班表":"工作班表与收入").navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("保存"){if (originalPay && !payEnabled) || (originalLocal && !custom){confirmClear=true}else{save()}}}
            }
            .confirmationDialog("将当前编辑草稿改为冬夏作息？",isPresented:$confirmPreset,titleVisibility:.visible){
                Button("填入预设"){
                    weekdays=Set(1...5)
                    seasons=[
                        WorkSeasonDraft(.init(month:5,day:1,segments:[.init(start:510,end:690),.init(start:840,end:1050)])),
                        WorkSeasonDraft(.init(month:10,day:1,segments:[.init(start:510,end:690),.init(start:810,end:1020)]))
                    ]
                }
                Button("取消",role:.cancel){}
            }message:{Text("仅替换当前草稿的星期和季节时段，保留已有例外、加班及金额；点击保存才生效。")}
            .confirmationDialog("清除已保存的本机值？",isPresented:$confirmClear,titleVisibility:.visible){
                Button("清除并保存",role:.destructive){save()};Button("取消",role:.cancel){}
            }message:{Text(target.instanceID == nil ? "将清除共享班表，所有继承这个班表的组件都会受影响。组件的单独班表和月薪不变；保存后自动更新，实际刷新由 iOS 决定。" : "仅清除这个组件已关闭的班表覆盖或月薪；不会修改其他组件，桌面旧快照不会被立即清空。")}
        }.hostCommitInteraction(saving || store.isCommitting)
    }
    private func save(){
        guard !saving else{return}
        do{
            let profile:LocalWorkProfile?
            if custom{
                let p=LocalWorkProfile(weekdays:weekdays.sorted(),seasons:try seasons.map{try $0.season()},overrides:try exceptions.map{try $0.exception()})
                _=try p.engine(); profile=p
            }else{profile=nil}
            let id=target.instanceID
            var pay:String?
            if id != nil{
                if allowPay && payEnabled{
                    let value=salary.trimmingCharacters(in:.whitespacesAndNewlines)
                    guard !value.isEmpty else{throw HostError.invalid("请填写月薪，或关闭工资估算后保存。")}
                    _=try MonthlyPay(cny:value);pay=value
                }
            }
            let frozenPay=pay;saving=true
            Task{defer{saving=false};do{
                if let id{try await store.setInstanceWorkSettings(id,profile:profile,monthlyPay:frozenPay)}
                else{try await store.setSharedWorkProfile(profile)}
                dismiss()
            }catch{message=error.localizedDescription}}
        }catch let e as ScheduleInputError{
            switch e{
            case .invalidWeekdays:message="请至少选择一个通常上班的星期。"
            case .invalidSeason:message="请检查季节开始日：须为真实月日，不可重复，每个季节至少有一段工作时间。"
            case .invalidShift:message="上班必须早于下班，各时段不能重叠或跨午夜。"
            case .invalidOverride:message="同一天只能设置一个整日例外。"
            case .invalidDate:message="请检查日历日期；请假和补班仅支持已收录的年份。"
            case .invalidAmount:message="月薪请填写非负人民币金额，最多两位小数，不带逗号或币种符号。"
            }
        }catch{message=error.localizedDescription}
    }
}
private struct WorkSeasonEditor:View{
    @Binding var season:WorkSeasonDraft
    let mayRemove:Bool
    let remove:()->Void
    var body:some View{
        Section{
            HStack{Text("每年起始");Spacer()
                Picker("月",selection:$season.month){ForEach(1...12,id:\.self){Text("\($0) 月").tag($0)}}.pickerStyle(.menu)
                Picker("日",selection:$season.day){ForEach(1...31,id:\.self){Text("\($0) 日").tag($0)}}.pickerStyle(.menu)
            }
            if season.sessions.allSatisfy({$0.start.isEmpty && $0.end.isEmpty}){
                Button("填入两段示例：09:00–12:00、13:00–18:00"){
                    season.sessions=[WorkSessionDraft(.init(start:540,end:720)),WorkSessionDraft(.init(start:780,end:1080))]
                }.font(.footnote)
            }
            ForEach($season.sessions){$session in
                WorkTimePair(session:$session){if season.sessions.count>1{season.sessions.removeAll{$0.id==session.id}}}
            }
            Button{season.sessions.append(.init())}label:{Label("增加工作时段",systemImage:"plus")}.disabled(season.sessions.count>=8)
            if mayRemove{Button("删除这一季班次",role:.destructive,action:remove)}
        }header:{Text("工作时段 · 从 \(season.month) 月 \(season.day) 日起")}
    }
}

// Wheel controls expose hours/minutes without free-form keyboard input.
// 24:00 is a valid exclusive end boundary only.
private struct WorkTimePair:View{
    @Binding var session:WorkSessionDraft
    let remove:()->Void
    var body:some View{
        VStack(alignment:.leading,spacing:7){
            WorkClockPicker(label:"上班 / 起始",value:$session.start,isEnd:false)
            WorkClockPicker(label:"下班 / 结束",value:$session.end,isEnd:true)
            Button(role:.destructive,action:remove){Label("移除此时段",systemImage:"minus.circle")}.font(.caption).buttonStyle(.borderless)
        }.padding(.vertical,4)
    }
}
private struct WorkClockPicker:View{
    let label:String
    @Binding var value:String
    let isEnd:Bool
    @State private var open=false
    @State private var selectedHour=8
    @State private var selectedMinute=30
    private var hour:Int{Int(value.split(separator:":").first ?? "08") ?? 8}
    private var minute:Int{Int(value.split(separator:":").last ?? "30") ?? 30}
    var body:some View{
        Button{
            selectedHour=min(isEnd ? 24:23,max(0,hour))
            selectedMinute=selectedHour==24 ? 0:min(59,max(0,minute))
            open=true
        }label:{
            HStack{Text(label).foregroundStyle(.primary);Spacer()
                Text(value.isEmpty ? "未选择":value).monospacedDigit().foregroundStyle(value.isEmpty ? Color.secondary:hostAccent)
                Image(systemName:"chevron.up.chevron.down").font(.caption2).foregroundStyle(.secondary)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .sheet(isPresented:$open){
            NavigationStack{
                HStack(spacing:4){
                    Picker("小时",selection:$selectedHour){
                        ForEach(0...(isEnd ? 24:23),id:\.self){Text(String(format:"%02d",$0)).tag($0)}
                    }.pickerStyle(.wheel).labelsHidden().accessibilityLabel(label+"小时")
                    Text(":").font(.title)
                    Picker("分钟",selection:$selectedMinute){
                        ForEach(selectedHour==24 ? [0]:Array(0...59),id:\.self){Text(String(format:"%02d",$0)).tag($0)}
                    }.pickerStyle(.wheel).labelsHidden().accessibilityLabel(label+"分钟").disabled(selectedHour==24)
                }.padding(.horizontal)
                .onChange(of:selectedHour){_,h in if h==24{selectedMinute=0}}
                .navigationTitle(label).navigationBarTitleDisplayMode(.inline)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("取消"){open=false}}
                    ToolbarItem(placement:.confirmationAction){
                        Button("确定"){
                            value=String(format:"%02d:%02d",selectedHour,selectedHour==24 ? 0:selectedMinute)
                            open=false
                        }
                    }
                }
            }.presentationDetents([.height(350),.medium]).presentationDragIndicator(.visible)
        }
    }
}

private struct PracticalControlPanel:View {
    @ObservedObject var store:HostStore
    let theme:PracticalTheme
    let instanceID:UUID
    @State private var draft=""
    @State private var error:String?
    private var values:[String:ParameterValue]{Dictionary(uniqueKeysWithValues:store.resolvedParameters(for:instanceID).map{($0.id,$0.value)})}
    private func run(_ action:PracticalTheme.Action,clearingDraft:Bool=false){
        guard !store.isCommitting else{return}
        let captured=draft,at=Date()
        Task{do{try await store.applyPractical(instanceID,action:action,at:at);error=nil
            if clearingDraft && draft==captured{draft=""}
        }catch{self.error=error.localizedDescription}}
    }
    private var count:Int{Int(values[theme.key("count")]?.number ?? 0)}
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Label(theme.label,systemImage:theme.icon).font(.headline)
            switch theme{
            case .counter:
                HStack{
                    Button{run(.step(-1))}label:{Image(systemName:"minus").frame(width:42,height:38)}.disabled(count==0).accessibilityLabel("减一次")
                    Spacer()
                    Text("\(count)").font(.system(.largeTitle,design:.rounded,weight:.semibold)).monospacedDigit().accessibilityIdentifier("practical.total")
                    Spacer()
                    Button{run(.step(1))}label:{Image(systemName:"plus").frame(width:42,height:38)}.disabled(count>=999_999).accessibilityLabel("加一次")
                }.buttonStyle(.glass)
            case .checklist:
                let rows=theme.names(values)
                if rows.isEmpty{Text("写下第一件想完成的小事。").foregroundStyle(.secondary)}
                ForEach(rows.map{$0.0},id:\.self){ n in
                    if let row=rows.first(where:{$0.0==n}){
                        HStack{
                            Button{run(.toggle(n))}label:{Label(row.1,systemImage:row.2 ? "checkmark.circle.fill":"circle").strikethrough(row.2).frame(maxWidth:.infinity,minHeight:44,alignment:.leading)}.buttonStyle(.plain).accessibilityValue(row.2 ? "已完成":"待完成")
                            Button{run(.remove(n))}label:{Image(systemName:"minus.circle").frame(width:44,height:44)}.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("移除"+row.1)
                        }
                    }
                }
                if rows.count<5 {
                    HStack{TextField("新事项（最多32字）",text:$draft).textFieldStyle(.roundedBorder).accessibilityIdentifier("practical.newItem")
                        Button("添加"){run(.add(draft),clearingDraft:true)}.buttonStyle(.glass).disabled(draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityIdentifier("practical.addItem")}
                }
            case .habit:
                TimelineView(.periodic(from:.now,by:30)){context in
                    let saved=theme.days(values),today=PracticalTheme.dateKey(context.date),marked=saved.contains(today),week=theme.lastWeek(values,at:context.date)
                    VStack(alignment:.leading,spacing:10){
                        HStack{ForEach(0..<7,id:\.self){i in
                            Image(systemName:week[i] ? "checkmark.circle.fill":"circle").font(.title3).foregroundStyle(week[i] ? Color.green:Color.secondary).frame(maxWidth:.infinity)
                        }}.accessibilityElement(children:.ignore).accessibilityLabel("近七天已打卡 \(week.filter{$0}.count) 天")
                        Button(marked ? "今天已打卡":"今天打卡"){run(.markToday)}.buttonStyle(.glass).disabled(marked).accessibilityIdentifier("practical.mark")
                    }
                }
            }
            if let error{Text(error).foregroundStyle(.red).font(.footnote)}
            Text("在这里记录，桌面展示最近一次同步的结果。").font(.caption).foregroundStyle(.secondary)
        }.hostPanel()
    }
}
