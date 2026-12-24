import SwiftUI
import UIKit
import ImageIO

/// A folded poster is an editing convenience, not an external URL or an executable reference.
enum WorkshopCodec {
    static let marker = "@attached/local-poster"
    struct Snapshot: Codable, Equatable { var text:String; var attachment:Data? }
    static func encode(_ package:ComponentPackage)throws->Snapshot {
        var p=package
        let image=p.poster; p.poster=nil
        var object=try JSONSerialization.jsonObject(with:PackageImport.encoded(p)) as! [String:Any]
        if image != nil {object["poster"]=marker}
        return .init(text:try json(object),attachment:image)
    }
    static func json(_ object:Any)throws->String {
        String(decoding:try JSONSerialization.data(withJSONObject:object,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]),as:UTF8.self)
    }
    static func decode(_ snap:Snapshot)throws->ComponentPackage {
        let bytes=Data(snap.text.utf8)
        guard bytes.count<=HostLimits.packageBytes else{throw PackageImportError.tooLarge}
        try WidgetCodec.inspectJSON(bytes,maxNodes:8192) // reject duplicate keys before any normalization
        if snap.text.contains(marker),var obj=try JSONSerialization.jsonObject(with:bytes) as? [String:Any],obj["poster"] as? String == marker {
            guard let image=snap.attachment else{throw HostError.invalid("找不到关联的本机图片；请选择素材或移除 poster。")}
            obj["poster"]=image.base64EncodedString()
            return try PackageImport.decode(JSONSerialization.data(withJSONObject:obj,options:[.withoutEscapingSlashes]))
        }
        return try PackageImport.decode(bytes)
    }
    struct Issue { let message:String; let line:Int? }
    static func issue(_ e:Error,_ text:String)->Issue {
        let n=e as NSError
        var msg=e.localizedDescription
        var field:String?
        if case PackageImportError.unknownField(let path) = e { field=path.split(separator:".").last.map(String.init) }
        if case DecodingError.keyNotFound(let k,let ctx) = e {msg="\(ctx.codingPath.map(\.stringValue).joined(separator:".")) 缺少 \(k.stringValue)";field=ctx.codingPath.last?.stringValue}
        if case DecodingError.typeMismatch(_,let ctx) = e {msg="字段类型不符："+ctx.codingPath.map(\.stringValue).joined(separator:".");field=ctx.codingPath.last?.stringValue}
        let bytes=Data(text.utf8)
        var line:Int?
        if bytes.count<=HostLimits.packageBytes && bytes.count<150_000 {
            do{_ = try JSONSerialization.jsonObject(with:bytes)}catch let parse as NSError {
                if let ix=parse.userInfo["NSJSONSerializationErrorIndex"] as? NSNumber {
                    let clamped=max(0,min(ix.intValue,(text as NSString).length))
                    line=(text as NSString).substring(to:clamped).components(separatedBy:"\n").count
                }
                let reason=parse.userInfo["NSDebugDescription"] as? String
                if let reason,let r=reason.range(of:"line [0-9]+",options:.regularExpression),let k=Int(reason[r].dropFirst(5)){line=k}
                if line != nil {msg="JSON 语法有误，检查分隔符、引号与括号。"}
            }
        }
        if line==nil,let key=field,let range=text.range(of:"\""+key+"\"") { line=text[..<range.lowerBound].reduce(1){$1=="\n" ? $0+1:$0} }
        if msg.isEmpty{msg=n.localizedDescription}
        return .init(message:msg,line:line)
    }
    static func preview(_ p:ComponentPackage)throws->RenderPlan {
        let i=InstanceRecord(id:p.id,packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:1)
        return try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:p.id,createdAt:Date(timeIntervalSince1970:0))
    }
    static func set(_ p:inout ComponentPackage,_ path:WritableKeyPath<RenderTemplate,BindingSpec>,_ value:ParameterValue) {
        var bind=p.template[keyPath:path]
        if let id=bind.parameterID,let j=p.parameters.firstIndex(where:{$0.id==id && $0.type==value.type}) {
            p.parameters[j].defaultValue=value
        }else{bind.parameterID=nil}
        bind.fallback=value;p.template[keyPath:path]=bind
    }
    static func surface(_ kind:String, symbol:String?=nil)->Data? {
        // Offline, exportable bitmap art; not a wallpaper-sampling system material.
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let size=CGSize(width:448,height:224)
        let render=UIGraphicsImageRenderer(size:size,format:format)
        let image=render.image{ctx in
            let c=ctx.cgContext
            let palettes:[String:[UIColor]]=[
                "ink":[UIColor(red:0.07,green:0.16,blue:0.24,alpha:1),UIColor(red:0.25,green:0.40,blue:0.49,alpha:1)],
                "paper":[UIColor(red:0.95,green:0.92,blue:0.84,alpha:1),UIColor(red:0.76,green:0.76,blue:0.65,alpha:1)],
                "bloom":[UIColor(red:0.90,green:0.84,blue:0.96,alpha:1),UIColor(red:0.63,green:0.73,blue:0.89,alpha:1)]
            ]
            let colors=palettes[kind] ?? palettes["ink"]!
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors.map(\.cgColor) as CFArray,locations:[0,1])!
            c.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:448,y:224),options:[])
            if kind=="paper" {
                c.setFillColor(UIColor.black.withAlphaComponent(0.045).cgColor)
                for i in 0..<1700 { let x=(i*97+i*i*13)%448, y=(i*53+i*i*11)%224;c.fillEllipse(in:CGRect(x:x,y:y,width:1,height:1)) }
            } else {
                c.setStrokeColor(UIColor.white.withAlphaComponent(0.14).cgColor);c.setLineWidth(1.25)
                for i in 0..<9 { c.strokeEllipse(in:CGRect(x:210+i*8,y:30+i*7,width:295,height:240)) }
            }
            if let symbol,let glyph=UIImage(systemName:symbol,withConfiguration:UIImage.SymbolConfiguration(pointSize:84,weight:.medium)) {
                let g=glyph.withTintColor(.white.withAlphaComponent(0.92),renderingMode:.alwaysOriginal)
                let ratio=min(110/g.size.width,110/g.size.height);let w=g.size.width*ratio,h=g.size.height*ratio
                g.draw(in:CGRect(x:337-w/2,y:112-h/2,width:w,height:h))
            }
        }
        return image.pngData()
    }
}

private struct WorkshopDraft: Codable {var baseVersion:Int;var snapshot:WorkshopCodec.Snapshot}
private enum WorkshopFile {
    static func url(_ id:UUID)throws->URL {
        let dir=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("WorkshopDrafts",isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        return dir.appendingPathComponent(id.uuidString+".json")
    }
    static func save(_ snap:WorkshopCodec.Snapshot,version:Int,id:UUID)throws{
        guard snap.text.utf8.count<=HostLimits.packageBytes,(snap.attachment?.count ?? 0)<=HostLimits.imageBytes else{throw PackageImportError.tooLarge}
        try JSONEncoder().encode(WorkshopDraft(baseVersion:version,snapshot:snap)).write(to:url(id),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
    static func retrieve(_ id:UUID)->WorkshopDraft?{
        guard let u=try? url(id),let n=try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize,n<=2*HostLimits.packageBytes,let d=try? Data(contentsOf:u) else{return nil}
        return try? JSONDecoder().decode(WorkshopDraft.self,from:d)
    }
    static func clear(_ id:UUID){if let u=try? url(id){try? FileManager.default.removeItem(at:u)}}
}

@MainActor private enum WorkshopThumbnails {
    // Six bounded, bundled choices only. Never inspect or cache user photos.
    private static let cache:NSCache<NSString,UIImage> = {let c=NSCache<NSString,UIImage>();c.countLimit=6;return c}()
    static func image(_ key:String)->UIImage?{
        if let cached=cache.object(forKey:key as NSString){return cached}
        let data:Data?
        switch key{
        case "art:Piggy","art:Penguin","art:Otter":
            data=(try? PackageImport.loadSample(String(key.dropFirst(4))))?.poster
        case "texture:paper","texture:ink","texture:bloom":
            data=WorkshopCodec.surface(String(key.dropFirst(8)))
        default:return nil
        }
        guard let data,let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:180,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
        let image=UIImage(cgImage:cg);cache.setObject(image,forKey:key as NSString);return image
    }
}
extension HostStore {
    func replaceWorkshopPackage(_ p:ComponentPackage,expectedVersion:Int)throws{
        try SchemaValidator.package(p)
        _=try HostRepository.update{s in
            guard let j=s.packages.firstIndex(where:{$0.id==p.id}),s.packages[j].version==expectedVersion,
                  p.version==expectedVersion,expectedVersion<999_999 else{throw HostError.conflict("版本已变化，请重开工作台；草稿仍保留。")}
            var next=p;next.version=expectedVersion+1;s.packages[j]=next;s.pending=nil
            // Existing overrides and identifiers are never cleared just to make a save succeed.
            try s.validate()
            for i in s.instances where i.packageID==p.id {
                _=try WidgetCompiler.compile(package:next,instance:i,globals:s.globalValues,component:s.componentValues[p.id] ?? [:],revision:max(1,i.revision),publicationID:i.id,createdAt:Date())
            }
        }
        refresh()
    }
}

@MainActor struct WorkshopEditorView:View {
    @ObservedObject var store:HostStore
    let componentID:UUID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var mode=0
    @State private var doc=WorkshopCodec.Snapshot(text:"",attachment:nil)
    @State private var initial=WorkshopCodec.Snapshot(text:"",attachment:nil)
    @State private var package:ComponentPackage?
    @State private var plan:RenderPlan?
    @State private var problem:WorkshopCodec.Issue?
    @State private var base=0
    @State private var undo:[WorkshopCodec.Snapshot]=[]
    @State private var action=""
    @State private var library=false
    @State private var field:Slot?
    @State private var textValue=""
    @State private var confirm=false
    @State private var staleDraft=false
    @State private var position="1:1"
    @State private var jump=0
    @State private var jumpID=0
    @State private var lineBox=false
    @State private var lineInput=""
    @State private var compact=false
    @State private var saved=false
    enum Slot:String,CaseIterable,Identifiable {
        case title="标题",metric="主数值",subtitle="副标题",footer="附注"
        var id:String{rawValue}
        var path:WritableKeyPath<RenderTemplate,BindingSpec>{
            switch self{case .title:return \.title;case .metric:return \.metric;case .subtitle:return \.subtitle;case .footer:return \.footer}
        }
        var icon:String{switch self{case .title:return "textformat";case .metric:return "number";case .subtitle:return "text.alignleft";case .footer:return "text.below.photo"}}
    }
    var dirty:Bool{initial != doc}
    var body:some View{
        NavigationStack{
            ScrollView {
                VStack(alignment:.leading,spacing:17){
                    HStack{
                        Text("组件工作台").font(.custom("PingFangSC-Regular",size:29,relativeTo:.largeTitle)).tracking(-0.5)
                        Spacer()
                        Text(dirty ? "草稿" : "已保存").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(package?.name ?? "本地项目").font(.subheadline).foregroundStyle(.secondary)
                    Picker("工作模式",selection:$mode){Text("可视组装").tag(0);Text("JSON 代码").tag(1)}.pickerStyle(.segmented)
                    preview
                    if staleDraft {VStack(alignment:.leading){Text("另有基于旧版本的本机草稿，并未覆盖现有内容。").font(.caption);Button("查看旧草稿"){if let draft=WorkshopFile.retrieve(componentID){doc=draft.snapshot;mode=1;staleDraft=false;check()}};Button("以当前版本为准",role:.destructive){WorkshopFile.clear(componentID);staleDraft=false}}}
                    if let issue=problem {
                        VStack(alignment:.leading,spacing:5){
                            Label(issue.message,systemImage:"exclamationmark.triangle").font(.footnote)
                            if let line=issue.line{Button("定位到第 \(line) 行"){mode=1;jump=line;jumpID+=1}.font(.caption)}
                        }.foregroundStyle(.orange)
                    }
                    if mode==0{
                        if problem==nil,let p=package{assembly(p)}
                        else{Button("返回代码修正草稿"){mode=1}.buttonStyle(.glass)}
                    }else{sourceEditor}
                    if !action.isEmpty{Text(action).foregroundStyle(.secondary).font(.footnote)}
                }.padding(18).frame(maxWidth:680)
            }.scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("关闭"){close()}}
                ToolbarItemGroup(placement:.primaryAction){
                    Button{popUndo()}label:{Image(systemName:"arrow.uturn.backward")}.disabled(undo.isEmpty).accessibilityLabel("撤销")
                    Button("保存"){confirm=true}.disabled(problem != nil || !dirty).buttonStyle(.glassProminent)
                }
            }
            .onAppear{boot()}
            .onDisappear{persist()}
            .task(id:doc){guard base>0 else{return};try? await Task.sleep(nanoseconds:380_000_000);guard !Task.isCancelled else{return};check();persist()}
            .confirmationDialog("保存到当前组件？",isPresented:$confirm,titleVisibility:.visible){
                Button("保存修改"){commit()}
                Button("取消",role:.cancel){}
            }message:{Text("保留同一组件及其所有实例。实例自己的参数设置仍然优先。")}
            .sheet(isPresented:$library){assets}
            .sheet(item:$field){s in fieldEditor(s)}
            .alert("跳到第几行？",isPresented:$lineBox){TextField("行号",text:$lineInput).keyboardType(.numberPad);Button("定位"){jump=max(1,Int(lineInput) ?? 1);jumpID+=1};Button("取消",role:.cancel){}}
            .alert("已保存到组件",isPresented:$saved){Button("完成"){dismiss()};Button("继续编辑",role:.cancel){}}message:{Text("原来的实例和独立设置均已保留。此提示不代表桌面已完成刷新。")}
        }
    }
    @ViewBuilder private var preview:some View{
        VStack(alignment:.leading,spacing:8){
            HStack{
                Label("组件预览",systemImage:"rectangle.on.rectangle").font(.subheadline.weight(.medium))
                Spacer()
                Button(compact ? "小号 ›" : "中号 ›"){withAnimation(reduce ? nil:.easeInOut(duration:0.18)){compact.toggle()}}.buttonStyle(.glass).controlSize(.small)
            }
            if let p=plan{
                NativeRenderView(plan:p,mode:.appPreview)
                    .frame(width:compact ? 150:nil,height:compact ? 150:148).frame(maxWidth:.infinity).allowsHitTesting(false)
            }else{Text("代码通过校验后显示预览").frame(maxWidth:.infinity,minHeight:100).foregroundStyle(.secondary)}
            Text(problem==nil ? "使用组件默认参数；实例覆盖以桌面选择为准。" : "草稿有误；预览保留上次有效版本。").font(.caption2).foregroundStyle(.secondary)
        }
    }
    private func assembly(_ p:ComponentPackage)->some View {
        VStack(alignment:.leading,spacing:12){
            HStack{
                Text("内容结构").font(.headline)
                Spacer()
                Button{library=true}label:{Label("素材库",systemImage:"square.grid.2x2")}.buttonStyle(.glass)
            }
            VStack(spacing:0){
                ForEach(Slot.allCases){s in
                    Button{
                        let b=p.template[keyPath:s.path]
                        textValue=b.parameterID.flatMap{id in p.parameters.first(where:{$0.id==id})?.defaultValue.display} ?? b.fallback.display
                        field=s
                    }label:{
                        HStack(spacing:12){
                            Image(systemName:s.icon).foregroundStyle(.teal).frame(width:22)
                            Text(s.rawValue).font(.subheadline)
                            Spacer()
                            Text(slotText(p,s)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }.padding(.horizontal,12).frame(minHeight:46).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if s != .footer {Divider().padding(.leading,46)}
                }
            }.background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:17))
            Text("主题搭配").font(.subheadline.weight(.medium))
            HStack(spacing:12){
                ForEach(Array(themes.enumerated()),id:\.offset){_,t in
                    Button{applyTheme(t)}label:{
                        VStack(spacing:5){ZStack{Circle().fill(ThemeColor.color(t.1)).frame(width:36,height:36);Circle().fill(ThemeColor.color(t.2)).frame(width:12,height:12)};Text(t.0).font(.caption2)}
                    }.buttonStyle(.plain).accessibilityLabel("应用"+t.0+"主题")
                }
            }
            Text("配色改变底色和强调色。画面中的海报使用原图颜色。").font(.caption2).foregroundStyle(.secondary)
        }
    }
    var themes:[(String,String,String)]{[("潮汐","#183A47","#A2E1DA"),("纸杏","#FFF0D7","#79442B"),("松露","#E5EEE2","#325642"),("薄暮","#302847","#D9C9FC"),("玫瑰","#F9E2E9","#783853")]}
    private func applyTheme(_ t:(String,String,String)){change{WorkshopCodec.set(&$0,\.background,.hexColor(t.1));WorkshopCodec.set(&$0,\.accent,.hexColor(t.2))}}
    func slotText(_ p:ComponentPackage,_ s:Slot)->String{let b=p.template[keyPath:s.path];return b.parameterID.flatMap{id in p.parameters.first(where:{$0.id==id})?.defaultValue.display} ?? b.fallback.display}
    func fieldEditor(_ s:Slot)->some View{
        NavigationStack{
            Form{
                Section("显示内容"){TextField("输入"+s.rawValue,text:$textValue,axis:.vertical).lineLimit(1...4)}
                if let p=package,let id=p.template[keyPath:s.path].parameterID{Section("参数绑定"){Text(id).font(.caption.monospaced());Text("编辑文本参数会修改它的默认值；非文本参数如需改为固定文本，将解除此显示槽的绑定。").font(.footnote).foregroundStyle(.secondary)}}
            }.navigationTitle(s.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){field=nil}};ToolbarItem(placement:.confirmationAction){Button("应用"){let text=textValue;change{WorkshopCodec.set(&$0,s.path,.string(text))};field=nil}}}
        }.presentationDetents([.medium,.large])
    }
    var sourceEditor:some View{
        VStack(alignment:.leading,spacing:9){
            HStack{Text("声明源文件").font(.headline);Spacer();Button("片段"){library=true}.buttonStyle(.glass).controlSize(.small);Button("格式化"){format()}.buttonStyle(.glass).controlSize(.small)}
            WorkshopTextView(text:Binding(get:{doc.text},set:{doc.text=$0}),position:$position,jump:jump,jumpID:jumpID)
                .frame(height:330).clipShape(RoundedRectangle(cornerRadius:14))
            HStack{Text("JSON · 行:列 "+position).font(.caption.monospaced());Spacer();Button("跳行"){lineInput="";lineBox=true};Button("校验"){check();if problem==nil{action="语法、字段、类型和原生渲染计划均已通过。"}}}.font(.caption)
            if doc.attachment != nil{Text("图片折叠为 @attached/local-poster；保存、导出时恢复完整字节。").font(.caption2).foregroundStyle(.secondary)}
            Text("本地声明，不执行 JavaScript，不访问网络。草稿在本机保留。").font(.caption2).foregroundStyle(.secondary)
        }
    }
    private var assets:some View {
        NavigationStack{
            List{
                Section("效果与动画"){
                    asset("rainbow","连续雨窗","完整雨帧 · 小 / 中 / 大雨"){ self.rain("medium") }
                    HStack { ForEach(["小雨","中雨","大雨"],id:\.self){ t in Button(t){rain(t=="小雨" ? "light":t=="大雨" ? "heavy":"medium")}.buttonStyle(.glass).controlSize(.small) } }
                    asset("rectangle","静态指标卡","去掉场景图，保留文字和主题"){ change{$0.poster=nil;$0.template.kind = .metric;WorkshopCodec.set(&$0,\.animated,.flag(false))} }
                }
                Section("本地插画 · 静态"){
                    ForEach([["Piggy","存钱小猪","banknote"],["Penguin","回家企鹅","snowflake"],["Otter","水獭日记","cloud.rain"]],id:\.first){item in
                        asset(item[2],item[1],"替换场景图，不覆盖标题和参数",thumbnail:"art:"+item[0]){let p=try PackageImport.loadSample(item[0]);guard let data=p.poster else{throw HostError.invalid("内置包没有图片")};change{$0.poster=data;$0.template.kind = .metric}}
                    }
                }
                Section("背景纹理 · 离线生成"){
                    ForEach([["paper","纤维纸","doc.plaintext"],["bloom","雾紫渐变","sun.haze"],["ink","墨蓝波纹","water.waves"]],id:\.first){item in
                        asset(item[2],item[1],"静态背景图，不模拟系统玻璃",thumbnail:"texture:"+item[0]){try applySurface(item[0],nil)}
                    }
                }
                Section("系统符号 · 生成本地装饰图"){
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:42))]){ForEach(["moon.stars.fill","leaf.fill","cloud.sun.fill","heart.fill","gamecontroller.fill","cup.and.saucer.fill","books.vertical.fill","pawprint.fill","bolt.fill","mountain.2.fill"],id:\.self){symbol in
                        Button{do{try applySurface("ink",symbol);library=false}catch{action=error.localizedDescription}}label:{Image(systemName:symbol).frame(width:40,height:40)}.buttonStyle(.glass).accessibilityLabel(symbol)
                    }}.padding(.vertical,6)
                }
                Section{Text("插入后仍可在 JSON 中编辑。当前图形槽一次呈现一张图片或一种雨窗动效；切换会替换当前图形，可撤销。").font(.footnote).foregroundStyle(.secondary)}
            }.navigationTitle(mode==1 ? "插入声明片段":"素材库").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.confirmationAction){Button("完成"){library=false}}}
        }
    }
    func asset(_ sf:String,_ title:String,_ subtitle:String,thumbnail:String?=nil,_ fn:@escaping ()throws->Void)->some View{
        Button{do{try fn();library=false}catch{action=error.localizedDescription;library=false}}label:{
            HStack(spacing:13){
                if let thumbnail,let picture=WorkshopThumbnails.image(thumbnail) {
                    Image(uiImage:picture).resizable().scaledToFill().frame(width:64,height:46).clipShape(RoundedRectangle(cornerRadius:9,style:.continuous)).overlay{RoundedRectangle(cornerRadius:9,style:.continuous).strokeBorder(.primary.opacity(0.09),lineWidth:0.6)}.accessibilityHidden(true)
                }else{Image(systemName:sf).frame(width:28).foregroundStyle(.teal).accessibilityHidden(true)}
                VStack(alignment:.leading,spacing:3){Text(title).font(.subheadline);Text(subtitle).font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"plus.circle").foregroundStyle(.secondary)}
        }.buttonStyle(.plain)
    }
    func applySurface(_ type:String,_ symbol:String?)throws{
        guard let art=WorkshopCodec.surface(type,symbol:symbol) else{throw HostError.invalid("无法生成本地素材")}
        try SchemaValidator.image(art)
        change{p in
            p.poster=art;p.template.kind = .metric
            let palette=type=="paper" ? ("#F2EBD6","#70452D"):type=="bloom" ? ("#DDDBF0","#4D356D"):("#172E42","#CCEEE9")
            WorkshopCodec.set(&p,\.background,.hexColor(palette.0));WorkshopCodec.set(&p,\.accent,.hexColor(palette.1))
        }
    }
    func rain(_ level:String){change{p in p.poster=nil;p.template.kind = .rainWindow;WorkshopCodec.set(&p,\.intensity,.choice(level));WorkshopCodec.set(&p,\.animated,.flag(true))};library=false}
    func boot(){
        guard base==0,let p=store.package(for:componentID) else{return}
        do{initial=try WorkshopCodec.encode(p);base=p.version;doc=initial
            if let draft=WorkshopFile.retrieve(componentID){if draft.baseVersion==base{doc=draft.snapshot;action="已恢复本机草稿。"}else{staleDraft=true}}
            check()
        }catch{problem=WorkshopCodec.issue(error,doc.text)}
    }
    func persist(){guard base>0 && !staleDraft else{return};if !dirty{WorkshopFile.clear(componentID);return};do{try WorkshopFile.save(doc,version:base,id:componentID)}catch{action="草稿未保存："+error.localizedDescription}}
    func close(){
        if dirty && !staleDraft {do{try WorkshopFile.save(doc,version:base,id:componentID)}catch{action="草稿未保存："+error.localizedDescription;return}}
        dismiss()
    }
    func check(){
        do{let p=try WorkshopCodec.decode(doc)
            guard p.id==componentID,p.version==base else{throw HostError.invalid("编辑时不能更改组件 ID 或版本号；保存后版本自动递增。")}
            let next=try WorkshopCodec.preview(p);package=p;plan=next;problem=nil
        }catch{problem=WorkshopCodec.issue(error,doc.text)}
    }
    func checkpoint(){if undo.last != doc {undo.append(doc);if undo.count>8{undo.removeFirst()}}}
    func popUndo(){guard let prior=undo.popLast() else{return};doc=prior;check();action="已撤销上一次组装或格式化。"}
    func format(){
        do{let p=try WorkshopCodec.decode(doc);let next=try WorkshopCodec.encode(p);checkpoint();doc=next;check();action="已格式化。"}catch{problem=WorkshopCodec.issue(error,doc.text)}
    }
    func change(_ edit:(inout ComponentPackage)->Void){
        do{var p=try WorkshopCodec.decode(doc);edit(&p);let newPlan=try WorkshopCodec.preview(p);let next=try WorkshopCodec.encode(p);checkpoint();doc=next;package=p;plan=newPlan;problem=nil;action="已更新预览，尚未保存。"}
        catch{action="未应用修改："+error.localizedDescription}
    }
    func commit(){
        do{let p=try WorkshopCodec.decode(doc);_=try WorkshopCodec.preview(p);try store.replaceWorkshopPackage(p,expectedVersion:base)
            guard let updated=store.package(for:componentID) else{throw HostError.unavailable("保存后未找到组件")}
            base=updated.version;initial=try WorkshopCodec.encode(updated);doc=initial;undo=[];WorkshopFile.clear(componentID);check();saved=true
        }catch{action=error.localizedDescription}
    }
}

/// UIKit text view keeps native selection, Undo/Redo, IME and hardware keyboard support.
private struct WorkshopTextView:UIViewRepresentable{
    @Binding var text:String;@Binding var position:String
    let jump:Int;let jumpID:Int
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeUIView(context:Context)->UITextView{
        let v=WorkshopCodeField();v.font = .monospacedSystemFont(ofSize:13,weight:.regular)
        v.backgroundColor = .secondarySystemGroupedBackground;v.textColor = .label
        v.autocorrectionType = .no;v.autocapitalizationType = .none;v.smartDashesType = .no;v.smartQuotesType = .no;v.smartInsertDeleteType = .no;v.isFindInteractionEnabled=true
        v.textContainerInset=UIEdgeInsets(top:12,left:45,bottom:16,right:8);v.delegate=context.coordinator
        v.accessibilityLabel="JSON 代码编辑器";v.accessibilityIdentifier="workshop.code"
        let bar=UIInputView(frame:CGRect(x:0,y:0,width:390,height:46),inputViewStyle:.keyboard)
        let keys=UIStackView();keys.axis = .horizontal;keys.distribution = .fillEqually
        keys.spacing=1;keys.translatesAutoresizingMaskIntoConstraints=false;bar.addSubview(keys)
        NSLayoutConstraint.activate([keys.leadingAnchor.constraint(equalTo:bar.leadingAnchor,constant:4),keys.trailingAnchor.constraint(equalTo:bar.trailingAnchor,constant:-4),keys.topAnchor.constraint(equalTo:bar.topAnchor),keys.bottomAnchor.constraint(equalTo:bar.bottomAnchor)])
        for k in ["{","}","[","]","\"",":",",","收起"]{
            let b=UIButton(type:.system);b.setTitle(k,for:.normal);b.titleLabel?.font = .monospacedSystemFont(ofSize:k=="收起" ? 13:19,weight:.medium);b.accessibilityLabel=k;b.addAction(UIAction{[weak v] _ in if k=="收起"{v?.resignFirstResponder()}else{v?.insertText(k)}},for:.touchUpInside);keys.addArrangedSubview(b)
        }
        v.inputAccessoryView=bar;v.showsHorizontalScrollIndicator=false
        return v
    }
    func updateUIView(_ v:UITextView,context:Context){
        context.coordinator.parent=self
        if v.text != text && v.markedTextRange==nil{let old=v.selectedRange;v.text=text;(v as? WorkshopCodeField)?.refreshInk();v.selectedRange=NSRange(location:min(old.location,(text as NSString).length),length:0)}
        if context.coordinator.jumpID != jumpID{
            context.coordinator.jumpID=jumpID
            let str=(v.text ?? "") as NSString
            var count=1,idx=0
            while count<jump && idx<str.length{idx=NSMaxRange(str.lineRange(for:NSRange(location:idx,length:0)));count+=1}
            let r=NSRange(location:idx,length:0);v.selectedRange=r;v.scrollRangeToVisible(r)
        }
    }
    class Coordinator:NSObject,UITextViewDelegate{
        var parent:WorkshopTextView;var jumpID=0
        init(_ p:WorkshopTextView){parent=p}
        func textViewDidChange(_ v:UITextView){guard v.markedTextRange==nil else{return};parent.text=v.text;(v as? WorkshopCodeField)?.refreshInk()}
        func textView(_ v:UITextView,shouldChangeTextIn range:NSRange,replacementText text:String)->Bool{
            guard !text.isEmpty else{return true}
            let current=v.text as NSString;guard NSMaxRange(range)<=current.length else{return false}
            return current.replacingCharacters(in:range,with:text).utf8.count<=HostLimits.packageBytes
        }
        func textViewDidChangeSelection(_ v:UITextView){
            let text=v.text as NSString,idx=min(v.selectedRange.location,text.length)
            let str=text.substring(to:idx);let rows=str.split(separator:"\n",omittingEmptySubsequences:false)
            let label="\(max(1,rows.count)):\((rows.last?.count ?? 0)+1)";let b=parent.$position
            DispatchQueue.main.async{if b.wrappedValue != label{b.wrappedValue=label}}
        }
    }
}

private final class WorkshopCodeField:UITextView {
    // Draw a logical line number only at its first wrapped fragment. Text and gutter
    // share the same layout manager; dynamic wrapping and scrolling stay aligned.
    private var newlineEnds=[0]
    private var painting=false
    private static let tokens=try! NSRegularExpression(pattern:#""(?:\\.|[^"\\])*"(?=\s*:)|\b(?:true|false|null)\b"#)
    func refreshInk(){
        guard !painting,markedTextRange==nil else{return}
        let source=(text ?? "") as NSString
        newlineEnds=[0];var index=0
        while index<source.length {let end=NSMaxRange(source.lineRange(for:NSRange(location:index,length:0))); guard end>index else{break};if end<source.length{newlineEnds.append(end)};index=end}
        if source.length>0 && source.length<=80_000 {
            painting=true;defer{painting=false}
            let all=NSRange(location:0,length:source.length)
            let layout=textStorage
            layout.beginEditing(); defer{layout.endEditing()}
            layout.addAttribute(.foregroundColor,value:UIColor.label,range:all)
            Self.tokens.enumerateMatches(in:source as String,range:all){m,_,_ in guard let m else{return};let quoted=source.character(at:m.range.location)==34;layout.addAttribute(.foregroundColor,value:quoted ? UIColor{tc in tc.userInterfaceStyle == .dark ? .systemMint:UIColor(red:0.02,green:0.35,blue:0.39,alpha:1)} : UIColor{tc in tc.userInterfaceStyle == .dark ? .systemPurple:UIColor(red:0.44,green:0.17,blue:0.55,alpha:1)},range:m.range)}
        }
        setNeedsDisplay()
    }
    override func draw(_ rect:CGRect) {
        super.draw(rect)
        let layout=layoutManager
        let box=CGRect(x:0,y:max(0,bounds.minY-textContainerInset.top-20),width:bounds.width,height:bounds.height+40)
        let range=layout.glyphRange(forBoundingRect:box,in:textContainer)
        let attr:[NSAttributedString.Key:Any]=[.font:UIFont.monospacedDigitSystemFont(ofSize:10,weight:.medium),.foregroundColor:UIColor.secondaryLabel]
        layout.enumerateLineFragments(forGlyphRange:range){_,used,_,glyphs,_ in
            let char=layout.characterIndexForGlyph(at:glyphs.location)
            var lo=0,hi=self.newlineEnds.count
            while lo<hi{let mid=(lo+hi)/2;if self.newlineEnds[mid]<char{lo=mid+1}else{hi=mid}}
            guard lo<self.newlineEnds.count,self.newlineEnds[lo]==char else{return}
            let label=String(lo+1) as NSString
            label.draw(at:CGPoint(x:34-label.size(withAttributes:attr).width,y:used.minY+self.textContainerInset.top+2),withAttributes:attr)
        }
    }
}
