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
        switch self { case .global: "通用"; case .component: "按组件"; case .instance: "按实例" }
    }
    var description: String {
        switch self {
        case .global: "统一设置颜色等可共享属性。已单独设置的组件或实例保持原值。"
        case .component: "选中一个组件，修改它的名称和所有实例共享的参数。"
        case .instance: "先选组件，再选具体实例。同一个组件可有多个不同配置。"
        }
    }
}

private func chineseSource(_ s: ParameterSource) -> String {
    switch s { case .instance: "此实例"; case .component: "组件设置"; case .global: "通用设置"; case .schema: "默认值" }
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
struct HostCompositionSample:View {
    let plan:RenderPlan
    let logicalSize:CGSize
    var body:some View{
        let w=logicalSize.width,h=logicalSize.height
        Color.clear.aspectRatio(w/h,contentMode:.fit)
            .overlay{GeometryReader{g in
                let scale=min(g.size.width/w,g.size.height/h)
                VStack(alignment:.leading,spacing:2){
                    NativeRenderView(plan:plan,mode:.widget)
                        .frame(width:w-32,height:h-46)
                    HStack{Spacer();Image(systemName:"arrow.trianglehead.clockwise").font(.system(size:9)).opacity(0.6)}
                        .foregroundStyle(ThemeColor.foreground(plan.background)).frame(height:12)
                }.padding(16).frame(width:w,height:h)
                    .background(ThemeColor.color(plan.background))
                    .clipShape(RoundedRectangle(cornerRadius:24))
                    .scaleEffect(scale,anchor:.topLeading)
            }}
            .frame(maxWidth:w)
            .allowsHitTesting(false)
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
                if plan.kind == .composition {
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
                   kind:p.kind,intensity:p.intensity,animationRequested:false,frames:p.frames,poster:p.poster,composition:p.composition)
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
                            Text("\(store.instances.filter{$0.packageID==p.id}.count) 个实例").font(.caption2).foregroundStyle(.secondary)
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
        .onReceive(NotificationCenter.default.publisher(for:.widgetHostPublicationChanged).receive(on:DispatchQueue.main)){_ in store.refresh()}
    }
}

@MainActor
private struct LibraryPage: View {
    @ObservedObject var store: HostStore
    let onParameters: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var search = ""
    @State private var searchShown = false
    @State private var showAdd = ["import","curated","themeGallery"].contains(SimulatorPreviewSelection.page)
    @State private var previewDetail = false
    @State private var filter:LibraryFilter = .all
    @State private var page=0
    @State private var pendingCreation:(packageID:UUID,advanced:Bool)?
    @State private var newEditor:ComponentPackage?
    @State private var createdInstanceID:UUID?
    @State private var notice:String?
    @Namespace private var transitions
    private var filtered: [ComponentPackage] {
        let q = search.trimmingCharacters(in:.whitespacesAndNewlines)
        return store.packages.filter { p in
            (q.isEmpty || (p.name + " " + p.summary).localizedCaseInsensitiveContains(q)) &&
            (filter == .all || (filter == .medium ? isWidePackage(p):!isWidePackage(p)))
        }.sorted { a,b in
            if isWidePackage(a) != isWidePackage(b) {return isWidePackage(a)}
            if isWidePackage(a),isWidePackage(b),(a.poster != nil) != (b.poster != nil){return a.poster != nil}
            return (store.packages.firstIndex(where:{$0.id==a.id}) ?? 0) < (store.packages.firstIndex(where:{$0.id==b.id}) ?? 0)
        }
    }
    private var pageCount:Int { max(1,(filtered.count+5)/6) }
    private var visible:[ComponentPackage] {Array(filtered.dropFirst(min(page,pageCount-1)*6).prefix(6))}
    private func selectFilter(_ f:LibraryFilter){
        withAnimation(reducedMotion ? nil:.smooth(duration:0.28)){filter=f;page=0}
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                HStack(alignment:.top) {
                    HostPageTitle(title:"组件库",subtitle:"\(store.packages.count) 个组件 · \(store.instances.count) 个实例")
                    Spacer(minLength:8)
                    HStack(spacing:8) {
                        Button {
                            withAnimation(reducedMotion ? nil : .snappy(duration:0.24)) {
                                searchShown.toggle()
                                if !searchShown {search=""}
                            }
                        } label: {
                            Image(systemName:searchShown ? "xmark":"magnifyingglass").font(.body.weight(.medium)).foregroundStyle(hostAccent)
                                .frame(width:28,height:28)
                        }.buttonStyle(.glass).controlSize(.regular)
                            .frame(minWidth:44,minHeight:44).accessibilityLabel(searchShown ? "关闭搜索":"搜索组件")
                        Button { showAdd = true } label: {
                            Image(systemName:"plus").font(.title3.weight(.medium)).foregroundStyle(hostAccent)
                                .frame(width:28,height:28)
                        }.buttonStyle(.glass).controlSize(.regular)
                            .frame(minWidth:44,minHeight:44).accessibilityLabel("新建或导入组件")
                    }
                }
                if searchShown {
                    HStack {
                        Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                        TextField("搜索组件名称或说明",text:$search).textInputAutocapitalization(.never).autocorrectionDisabled()
                        if !search.isEmpty {Button{search=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.buttonStyle(.plain).accessibilityLabel("清空搜索")}
                    }.hostPanel(17)
                }
                if let message = store.error { ErrorBanner(message:message, dismiss:{ store.error = nil }) }
                if let notice {
                    HStack(spacing:10) {
                        Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)
                        Text(notice).font(.footnote);Spacer()
                        Button{self.notice=nil} label:{Image(systemName:"xmark").font(.caption)}.buttonStyle(.plain).accessibilityLabel("关闭创建提示")
                    }.hostPanel(16).accessibilityElement(children:.combine)
                }
                if !store.packages.isEmpty && !searchShown {
                    Button{showAdd=true}label:{
                        HStack(spacing:12){
                            Image(systemName:"pawprint.fill").font(.title2).foregroundStyle(hostAccent).frame(width:36)
                            VStack(alignment:.leading,spacing:5){
                                Text("新建精品主题").font(.headline)
                                Text("选择动物、画风、配色和真实数据").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength:4)
                            Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }.frame(minHeight:52).hostPanel()
                    }.buttonStyle(.plain)
                }
                HStack(spacing:8) {
                    ForEach(LibraryFilter.allCases){f in
                        Button{selectFilter(f)}label:{
                            HStack(spacing:5){if filter==f{Image(systemName:"checkmark").font(.caption2.weight(.medium))};Text(f.title)}
                                .font(.subheadline.weight(filter==f ? .medium:.regular)).frame(minHeight:32)
                        }.buttonStyle(.glass).tint(filter==f ? hostAccent:Color.primary)
                            .frame(minHeight:44).accessibilityAddTraits(filter==f ? .isSelected:[])
                    }
                    Spacer()
                    Text("\(filtered.count) 项").font(.caption).foregroundStyle(.secondary)
                }
                if store.packages.isEmpty && !searchShown {
                    VStack(alignment:.center,spacing:13){
                        if let image=CuratedPetArt.image(.penguin,finish:.plush){Image(uiImage:image).resizable().scaledToFit().frame(height:92)}
                        Text("给桌面挑一位新伙伴").font(.title3.weight(.medium))
                        Text("自定义动物和配色，把下班时间或今日工资估算放到桌面。").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button{showAdd=true}label:{Label("新建精品主题",systemImage:"plus").frame(maxWidth:.infinity)}
                            .buttonStyle(.glassProminent).controlSize(.large)
                    }.frame(maxWidth:.infinity).hostPanel()
                }else if filtered.isEmpty {
                    ContentUnavailableView("没有匹配组件",systemImage:"square.dashed",description:Text("切换分类、搜索，或添加一个新组件。"))
                    Button { showAdd = true } label: { Label("添加组件",systemImage:"plus") }
                        .buttonStyle(.glassProminent).controlSize(.large).frame(maxWidth:.infinity)
                } else {
                    VStack(alignment:.leading,spacing:18) {
                        let wide=visible.filter{isWidePackage($0)}
                        let square=visible.filter{!isWidePackage($0)}
                        if let featured=wide.first {wideCard(featured)}
                        grid(square)
                        ForEach(wide.dropFirst()) {wideCard($0)}
                    }.id("\(filter.rawValue)-\(page)")
                        .transition(reducedMotion ? .identity:.opacity.combined(with:.offset(y:8)))
                    if pageCount>1 {
                        HStack {
                            Button{withAnimation(reducedMotion ? nil:.smooth(duration:0.25)){page=max(0,page-1)}}label:{Image(systemName:"chevron.left").frame(minWidth:34,minHeight:34)}.buttonStyle(.glass).disabled(page==0).accessibilityLabel("上一页")
                            Spacer()
                            Text("\(page+1) / \(pageCount)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Spacer()
                            Button{withAnimation(reducedMotion ? nil:.smooth(duration:0.25)){page=min(page+1,pageCount-1)}}label:{Image(systemName:"chevron.right").frame(minWidth:34,minHeight:34)}.buttonStyle(.glass).disabled(page>=pageCount-1).accessibilityLabel("下一页")
                        }.frame(minHeight:44)
                    }
                }
                Button(action:onParameters) {
                    HStack(spacing:14) {
                        Image(systemName:"slider.horizontal.3").font(.title2).foregroundStyle(hostAccent).frame(width:42)
                        VStack(alignment:.leading,spacing:5) {
                            Text("参数设置").font(.headline).foregroundStyle(.primary)
                            Text("通用 · 按组件 · 按实例").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }.hostPanel()
                }.buttonStyle(.plain)
            }.padding(.horizontal,18).padding(.vertical,8).padding(.bottom,82)
        }
        .hostPageBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden,for:.navigationBar)
        .onChange(of:search){_,_ in page=0}
        .onChange(of:pageCount){_,n in page=min(page,n-1)}
        .sheet(isPresented:$showAdd,onDismiss:{
            guard let creation=pendingCreation else{return}
            pendingCreation=nil
            guard let p=store.package(for:creation.packageID) else{return}
            notice="已创建「"+p.name+"」，尚未同步到桌面。"
            filter = .all;search="";page=0
            if creation.advanced{newEditor=p}
            else if let instance=store.instances.first(where:{$0.packageID==p.id && $0.id==store.selectedInstanceID}) ?? store.instances.first(where:{$0.packageID==p.id}){
                createdInstanceID=instance.id;previewDetail=true
            }
        }) {AddPackageSheet(store:store,onCreated:{id,advanced in pendingCreation=(id,advanced)})}
        .sheet(item:$newEditor){p in WorkshopEditorView(store:store,componentID:p.id)}
        .onAppear {
            if SimulatorPreviewSelection.page == "detail",!store.instances.isEmpty {previewDetail=true}
        }
        .navigationDestination(isPresented:$previewDetail) {
            if let id=createdInstanceID ?? store.selectedInstanceID ?? store.instances.first?.id {InstanceDetailPage(store:store,instanceID:id)}
        }
    }

    @ViewBuilder private func destination(_ p:ComponentPackage)->some View {
        if reducedMotion {PackageDetailPage(store:store,packageID:p.id)}
        else {PackageDetailPage(store:store,packageID:p.id).navigationTransition(.zoom(sourceID:p.id,in:transitions))}
    }
    private func wideCard(_ p:ComponentPackage)->some View {
        NavigationLink {destination(p)} label:{LibraryCard(store:store,package:p,wide:true).matchedTransitionSource(id:p.id,in:transitions)}.buttonStyle(.plain)
    }
    private func grid(_ packages:[ComponentPackage])->some View {
        LazyVGrid(columns:[GridItem(.flexible(),spacing:14),GridItem(.flexible(),spacing:14)],spacing:18) {
            ForEach(packages){p in
                NavigationLink {destination(p)} label:{LibraryCard(store:store,package:p,wide:false).matchedTransitionSource(id:p.id,in:transitions)}.buttonStyle(.plain)
            }
        }
    }

}

@MainActor
private struct LibraryCard: View {
    @ObservedObject var store: HostStore
    let package: ComponentPackage
    let wide: Bool
    private var instances: [InstanceRecord] { store.instances.filter { $0.packageID == package.id } }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            if let instance = instances.first, let plan = store.renderPlan(for:instance.id) {
                if plan.kind == .composition {
                    HostCompositionSample(plan:plan,logicalSize:hostSampleSize(wide:wide))
                        .frame(maxWidth:.infinity)
                        .accessibilityLabel(package.name + "，桌面尺寸示意")
                } else {
                NativeRenderView(plan:plan,mode:.appPreview)
                    .aspectRatio(wide ? 2.0 : 1.0,contentMode:.fit)
                    .frame(maxWidth:.infinity)
                    .clipShape(RoundedRectangle(cornerRadius:24))
                    .accessibilityLabel(package.name + "，应用内预览")
                }
            } else {
                RoundedRectangle(cornerRadius:24).fill(Color(uiColor:.secondarySystemGroupedBackground))
                    .aspectRatio(wide ? 2.0 : 1.0,contentMode:.fit)
                    .frame(maxWidth:.infinity)
                    .overlay { VStack(spacing:7) { Image(systemName:"square.dashed").font(.title2);Text(instances.isEmpty ? "暂无实例" : "渲染配置待修正").font(.caption) }.foregroundStyle(.secondary) }
            }
            HStack(alignment:.firstTextBaseline) {
                Text(package.name).font(.headline).lineLimit(1)
                Spacer(minLength:2)
                if wide { Text("中号").font(.caption).foregroundStyle(hostAccent).padding(.horizontal,10).padding(.vertical,5).background(hostAccent.opacity(0.10),in:Capsule()) }
            }
            Text("\(instances.count) 个实例 · \(package.template.kind == .composition ? "模块组合" : (package.template.kind == .rainWindow && package.poster == nil ? "动画预览" : "静态组件"))")
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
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
            Text("小号桌面预览 · 已预留系统边距与收据栏")
                .font(.caption2).foregroundStyle(.secondary)
            Label("真实本机数据 · 排版预览（桌面适用时播放）",systemImage:"checkmark.shield")
                .font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity)
    }
    private var animalPicker:some View{
        VStack(alignment:.leading,spacing:13){
            Text("动物和画风").font(.headline)
            if original != nil{Text(animal==nil ? "保留当前插画。选择下方动物后才会替换所有实例共享的素材。":"保存后替换组件共享插画，现有实例与数据不变。").font(.caption).foregroundStyle(.secondary)}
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
            Text("桌面长按 → 编辑小组件，可以为这个位置选预设色或输入 #RRGGBB。主题与其他位置不受影响。")
                .font(.caption).foregroundStyle(.secondary)
            Label("动物动画",systemImage:"pawprint.fill").font(.subheadline.weight(.medium))
            Text("原小猪、企鹅、水獭使用已验证的原色逐姿态动画；精品工作主题的对应毛绒伙伴按班表自动播放：企鹅工作时踏步，下班、午休和休息日自然打游戏。其他画风保持原图；桌面编辑中可选静态或原示例的动作预览（不代表真实状态）。低电量/减少动态效果下优先完整静态。水獭天气示例的雨为本地动效，不是实时天气。")
                .font(.caption).foregroundStyle(.secondary)
            #if DEBUG && SUNWIDGET_GLASS_CANDIDATE
            Text("透明玻璃、折射玻璃是独立的桌面组件；从系统组件库添加对应材质，再选择组件和实例。不必改变桌面图标。")
                .font(.caption).foregroundStyle(.secondary)
            #endif
            if original != nil{
                Text("修改组件默认配色。已有组件或实例颜色覆盖保留原值；在参数页可恢复默认。")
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
                    Text("名称只用于组件库和实例选择，不替换画面上的数据文字。").font(.caption).foregroundStyle(.secondary)
                }.hostPanel()
                animalPicker
                palettePicker
                VStack(alignment:.leading,spacing:8){
                    Label("数据与班表",systemImage:theme.icon).font(.headline)
                    Text(original != nil ? "班表和月薪按实例单独设置。这里不会更改任何已有实例的私有数据。" : theme == .savings ? "创建后填写当前实例的月薪与班表。未设置的值不会用示例金额代替。":"创建后核对工作日与工作时段。本机班表之外的时刻不会继续累计。")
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
                    DisclosureGroup("旧版示例（可选）",isExpanded:$legacy){
                        VStack(alignment:.leading,spacing:8){
                            Text("旧版静态图卡及雨窗演示不会自动加入组件库。它们不是实时工资、班表或天气数据。").font(.caption).foregroundStyle(.secondary)
                            legacySample("Piggy",label:"小猪存钱罐",description:"旧版静态插画",symbol:"yensign.circle")
                            Divider()
                            legacySample("Penguin",label:"小企鹅回家",description:"旧版静态插画",symbol:"house")
                            Divider()
                            legacySample("Otter",label:"水獭天气日记",description:"旧版静态插画",symbol:"cloud")
                            Divider()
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
    private func legacySample(_ filename:String,label:String,description:String,symbol:String)->some View{
        Button{
            do{review=try PackageImport.loadSample(filename)}catch{message=error.localizedDescription}
        }label:{
            HStack(spacing:12){
                Image(systemName:symbol).foregroundStyle(hostAccent).frame(width:30)
                VStack(alignment:.leading,spacing:4){
                    Text(label).font(.subheadline.weight(.medium))
                    Text(description).font(.caption).foregroundStyle(.secondary)
                }
                Spacer();Image(systemName:"chevron.right").foregroundStyle(.tertiary).font(.caption)
            }.frame(minHeight:44)
        }.buttonStyle(.plain)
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
private struct PackageDetailPage: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HostStore
    let packageID: UUID
    @State private var editSource = false
    @State private var editTheme=false
    @State private var createInstance = false
    @State private var rename = false
    @State private var delete = false
    @State private var exportConfirm = false
    @State private var exporting = false
    @State private var document: WidgetPackageDocument?
    @State private var issue:String?
    var body: some View {
        Group {
            if let p=store.package(for:packageID) {
                let instances=store.instances.filter{$0.packageID==packageID}
                ScrollView {
                    VStack(alignment:.leading,spacing:18) {
                        Button{rename=true}label:{Label("修改组件名称",systemImage:"pencil").frame(maxWidth:.infinity,alignment:.leading)}
                            .buttonStyle(.bordered).accessibilityLabel("修改组件名称：" + p.name)
                        if p.template.composition?.layout == .petScene{
                            Button{editTheme=true}label:{Label("主题设置",systemImage:"pawprint").frame(maxWidth:.infinity,alignment:.leading)}
                                .buttonStyle(.glassProminent).controlSize(.large)
                        }
                        Text(p.summary).font(.subheadline).foregroundStyle(.secondary)
                        if let instance=instances.first, let plan=store.renderPlan(for:instance.id) {
                            if plan.kind == .composition {
                                let wide=isWidePackage(p)
                                HostCompositionSample(plan:plan,logicalSize:hostSampleSize(wide:wide)).frame(maxWidth:.infinity)
                                Label(wide ? "中号尺寸示意 · 已预留系统边距和收据栏":"小号尺寸示意 · 已预留系统边距和收据栏",systemImage:"iphone")
                                    .font(.caption).foregroundStyle(.secondary)
                            }else{
                            NativeRenderView(plan:plan,mode:.appPreview).aspectRatio(isWidePackage(p) ? 2.0:1.0,contentMode:.fit).frame(maxWidth:.infinity)
                                .clipShape(RoundedRectangle(cornerRadius:26))
                            Label("App 内实际渲染预览 · 桌面效果待本次发布",systemImage:"iphone")
                                .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if let issue { ErrorBanner(message:issue,dismiss:{self.issue=nil}) }
                        HStack {
                            Text("独立实例").font(.title3.weight(.semibold))
                            Spacer()
                            Button { createInstance=true } label: { Label("新增",systemImage:"plus") }.buttonStyle(.glass)
                        }
                        VStack(spacing:0) {
                            if instances.isEmpty { Text("创建一个独立实例后可配置参数并准备发布。").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading) }
                            ForEach(instances) { r in
                                NavigationLink { InstanceDetailPage(store:store,instanceID:r.id) } label: {
                                    HStack(alignment:.center) {
                                        PackageThumb(store:store,package:p,instanceID:r.id,size:56)
                                        VStack(alignment:.leading,spacing:4) {
                                            Text(r.name).font(.headline)
                                            Text("修订 \(r.revision) · \(r.overrides.count) 个覆盖").font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
                                    }.frame(minHeight:54)
                                }.buttonStyle(.plain)
                                if r.id != instances.last?.id { Divider() }
                            }
                        }.hostPanel()
                        VStack(spacing:10) {
                            Button {editSource=true} label:{Label("高级编辑 · 自由组装与代码",systemImage:"hammer").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                            Button {
                                perform { try store.duplicatePackage(packageID) }
                            } label: {Label("复制为新项目",systemImage:"plus.square.on.square").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                            Button {exportConfirm=true} label:{Label("导出包定义",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                        }.controlSize(.large)
                    }.padding(18)
                }.hostPageBackground()
                .navigationTitle(p.name)
                .toolbar(.visible,for:.navigationBar)
                .toolbar { ToolbarItem(placement:.primaryAction) {
                    Menu {
                        Button("重命名",systemImage:"pencil") {rename=true}
                        Button("删除项目",systemImage:"trash",role:.destructive) {delete=true}
                    } label:{Image(systemName:"ellipsis.circle")}
                }}
                .sheet(isPresented:$editSource) { WorkshopEditorView(store:store,componentID:p.id) }
                .sheet(isPresented:$editTheme){
                    if let latest=store.package(for:packageID),
                       let kind=latest.template.composition?.modules.first?.kind,kind.isWork{
                        NavigationStack{
                            CuratedPetWizard(store:store,theme:kind == .earnedToday ? .savings:.clockOut,original:latest,onCreated:{_ in editTheme=false})
                                .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){editTheme=false}}}
                        }
                    }
                }
                .sheet(isPresented:$createInstance) {
                    NameSheet(title:"新增实例",initial:p.name+" \(instances.count+1)") { n in
                        try store.createInstance(packageID:packageID,name:n)
                    }
                }
                .sheet(isPresented:$rename) {
                    NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp) { n in try store.renamePackage(packageID,name:n) }
                }
                .confirmationDialog("删除项目？",isPresented:$delete,titleVisibility:.visible) {
                    Button("删除空项目",role:.destructive) {
                        perform { try store.deletePackage(packageID) }; if store.package(for:packageID)==nil {dismiss()}
                    }.disabled(!instances.isEmpty)
                    Button("取消",role:.cancel){}
                } message: {Text(instances.isEmpty ? "将删除空项目。此前已发布的扩展副本与缓存不会自动清除，可能长期显示；请手动移除或重新配置对应组件。" : "此项目还有 \(instances.count) 个实例。请先在实例详情逐一处理，再删除项目。")}
                .confirmationDialog("导出包定义？",isPresented:$exportConfirm,titleVisibility:.visible) {
                    Button("导出") {
                        do {document=WidgetPackageDocument(data:try PackageImport.encoded(p));exporting=true}
                        catch{issue=error.localizedDescription}
                    }
                    Button("取消",role:.cancel){}
                } message:{Text("导出包含名称、声明式结构、定义默认值及静态素材；不包含实例、组件或全局覆盖与日志。请确认默认值、固定模块文字及图片本身不含隐私。")}
                .fileExporter(isPresented:$exporting,document:document,contentType:.widgetPackage,defaultFilename:p.name.replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"\\",with:"_")+".wpack") { result in
                    if case .failure(let e)=result {issue=e.localizedDescription}
                }
            } else { ContentUnavailableView("项目已删除",systemImage:"folder.badge.questionmark") }
        }
    }
    private func perform(_ action:() throws->Void) {
        do {try action();issue=nil} catch{issue=error.localizedDescription}
    }
}

private struct NameSheet: View {
    static let componentHelp="用于识别组件库中的项目。不会修改各实例的名称，也不会替换画面里的文字。"
    static let instanceHelp="用于区分同一组件的不同实例。不会修改组件名称或画面里的文字；已添加的桌面实例需重新同步。"
    @Environment(\.dismiss) private var dismiss
    @FocusState private var fieldFocused:Bool
    let title:String,help:String
    let onSave:(String)throws->Void
    @State private var name:String
    @State private var message:String?
    private var trimmed:String{name.trimmingCharacters(in:.whitespacesAndNewlines)}
    init(title:String,initial:String,help:String="用于在组件的实例列表中区分这个实例。",onSave:@escaping(String)throws->Void){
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
    @State private var scope:ParamScope = ["instance","custom"].contains(SimulatorPreviewSelection.page) ? .instance : (SimulatorPreviewSelection.page=="component" ? .component:.global)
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
                HostPageTitle(title:"参数中心",subtitle:"设置共享值，也为每个实例保留自己的样式")
                HStack(spacing:0) {
                    ForEach(ParamScope.allCases){item in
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
                    Text("实例设置优先于组件设置，其次通用设置，最后是组件定义默认值。只有声明中允许通用共享的同一字段才跨组件作用。恢复继承清除这一层的覆盖，不会清空数据。")
                        .font(.footnote).foregroundStyle(.secondary).padding(.top,7)
                }.font(.subheadline).hostPanel(17)
            }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
        }.hostPageBackground().navigationTitle("").navigationBarTitleDisplayMode(.inline).toolbar(.hidden,for:.navigationBar)
        .sheet(item:$edit){r in ParameterEditSheet(request:r,onSave:{v in try save(r,v)},onReset:r.hasOverride ? {try save(r,nil)}:nil)}
        .sheet(isPresented:$custom){if let id=chosenInstance {CustomParameterSheet{d in try store.addCustomParameter(instanceID:id,definition:d)}}}
        .sheet(item:$workTarget){WorkSettingsSheet(store:store,target:$0)}
        .sheet(isPresented:$renamePackage){if let id=chosenPackage,let p=store.package(for:id){NameSheet(title:"修改组件名称",initial:p.name,help:NameSheet.componentHelp){n in try store.renamePackage(id,name:n)}}}
        .sheet(isPresented:$renameInstance){if let id=chosenInstance,let r=store.instances.first(where:{$0.id==id}){NameSheet(title:"修改实例名称",initial:r.name,help:NameSheet.instanceHelp){n in try store.renameInstance(id,name:n)}}}
        .sheet(isPresented:$createInstance){if let id=chosenInstancePackage,let p=store.package(for:id){NameSheet(title:"新增独立实例",initial:p.name+" \(groupInstances.count+1)"){n in
            try store.createInstance(packageID:id,name:n);instanceID=store.selectedInstanceID
        }}}
        .confirmationDialog("移除此自定义字段？",isPresented:$confirmDelete,titleVisibility:.visible) {
            Button("移除",role:.destructive){if let id=chosenInstance,let def=pendingDelete {do{try store.removeCustomParameter(instanceID:id,id:def.id)}catch{message=error.localizedDescription}}}
            Button("取消",role:.cancel){}
        } message:{Text("移除本实例字段及其值；若模板引用此字段，保留声明中的回退值。")}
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
            HStack{Text("组件参数").font(.headline.weight(.medium));Spacer();Text("\(store.instances.filter{$0.packageID==id}.count) 个实例可继承").font(.caption).foregroundStyle(.secondary)}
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
            Text("1. 选择组件").font(.headline.weight(.medium))
            PackageChooser(store:store,selected:package.id){id in instancePackageID=id;instanceID=store.instances.first(where:{$0.packageID==id})?.id;if let instanceID{store.selectedInstanceID=instanceID}}
            HStack {
                Text("2. 选择实例").font(.headline.weight(.medium));Spacer()
                Button{createInstance=true}label:{Label("新增",systemImage:"plus")}.buttonStyle(.glass)
            }
            VStack(spacing:8) {
                ForEach(groupInstances){r in
                    let isSelected=chosenInstance==r.id
                    Button{withAnimation(reducedMotion ? nil:.smooth(duration:0.22)){instanceID=r.id;store.selectedInstanceID=r.id}}label:{
                        HStack(spacing:12) {
                            PackageThumb(store:store,package:package,instanceID:r.id,size:58)
                            VStack(alignment:.leading,spacing:4){Text(r.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary);Text("\(r.overrides.count) 个单独设置 · \(r.customDefinitions.count) 个自定义字段").font(.caption2).foregroundStyle(.secondary)}
                            Spacer(minLength:3)
                            Image(systemName:isSelected ? "checkmark.circle.fill":"circle").font(.title3).foregroundStyle(isSelected ? hostAccent:Color.secondary.opacity(0.35))
                        }.padding(8).frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:17))
                            .overlay{RoundedRectangle(cornerRadius:17).strokeBorder(isSelected ? hostAccent.opacity(0.65):Color.clear,lineWidth:1.2)}
                    }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected:[])
                }
                if groupInstances.isEmpty{Text("尚无实例，点击新增创建独立配置。").font(.footnote).foregroundStyle(.secondary).hostPanel()}
            }
            if let id=chosenInstance,let r=groupInstances.first(where:{$0.id==id}){
                if package.usesWorkSchedule || store.instanceWorkProfile(id) != nil || store.monthlyPayText(id) != nil {
                    WorkSettingsLink(title:"工作班表与收入",subtitle:"此实例 · 继承或另设班表，月薪仅本机填写",run:{workTarget = .instance(id)})
                }
                HStack{Text("实例参数").font(.headline.weight(.medium));Spacer();Button{renameInstance=true}label:{Label("改名",systemImage:"pencil")}.buttonStyle(.glass)}
                let values=store.resolvedParameters(for:id)
                VStack(spacing:0){
                    ForEach(values){item in
                        HStack {
                            ParameterValueRow(definition:item.definition,value:item.value,source:item.source){edit=EditRequest(definition:item.definition,value:item.value,source:item.source,hasOverride:r.overrides[item.definition.id] != nil,scope:.instance,ownerID:id)}
                            if r.customDefinitions.contains(where:{$0.id==item.definition.id}){Button(role:.destructive){pendingDelete=item.definition;confirmDelete=true}label:{Image(systemName:"trash").frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel("移除自定义字段")}
                        }
                        if item.id != values.last?.id {Divider()}
                    }
                    if values.isEmpty{Text("此实例尚无参数").font(.footnote).foregroundStyle(.secondary)}
                }.hostPanel()
                Button{custom=true}label:{Label("新增自定义参数",systemImage:"plus").frame(maxWidth:.infinity)}.buttonStyle(.glass).controlSize(.large)
                Text("自定义参数仅在声明式模板明确引用时生效，不会自动执行代码或申请权限。").font(.footnote).foregroundStyle(.secondary)
            }
        }else{empty("暂无组件与实例")}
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
                    Text("实例独立字段").font(.title2.weight(.semibold))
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
private struct InstanceDetailPage:View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store:HostStore
    let instanceID:UUID
    @State private var edit:EditRequest?
    @State private var custom=false
    @State private var rename=false
    @State private var delete=false
    @State private var message:String?
    @State private var copiedID=false
    @State private var syncHelp=false
    @State private var workOpen=false
    @Environment(\.scenePhase) private var scenePhase
    @State private var latestAttempt:PublicationAttempt?
    private func readAttempt(){latestAttempt=HostPublicationDiagnostics.latest(instanceID:instanceID)}
    var body:some View {
        Group {
            if let r=store.instances.first(where:{$0.id==instanceID}) {
                ScrollView {
                    VStack(alignment:.leading,spacing:18) {
                        Button{rename=true}label:{Label("修改实例名称",systemImage:"pencil").frame(maxWidth:.infinity,alignment:.leading)}
                            .buttonStyle(.bordered).accessibilityLabel("修改实例名称：" + r.name)
                        if let plan=store.renderPlan(for:instanceID) {
                            let wide=store.package(for:r.packageID).map(isWidePackage) == true
                            if plan.kind == .composition {
                                HostCompositionSample(plan:plan,logicalSize:hostSampleSize(wide:wide)).frame(maxWidth:.infinity)
                                Label(wide ? "中号尺寸示意 · 已预留系统边距和收据栏":"小号尺寸示意 · 已预留系统边距和收据栏",systemImage:"iphone").font(.caption).foregroundStyle(.secondary)
                            }else{
                                NativeRenderView(plan:plan,mode:.appPreview).aspectRatio(wide ? 2.0:1.0,contentMode:.fit).frame(maxWidth:.infinity).clipShape(RoundedRectangle(cornerRadius:25))
                            }
                        } else {
                            Label("当前渲染配置无法生成预览，请检查参数或准备发布时查看具体错误。",systemImage:"exclamationmark.triangle").font(.footnote).foregroundStyle(.orange).hostPanel()
                        }
                        Text("App 内预览 · 修订 \(r.revision)").font(.caption).foregroundStyle(.secondary)
                        if let message {ErrorBanner(message:message,dismiss:{self.message=nil})}
                        if store.package(for:r.packageID)?.usesWorkSchedule == true || store.instanceWorkProfile(instanceID) != nil || store.monthlyPayText(instanceID) != nil {
                            WorkSettingsLink(title:"设置班表与收入",subtitle:"先配置数据；保存后再同步到桌面",run:{workOpen=true})
                        }
                        VStack(alignment:.leading,spacing:10) {
                            Text("桌面同步").font(.headline.weight(.medium))
                            Text("组件或实例编辑后，使用系统动作发送最新版本。桌面接收后，在编辑小组件时先选组件、再选实例，即可显示已缓存内容。")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button(intent:StageAndPublishIntent(instanceID:instanceID)){
                                Label("同步到桌面",systemImage:"arrow.trianglehead.clockwise.rotate.90").frame(maxWidth:.infinity)
                            }.buttonStyle(.glassProminent).controlSize(.large)
                            if let attempt=latestAttempt{
                                LabeledContent("最近同步",value:attempt.statusText).font(.footnote)
                                Text("更新于 "+attempt.updatedAt.formatted(date:.omitted,time:.standard))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            Text("请求已发起不代表桌面已收到；完成以桌面收据为准。无缓存时需首次同步；未验证的系统路由失败时可用下方备用方式。")
                                .font(.caption).foregroundStyle(.secondary)
                            DisclosureGroup("首次添加或同步失败？",isExpanded:$syncHelp){
                                VStack(alignment:.leading,spacing:10){
                                    Text("先添加「SunWidget」，长按编辑小组件，在组件及实例中选择此实例；没有缓存时使用桌面首次同步。若列表不可选，复制此 ID 到备用实例 ID（仅无实例选择时生效）。")
                                        .font(.footnote).foregroundStyle(.secondary)
                                    Button {
                                        do{try store.stagePublication(instanceID:instanceID);message=nil}
                                        catch{message=error.localizedDescription}
                                    }label:{Label("仅暂存（备用）",systemImage:"doc.badge.arrow.up").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                                    HStack{Text("实例 ID").font(.caption.weight(.medium));Spacer();Button(copiedID ? "已复制":"复制"){UIPasteboard.general.string=instanceID.uuidString;copiedID=true}.buttonStyle(.glass).controlSize(.small)}
                                    Text(instanceID.uuidString).font(.caption2.monospaced()).textSelection(.enabled).foregroundStyle(.secondary)
                                }.padding(.top,8)
                            }.font(.subheadline)
                            if let p=store.pendingPublication,p.instanceID==instanceID {
                                LabeledContent("待发布修订",value:String(p.revision))
                                LabeledContent("包大小",value:"\(p.byteCount) B")
                                Text("待发布，编辑后请重新同步。完整指纹见设置中的发布诊断。").font(.caption).foregroundStyle(.secondary)
                            }
                            if let p=store.lastRequest,p.instanceID==instanceID {
                                Label("宿主已发起 R\(p.revision) · 以桌面收据为准",systemImage:"arrow.up.circle").font(.caption).foregroundStyle(.secondary)
                            }
                        }.hostPanel()
                        Text("实例独立参数").font(.title3.weight(.semibold))
                        let resolved=store.resolvedParameters(for:instanceID)
                        VStack(spacing:0) {
                            ForEach(resolved,id:\.definition.id){ item in
                                ParameterValueRow(definition:item.definition,value:item.value,source:item.source) {
                                    edit=EditRequest(definition:item.definition,value:item.value,source:item.source,hasOverride:r.overrides[item.definition.id] != nil,scope:.instance,ownerID:instanceID)
                                }
                                if item.definition.id != resolved.last?.definition.id {Divider()}
                            }
                        }.hostPanel()
                        Button{custom=true}label:{Label("新增自定义参数",systemImage:"plus").frame(maxWidth:.infinity)}
                            .buttonStyle(.glass).controlSize(.large)
                    }.padding(.horizontal,18).padding(.top,12).padding(.bottom,82)
                }.hostPageBackground().navigationTitle(r.name)
                    .onAppear{readAttempt()}
                    .onChange(of:scenePhase){_,phase in if phase == .active{readAttempt()}}
                    .onReceive(NotificationCenter.default.publisher(for:.widgetHostPublicationChanged).receive(on:DispatchQueue.main)){_ in readAttempt()}
                    .sheet(isPresented:$workOpen){WorkSettingsSheet(store:store,target:.instance(instanceID))}
                    .toolbar(.visible,for:.navigationBar)
                    .toolbar{ToolbarItem(placement:.primaryAction) {
                        Menu {
                            Button("重命名",systemImage:"pencil"){rename=true}
                            Button("删除实例",systemImage:"trash",role:.destructive){delete=true}
                        }label:{Image(systemName:"ellipsis.circle")}
                    }}
                    .sheet(item:$edit){req in ParameterEditSheet(request:req,onSave:{v in try store.setInstance(instanceID:instanceID,id:req.definition.id,value:v)},onReset:req.hasOverride ? {try store.setInstance(instanceID:instanceID,id:req.definition.id,value:nil)} : nil)}
                    .sheet(isPresented:$custom){CustomParameterSheet {d in try store.addCustomParameter(instanceID:instanceID,definition:d)}}
                    .sheet(isPresented:$rename){NameSheet(title:"修改实例名称",initial:r.name,help:NameSheet.instanceHelp){name in try store.renameInstance(instanceID,name:name)}}
                    .confirmationDialog("删除独立实例？",isPresented:$delete,titleVisibility:.visible){
                        Button("删除实例",role:.destructive){do{try store.deleteInstance(instanceID);dismiss()}catch{message=error.localizedDescription}}
                        Button("取消",role:.cancel){}
                    }message:{Text("删除宿主实例不会删除扩展缓存；已发布快照可能长期留在桌面。请手动移除或重新配置对应组件（移除桌面不等于清除缓存）。首版没有扩展清除控制，保留的缓存受总容量限制。")}
            }else{ContentUnavailableView("实例不存在",systemImage:"square.dashed")}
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
                        NavigationLink{DataManagementPage(store:store)}label:{SettingRow(icon:"externaldrive",title:"本地数据管理",detail:"\(store.packages.count) 个组件 · \(store.instances.count) 个实例；导出与管理")}.buttonStyle(.plain)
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
                    capability("系统玻璃与材质","受系统限制","App使用系统Liquid Glass；桌面由iOS外观决定，不能强制复刻Dock折射。","circle.lefthalf.filled",.orange)
                    Divider()
                    capability("实例与桌面文件接力","受系统限制","由用户主动触发；扩展缓存和宿主分开，无App Group，不保证后台自动同步。","square.and.arrow.up",.orange)
                }.hostPanel()
                Text("数据接入与权限").font(.headline.weight(.medium))
                VStack(alignment:.leading,spacing:0){
                    capability("日历与提醒事项","未接入","尚未请求 EventKit 权限，也不读取日历和提醒事项。","calendar",.secondary)
                    Divider()
                    capability("位置与天气","未接入","未请求位置权限；原天气角色仍是静态示例。","location",.secondary)
                    capability("班表与工资估算","本机配置","班表可共享或自定义；月薪由实例单独设置。估算不等于入账，不读取银行或工资单。","yensign.circle",.green)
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
                Text("组件定义、素材、各级参数和实例保存在这台设备。可以按组件导出定义或管理独立实例；不会自动上传。") .font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment:.leading,spacing:12){
                    LabeledContent("组件",value:"\(store.packages.count) 个")
                    LabeledContent("独立实例",value:"\(store.instances.count) 个")
                    LabeledContent("宿主状态文件",value:stateBytes.map(sizeLabel) ?? "暂不可读")
                    LabeledContent("其中图片素材（原始压缩文件）",value:sizeLabel(imageBytes))
                    Button{store.refresh();measure()}label:{Label("重新检查本地数据",systemImage:"arrow.clockwise").frame(maxWidth:.infinity)}.buttonStyle(.glass)
                }.hostPanel()
                Text("管理组件与实例").font(.headline.weight(.medium))
                VStack(spacing:0){
                    ForEach(store.packages){p in
                        NavigationLink{PackageDetailPage(store:store,packageID:p.id)}label:{
                            HStack(spacing:12){PackageThumb(store:store,package:p,size:46);VStack(alignment:.leading,spacing:4){Text(p.name).font(.subheadline.weight(.medium));Text("\(store.instances.filter{$0.packageID==p.id}.count) 个实例 · 可导出定义、重命名或删除").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)}.frame(minHeight:58)
                        }.buttonStyle(.plain)
                        if p.id != store.packages.last?.id{Divider()}
                    }
                    if store.packages.isEmpty{Text("还没有组件").font(.footnote).foregroundStyle(.secondary)}
                }.hostPanel()
                Text("导出的是组件定义、默认值及素材，不包含实例覆盖。桌面扩展有独立缓存，宿主不能读取其磁盘用量，删除本地项目不会自动擦除旧桌面快照。请先移除或重新配置对应桌面小组件。") .font(.footnote).foregroundStyle(.secondary)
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
                Text("仅用于排查同步问题。宿主已准备或已发起不等于桌面已收到；请以对应桌面内容及收据为准。") .font(.subheadline).foregroundStyle(.secondary)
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
                Text("系统文件接力不是后台连续同步，也不使用App Group。收据仅在扩展独立缓存完整校验后显示。") .font(.footnote).foregroundStyle(.secondary)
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
                    Toggle(target.instanceID == nil ? "配置共享班表":"单独设置这个实例的班表",isOn:$custom)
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
                    ForEach($seasons){$season in
                        WorkSeasonEditor(season:$season,mayRemove:seasons.count>1){seasons.removeAll{$0.id==season.id}}
                    }
                    Section{
                        Button{let next=(1...12).first{m in !seasons.contains{$0.month==m}} ?? 1;seasons.append(.init(month:next))}label:{Label("增加季节班次",systemImage:"plus")}.disabled(seasons.count>=12)
                    }footer:{Text("每组从所选月日开始，至下一组起始日之前，自动跨年循环。午休留空：上午、下午分别填一段，不填午休时段。")}
                    Section{
                        ForEach($exceptions){$e in
                            HStack{
                                DatePicker("日期",selection:$e.date,in:WorkExceptionDraft.range,displayedComponents:.date).labelsHidden()
                                    .environment(\.calendar,WorkExceptionDraft.calendar).environment(\.timeZone,WorkExceptionDraft.zone)
                                Spacer()
                                Picker("整日安排",selection:$e.working){Text("休息").tag(false);Text("上班").tag(true)}.pickerStyle(.menu)
                                Button(role:.destructive){exceptions.removeAll{$0.id==e.id}}label:{Image(systemName:"minus.circle")}.buttonStyle(.borderless).accessibilityLabel("删除这条例外")
                            }
                        }
                        Button{exceptions.append(.init())}label:{Label("添加整日请假或补班",systemImage:"plus")}
                            .disabled(exceptions.count>=732)
                    }header:{Text("例外日期")}footer:{Text("个人例外优先于官方安排；仅整日生效。不支持半日假、加班或跨午夜班次。")}
                }
                if allowPay{
                    Section{
                        Toggle("启用此实例的工资估算",isOn:$payEnabled)
                        if payEnabled{
                            HStack{Text("月薪（元）");Spacer();SecureField("未设置",text:$salary).keyboardType(.decimalPad).multilineTextAlignment(.trailing).privacySensitive()}
                        }
                    }header:{Text("本机月薪")}footer:{Text("估算 = 月薪 ÷ 当月实际工作日 × 今天已工作的比例，午休不计。空值不会当成零；显式填写 0 才会按零计算。金额不是实际收入。")}
                }
                Section("隐私与桌面"){
                    Text("班表和月薪保存在本机，不随普通模板、素材包导出；这不是加密存储的承诺。同步桌面会发送近期日期与工作时段。开启工资估算时，扩展还会收到日薪估计；结合本月工作日可能反推出月薪。").font(.footnote)
                    Text("清空后请在实例详情重新同步。扩展成功接收后不保留上一个含班表或工资的版本，也不提供回退。iOS 仍可能暂时显示之前的画面；要先停止展示，请移除桌面小组件。").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(target.instanceID==nil ? "共享工作班表":"工作班表与收入").navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("保存"){if (originalPay && !payEnabled) || (originalLocal && !custom){confirmClear=true}else{save()}}}
            }
            .confirmationDialog("清除已保存的本机值？",isPresented:$confirmClear,titleVisibility:.visible){
                Button("清除并保存",role:.destructive){save()};Button("取消",role:.cancel){}
            }message:{Text(target.instanceID == nil ? "将清除共享班表，所有继承这个班表的实例都会受影响。实例的单独班表和月薪不变；请分别重新同步桌面。" : "仅清除这个实例已关闭的班表覆盖或月薪；不会修改其他实例，桌面旧快照不会被立即清空。")}
        }
    }
    private func save(){
        do{
            let profile:LocalWorkProfile?
            if custom{
                let p=LocalWorkProfile(weekdays:weekdays.sorted(),seasons:try seasons.map{try $0.season()},overrides:exceptions.map(\.exception))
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
            ForEach($season.sessions){$s in HStack{
                TextField("如 09:00",text:$s.start).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.center).accessibilityLabel("上班时间")
                Image(systemName:"arrow.right").font(.caption).foregroundStyle(.secondary)
                TextField("如 12:00",text:$s.end).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.center).accessibilityLabel("下班时间")
                if season.sessions.count>1{Button(role:.destructive){season.sessions.removeAll{$0.id==s.id}}label:{Image(systemName:"minus.circle")}.buttonStyle(.borderless).accessibilityLabel("删除时段")}
            }}
            Button{season.sessions.append(.init())}label:{Label("增加工作时段",systemImage:"plus")}.disabled(season.sessions.count>=8)
            if mayRemove{Button("删除这一季班次",role:.destructive,action:remove)}
        }header:{Text("工作时段 · 从 \(season.month) 月 \(season.day) 日起")}
    }
}
