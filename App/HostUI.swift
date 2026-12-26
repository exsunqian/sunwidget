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
    @ObservedObject private var weather=HostWeatherPreview.shared
    var body:some View{
        let w=logicalSize.width,h=logicalSize.height
        Color.clear.aspectRatio(w/h,contentMode:.fit)
            .overlay{GeometryReader{g in
                let scale=min(g.size.width/w,g.size.height/h)
                NativeRenderView(plan:plan,mode:.widget)
                    .environment(\.desktopNativeCanvas,true)
                    .environment(\.desktopArtworkFooterInset,0)
                    .environment(\.desktopMaterial,material)
                    .environment(\.desktopCustomSurface,customSurface || plan.appearance?.background != nil)
                    .environment(\.desktopPetMotion,forceStill ? .still:(plan.appearance?.motion.motion ?? .automatic))
                    .environment(\.desktopPetSelection,plan.appearance?.animal ?? .inherit)
                    .environment(\.desktopWeather,weather.reading(for:plan.weatherStation))
                    .frame(width:w,height:h)
                    .background(material == .ordinary ? ThemeColor.color(plan.background):Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius:24))
                    .scaleEffect(scale,anchor:.topLeading)
            }}
            .frame(maxWidth:w)
            .clipped()
            .allowsHitTesting(false)
            .task(id:plan.weatherStation){
                if let station=plan.weatherStation{await weather.refresh(station)}
            }
    }
}
private func hostSampleSize(wide:Bool)->CGSize{CGSize(width:wide ? 338:158,height:158)}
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
    var body:some View {
        let wide=isWidePackage(package)
        ZStack {
            RoundedRectangle(cornerRadius:12).fill(Color(uiColor:.secondarySystemGroupedBackground))
            if let i=instanceID ?? store.instances.first(where:{$0.packageID==package.id})?.id,
               let plan=store.renderPlan(for:i) {
                // Lay out at the renderer's real logical widget dimensions,
                // then downscale the entire resolved card. Text participates in
                // the same scale, so a small preview cannot clip its layout.
                if plan.kind == .composition || plan.weatherStation != nil {
                    HostCompositionSample(plan:thumbnailPlan(plan),logicalSize:hostSampleSize(wide:wide))
                        .frame(width:size)
                } else {
                NativeRenderView(plan:thumbnailPlan(plan),mode:.appPreview)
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
                   kind:p.kind,intensity:p.intensity,animationRequested:false,frames:p.frames,poster:p.poster,composition:p.composition,weatherStation:p.weatherStation)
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
        TabView(selection:$tab) {
            NavigationStack { LibraryPage(store:store, onParameters: { withAnimation(reducedMotion ? nil:.smooth(duration:0.25)){tab = .parameters} }) }
                .tabItem { Label("组件",systemImage:"square.grid.2x2") }.tag(HostTab.library)
            NavigationStack { ParameterCenterPage(store:store) }
                .tabItem { Label("参数",systemImage:"slider.horizontal.3") }.tag(HostTab.parameters)
            NavigationStack { SettingsPage(store:store) }
                .tabItem { Label("设置",systemImage:"gearshape") }.tag(HostTab.settings)
        }
        .tint(hostAccent)
        .onOpenURL{url in
            guard url.scheme==ProcessIdentity.hostBundleID,url.host=="component",let id=UUID(uuidString:String(url.path.dropFirst())),store.instances.contains(where:{$0.id==id}) else{return}
            openedComponent=id;linkPresented=true
        }
        .sheet(isPresented:$linkPresented){if let id=openedComponent{NavigationStack{InstanceDetailPage(store:store,instanceID:id)}}}
        .onReceive(NotificationCenter.default.publisher(for:.widgetHostPublicationChanged).receive(on:DispatchQueue.main)){_ in store.refresh()}
    }
}

private enum LibrarySection:String,CaseIterable,Identifiable{
    case mine,featured
    var id:Self{self}
    var title:String{self == .mine ? "我的组件":"内置精选"}
}
private enum LibrarySort:String,CaseIterable,Identifiable{
    case recent,name,size
    var id:Self{self}
    var title:String{switch self{case .recent:return "最近添加";case .name:return "名称排序";case .size:return "按尺寸"}}
}

@MainActor
private struct LibraryPage: View {
    @ObservedObject var store: HostStore
    let onParameters: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var section:LibrarySection
    @State private var search=""
    @State private var grid=false
    @State private var centeredID:UUID?
    @State private var rememberedMine:UUID?
    @State private var rememberedFeatured:UUID?
    @State private var deckMoving=false
    @State private var openedPackageID:UUID?
    @FocusState private var searching:Bool
    @State private var showAdd=["import","curated","themeGallery"].contains(SimulatorPreviewSelection.page)
    @State private var previewDetail=false
    @State private var filter:LibraryFilter = .all
    @State private var sort:LibrarySort = .recent
    @State private var pendingCreation:(packageID:UUID,advanced:Bool)?
    @State private var newEditor:ComponentPackage?
    @State private var createdInstanceID:UUID?
    @State private var notice:String?
    @State private var renameTarget:ComponentPackage?
    @State private var copyTarget:ComponentPackage?
    @State private var deleteTarget:ComponentPackage?
    @State private var resetTarget:ComponentPackage?
    @State private var copyPay=false
    @Namespace private var transitions
    private let top="library-list-top"

    init(store:HostStore,onParameters:@escaping ()->Void){
        self.store=store;self.onParameters=onParameters
        let mine=store.packages.filter{!store.isFeatured(packageID:$0.id)}
        let featured=store.featuredComponents
        _section=State(initialValue:mine.isEmpty ? .featured:.mine)
        _centeredID=State(initialValue:mine.last?.id ?? featured.first?.id)
        _rememberedMine=State(initialValue:mine.last?.id)
        _rememberedFeatured=State(initialValue:featured.first?.id)
    }
    private var myPackages:[ComponentPackage]{store.packages.filter{!store.isFeatured(packageID:$0.id)}}
    private var filtered:[ComponentPackage]{
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        let matching=myPackages.filter { p in
            (q.isEmpty || (p.name+" "+p.summary).localizedCaseInsensitiveContains(q)) &&
            (filter == .all || (filter == .medium ? isWidePackage(p):!isWidePackage(p)))
        }
        switch sort{
        case .recent:return Array(matching.reversed())
        case .name:return matching.sorted{
            let order=$0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
        case .size:return matching.sorted{
            let aw=isWidePackage($0),bw=isWidePackage($1)
            if aw != bw{return !aw}
            let order=$0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
        }
    }
    private var visiblePackages:[ComponentPackage]{section == .mine ? filtered:store.featuredComponents}
    private var visibleIDs:[UUID]{visiblePackages.map(\.id)}
    private var transitionAnimation:Animation?{reducedMotion ? nil:.smooth(duration:0.30)}
    private var focusAnimation:Animation?{reducedMotion ? nil:.smooth(duration:0.36,extraBounce:0.08)}
    private func normalizeFocus(){
        let ids=visibleIDs
        if let centeredID,ids.contains(centeredID){return}
        let remembered=section == .mine ? rememberedMine:rememberedFeatured
        centeredID=remembered.flatMap{ids.contains($0) ? $0:nil} ?? ids.first
        deckMoving = !grid && !ids.isEmpty
    }
    private func choose(_ selected:LibrarySection){
        searching=false
        guard selected != section else{return}
        if let centeredID{
            if section == .mine{rememberedMine=centeredID}else{rememberedFeatured=centeredID}
        }
        withAnimation(transitionAnimation){
            section=selected
            // A newly created native ScrollView starts at its first target.
            // Reset source switches together instead of showing the previous
            // UUID/page over a different physical card.
            centeredID=visibleIDs.first
            deckMoving = !grid && !visibleIDs.isEmpty
        }
    }
    private func focus(_ id:UUID){
        guard visibleIDs.contains(id),centeredID != id else{return}
        searching=false
        if !grid{deckMoving=true}
        withAnimation(focusAnimation){centeredID=id}
    }
    private func open(_ p:ComponentPackage){
        searching=false
        guard !deckMoving else{return}
        openedPackageID=p.id
    }
    private func run(_ action:()throws->Void){
        do{try action()}catch{store.error=error.localizedDescription}
    }
    var body:some View{
        VStack(spacing:0){
            header
            Divider().opacity(0.55).padding(.horizontal,18)
            ScrollViewReader{proxy in
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:10){
                        Color.clear.frame(height:1).id(top).accessibilityHidden(true)
                        if let message=store.error{ErrorBanner(message:message,dismiss:{store.error=nil})}
                        if let notice{noticeRow(notice)}
                        if section == .mine{myComponents}
                        else{featuredLibrary}
                        if section == .mine && !myPackages.isEmpty{
                            Button(action:onParameters){Label("共享参数设置",systemImage:"slider.horizontal.3").font(.subheadline)}.buttonStyle(.plain).foregroundStyle(hostAccent).padding(.vertical,12).frame(maxWidth:.infinity)
                        }
                    }
                    .padding(.horizontal,18).padding(.top,5).padding(.bottom,84)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of:section){_,_ in normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                .onChange(of:filter){_,_ in normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                .onChange(of:sort){_,_ in normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                .onChange(of:search){_,_ in normalizeFocus();proxy.scrollTo(top,anchor:.top)}
                .onChange(of:visibleIDs){_,_ in normalizeFocus()}
                .onChange(of:centeredID){_,id in
                    guard let id,visibleIDs.contains(id) else{return}
                    if section == .mine{rememberedMine=id}else{rememberedFeatured=id}
                }
            }
        }
        .hostPageBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden,for:.navigationBar)
        .sheet(isPresented:$showAdd,onDismiss:{
            guard let creation=pendingCreation else{return}
            pendingCreation=nil;openCreated(creation.packageID,advanced:creation.advanced)
        }){AddPackageSheet(store:store,onCreated:{id,advanced in pendingCreation=(id,advanced)})}
        .sheet(item:$newEditor){p in WorkshopEditorView(store:store,componentID:p.id)}
        .sheet(item:$renameTarget){p in
            NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp){name in
                try store.renamePackage(p.id,name:name)
                notice="已重命名「"+name+"」。"
                search=""
            }
        }
        .sheet(item:$copyTarget){p in copySheet(p)}
        .confirmationDialog("删除组件？",isPresented:Binding(get:{deleteTarget != nil},set:{if !$0{deleteTarget=nil}}),titleVisibility:.visible){
            Button("删除组件",role:.destructive){
                if let p=deleteTarget{run{
                    try store.deletePackage(p.id)
                    notice="已删除「"+p.name+"」；桌面旧画面可能暂时保留。"
                }}
                deleteTarget=nil
            }
            Button("取消",role:.cancel){deleteTarget=nil}
        }message:{
            Text("删除「"+(deleteTarget?.name ?? "")+"」及其独立设置，先发送安全删除记录；无法发送时保留原组件。桌面旧画面可能暂留。")
        }
        .confirmationDialog("恢复内置组件的默认设计？",isPresented:Binding(get:{resetTarget != nil},set:{if !$0{resetTarget=nil}}),titleVisibility:.visible){
            Button("重置为默认设计",role:.destructive){
                if let p=resetTarget{run{
                    try store.resetFeatured(packageID:p.id)
                    notice="已恢复默认设计；名称、月薪、班表、城市和桌面身份保留。"
                }}
                resetTarget=nil
            }
            Button("取消",role:.cancel){resetTarget=nil}
        }message:{
            Text("重置「"+(resetTarget?.name ?? "")+"」的默认声明、外观及此组件自定义参数。保留当前名称、原桌面身份、本机月薪、班表、已选城市及全局值，不影响其他组件。")
        }
        .onAppear{
            normalizeFocus()
            if SimulatorPreviewSelection.page == "detail",!store.instances.isEmpty{previewDetail=true}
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
        VStack(alignment:.leading,spacing:10){
            HStack(alignment:.center,spacing:8){
                HostPageTitle(title:"组件库",subtitle:"\(myPackages.count) 个自建 · \(store.featuredComponents.count) 个内置")
                Button{
                    searching=false
                    withAnimation(transitionAnimation){
                        grid.toggle()
                        if !grid{centeredID=visibleIDs.first}
                        normalizeFocus()
                        deckMoving = !grid && !visibleIDs.isEmpty
                    }
                }label:{
                    Image(systemName:grid ? "rectangle.on.rectangle.angled":"square.grid.2x2")
                        .font(.body.weight(.medium)).foregroundStyle(hostAccent).frame(width:24,height:24)
                }.buttonStyle(.glass).frame(minWidth:44,minHeight:44)
                    .accessibilityIdentifier("library.viewMode").accessibilityLabel(grid ? "卡片视图":"网格视图")
                Button{searching=false;showAdd=true}label:{
                    Image(systemName:"plus").font(.title3.weight(.medium)).foregroundStyle(hostAccent).frame(width:28,height:28)
                }.buttonStyle(.glass).controlSize(.regular).frame(minWidth:44,minHeight:44)
                  .accessibilityLabel("新建或导入组件")
            }
            Picker("组件来源",selection:Binding(get:{section},set:{choose($0)})){
                ForEach(LibrarySection.allCases){value in Text(value.title).tag(value)}
            }.pickerStyle(.segmented).accessibilityIdentifier("library.sections")
            if section == .mine && !myPackages.isEmpty{
                ViewThatFits(in:.horizontal){
                    HStack(spacing:6){searchBar;sizeMenu;sortMenu}
                    VStack(alignment:.leading,spacing:3){searchBar;HStack{sizeMenu;sortMenu;Spacer(minLength:0)}}
                }
            }
        }.padding(.horizontal,18).padding(.top,3).padding(.bottom,9)
    }
    private var searchBar:some View{
        HStack(spacing:8){
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索组件",text:$search).focused($searching)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).accessibilityIdentifier("library.search")
            if !search.isEmpty{
                Button{search=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary).frame(width:34,height:34)}
                    .buttonStyle(.plain).accessibilityLabel("清空搜索")
            }
        }.padding(.horizontal,12).frame(minWidth:120,minHeight:44)
            .background(Color(uiColor:.secondarySystemGroupedBackground),in:Capsule())
    }
    private var sizeMenu:some View{
        Menu{
            ForEach(LibraryFilter.allCases){f in
                Button{searching=false;withAnimation(transitionAnimation){filter=f}}label:{
                    if filter==f{Label(f.title,systemImage:"checkmark")}
                    else{Text(f.title)}
                }
            }
        }label:{
            HStack(spacing:4){
                Image(systemName:"line.3.horizontal.decrease")
                Text(filter.title).lineLimit(1)
            }.font(.caption.weight(.medium)).foregroundStyle(hostAccent)
        }.buttonStyle(.glass).controlSize(.small).frame(minHeight:44)
            .accessibilityLabel("组件尺寸").accessibilityValue(filter.title)
    }
    private var sortMenu:some View{
        Menu{
            ForEach(LibrarySort.allCases){value in
                Button{searching=false;withAnimation(transitionAnimation){sort=value}}label:{
                    if value==sort{Label(value.title,systemImage:"checkmark")}
                    else{Text(value.title)}
                }
            }
        }label:{
            Image(systemName:"arrow.up.arrow.down").font(.subheadline.weight(.medium)).foregroundStyle(hostAccent)
        }.buttonStyle(.glass).controlSize(.small).frame(minWidth:44,minHeight:44)
            .accessibilityLabel("组件排序").accessibilityValue(sort.title)
    }
    private func noticeRow(_ text:String)->some View{
        HStack(spacing:9){
            Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)
            Text(text).font(.footnote);Spacer(minLength:4)
            Button{notice=nil}label:{Image(systemName:"xmark").font(.caption).frame(minWidth:44,minHeight:44)}
                .buttonStyle(.plain).accessibilityLabel("关闭创建提示")
        }.padding(.leading,12).background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:15))
    }
    @ViewBuilder private var myComponents:some View{
        if store.componentDeletionPending()>0{
            Label("有 \(store.componentDeletionPending()) 个删除待桌面确认",systemImage:"clock").font(.caption).foregroundStyle(.orange)
        }
        if myPackages.isEmpty{
            VStack(spacing:14){
                Image(systemName:"square.grid.2x2").font(.system(size:40,weight:.light)).foregroundStyle(hostAccent)
                Text("还没有自建组件").font(.title3.weight(.medium))
                Text("内置精选可直接使用和编辑；也可以创建、导入自己的组件。").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button{choose(.featured)}label:{Label("浏览内置精选",systemImage:"sparkles").frame(maxWidth:.infinity)}
                    .buttonStyle(.glassProminent).controlSize(.large)
            }.frame(maxWidth:.infinity).padding(24)
                .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:24))
        }else{
            HStack{
                Text("\(filtered.count) 项").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(sort.title).font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal,3).padding(.vertical,2)
            if filtered.isEmpty{
                ContentUnavailableView("没有匹配的组件",systemImage:"magnifyingglass",description:Text("改变关键词或尺寸筛选试试。"))
                Button{withAnimation(transitionAnimation){filter = .all;search=""}}label:{Text("清除筛选").frame(maxWidth:.infinity)}
                    .buttonStyle(.glass).controlSize(.regular)
            }else{
                collection(filtered,featured:false)
            }
        }
    }
    private func management(_ p:ComponentPackage,featured:Bool,deck:Bool=false)->some View{
        Menu{
            Button("重命名",systemImage:"pencil"){searching=false;renameTarget=p}
            Button("复制为独立组件",systemImage:"plus.square.on.square"){searching=false;copyPay=false;copyTarget=p}
            if featured{
                Button("重置为默认设计",systemImage:"arrow.counterclockwise"){searching=false;resetTarget=p}
            }else{
                Button("删除组件",systemImage:"trash",role:.destructive){searching=false;deleteTarget=p}
            }
        }label:{
            if deck{Label("管理",systemImage:"ellipsis.circle").font(.subheadline.weight(.medium)).frame(minHeight:34)}
            else{Image(systemName:"ellipsis").font(.body.weight(.medium)).foregroundStyle(.secondary).frame(width:44,height:44)}
        }.buttonStyle(.glass).accessibilityLabel("管理"+p.name)
    }
    @ViewBuilder private func collection(_ packages:[ComponentPackage],featured:Bool)->some View{
        if grid{
            LazyVGrid(columns:[GridItem(.adaptive(minimum:168),spacing:10,alignment:.top)],spacing:10){
                ForEach(packages){p in
                    VStack(spacing:3){
                        Button{centeredID=p.id;open(p)}label:{
                            LibraryCoverCard(store:store,package:p,featured:featured,width:168,height:182,selected:false,compact:true)
                                .matchedTransitionSource(id:p.id,in:transitions)
                                .frame(height:182)
                        }.buttonStyle(.plain).accessibilityElement(children:.ignore)
                            .accessibilityLabel(p.name).accessibilityHint("打开组件详情").accessibilityAddTraits(.isButton)
                        management(p,featured:featured)
                    }.frame(maxWidth:.infinity)
                        .padding(5).background(Color(uiColor:.secondarySystemGroupedBackground).opacity(0.70),in:RoundedRectangle(cornerRadius:22))
                }
            }.transition(reducedMotion ? .identity:.opacity)
        }else{
            LibraryCoverFlow(store:store,packages:packages,featured:featured,selection:$centeredID,moving:$deckMoving,
                             transitions:transitions,onFocus:focus,onOpen:open)
                .padding(.horizontal,-18)
                .id(section)
            if let id=centeredID,let p=packages.first(where:{$0.id==id}){
                HStack(spacing:11){
                    Button{open(p)}label:{
                        Label("编辑组件",systemImage:"slider.horizontal.3").font(.subheadline.weight(.medium))
                            .frame(maxWidth:.infinity,minHeight:34)
                    }.buttonStyle(.glassProminent).accessibilityLabel("编辑"+p.name).disabled(deckMoving)
                    management(p,featured:featured,deck:true).disabled(deckMoving)
                }.padding(.horizontal,7)
            }
        }
    }
    private var featuredLibrary:some View{
        VStack(alignment:.leading,spacing:9){
            HStack{
                Label("内置精选",systemImage:"sparkles").font(.subheadline.weight(.medium)).foregroundStyle(hostAccent)
                Spacer()
                Text("\(store.featuredComponents.count) 款 · 直接编辑").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal,3).padding(.top,2)
            collection(store.featuredComponents,featured:true)
            Text("内置精选与桌面是同一个组件。可直接编辑；重置保留名称、月薪、班表和已选城市。")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal,5).padding(.top,5)
        }
    }
    private func copySheet(_ p:ComponentPackage)->some View{
        NavigationStack{
            Form{
                Text("复制「"+p.name+"」会生成一份可独立编辑的组件。原组件不会改变；明确继承全局的参数继续继承全局。")
                if let i=store.instances.first(where:{$0.packageID==p.id}),store.monthlyPayText(i.id) != nil{
                    Toggle("同时复制本机月薪",isOn:$copyPay)
                }
                Button("复制"){
                    run{
                        try store.duplicatePackage(p.id,includeSensitivePay:copyPay)
                        notice="已创建独立副本。"
                        copyTarget=nil
                        withAnimation(transitionAnimation){section = .mine;filter = .all;search="";sort = .recent;centeredID=store.packages.last?.id}
                    }
                }.frame(maxWidth:.infinity)
            }.navigationTitle("复制为独立组件").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){copyTarget=nil}}}
        }.presentationDetents([.medium,.large]).presentationDragIndicator(.visible)
    }
    private func openCreated(_ packageID:UUID,advanced:Bool){
        guard let p=store.package(for:packageID) else{return}
        let id=store.instances.first(where:{$0.packageID==p.id})?.id
        let sent=id.flatMap{store.bridgeSent($0)}
        let ack=id.flatMap{store.bridgeReceipt($0)}
        let pending=id.map{store.bridgePending($0)} ?? false
        let received=sent != nil && ack?.revision==sent?.revision && ack?.sha256==sent?.sha256 && ack?.deleted==false && !pending
        let status=received ? "桌面扩展已接收；iOS 决定显示时间。":
            (pending ? "已保存，自动更新待处理；可在详情重试。":
                (sent != nil ? "已自动发送，等待桌面扩展接收。":"已保存；添加到桌面并选择此组件。"))
        notice="已创建「"+p.name+"」。"+status
        searching=false
        withAnimation(transitionAnimation){section = .mine;filter = .all;search="";sort = .recent;centeredID=packageID;rememberedMine=packageID}
        if advanced{newEditor=p}
        else if let instance=store.instances.first(where:{$0.packageID==p.id && $0.id==store.selectedInstanceID}) ?? store.instances.first(where:{$0.packageID==p.id}){
            createdInstanceID=instance.id;previewDetail=true
        }
    }
    @ViewBuilder private func destination(_ p:ComponentPackage)->some View {
        if reducedMotion{PackageDetailPage(store:store,packageID:p.id)}
        else{PackageDetailPage(store:store,packageID:p.id).navigationTransition(.zoom(sourceID:p.id,in:transitions))}
    }
}

/// One horizontal native scroll target per real component. Scroll geometry,
/// not manually moved animal layers, drives continuous depth. All previews
/// use the shared renderer and weather state, with static animal pose.
@MainActor
private struct LibraryCoverFlow:View{
    @ObservedObject var store:HostStore
    let packages:[ComponentPackage]
    let featured:Bool
    @Binding var selection:UUID?
    @Binding var moving:Bool
    let transitions:Namespace.ID
    let onFocus:(UUID)->Void
    let onOpen:(ComponentPackage)->Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var physicalID:UUID?
    @State private var scrolling=false
    private struct Alignment:Equatable{
        let selected:UUID?
        let physical:UUID?
        let scrolling:Bool
    }
    private var alignment:Alignment{.init(selected:selection,physical:physicalID,scrolling:scrolling)}
    private var ready:Bool{!scrolling && selection != nil && physicalID==selection}
    private func updateInteraction(){moving = !ready}
    private var index:Int{selection.flatMap{id in packages.firstIndex{$0.id==id}} ?? 0}
    private var stageTint:Color{
        guard packages.indices.contains(index),let row=store.instances.first(where:{$0.packageID==packages[index].id}) else{return hostAccent}
        if let saved=store.appearance(for:row.id).background{return ThemeColor.color(saved)}
        let spec=packages[index].template.background
        let resolved=spec.parameterID.flatMap{id in store.resolvedParameters(for:row.id).first(where:{$0.id==id})?.value.text}
        return ThemeColor.color(resolved ?? spec.fallback.text ?? "#DBEAF8")
    }
    private func step(_ delta:Int){
        let next=index+delta
        if packages.indices.contains(next){onFocus(packages[next].id)}
    }
    var body:some View{
        VStack(spacing:3){
            GeometryReader{geo in
                let reduce=reducedMotion
                let width=max(190,min(304,geo.size.width*0.67))
                let inset=max(0,(geo.size.width-width)/2)
                let ids=packages.map(\.id),stride=width+8
                ZStack{
                    RadialGradient(colors:[stageTint.opacity(colorScheme == .dark ? 0.25:0.38),hostAccent.opacity(0.035),.clear],
                                   center:.center,startRadius:10,endRadius:geo.size.width*0.57)
                        .animation(reduce ? nil:.smooth(duration:0.40),value:selection)
                    ScrollView(.horizontal){
                        LazyHStack(spacing:8){
                            ForEach(packages){p in
                                let centered=selection==p.id
                                Button{
                                    if centered && ready && !moving{onOpen(p)}
                                    else if !centered{onFocus(p.id)}
                                }label:{
                                    LibraryCoverCard(store:store,package:p,featured:featured,width:width,height:314,
                                                     selected:centered && !moving,compact:false)
                                        .matchedTransitionSource(id:p.id,in:transitions)
                                }
                                .buttonStyle(.plain)
                                .frame(width:width,height:324)
                                .contentShape(Rectangle())
                                .accessibilityElement(children:.ignore)
                                .accessibilityLabel(p.name)
                                .accessibilityHint(centered ? "打开组件详情":"移到中心")
                                .accessibilityAddTraits(centered ? [.isSelected,.isButton]:.isButton)
                                .scrollTransition(.interactive,axis:.horizontal){content,phase in
                                    let v=reduce ? 0.0:phase.value
                                    return content
                                        .scaleEffect(1-abs(v)*0.15,anchor:v<0 ? .trailing:.leading)
                                        .rotation3DEffect(.degrees(-v*33),axis:(x:0,y:1,z:0),
                                                          anchor:v<0 ? .trailing:.leading,perspective:0.48)
                                        .offset(x:-v*12,y:abs(v)*14)
                                        .opacity(1-abs(v)*0.25)
                                }
                                .zIndex(centered ? 2:0)
                                .id(p.id)
                            }
                        }.scrollTargetLayout()
                    }
                    .contentMargins(.horizontal,inset,for:.scrollContent)
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned(limitBehavior:.alwaysByOne,anchor:.center))
                    .scrollPosition(id:$selection,anchor:.center)
                    // Native selection can restore before the geometry of a
                    // recreated scroll view. Only a target physically aligned
                    // to its center snap point is allowed to open/manage.
                    .onScrollGeometryChange(for:Optional<UUID>.self){g in
                        let offset=g.contentOffset.x+g.contentInsets.leading
                        let position=offset/stride
                        guard position.isFinite,position>=(-1),position<=CGFloat(ids.count) else{return nil}
                        let i=Int(position.rounded())
                        guard ids.indices.contains(i),abs(offset-CGFloat(i)*stride)<=3 else{return nil}
                        return ids[i]
                    }action:{_,actual in physicalID=actual;updateInteraction()}
                    .onScrollPhaseChange{_,phase in scrolling=phase.isScrolling;updateInteraction()}
                    .onChange(of:selection){_,_ in updateInteraction()}
                    .onAppear{updateInteraction()}
                    .task(id:alignment){
                        // Allow a requested programmatic scroll to start.
                        // If the native binding did not move at all, choose
                        // the actually snapped card after idle rather than
                        // leaving a stale selection/edit action enabled.
                        guard !scrolling,let actual=physicalID,actual != selection else{return}
                        do{try await Task.sleep(nanoseconds:450_000_000)}catch{return}
                        guard !Task.isCancelled,!scrolling,physicalID==actual,selection != actual else{return}
                        var tx=Transaction(animation:nil);tx.disablesAnimations=true
                        withTransaction(tx){selection=actual}
                        updateInteraction()
                    }
                    .accessibilityIdentifier("library.deck")
                }
            }.frame(height:350)
            HStack(spacing:13){
                Button{step(-1)}label:{Image(systemName:"chevron.left").font(.subheadline.weight(.medium)).frame(width:30,height:30)}
                    .buttonStyle(.glass).frame(minWidth:44,minHeight:44).disabled(index==0 || packages.isEmpty).accessibilityLabel("上一项")
                VStack(spacing:3){
                    Text(packages.isEmpty ? "0 / 0":"\(index+1) / \(packages.count)")
                        .font(.subheadline.monospacedDigit().weight(.medium)).foregroundStyle(.primary)
                        .accessibilityIdentifier("library.pageIndicator")
                        .accessibilityLabel("第 \(packages.isEmpty ? 0:index+1) 项，共 \(packages.count) 项")
                    Text(packages.count>1 ? "左右滑动切换":"已选组件").font(.caption2).foregroundStyle(.secondary)
                }.frame(minWidth:116).accessibilityElement(children:.contain)
                Button{step(1)}label:{Image(systemName:"chevron.right").font(.subheadline.weight(.medium)).frame(width:30,height:30)}
                    .buttonStyle(.glass).frame(minWidth:44,minHeight:44).disabled(index>=packages.count-1).accessibilityLabel("下一项")
            }.foregroundStyle(hostAccent)
            if packages.count>1{
                ScrollViewReader{proxy in
                    ScrollView(.horizontal){
                        HStack(spacing:4){
                            ForEach(Array(packages.enumerated()),id:\.element.id){i,p in
                                let current=selection==p.id
                                Button{onFocus(p.id)}label:{
                                    Text(String(format:"%02d",i+1)).font(.caption2.monospacedDigit().weight(current ? .semibold:.regular))
                                        .foregroundStyle(current ? hostAccent:.secondary)
                                        .frame(width:33,height:26)
                                        .background(current ? hostAccent.opacity(0.13):Color.clear,in:Capsule())
                                        .frame(minWidth:44,minHeight:44)
                                }.buttonStyle(.plain).accessibilityLabel("定位"+p.name)
                                    .accessibilityAddTraits(current ? .isSelected:[]).id(p.id)
                            }
                        }.padding(.horizontal,8)
                    }.scrollIndicators(.hidden).frame(maxWidth:packages.count<7 ? CGFloat(packages.count)*48+16:320)
                        .onAppear{if let selection{proxy.scrollTo(selection,anchor:.center)}}
                        .onChange(of:selection){_,id in
                            if let id{withAnimation(reducedMotion ? nil:.smooth(duration:0.24)){proxy.scrollTo(id,anchor:.center)}}
                        }
                }
            }
        }
    }
}
@MainActor
private struct LibraryCoverCard:View{
    @ObservedObject var store:HostStore
    let package:ComponentPackage
    let featured:Bool
    let width:CGFloat
    let height:CGFloat
    let selected:Bool
    let compact:Bool
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.colorScheme) private var colorScheme
    private var row:InstanceRecord?{store.instances.first(where:{$0.packageID==package.id})}
    private var description:String{
        let mods=package.template.composition?.modules ?? []
        if mods.contains(where:{$0.kind == .earnedToday}){return "工资估算"}
        if mods.contains(where:{$0.kind == .offDutyCountdown}){return "下班倒计时"}
        if NativePetSpecies.legacyPoster(package.poster) == .otter || package.template.kind == .rainWindow{return "天气"}
        return package.template.kind == .composition ? "自定义":"图文"
    }
    private var status:(String,String,Color){
        guard let id=row?.id else{return("待初始化","circle.dashed",.secondary)}
        if store.bridgePending(id){return("待自动更新","clock",.secondary)}
        if let sent=store.bridgeSent(id){
            let ack=store.bridgeReceipt(id)
            if ack?.revision==sent.revision && ack?.sha256==sent.sha256 && ack?.deleted==false{return("桌面已接收","checkmark.circle.fill",.teal)}
            return("待桌面接收","arrow.up.circle",.secondary)
        }
        return("未发送","circle.dashed",.secondary)
    }
    var body:some View{
        let wide=isWidePackage(package)
        let artSize=CGSize(width:width-24,height:compact ? (wide ? 76:100):(wide ? 123:210))
        let panelHeight=compact ? (wide ? 117.0:139.0):(wide ? 177.0:263.0)
        let panel=RoundedRectangle(cornerRadius:compact ? 16:32,style:.continuous)
        VStack(spacing:compact ? 5:10){
            VStack(spacing:compact ? 6:8){
                HStack(spacing:4){
                    Label(wide ? "横向":"方形",systemImage:wide ? "rectangle":"square")
                        .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    Spacer(minLength:1)
                    if featured{
                        Text("内置精选").font(.caption2.weight(.medium)).foregroundStyle(hostAccent)
                            .padding(.horizontal,7).padding(.vertical,4).background(hostAccent.opacity(0.10),in:Capsule())
                    }
                }
                LibraryCoverArt(plan:row.flatMap{store.renderPlan(for:$0.id)},wide:wide,box:artSize)
                    .shadow(color:.black.opacity(selected ? 0.14:0.075),radius:selected ? 9:5,x:0,y:selected ? 6:3)
            }.padding(compact ? 8:10)
                .frame(width:width,height:panelHeight)
                .background{
                    panel.fill(Color(uiColor:.secondarySystemGroupedBackground))
                        .overlay{panel.fill(LinearGradient(colors:[hostAccent.opacity(colorScheme == .dark ? 0.09:0.01),Color.clear,hostAccent.opacity(colorScheme == .dark ? 0.16:0.045)],startPoint:.topLeading,endPoint:.bottomTrailing))}
                }
                .overlay{panel.strokeBorder(LinearGradient(colors:[.white.opacity(colorScheme == .dark ? 0.22:0.95),hostAccent.opacity(selected ? 0.23:0.08),.clear],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:selected ? 1.5:1)}
                .shadow(color:hostAccent.opacity(selected ? 0.19:0.06),radius:selected ? 16:5,x:0,y:selected ? 9:3)
            // Name and status live below, never straddle the rounded shell.
            VStack(spacing:compact ? 3:4){
                Text(package.name)
                    .font(compact ? .subheadline.weight(.medium):.title3.weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.72).foregroundStyle(.primary)
                HStack(spacing:7){
                    Text(description)
                    if !compact{Circle().frame(width:3,height:3); Label(status.0,systemImage:status.1).foregroundStyle(status.2)}
                }.font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }.padding(.horizontal,5).frame(maxWidth:.infinity)
        }.frame(width:width,height:height)
            .animation(reducedMotion ? nil:.smooth(duration:0.30,extraBounce:0.06),value:selected)
            .contentShape(Rectangle())
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityValue((wide ? "横向":"方形")+"，"+description+"，"+status.0)

    }
}
/// Display the existing resolved widget at its actual logical size and use
/// one uniform scale. Square and wide scenes never stretch or crop.
private struct LibraryCoverArt:View{
    let plan:RenderPlan?
    let wide:Bool
    let box:CGSize
    var body:some View{
        let logical=hostSampleSize(wide:wide)
        let scale=min(box.width/logical.width,box.height/logical.height)
        ZStack{
            if let plan{
                HostCompositionSample(plan:plan,logicalSize:logical,forceStill:true)
                    .frame(width:logical.width,height:logical.height)
                    .scaleEffect(scale)
                    .frame(width:logical.width*scale,height:logical.height*scale)
                    .clipped()
            }else{
                RoundedRectangle(cornerRadius:18).fill(Color(uiColor:.tertiarySystemGroupedBackground))
                    .overlay{Image(systemName:"square.dashed").foregroundStyle(.secondary)}
                    .frame(width:logical.width*scale,height:logical.height*scale)
            }
        }.frame(width:box.width,height:box.height)
            .accessibilityHidden(true).allowsHitTesting(false)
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
        let plan=try WidgetCompiler.compile(package:package,instance:instance,globals:store.globalValues,component:[:],revision:1,publicationID:instance.id,createdAt:Date(timeIntervalSince1970:0),workProfile:store.sharedWorkProfile(),monthlyPay:nil,workDate:Date())
        guard let composition=plan.composition,CompositionGeometry.fit(composition,width:118,height:104) != nil else{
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
            let instance=store.instances.first(where:{$0.packageID==package.id && $0.id==store.selectedInstanceID})
                ?? store.instances.first(where:{$0.packageID==package.id})
                ?? InstanceRecord(id:UUID(),packageID:package.id,name:package.name,overrides:[:],customDefinitions:[],revision:1)
            let plan=try WidgetCompiler.compile(package:package,instance:instance,globals:store.globalValues,
                component:store.componentOverrides(for:package.id),revision:max(1,instance.revision),publicationID:instance.id,
                createdAt:Date(timeIntervalSince1970:0),
                workProfile:store.instanceWorkProfile(instance.id) ?? store.sharedWorkProfile(),
                monthlyPay:store.monthlyPayText(instance.id),workDate:Date())
            guard let compiled=plan.composition,CompositionGeometry.fit(compiled,width:118,height:104) != nil else{throw HostError.invalid("当前布局不能在代表性小号桌面显示")}
            return (package,plan)
        }
        guard let animal,let palette else{throw HostError.invalid("请选择动物和颜色")}
        return try CuratedPetPreview.build(theme:theme,name:name,animal:animal,finish:finish,palette:palette,store:store)
    }
    private func create(){
        do{
            guard SchemaValidator.cleanName(trimmedName,max:48) else{throw HostError.invalid("名称应为 1 至 48 个字，不含控制字符")}
            let (package,_)=try build(trimmedName)
            if let original{try store.replaceWorkshopPackage(package,expectedVersion:original.version)}
            else{try store.importPackage(package)}
            onCreated(package.id)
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
        .task(id:key){
            // Publish only from the exact currently selected options.
            do{plan=try build(original?.name ?? theme.label).1;message=nil}
            catch{plan=nil;message=error.localizedDescription}
        }
    }
}

@MainActor
private struct AddPackageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HostStore
    let onCreated:(UUID,Bool)->Void
    @State private var picking = false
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
                    HostPageTitle(title:"精品主题",subtitle:"先选一个心仪主题，再换动物、颜色和自己的数据。")
                    LazyVGrid(columns:[GridItem(.flexible(),spacing:12),GridItem(.flexible(),spacing:12)],alignment:.center,spacing:12){
                        ForEach(CuratedPetTheme.allCases){theme in
                            NavigationLink{
                                CuratedPetWizard(store:store,theme:theme,onCreated:{onCreated($0,false);dismiss()})
                            }label:{
                                CuratedThemeCard(store:store,theme:theme)
                            }.buttonStyle(.plain)
                        }
                    }
                    Label("14 种动物 · 3 种画风 · 本机渲染",systemImage:"pawprint")
                        .font(.caption).foregroundStyle(.secondary)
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
                                do{
                                    let p=PackageImport.blank(name:name.trimmingCharacters(in:.whitespacesAndNewlines))
                                    try store.importPackage(p);onCreated(p.id,true);dismiss()
                                }catch{message=error.localizedDescription}
                            }label:{Label("从空白进入工作台",systemImage:"hammer").frame(maxWidth:.infinity)}
                                .buttonStyle(.glass).controlSize(.large)
                                .disabled(!SchemaValidator.cleanName(name.trimmingCharacters(in:.whitespacesAndNewlines),max:48))
                            Label("不支持运行 SWT、JS 或 JSX。",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)
                        }.padding(.top,12)
                    }.font(.headline).hostPanel()
                    DisclosureGroup("雨窗演示（可选）",isExpanded:$legacy){
                        VStack(alignment:.leading,spacing:8){
                            Text("手动数据的动画演示，不会自动加入组件库。三款可编辑内置组件请直接在内置精选查看。").font(.caption).foregroundStyle(.secondary)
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
                    review = try PackageImport.read(url)
                } catch { message = error.localizedDescription }
            }
            .sheet(item:$review) { package in
                ImportReviewSheet(store:store,package:package,onAccepted:{id in onCreated(id,false);dismiss()})
            }
        }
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
                        do {
                            var p=package
                            if duplicate {p.id=UUID();p.name=String((p.name+" 副本").prefix(48))}
                            try store.importPackage(p)
                            dismiss(); onAccepted(p.id)
                        } catch {message=error.localizedDescription}
                    } label: {
                        Label(duplicate ? "另存为新项目" : "仅导入项目",systemImage:"square.and.arrow.down").frame(maxWidth:.infinity)
                    }.buttonStyle(.glassProminent).controlSize(.large)
                }.padding(20)
            }.hostPageBackground()
            .navigationTitle("导入确认").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } } }
        }.presentationDragIndicator(.visible)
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
    let onSave:(String)throws->Void
    @State private var name:String
    @State private var message:String?
    private var trimmed:String{name.trimmingCharacters(in:.whitespacesAndNewlines)}
    init(title:String,initial:String,help:String="用于在组件库中区分这个组件。",onSave:@escaping(String)throws->Void){
        self.title=title;self.help=help;self.onSave=onSave;_name=State(initialValue:initial)
    }
    private func save(){
        guard SchemaValidator.cleanName(trimmed,max:48) else{message="请填写 1 至 48 个字，不能包含换行或控制字符。";return}
        do{try onSave(trimmed);dismiss()}catch{message=error.localizedDescription}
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
        }.presentationDetents([.medium,.large])
    }
}

private struct EditRequest: Identifiable {
    let id=UUID()
    let definition: ParameterDefinition
    let value: ParameterValue
    let source: ParameterSource
    let hasOverride: Bool
    let scope: ParamScope
    let ownerID:UUID?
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
        }.buttonStyle(.plain)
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
    @State private var pendingDelete:ParameterDefinition?
    @State private var confirmDelete=false
    @State private var renamePackage=false
    @State private var renameInstance=false
    @State private var createInstance=false
    @State private var didPreviewColor=false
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
    var body:some View {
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
        .sheet(item:$edit){r in ParameterEditSheet(request:r,onSave:{v in try save(r,v)},onReset:r.hasOverride ? {try save(r,nil)}:nil)}
        .sheet(isPresented:$custom){if let id=chosenInstance {CustomParameterSheet{d in try store.addCustomParameter(instanceID:id,definition:d)}}}
        .sheet(item:$workTarget){WorkSettingsSheet(store:store,target:$0)}
        .sheet(isPresented:$renamePackage){if let id=chosenPackage,let p=store.package(for:id){NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp){n in try store.renamePackage(id,name:n)}}}
        .sheet(isPresented:$renameInstance){if let id=chosenInstance,let r=store.instances.first(where:{$0.id==id}){NameSheet(title:"修改组件名称",initial:r.name,help:NameSheet.instanceHelp){n in try store.renameInstance(id,name:n)}}}
        .sheet(isPresented:$createInstance){if let id=chosenInstancePackage,let p=store.package(for:id){NameSheet(title:"新增独立组件",initial:p.name+" \(groupInstances.count+1)"){n in
            try store.createInstance(packageID:id,name:n);instanceID=store.selectedInstanceID
        }}}
        .confirmationDialog("移除此自定义字段？",isPresented:$confirmDelete,titleVisibility:.visible) {
            Button("移除",role:.destructive){if let id=chosenInstance,let def=pendingDelete {do{try store.removeCustomParameter(instanceID:id,id:def.id)}catch{message=error.localizedDescription}}}
            Button("取消",role:.cancel){}
        } message:{Text("移除此组件字段及其值；若模板引用此字段，保留声明中的回退值。")}
        .onAppear {
            if SimulatorPreviewSelection.page=="color",!didPreviewColor,let d=globalDefinitions.first(where:{$0.type == .color}) {
                didPreviewColor=true
                let v=store.globalValues[d.id]
                edit=EditRequest(definition:d,value:v ?? d.defaultValue,source:v==nil ? .schema:.global,hasOverride:v != nil,scope:.global,ownerID:nil)
            }
        }
    }
    @ViewBuilder private var globalContent:some View {
        WorkSettingsLink(title:"共享工作班表",subtitle:store.sharedWorkProfile() == nil ? "未设置 · 选择工作日、工作时段与午休" : "已设置 · 按年循环，可单列请假与补班",run:{workTarget = .shared})
        if globalDefinitions.isEmpty {empty("暂无可共享的通用参数")}
        else {
            HStack{Text("通用参数").font(.headline.weight(.medium));Spacer();Text("\(store.globalValues.count) 项已设置").font(.caption).foregroundStyle(.secondary)}
            VStack(spacing:0){
                ForEach(globalDefinitions){d in
                    let own=store.globalValues[d.id]
                    let others=store.packages.flatMap(\.parameters).filter{$0.id==d.id && $0.allowsGlobal}
                    let differs=others.contains{$0.defaultValue != d.defaultValue}
                    ParameterValueRow(definition:d,value:own ?? d.defaultValue,source:own==nil ? .schema:.global,displayOverride:own==nil && differs ? "各组件默认":nil){
                        edit=EditRequest(definition:d,value:own ?? d.defaultValue,source:own==nil ? .schema:.global,hasOverride:own != nil,scope:.global,ownerID:nil)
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
            VStack(spacing:0){
                ForEach(p.parameters){d in
                    let own=overrides[d.id]
                    let shared=d.allowsGlobal ? store.globalValues[d.id]:nil
                    let source:ParameterSource=own != nil ? .component:(shared != nil ? .global:.schema)
                    ParameterValueRow(definition:d,value:own ?? shared ?? d.defaultValue,source:source){
                        edit=EditRequest(definition:d,value:own ?? shared ?? d.defaultValue,source:source,hasOverride:own != nil,scope:.component,ownerID:id)
                    }
                    if d.id != p.parameters.last?.id{Divider()}
                }
                if p.parameters.isEmpty{Text("当前组件未声明参数").font(.footnote).foregroundStyle(.secondary)}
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
                let values=store.resolvedParameters(for:id)
                VStack(spacing:0){
                    ForEach(values){item in
                        HStack {
                            ParameterValueRow(definition:item.definition,value:item.value,source:item.source){edit=EditRequest(definition:item.definition,value:item.value,source:item.source,hasOverride:r.overrides[item.definition.id] != nil,scope:.instance,ownerID:id)}
                            if r.customDefinitions.contains(where:{$0.id==item.definition.id}){Button(role:.destructive){pendingDelete=item.definition;confirmDelete=true}label:{Image(systemName:"trash").frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel("移除自定义字段")}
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
    private func save(_ r:EditRequest,_ v:ParameterValue?)throws {
        switch r.scope {
        case .global:try store.setGlobal(r.definition.id,value:v)
        case .component:if let id=r.ownerID{try store.setComponent(packageID:id,id:r.definition.id,value:v)}
        case .instance:if let id=r.ownerID{try store.setInstance(instanceID:id,id:r.definition.id,value:v)}
        }
    }
    private func empty(_ title:String)->some View{ContentUnavailableView(title,systemImage:"slider.horizontal.3")}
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
                        Button{text=item.1}label:{VStack(spacing:4){
                            ZStack{Circle().fill(colorFromHex(item.1) ?? .clear).frame(width:36,height:36)
                                .overlay{Circle().strokeBorder(Color.primary.opacity(0.13),lineWidth:1)}
                                if chosen{Image(systemName:"checkmark.circle.fill").font(.system(size:17,weight:.medium)).symbolRenderingMode(.palette).foregroundStyle(Color.white,hostAccent).offset(x:12,y:12)}
                            }.frame(width:44,height:44)
                            Text(item.0).font(.caption2).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity)}.buttonStyle(.plain).accessibilityLabel(item.0+" "+item.1).accessibilityAddTraits(chosen ? .isSelected:[])
                    }
                }
                Divider()
                ColorPicker("自定义颜色",selection:Binding(get:{currentColor},set:{setColor($0)}),supportsOpacity:true)
                TextField("#RRGGBB 或 #RRGGBBAA",text:$text).font(.system(.body,design:.monospaced)).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.characters)
            }
        case .text:
            TextField("文本",text:$text,axis:.vertical).textFieldStyle(.roundedBorder)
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

private struct ParameterEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let request:EditRequest
    let onSave:(ParameterValue)throws->Void
    let onReset:(()throws->Void)?
    @State private var text:String
    @State private var flag:Bool
    @State private var message:String?
    init(request:EditRequest,onSave:@escaping(ParameterValue)throws->Void,onReset:(()throws->Void)?) {
        self.request=request;self.onSave=onSave;self.onReset=onReset
        _text=State(initialValue:request.value.text ?? request.value.number.map{String($0)} ?? request.value.display)
        _flag=State(initialValue:request.value.bool ?? false)
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    Text(request.definition.label).font(.title2.weight(.semibold))
                    Text(request.definition.id).font(.caption).foregroundStyle(.secondary)
                    LabeledContent("当前来源",value:chineseSource(request.source))
                    VStack(alignment:.leading,spacing:12) {
                        Text("新值 · \(chineseType(request.definition.type))").font(.headline)
                        TypedValueInput(type:request.definition.type,text:$text,flag:$flag,constraint:request.definition.constraint)
                        Text("有效值：\(request.value.display)").font(.footnote).foregroundStyle(.secondary)
                    }.hostPanel()
                    if let message{ErrorBanner(message:message,dismiss:{self.message=nil})}
                    Button("保存参数") {
                        do{try onSave(editedValue(request.definition.type,text,flag));dismiss()}
                        catch{message=error.localizedDescription}
                    }.buttonStyle(.glassProminent).controlSize(.large).frame(maxWidth:.infinity)
                    if let onReset {
                        Button("恢复继承") {do{try onReset();dismiss()}catch{message=error.localizedDescription}}
                            .buttonStyle(.glass).controlSize(.large).frame(maxWidth:.infinity)
                        Text("移除此层覆盖，空字符串、0 与 false 本身不是继承。").font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(18)
            }.hostPageBackground()
            .navigationTitle("编辑参数").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}}
        }
        .presentationDetents(request.definition.type == .color ? [.large]:[.medium,.large]).presentationDragIndicator(.visible)
    }
}

private struct CustomParameterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave:(ParameterDefinition)throws->Void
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
        }.presentationDragIndicator(.visible)
    }
    private func submit(){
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
            try onSave(d);dismiss()
        }catch{message=error.localizedDescription}
    }
}

@MainActor
private struct InstanceDetailPage:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let instanceID:UUID
    @State private var edit:EditRequest?
    @State private var custom=false
    @State private var rename=false
    @State private var delete=false
    @State private var resetFeatured=false
    @State private var workOpen=false
    @State private var appearanceOpen=false
    @State private var weatherOpen=false
    @State private var themeOpen=false
    @State private var editor=false
    @State private var duplicate=false
    @State private var includePay=false
    @State private var versions=false
    @State private var exportConfirm=false
    @State private var exporting=false
    @State private var document:WidgetPackageDocument?
    @State private var message:String?
    @State private var latestAttempt:PublicationAttempt?
    @Environment(\.scenePhase) private var scenePhase
    private func readAttempt(){latestAttempt=HostPublicationDiagnostics.latest(instanceID:instanceID)}
    private func run(_ action:()throws->Void){do{try action();message=nil}catch{message=error.localizedDescription}}
    var body:some View{
        Group{
            if let record=store.instances.first(where:{$0.id==instanceID}),let p=store.package(for:record.packageID){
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
                        if let message{ErrorBanner(message:message,dismiss:{self.message=nil})}
                        VStack(alignment:.leading,spacing:10){
                            Button{appearanceOpen=true}label:{SettingRow(icon:"paintpalette",title:"外观与颜色",detail:"添加材质引导、普通背景、动物、动画")}.buttonStyle(.plain)
                            if p.template.composition?.layout == .petScene{
                                Divider()
                                Button{themeOpen=true}label:{SettingRow(icon:"pawprint.fill",title:"主题设置",detail:"更换动物、画风及配色")}.buttonStyle(.plain)
                            }
                            if p.template.kind == .rainWindow || NativePetSpecies.legacyPoster(p.poster) == .otter || store.weatherStation(for:instanceID) != nil{
                                Divider()
                                Button{weatherOpen=true}label:{SettingRow(icon:"cloud.sun.rain",title:"真实天气",detail:store.weatherStation(for:instanceID)?.city ?? "手动选择中央气象台城市")}.buttonStyle(.plain)
                            }
                            if p.usesWorkSchedule{
                                Divider()
                                WorkSettingsLink(title:"班表与收入",subtitle:"继承全局班表或单独设置；金额仅本机",run:{workOpen=true})
                            }
                            Divider()
                            Button{editor=true}label:{SettingRow(icon:"hammer",title:"高级编辑",detail:"组装与 JSON 源码")}.buttonStyle(.plain)
                            Divider()
                            Button{versions=true}label:{SettingRow(icon:"clock.arrow.circlepath",title:"组件版本",detail:"当前 V\(p.version) · 历史声明可恢复")}.buttonStyle(.plain)
                            if store.isFeatured(packageID:p.id){
                                Divider()
                                Button{resetFeatured=true}label:{SettingRow(icon:"arrow.counterclockwise",title:"重置为默认设计",detail:"保留名称、月薪、班表和已选城市")}.buttonStyle(.plain)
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
                                Button{run{try store.retryAutomatic(instanceID)}}label:{Label("重试自动更新",systemImage:"arrow.clockwise")}.buttonStyle(.glass)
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
                        let resolved=store.resolvedParameters(for:instanceID)
                        VStack(spacing:0){
                            ForEach(resolved,id:\.definition.id){item in
                                HStack{
                                    ParameterValueRow(definition:item.definition,value:item.value,source:item.source){
                                        edit=EditRequest(definition:item.definition,value:item.value,source:item.source,hasOverride:record.overrides[item.definition.id] != nil,scope:.instance,ownerID:instanceID)
                                    }
                                    if record.customDefinitions.contains(where:{$0.id==item.definition.id}){
                                        Button(role:.destructive){run{try store.removeCustomParameter(instanceID:instanceID,id:item.definition.id)}}label:{Image(systemName:"trash").frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel("移除自定义字段")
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
                                Button("复制为独立组件",systemImage:"plus.square.on.square"){includePay=false;duplicate=true}
                                Button("导出定义",systemImage:"square.and.arrow.up"){exportConfirm=true}
                                if store.isFeatured(packageID:p.id){
                                    Button("重置为默认设计",systemImage:"arrow.counterclockwise"){resetFeatured=true}
                                }else{
                                    Button("删除组件",systemImage:"trash",role:.destructive){delete=true}
                                }
                            }label:{Image(systemName:"ellipsis.circle")}
                        }
                    }
                    .onAppear{readAttempt()}
                    .onChange(of:scenePhase){_,phase in if phase == .active{readAttempt()}}
                    .onReceive(NotificationCenter.default.publisher(for:.widgetHostPublicationChanged).receive(on:DispatchQueue.main)){_ in readAttempt();store.refresh()}
                    .sheet(isPresented:$workOpen){WorkSettingsSheet(store:store,target:.instance(instanceID))}
                    .sheet(isPresented:$appearanceOpen){ComponentAppearanceSheet(store:store,instanceID:instanceID)}
                    .sheet(isPresented:$weatherOpen){WeatherSettingsSheet(store:store,instanceID:instanceID)}
                    .sheet(isPresented:$editor){WorkshopEditorView(store:store,componentID:p.id)}
                    .sheet(isPresented:$themeOpen){
                        if let k=p.template.composition?.modules.first?.kind,k.isWork{
                            NavigationStack{
                                CuratedPetWizard(store:store,theme:k == .earnedToday ? .savings:.clockOut,original:p,onCreated:{_ in themeOpen=false})
                                    .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){themeOpen=false}}}
                            }
                        }
                    }
                    .sheet(item:$edit){req in ParameterEditSheet(request:req,onSave:{v in try store.setInstance(instanceID:instanceID,id:req.definition.id,value:v)},onReset:req.hasOverride ? {try store.setInstance(instanceID:instanceID,id:req.definition.id,value:nil)} : nil)}
                    .sheet(isPresented:$custom){CustomParameterSheet{d in try store.addCustomParameter(instanceID:instanceID,definition:d)}}
                    .sheet(isPresented:$rename){NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp){name in try store.renamePackage(p.id,name:name)}}
                    .sheet(isPresented:$versions){ComponentVersionSheet(store:store,componentID:p.id)}
                    .sheet(isPresented:$duplicate){
                        NavigationStack{
                            Form{
                                Text("生成一个拥有独立名称、主题、参数和班表的组件。以后对原组件的修改不会影响副本；明确继承全局的值继续继承全局。")
                                if store.monthlyPayText(instanceID) != nil{Toggle("同时复制本机月薪",isOn:$includePay)}
                                Button("复制") {run{try store.duplicatePackage(p.id,includeSensitivePay:includePay);duplicate=false;dismiss()}}
                            }.navigationTitle("复制为独立组件").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){duplicate=false}}}
                        }.presentationDetents([.medium,.large])
                    }
                    .confirmationDialog("恢复内置组件的默认设计？",isPresented:$resetFeatured,titleVisibility:.visible){
                        Button("重置为默认设计",role:.destructive){run{try store.resetFeatured(packageID:p.id)}}
                        Button("取消",role:.cancel){}
                    }message:{
                        Text("恢复此内置组件的默认声明、外观与自定义参数。保留当前名称、原桌面身份、本机月薪、班表、已选城市及全局值；不影响其他组件。")
                    }
                    .confirmationDialog("删除组件？",isPresented:$delete,titleVisibility:.visible){
                        Button("删除",role:.destructive){run{try store.deletePackage(p.id);dismiss()}}
                        Button("取消",role:.cancel){}
                    }message:{Text("删除会先发送安全墓碑，再移除本机定义和私人配置。若本地共享无法发送则保留原组件。iOS 可能暂存已归档画面；请移除桌面旧组件，扩展完成清理后记录实际回执。")}
                    .confirmationDialog("导出包定义？",isPresented:$exportConfirm,titleVisibility:.visible){
                        Button("导出"){run{document=WidgetPackageDocument(data:try PackageImport.encoded(p));exporting=true}}
                        Button("取消",role:.cancel){}
                    }message:{Text("仅导出声明、默认值和静态图片，不导出私人参数、班表、月薪、外观设置或历史版本，请检查固定文案和图片中的隐私。")}
                    .fileExporter(isPresented:$exporting,document:document,contentType:.widgetPackage,defaultFilename:p.name.replacingOccurrences(of:"/",with:"_")+".wpack"){result in
                        if case .failure(let error)=result{message=error.localizedDescription}
                    }
            }else{ContentUnavailableView("组件不存在",systemImage:"square.dashed")}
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
                            ForEach(provinces){p in Button(p.name){province=p;station=nil;Task{await loadCities(p)}}}
                        }
                        Menu(station?.city ?? "选择城市"){
                            ForEach(stations){city in Button(city.city){station=city}}
                        }
                        Button("选择杭州"){station = .hangzhou}
                        Button(locator.busy ? "正在查找城市…" : "使用当前位置查找城市"){locator.locate()}.disabled(locator.busy)
                        Text("仅此次请求前台位置，使用 Apple 系统地理编码匹配省市；坐标不保存，不发送给中央气象台。匹配后仍由你确认保存。").font(.caption).foregroundStyle(.secondary)
                        if let issue=locator.issue{Text(issue).font(.caption).foregroundStyle(.orange)}
                        if provinces.isEmpty{Button("加载省市列表"){Task{await loadProvinces()}}}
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
                .task{if enabled{await loadProvinces()}}
                .onChange(of:enabled){_,v in if v{Task{await loadProvinces()}}else{locator.cancel()}}
                .onChange(of:locator.city){_,city in if let city{Task{await chooseLocation(city)}}}
                .onDisappear{locator.cancel()}
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("保存"){
                        do{if enabled && station==nil{throw HostError.invalid("请先选择城市")}
                            try store.setWeatherStation(instanceID,enabled ? station:nil);dismiss()
                        }catch{issue=error.localizedDescription}
                    }}
                }
        }
    }
    @MainActor private func chooseLocation(_ result:WeatherCityLocator.City)async{
        func normalized(_ s:String)->String{
            var t=s.trimmingCharacters(in:.whitespacesAndNewlines)
            for suffix in ["特别行政区","维吾尔自治区","壮族自治区","回族自治区","自治区","省","市","地区","自治州"] where t.hasSuffix(suffix){t=String(t.dropLast(suffix.count));break}
            return t
        }
        do{
            provinces=try await WeatherService.shared.provinces()
            let matching=provinces.filter{normalized($0.name)==normalized(result.province)}
            guard matching.count==1,let p=matching.first else{issue="无法唯一匹配省份，请手动选择";return}
            province=p;stations=try await WeatherService.shared.stations(in:p.code)
            let cities=stations.filter{normalized($0.city)==normalized(result.city)}
            guard cities.count==1,let candidate=cities.first else{issue="已找到省份；请选择城市以确认";return}
            station=candidate;issue="已匹配 "+candidate.city+"，请确认保存"
        }catch{issue="城市匹配失败，请手动选择"}
    }
    @MainActor private func loadProvinces()async{
        do{provinces=try await WeatherService.shared.provinces();issue=nil}catch{issue="暂时无法加载城市目录，请重试"}
    }
    @MainActor private func loadCities(_ p:WeatherProvince)async{
        do{stations=try await WeatherService.shared.stations(in:p.code);issue=nil}catch{stations=[];issue="暂时无法加载该省城市"}
    }
}
private struct ComponentAppearanceSheet:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let instanceID:UUID
    @State private var value:ComponentAppearance
    @State private var useColor:Bool
    @State private var custom:String
    @State private var issue:String?
    @State private var previewMaterial:DesktopMaterial = .ordinary
    init(store:HostStore,instanceID:UUID){
        self.store=store;self.instanceID=instanceID
        let old=store.appearance(for:instanceID);_value=State(initialValue:old);_useColor=State(initialValue:old.background != nil);_custom=State(initialValue:old.background ?? "#FFF2DD")
    }
    private var draftPreviewPlan:RenderPlan?{
        guard var p=store.renderPlan(for:instanceID,applyingSavedBackground:false) else{return nil}
        var draft=value
        draft.background=useColor ? DesktopMaterial.rgb(custom):nil
        p.appearance=draft
        return p.withDesktopBackground(draft.background)
    }
    @ViewBuilder private var materialPreview:some View{
        if let colored=draftPreviewPlan{
            let wide=store.instances.first(where:{$0.id==instanceID}).flatMap{store.package(for:$0.packageID)}.map(isWidePackage) ?? false
            VStack(spacing:5){
                HostCompositionSample(plan:colored,logicalSize:hostSampleSize(wide:wide),
                    material:previewMaterial,customSurface:colored.appearance?.background != nil,forceStill:true)
                    .frame(maxWidth:wide ? 270:158).frame(maxWidth:.infinity)
                    .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:18))
                Text(previewMaterial == .ordinary ? "当前普通颜色预览":"仅前景示意 · 实际壁纸效果由 iOS 桌面渲染")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
    var body:some View{
        NavigationStack{
            Form{
                Section("材质与添加"){
                    if PersonalGlassDeployment.isThreeKindBuild{
                        Picker("仅预览内容",selection:$previewMaterial){
                            ForEach(DesktopMaterial.allCases,id:\.self){Text($0.title).tag($0)}
                        }.pickerStyle(.segmented)
                        materialPreview
                        Text("这里只预览内容，不能切换已经添加到桌面的材质。")
                            .font(.caption.weight(.medium)).foregroundStyle(.primary)
                        Text("添加方法：长按主屏空白处 → 添加小组件 → SunWidget 0.7 验收 → 选择「"+previewMaterial.title+" · 0.7 验收」，再长按小组件选中此组件。三个入口共享数据；换材质需重新添加对应入口，不必复制组件。")
                            .font(.footnote).foregroundStyle(.secondary)
                        if !PersonalGlassDeployment.authorized{
                            Text("当前系统不符合独立玻璃门槛，请使用普通入口。").font(.caption).foregroundStyle(.orange)
                        }
                    }else{
                        Picker("系统材质",selection:$value.material){ForEach(ComponentMaterialPreference.allCases){Text($0.title).tag($0)}}
                        Text("独立透明玻璃、折射玻璃目前仅隔离实验通过，正式单组件入口无法独立更换真实壁纸折射。跟随系统仅遵循 iOS 主屏当前外观；不伪造折射。").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("普通背景颜色"){
                    Toggle("自定义背景",isOn:$useColor)
                    if useColor{
                        HStack{ForEach(["#FFF2DD","#F5DFE6","#DBEAF8","#2A5042","#223344"],id:\.self){hex in
                            Button{custom=hex}label:{Circle().fill(ThemeColor.color(hex)).frame(width:35,height:35).overlay{Circle().strokeBorder(custom==hex ? Color.primary:Color.secondary.opacity(0.2),lineWidth:custom==hex ? 2:1)}}.buttonStyle(.plain).accessibilityLabel(hex)
                        }}
                        ColorPicker("精细选色",selection:Binding(get:{ThemeColor.color(DesktopMaterial.rgb(custom) ?? "#FFF2DD")},set:{newColor in
                            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
                            if UIColor(newColor).getRed(&r,green:&g,blue:&b,alpha:&a){custom=String(format:"#%02X%02X%02X",Int((r*255).rounded()),Int((g*255).rounded()),Int((b*255).rounded()))}
                        }),supportsOpacity:false)
                        TextField("#RRGGBB",text:$custom).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    }
                    Text(PersonalGlassDeployment.isThreeKindBuild ? "保存后已添加的普通入口自动收到此颜色。两种玻璃忽略普通颜色；实际刷新由 iOS 调度。":"仅用于全彩普通背景。系统清透/着色时由 iOS 控制实际外观；不覆盖其他组件。").font(.caption).foregroundStyle(.secondary)
                }
                Section("伙伴外观"){
                    Picker("动物",selection:$value.animal){ForEach(ComponentAnimalPreference.allCases){Text($0.title).tag($0)}}
                    Picker("动画",selection:$value.motion){ForEach(ComponentMotionPreference.allCases){Text($0.title).tag($0)}}
                    Text("动物选择只对已支持的伙伴主题生效，其他图片保持原样。动画预览不代表真实状态。").font(.caption).foregroundStyle(.secondary)
                }
                if let issue{Text(issue).foregroundStyle(.orange)}
            }.navigationTitle("外观与颜色")
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("保存"){
                        do{var next=value
                            if useColor{
                                guard let hex=DesktopMaterial.rgb(custom) else{throw HostError.invalid("请输入六位十六进制颜色")}
                                next.background=hex
                            }else{next.background=nil}
                            try store.setAppearance(instanceID,next);dismiss()
                        }catch{issue=error.localizedDescription}
                    }}
                }
        }
    }
}
private struct ComponentVersionSheet:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let componentID:UUID
    @State private var selected:ComponentVersionRecord?
    @State private var issue:String?
    var body:some View{
        NavigationStack{
            List{
                Section("当前声明"){Text("V\(store.package(for:componentID)?.version ?? 0)")}
                Section("历史声明"){
                    ForEach(store.revisions(for:componentID)){version in
                        Button{selected=version}label:{VStack(alignment:.leading){Text("V\(version.id) · "+version.package.name);Text(version.savedAt.formatted()).font(.caption).foregroundStyle(.secondary)}}
                    }
                    if store.revisions(for:componentID).isEmpty{Text("尚无历史版本").foregroundStyle(.secondary)}
                }
                Text("每个组件最多 5 条历史，全局 8 MiB。恢复生成新的版本，不更换组件身份，不还原私人参数、班表或月薪。若声明不兼容现有设置，恢复会拒绝，不删除配置。").font(.footnote).foregroundStyle(.secondary)
                if let issue{Text(issue).foregroundStyle(.orange)}
            }.navigationTitle("组件版本")
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("完成"){dismiss()}}}
                .confirmationDialog("恢复历史声明？",isPresented:Binding(get:{selected != nil},set:{if !$0{selected=nil}}),titleVisibility:.visible){
                    Button("恢复"){if let old=selected{do{try store.restoreVersion(componentID:componentID,version:old.id);selected=nil}catch{issue=error.localizedDescription;selected=nil}}}
                    Button("取消",role:.cancel){selected=nil}
                }message:{Text("原组件 UUID 和独立参数将保留，该操作创建新版本。")}
        }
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
                    Button{store.refresh();measure()}label:{Label("重新检查本地数据",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                }.hostPanel()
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
                    if LocalSnapshotBridge.catalogSendFailed{Text("组件目录未能自动发送，请重新打开 App 重试；已接收的桌面内容保留。").font(.caption).foregroundStyle(.orange)}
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
                Button{store.refresh()}label:{Label("刷新诊断",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)}.buttonStyle(.glass)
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
        }
    }
    private func save(){
        do{
            let profile:LocalWorkProfile?
            if custom{
                let p=LocalWorkProfile(weekdays:weekdays.sorted(),seasons:try seasons.map{try $0.season()},overrides:try exceptions.map{try $0.exception()})
                _=try p.engine(); profile=p
            }else{profile=nil}
            if let id=target.instanceID{
                var pay:String?
                if allowPay && payEnabled{
                    let value=salary.trimmingCharacters(in:.whitespacesAndNewlines)
                    guard !value.isEmpty else{throw HostError.invalid("请填写月薪，或关闭工资估算后保存。")}
                    _=try MonthlyPay(cny:value);pay=value
                }
                try store.setInstanceWorkSettings(id,profile:profile,monthlyPay:pay)
            }else{try store.setSharedWorkProfile(profile)}
            dismiss()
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
