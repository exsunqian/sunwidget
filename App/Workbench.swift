import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// A folded poster is an editing convenience, not an external URL or an executable reference.
enum WorkshopCodec {
    static let marker = "@attached/local-poster"
    struct Snapshot: Codable, Equatable, Sendable { var text:String; var attachment:Data?; var moduleImages:[String:Data]?=nil }
    static func encode(_ package:ComponentPackage)throws->Snapshot {
        var p=package
        let image=p.poster; p.poster=nil
        var images=[String:Data]()
        if let composition=p.template.composition {
            for i in composition.modules.indices {
                if let bytes=composition.modules[i].image {
                    images[composition.modules[i].id.uuidString]=bytes
                }
            }
        }
        var object=try JSONSerialization.jsonObject(with:PackageImport.encoded(p)) as! [String:Any]
        if image != nil {object["poster"]=marker}
        if var template=object["template"] as? [String:Any],var composition=template["composition"] as? [String:Any],var modules=composition["modules"] as? [[String:Any]]{
            for i in modules.indices {
                if let id=modules[i]["id"] as? String,images[id] != nil{modules[i]["image"]="@attached/module/"+id}
            }
            composition["modules"]=modules;template["composition"]=composition;object["template"]=template
        }
        return .init(text:try json(object),attachment:image,moduleImages:images.isEmpty ? nil:images)
    }
    static func json(_ object:Any)throws->String {
        String(decoding:try JSONSerialization.data(withJSONObject:object,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]),as:UTF8.self)
    }
    static func decode(_ snap:Snapshot)throws->ComponentPackage {
        let bytes=Data(snap.text.utf8)
        guard bytes.count<=HostLimits.packageBytes else{throw PackageImportError.tooLarge}
        try WidgetCodec.inspectJSON(bytes,maxNodes:8192) // reject duplicate keys before any normalization
        guard var obj=try JSONSerialization.jsonObject(with:bytes) as? [String:Any] else{throw PackageImportError.badJSON}
        if obj["poster"] as? String == marker {
            guard let image=snap.attachment else{throw HostError.invalid("找不到关联的本机图片；请选择素材或移除 poster。")}
            obj["poster"]=image.base64EncodedString()
        }
        if var template=obj["template"] as? [String:Any],var composition=template["composition"] as? [String:Any],var modules=composition["modules"] as? [[String:Any]]{
            for i in modules.indices{
                if let token=modules[i]["image"] as? String,token.hasPrefix("@attached/module/"){
                    guard let id=modules[i]["id"] as? String,token=="@attached/module/"+id,
                          let image=snap.moduleImages?[id] else{throw HostError.invalid("找不到关联的模块图片；请重新选择本地图片。")}
                    modules[i]["image"]=image.base64EncodedString()
                }
            }
            composition["modules"]=modules;template["composition"]=composition;obj["template"]=template
        }
        return try PackageImport.decode(JSONSerialization.data(withJSONObject:obj,options:[.withoutEscapingSlashes]))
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
                "linen":[UIColor(red:0.89,green:0.92,blue:0.86,alpha:1),UIColor(red:0.77,green:0.83,blue:0.74,alpha:1)],
                "ledger":[UIColor(red:0.93,green:0.92,blue:0.86,alpha:1),UIColor(red:0.82,green:0.85,blue:0.81,alpha:1)],
                "paper":[UIColor(red:0.95,green:0.92,blue:0.84,alpha:1),UIColor(red:0.76,green:0.76,blue:0.65,alpha:1)],
                "bloom":[UIColor(red:0.90,green:0.84,blue:0.96,alpha:1),UIColor(red:0.63,green:0.73,blue:0.89,alpha:1)]
            ]
            let colors=palettes[kind] ?? palettes["ink"]!
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors.map(\.cgColor) as CFArray,locations:[0,1])!
            c.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:448,y:224),options:[])
            if kind=="paper" {
                c.setFillColor(UIColor.black.withAlphaComponent(0.045).cgColor)
                for i in 0..<1700 { let x=(i*97+i*i*13)%448, y=(i*53+i*i*11)%224;c.fillEllipse(in:CGRect(x:x,y:y,width:1,height:1)) }
            } else if kind=="linen" || kind=="ledger" {
                // Static original vector patterns, no photos, textures or downloaded assets.
                let pitch = kind=="linen" ? 4 : 16
                c.setLineWidth(kind=="linen" ? 0.45 : 0.65)
                c.setStrokeColor(UIColor(red:0.19,green:0.34,blue:0.27,alpha:kind=="linen" ? 0.14 : 0.18).cgColor)
                c.beginPath()
                for x in stride(from:0,to:448,by:pitch) {
                    c.move(to:CGPoint(x:x,y:0)); c.addLine(to:CGPoint(x:x,y:224))
                }
                for y in stride(from:0,to:224,by:pitch) {
                    c.move(to:CGPoint(x:0,y:y)); c.addLine(to:CGPoint(x:448,y:y))
                }
                c.strokePath()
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

struct WorkshopDraft: Codable, Sendable {
    var baseVersion:Int
    var ownerInstanceID:UUID? // nil is legacy/unverified; never auto-restored
    var baseDeclarationSHA:String?
    var snapshot:WorkshopCodec.Snapshot
    func belongs(to authority:WorkshopSaveAuthority)->Bool{
        ownerInstanceID==authority.instanceID
    }
    func matches(_ authority:WorkshopSaveAuthority)->Bool{
        belongs(to:authority) && baseVersion==authority.baseVersion &&
        baseDeclarationSHA==authority.baseDeclarationSHA
    }
    var hasVerifiedBase:Bool{baseDeclarationSHA.map(WidgetCodec.validSHA)==true}
}
enum WorkshopFile {
    static func url(_ id:UUID,root:URL?=nil,create:Bool=false)throws->URL {
        let dir:URL
        if let root{dir=root}
        else{
            dir=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:create)
                .appendingPathComponent("WorkshopDrafts",isDirectory:true)
        }
        if create{try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)}
        return dir.appendingPathComponent(id.uuidString+".json")
    }
    static func save(_ snap:WorkshopCodec.Snapshot,authority:WorkshopSaveAuthority,root:URL?=nil)throws{
        let images=snap.moduleImages ?? [:]
        guard snap.text.utf8.count<=HostLimits.packageBytes,(snap.attachment?.count ?? 0)<=HostLimits.imageBytes,
              images.count<=12,images.values.allSatisfy({$0.count<=HostLimits.imageBytes}),
              images.values.reduce(0,{$0+$1.count})<=HostLimits.packageBytes else{throw PackageImportError.tooLarge}
        if hasFile(authority.componentID,root:root){
            guard let existing=retrieve(authority.componentID,root:root) else{
                throw HostError.conflict("旧草稿无法核验，请先明确清除或保留；不会覆盖")
            }
            guard existing.belongs(to:authority),existing.hasVerifiedBase,existing.baseVersion<=authority.baseVersion,
                  existing.baseVersion != authority.baseVersion || existing.matches(authority)
            else{throw HostError.conflict("检测到其他归属或新版本草稿；不会覆盖")}
        }
        let bytes=try JSONEncoder().encode(WorkshopDraft(baseVersion:authority.baseVersion,ownerInstanceID:authority.instanceID,baseDeclarationSHA:authority.baseDeclarationSHA,snapshot:snap))
        guard bytes.count<=2*HostLimits.packageBytes else{throw PackageImportError.tooLarge}
        try bytes.write(to:url(authority.componentID,root:root,create:true),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
    static func retrieve(_ id:UUID,root:URL?=nil)->WorkshopDraft?{
        guard let u=try? url(id,root:root),
              let d=try? AtomicFiles.read(u,maxBytes:2*HostLimits.packageBytes) else{return nil}
        return try? JSONDecoder().decode(WorkshopDraft.self,from:d)
    }
    // Only an explicit discard or a successful host deletion/import may
    // purge every record for this UUID. Ordinary close/commit is owner- and
    // revision-scoped, so a stale editor cannot remove a newer draft.
    static func purge(_ id:UUID,root:URL?=nil)throws{
        let file=try url(id,root:root)
        do{try FileManager.default.removeItem(at:file)}
        catch let e as NSError where e.domain==NSCocoaErrorDomain && e.code==NSFileNoSuchFileError{return}
        catch{throw error}
    }
    static func clear(_ authority:WorkshopSaveAuthority,root:URL?=nil){
        guard let d=retrieve(authority.componentID,root:root),d.matches(authority) else{return}
        try? purge(authority.componentID,root:root)
    }
    // Reconcile only explicit durable deletion evidence. A component
    // missing from a freshly seeded or restored host file is not by itself
    // permission to delete an unknown unsaved draft. If a tombstone has
    // already been consumed the file may remain for recovery, but the
    // owner/fingerprint checks and successful reimport cleanup prevent use.
    static func purgeKnownDeleted(active:Set<UUID>,deletedOwners:Set<UUID>,root:URL?=nil)throws{
        guard !deletedOwners.isEmpty else{return}
        let dir=try url(UUID(),root:root).deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath:dir.path) else{return}
        let files=try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.isRegularFileKey],options:[.skipsHiddenFiles])
        for file in files where file.pathExtension=="json" {
            guard let id=UUID(uuidString:file.deletingPathExtension().lastPathComponent),!active.contains(id),
                  (try? file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true,
                  let owner=retrieve(id,root:root)?.ownerInstanceID,deletedOwners.contains(owner) else{continue}
            try purge(id,root:root)
        }
    }
    static func hasFile(_ id:UUID,root:URL?=nil)->Bool{
        guard let path=try? url(id,root:root) else{return false}
        return FileManager.default.fileExists(atPath:path.path) ||
            (try? FileManager.default.destinationOfSymbolicLink(atPath:path.path)) != nil
    }
}

// Every production draft/file action goes through the same serial owner as
// repository commits. No user data or UIKit objects cross this boundary.
enum WorkshopDraftCleanup:HostCommitFollowup {
    case refresh, imported(UUID), deleted(UUID), saved(WorkshopSaveAuthority)
    func afterCommit(_ state:HostState)->String?{
        do{
            switch self{
            case .refresh:
                try WorkshopFile.purgeKnownDeleted(active:Set(state.packages.map(\.id)),deletedOwners:Set((state.deletedComponents ?? [:]).keys))
            case .imported(let id),.deleted(let id):try WorkshopFile.purge(id)
            case .saved(let authority):
                if WorkshopFile.retrieve(authority.componentID)?.matches(authority)==true{try WorkshopFile.purge(authority.componentID)}
            }
            return nil
        }catch{
            if case .refresh=self{return "本机孤立草稿清理失败；不会自动加载旧身份草稿。"}
            return "组件状态已保存，但本机草稿清理失败；旧身份草稿不会自动恢复。"
        }
    }
}
struct WorkshopDraftInspection:Sendable {
    let draft:WorkshopDraft?
    let exists:Bool
    let fingerprint:String?
    static func inspect(_ id:UUID)->Self{
        guard let url=try? WorkshopFile.url(id),WorkshopFile.hasFile(id) else{return .init(draft:nil,exists:false,fingerprint:nil)}
        guard let data=try? AtomicFiles.read(url,maxBytes:2*HostLimits.packageBytes) else{return .init(draft:nil,exists:true,fingerprint:nil)}
        return .init(draft:try? JSONDecoder().decode(WorkshopDraft.self,from:data),exists:true,fingerprint:WidgetCodec.sha256(data))
    }
}
struct WorkshopDraftInspect:HostFileCommand {
    let componentID:UUID
    func execute()throws->WorkshopDraftInspection{
        WorkshopDraftInspection.inspect(componentID)
    }
}
// A real draft save is a different command type from ordinary file jobs.
// Only the owned repository queue may run it, after checking the latest
// durable row and canonical base declaration; an old UI snapshot cannot
// create an orphaned file after deletion/reimport.
struct WorkshopDraftSave:HostOwnedFileCommand {
    let snapshot:WorkshopCodec.Snapshot
    let authority:WorkshopSaveAuthority
    var root:URL?=nil // synthetic proof can isolate its files
    func execute()throws->Bool{
        try WorkshopFile.save(snapshot,authority:authority,root:root)
        return true
    }
}
enum WorkshopDraftWrite:HostFileCommand {
    case clear(WorkshopSaveAuthority), purge(UUID,expectedSHA:String)
    func execute()throws->Bool{
        switch self{
        case .clear(let authority):WorkshopFile.clear(authority)
        case .purge(let id,let expectedSHA):
            let current=WorkshopDraftInspection.inspect(id)
            if current.exists{
                guard current.fingerprint==expectedSHA else{throw HostError.conflict("旧草稿在确认后已变化，请重开工作台")}
                try WorkshopFile.purge(id)
            }
        }
        return true
    }
}


@MainActor private enum WorkshopThumbnails {
    // Bounded built-in choices only. Never inspect or cache user photos.
    private static let cache:NSCache<NSString,UIImage> = {let c=NSCache<NSString,UIImage>();c.countLimit=8;return c}()
    static func image(_ key:String)->UIImage?{
        if let cached=cache.object(forKey:key as NSString){return cached}
        let data:Data?
        switch key{
        case "texture:paper","texture:ink","texture:bloom","texture:linen","texture:ledger":
            data=WorkshopCodec.surface(String(key.dropFirst(8)))
        default:return nil
        }
        guard let data,let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:180,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
        let image=UIImage(cgImage:cg);cache.setObject(image,forKey:key as NSString);return image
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
    @State private var ownerInstanceID:UUID?
    @State private var baseDeclarationSHA:String?
    @State private var approvedSnapshot:WorkshopCodec.Snapshot?
    @State private var unverifiedDraft=false
    private var authority:WorkshopSaveAuthority?{
        guard let ownerInstanceID,let baseDeclarationSHA else{return nil}
        return .init(componentID:componentID,instanceID:ownerInstanceID,baseVersion:base,baseDeclarationSHA:baseDeclarationSHA)
    }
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
    @State private var previewFamily:AppEditorPreviewSize = .small
    @State private var editName=false
    @State private var newName=""
    @State private var saved=false
    @State private var moduleLibrary=false
    @State private var libraryTab=0
    @State private var catalogQuery=""
    @State private var moduleEdit:ModuleSpec?
    @State private var recipeSelection:WorkshopRecipe?
    @State private var pendingRecipe:WorkshopRecipe?
    @State private var samplePhoto:Data?
    private enum PendingPhotoAction:Equatable {case appendImage,recipe}
    @State private var pendingPhotoAction:PendingPhotoAction?
    @State private var choosingLocalPhoto=false
    enum Slot:String,CaseIterable,Identifiable {
        case title="标题",metric="主数值",subtitle="副标题",footer="附注"
        var id:String{rawValue}
        var path:WritableKeyPath<RenderTemplate,BindingSpec>{
            switch self{case .title:return \.title;case .metric:return \.metric;case .subtitle:return \.subtitle;case .footer:return \.footer}
        }
        var icon:String{switch self{case .title:return "textformat";case .metric:return "number";case .subtitle:return "text.alignleft";case .footer:return "text.below.photo"}}
    }
    @State private var cleanupMessage:String?
    @State private var oldDraftFingerprint:String?
    @State private var fileBusy=false
    @State private var committing=false
    @State private var draftWriteBlocked=false
    @State private var draftAttempt=UUID()
    @State private var draftSavesInFlight=0
    @State private var confirmAbandon=false
    @State private var abandoning=false
    private var busy:Bool{fileBusy || committing || store.isCommitting}
    var dirty:Bool{initial != doc}
    var body:some View{
        NavigationStack{
            GeometryReader{g in
                VStack(spacing:0){
                    VStack(alignment:.leading,spacing:8){
                        HStack{
                            Text("组件工作台").font(.custom("PingFangSC-Regular",size:24,relativeTo:.title2)).tracking(-0.4)
                            Spacer()
                            Text(dirty ? "草稿" : "已保存").font(.caption).foregroundStyle(.secondary)
                        }
                        Button {
                            newName=package?.name ?? "";editName=true
                        } label: {
                            HStack{Text(package?.name ?? "本地项目").font(.subheadline.weight(.medium));Image(systemName:"pencil").font(.caption);Spacer();Text("修改组件名称").font(.caption)}
                        }.buttonStyle(AppEditorPressStyle()).foregroundStyle(.secondary).disabled(package == nil || problem != nil || staleDraft)
                        Picker("工作模式",selection:$mode){Text("可视组装").tag(0);Text("JSON 代码").tag(1)}.pickerStyle(.segmented)
                            .onChange(of:mode){_,_ in AppMotion.feedback(reduce)}
                        preview(availableWidth:max(1,g.size.width-36),height:max(80,min(mode==0 ? 155:110,g.size.height*0.23)))
                    }.padding(.horizontal,18).padding(.top,6).padding(.bottom,9)
                        .frame(maxWidth:680)
                    Divider()
                    ScrollView{
                        VStack(alignment:.leading,spacing:17){
                            if staleDraft {
                                VStack(alignment:.leading,spacing:8){
                                    Text(unverifiedDraft ? "另有无法核验归属的旧草稿，未自动载入，文件仍保留。" : "另有基于旧版本的本机草稿，并未覆盖现有内容。").font(.caption)
                                    if !unverifiedDraft{
                                        Button("查看旧草稿"){readOldDraft()}
                                    }
                                    Button("以当前版本为准，清除旧草稿",role:.destructive){
                                        discardOldDraft()
                                    }
                                }
                            }
                            if let issue=problem {
                                VStack(alignment:.leading,spacing:5){
                                    Label(issue.message,systemImage:"exclamationmark.triangle").font(.footnote)
                                    if let line=issue.line{Button("定位到第 \(line) 行"){mode=1;jump=line;jumpID+=1}.font(.caption)}
                                }.foregroundStyle(.orange)
                            }
                            if !staleDraft{
                                if mode==0{
                                    if problem==nil,let p=package{if let composition=p.template.composition{compositionEditor(p,composition)}else{assembly(p)}}
                                    else{Button("返回代码修正草稿"){mode=1}.buttonStyle(.glass)}
                                }else{sourceEditor}
                            }
                            if !action.isEmpty{Text(action).foregroundStyle(.secondary).font(.footnote)}
                            if draftWriteBlocked && dirty{
                                Button("放弃本次未保存修改",role:.destructive){confirmAbandon=true}.font(.footnote).disabled(draftSavesInFlight>0)
                            }
                        }.padding(18).frame(maxWidth:680)
                    }.scrollDismissesKeyboard(.interactively)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("关闭"){close()}}
                ToolbarItemGroup(placement:.primaryAction){
                    Button{popUndo()}label:{Image(systemName:"arrow.uturn.backward")}.disabled(undo.isEmpty).accessibilityLabel("撤销")
                    Button("保存"){beginConfirmation()}
                        .disabled(problem != nil || !dirty || staleDraft).buttonStyle(.glassProminent)
                }
            }
            .disabled(busy)
            .overlay(alignment:.topTrailing){if busy{ProgressView().padding(10).accessibilityLabel("正在处理本机组件")}}
            .task{await boot()}
            .onDisappear{if !busy && !abandoning{Task{await persist()}}}
            .task(id:doc){guard base>0 else{return};do{try await Task.sleep(nanoseconds:380_000_000)}catch{return};guard !Task.isCancelled,!busy else{return};check();await persist()}
            .confirmationDialog("放弃本次未保存修改？",isPresented:$confirmAbandon,titleVisibility:.visible){
                Button("放弃并关闭",role:.destructive){
                    guard draftSavesInFlight==0 else{action="请等待刚才的本机草稿保存操作结束。";return}
                    draftAttempt=UUID();abandoning=true;dismiss()
                }
                Button("继续编辑",role:.cancel){}
            }message:{Text("只放弃当前工作台未能保存的修改。不会改动组件，也不会删除已有草稿。")}
            .confirmationDialog("保存到当前组件？",isPresented:$confirm,titleVisibility:.visible){
                Button("保存修改"){commit()}
                Button("取消",role:.cancel){approvedSnapshot=nil}
            }message:{Text(cleanupMessage ?? "保存后仍保留当前组件及其独立设置。组件已经设置的参数优先使用。")}
            .sheet(isPresented:$library){assets.presentationDetents([.medium,.large]).presentationDragIndicator(.visible).presentationContentInteraction(.scrolls)}
            .sheet(isPresented:$moduleLibrary,onDismiss:{
                if pendingPhotoAction != nil{choosingLocalPhoto=true}
                else if let pendingRecipe{recipeSelection=pendingRecipe;self.pendingRecipe=nil}
            }){moduleCatalog.presentationDetents([.medium,.large]).presentationDragIndicator(.visible).presentationContentInteraction(.scrolls)}
            .fileImporter(isPresented:$choosingLocalPhoto,allowedContentTypes:[.png,.jpeg]){result in
                let request=pendingPhotoAction;pendingPhotoAction=nil
                do{
                    let bytes=try WorkshopLocalPhoto.load(result.get())
                    if request == .appendImage{
                        _ = change{p in p=try WorkshopAssembly.appending(.init(kind:.image,image:bytes,scale:.large),to:p)}
                    }else if request == .recipe{
                        samplePhoto=bytes;recipeSelection = .photo
                    }
                }catch{action="未应用修改："+error.localizedDescription}
            }
            .sheet(item:$moduleEdit){m in
                WorkshopModuleEditor(module:m,parameters:package?.parameters ?? []){updated in
                    let applied=change{p in
                        guard var c=p.template.composition,let i=c.modules.firstIndex(where:{$0.id==updated.id}) else{throw HostError.conflict("模块不存在，请返回重新选择")}
                        c.modules[i]=updated;p.template.composition=c
                    }
                    if applied{moduleEdit=nil;return nil}
                    return action
                }
            }
            .confirmationDialog("使用完整模板？",isPresented:Binding(get:{recipeSelection != nil},set:{if !$0{recipeSelection=nil}}),titleVisibility:.visible){
                if let recipe=recipeSelection {
                    Button("替换当前布局"){applyRecipe(recipe);recipeSelection=nil;samplePhoto=nil}
                }
                Button("取消",role:.cancel){recipeSelection=nil;samplePhoto=nil}
            }message:{Text("这会替换布局与图形。当前组件及其原有参数设置会保留，但新布局可能不再引用原绑定。可以撤销。模板先使用示例值，之后可手填或绑定现有参数。照片模板只使用刚才明确选择的本地图片。")}
            .sheet(item:$field){s in fieldEditor(s)}
            .alert("修改组件名称",isPresented:$editName){
                TextField("名称",text:$newName)
                Button("确定"){let n=newName.trimmingCharacters(in:.whitespacesAndNewlines);_ = change{p in guard SchemaValidator.cleanName(n,max:48) else{throw HostError.invalid("组件名称须为1–48个字符")};p.name=n}}
                Button("取消",role:.cancel){}
            }message:{Text("这是组件库及桌面选择器中的名称，不会更改组件画面中的文字。点击保存后才生效。")}
            .alert("跳到第几行？",isPresented:$lineBox){TextField("行号",text:$lineInput).keyboardType(.numberPad);Button("定位"){jump=max(1,Int(lineInput) ?? 1);jumpID+=1};Button("取消",role:.cancel){}}
            .alert("已保存到组件",isPresented:$saved){Button("完成"){dismiss()};Button("继续编辑",role:.cancel){}}message:{Text("当前组件及其独立设置均已保留。桌面将随系统自动更新，此提示不代表刷新已完成。")}
        }.interactiveDismissDisabled(busy || (dirty && !abandoning))
    }
    private func preview(availableWidth:CGFloat,height:CGFloat)->some View{
        VStack(alignment:.leading,spacing:6){
            AppEditorSizePicker(size:$previewFamily)
            AppEditorPreview(plan:plan,size:previewFamily,availableWidth:availableWidth,height:height,
                animate:false,caption:problem==nil ? "当前组件有效参数草稿 · 参考尺寸":"草稿有误 · 保留上次有效预览")
            if let c=plan?.composition,
               !CompositionGeometry.fitsDesktop(c,width:Double(previewFamily.logicalSize.width),height:Double(previewFamily.logicalSize.height)) {
                Label("当前参考尺寸容纳不了这些模块；请减少内容或改用更大参考尺寸。",systemImage:"exclamationmark.triangle").font(.caption2).foregroundStyle(.orange)
            }
        }
    }
    // Native sheet users keep the actual current draft in sight while
    // browsing modules or assets. Opening a sheet doesn't save/publish.
    private var selectorPreview:some View{
        AppEditorPreview(plan:plan,size:previewFamily,availableWidth:320,height:99,
            animate:false,caption:"当前组装草稿 · 尚未保存").padding(.horizontal,14).padding(.bottom,5)
    }
    private func assembly(_ p:ComponentPackage)->some View {
        VStack(alignment:.leading,spacing:12){
            HStack{
                Text("内容结构").font(.headline);Spacer()
                Button{libraryTab=1;openModules()}label:{Label("模块库",systemImage:"square.grid.2x2")}.buttonStyle(.glass)
                Button{library=true}label:{Image(systemName:"photo.on.rectangle")}.buttonStyle(.glass).accessibilityLabel("素材库")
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
            LazyVGrid(columns:[GridItem(.adaptive(minimum:56),spacing:9)],spacing:8){
                ForEach(Array(themes.enumerated()),id:\.offset){_,t in
                    Button{applyTheme(t)}label:{
                        VStack(spacing:5){ZStack{Circle().fill(ThemeColor.color(t.1)).frame(width:36,height:36);Circle().fill(ThemeColor.color(t.2)).frame(width:12,height:12)};Text(t.0).font(.caption2)}
                    }.buttonStyle(.plain).accessibilityLabel("应用"+t.0+"主题")
                }
            }
            Text("配色改变底色和强调色。画面中的海报使用原图颜色。").font(.caption2).foregroundStyle(.secondary)
        }
    }
    private func compositionEditor(_ p:ComponentPackage,_ composition:CompositionSpec)->some View{
        VStack(alignment:.leading,spacing:14){
            HStack{Text("内容模块").font(.headline);Text("\(composition.modules.first?.id == PackageImport.emptyStarterID && composition.modules.count == 1 ? 0 : composition.modules.count)/12").font(.caption).foregroundStyle(.secondary);Spacer();Button{libraryTab=0;openModules()}label:{Label("模块库",systemImage:"square.grid.2x2")}.buttonStyle(.glass)}
            Text(composition.layout == .aiScene ? "AI 伙伴场景仅保留一个真实班表或收入模块；角色资源由外观管理。若需添加其他模块，请先切换下方通用布局。" : composition.layout == .petScene ? "旧精选场景锁定两个模块的排版。若需自由调整模块，请先切换下方通用布局。" : "按顺序布局，非自由浮层。点模块编辑；用箭头排序。").font(.caption).foregroundStyle(.secondary)
            if composition.modules.count==1,composition.modules.first?.id==PackageImport.emptyStarterID{
                ContentUnavailableView("空白画布",systemImage:"square.dashed",description:Text("从模块库选择需要的内容，或选用完整模板。")).frame(maxHeight:150)
            }else{
            VStack(spacing:0){
                ForEach(Array(composition.modules.enumerated()),id:\.element.id){i,m in
                    HStack(spacing:6){
                        Button{moduleEdit=m}label:{
                            HStack(spacing:9){
                                Image(systemName:moduleIcon(m.kind)).foregroundStyle(.teal).frame(width:24)
                                VStack(alignment:.leading,spacing:3){Text(m.kind.label).font(.subheadline);Text(moduleSummary(m)).lineLimit(1).font(.caption).foregroundStyle(.secondary)}
                                Spacer(minLength:1);Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
                            }.frame(minHeight:44).contentShape(Rectangle())
                        }.buttonStyle(AppEditorPressStyle()).accessibilityIdentifier("workshop.edit."+m.kind.rawValue+"."+String(i))
                        Button{reorder(m.id,-1)}label:{Image(systemName:"chevron.up").frame(width:44,height:44)}.disabled(i==0 || composition.layout == .petScene || composition.layout == .aiScene).accessibilityLabel("上移第\(i+1)项")
                        Button{reorder(m.id,1)}label:{Image(systemName:"chevron.down").frame(width:44,height:44)}.disabled(i==composition.modules.count-1 || composition.layout == .petScene || composition.layout == .aiScene).accessibilityLabel("下移第\(i+1)项")
                        Button(role:.destructive){_ = change{p in p.template.composition?.modules.removeAll{$0.id==m.id}}}label:{Image(systemName:"trash").frame(width:44,height:44)}.disabled(composition.modules.count<=1 || composition.layout == .petScene || composition.layout == .aiScene).accessibilityLabel("删除第\(i+1)项")
                    }.buttonStyle(.plain).padding(.horizontal,8)
                    if i<composition.modules.count-1 {Divider().padding(.leading,42)}
                }
            }.background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:18))
            }
            Text("排列与外观").font(.headline)
            Picker("排列",selection:Binding(get:{composition.layout},set:{v in _ = change{$0.template.composition?.layout=v}})){
                if composition.layout == .petScene {Text("旧精选").tag(CompositionLayout.petScene)}
                if composition.layout == .aiScene {Text("AI 场景").tag(CompositionLayout.aiScene)}
                ForEach([CompositionLayout.vertical,.horizontal,.grid],id:\.rawValue){Text($0.label).tag($0)}
            }.pickerStyle(.segmented)
            Stepper("间距 \(Int(composition.spacing))",value:Binding(get:{composition.spacing},set:{v in _ = change{$0.template.composition?.spacing=v}}),in:2...16,step:1).font(.subheadline)
            Stepper("圆角 \(Int(composition.appearance?.cornerRadius ?? 20))",value:Binding(get:{composition.appearance?.cornerRadius ?? 20},set:{v in _ = change{p in var a=p.template.composition?.appearance ?? CompositionAppearance();a.cornerRadius=v;p.template.composition?.appearance=a}}),in:0...32,step:2).font(.subheadline)
            HStack{Text("背景材质").font(.subheadline);Spacer();Button("纯色"){_ = change{p in p.template.composition?.appearance?.gradient=nil}}.buttonStyle(.glass).controlSize(.small)}
            HStack(spacing:12){
                ForEach(Array(gradients.enumerated()),id:\.offset){_,g in
                    Button{_ = change{p in var appearance=p.template.composition?.appearance ?? CompositionAppearance();appearance.gradient=[BindingSpec(parameterID:nil,fallback:.hexColor(g.1)),BindingSpec(parameterID:nil,fallback:.hexColor(g.2))];p.template.composition?.appearance=appearance}}label:{
                        VStack(spacing:4){RoundedRectangle(cornerRadius:10).fill(LinearGradient(colors:[ThemeColor.color(g.1),ThemeColor.color(g.2)],startPoint:.topLeading,endPoint:.bottomTrailing)).frame(height:37);Text(g.0).font(.caption2)}
                    }.buttonStyle(.plain)
                }
            }
            Text("实际原生渐变，非桌面玻璃。可在 JSON 中进一步修改颜色。").font(.caption2).foregroundStyle(.secondary)
            Text("主题搭配").font(.headline)
            Text("点选底色和强调色；会替换上方渐变，可撤销。").font(.caption2).foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:56),spacing:9)],spacing:8){
                ForEach(Array(themes.enumerated()),id:\.offset){_,t in
                    Button{applyTheme(t)}label:{VStack(spacing:5){ZStack{Circle().fill(ThemeColor.color(t.1)).frame(width:36,height:36);Circle().fill(ThemeColor.color(t.2)).frame(width:12,height:12)};Text(t.0).font(.caption2)}}.buttonStyle(.plain)
                }
            }
            Button{library=true}label:{Label("原有图文及雨窗素材",systemImage:"photo.on.rectangle")}.buttonStyle(.glass)
        }
    }
    private var gradients:[(String,String,String)]{[("霜蓝","#E6F2FA","#C0D8EB"),("暮紫","#EDE2F8","#C7BEDF"),("焦糖","#FAE9D3","#E8C8A9"),("深海","#173542","#375667")]}
    private func reorder(_ id:UUID,_ offset:Int){
        _ = change{p in guard var c=p.template.composition,let i=c.modules.firstIndex(where:{$0.id==id}),c.modules.indices.contains(i+offset) else{return};c.modules.swapAt(i,i+offset);p.template.composition=c}
    }
    private func openModules(){
        samplePhoto=nil
        catalogQuery="";moduleLibrary=true
    }
    private func applyRecipe(_ recipe:WorkshopRecipe){
        let image=samplePhoto
        _ = change{p in p=try recipe.applying(to:p,photo:image)}
    }
    private func insertModule(_ kind:ModuleKind){
        if kind == .image{pendingPhotoAction = .appendImage;moduleLibrary=false;return}
        let applied=change{p in
            let module=ModuleSpec.example(kind:kind)
            p=try WorkshopAssembly.appending(module,to:p)
        }
        if applied{moduleLibrary=false}
    }
    private func moduleThumbnail(_ recipe:WorkshopRecipe)->some View{
        Group{
            if let p=package,let new=try? recipe.applying(to:p,photo:samplePhoto),let render=try? WorkshopCodec.preview(new){
                NativeRenderView(plan:render,mode:.appPreview).environment(\.desktopGPTDayDraftPreview,true).environment(\.desktopVisualMotionAllowed,false).frame(width:148,height:148).scaleEffect(0.50).frame(width:74,height:74).clipped().allowsHitTesting(false)
            }else{
                Image(systemName:recipe.icon).font(.title2).foregroundStyle(ThemeColor.color(recipe.colors.1)).frame(width:74,height:74).background(ThemeColor.color(recipe.colors.0),in:RoundedRectangle(cornerRadius:14))
            }
        }.accessibilityHidden(true)
    }
    private var moduleCatalog:some View{
        NavigationStack{
            VStack(spacing:0){selectorPreview;Divider()
            List{
                Picker("资源类别",selection:$libraryTab){Text("基础模块").tag(0);Text("完整模板").tag(1);Text("AI 角色").tag(2)}.pickerStyle(.segmented)
                if action.hasPrefix("未应用修改"){Section{Label(action,systemImage:"exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)}}
                if libraryTab == 0{
                    if package?.template.kind != .composition{Section{Text("插入模块会转为组合布局，保留兼容的文字及本地图片。雨窗动效不能与组合布局叠加，可撤销。").font(.footnote).foregroundStyle(.secondary)}}
                    ForEach(["文本与图形","日期与日历","班表与收入","手填图表","进度与倒计时","布局辅助"],id:\.self){section in
                        let matches=moduleKinds(section).filter{matchesCatalog([$0.label,moduleDescription($0),section,$0.rawValue])}
                        if !matches.isEmpty { Section(section){
                            ForEach(matches,id:\.rawValue){kind in
                                asset(moduleIcon(kind),kind.label,moduleDescription(kind)){insertModule(kind)}
                                    .accessibilityIdentifier("workshop.add."+kind.rawValue)
                                    .disabled((package?.template.composition?.modules.count ?? 0)>=12 || package?.template.composition?.layout == .aiScene || package?.template.composition?.layout == .petScene || problem != nil)
                            }
                        } }
                    }
                    if !ModuleKind.allCases.contains(where:{kind in matchesCatalog([kind.label,moduleDescription(kind),kind.rawValue]) || moduleKindsMatchingSection(kind)}){emptySearch}
                }else if libraryTab == 2{
                    AICompanionShelfView(query:catalogQuery,converting:package?.template.kind != .composition,
                                    full:(package?.template.composition?.modules.count ?? 0)>=12,locked:package?.template.composition?.layout == .aiScene || package?.template.composition?.layout == .petScene){ bytes in
                        let ok=change{p in p=try WorkshopAssembly.appending(.init(kind:.image,image:bytes,scale:.large),to:p)}
                        if ok{moduleLibrary=false}
                        return ok ? nil : action
                    }
                }else{
                    ForEach(["班表与收入","日历与节奏","手填数据图","日常与专注","目标与时间","展示与生活"],id:\.self){section in
                        let matches=WorkshopRecipe.allCases.filter{$0.group==section && matchesCatalog([$0.group,$0.label,$0.detail,$0.rawValue])}
                        if !matches.isEmpty { Section(section){
                            ForEach(matches){recipe in
                                Button{
                                    if recipe == .photo{pendingPhotoAction = .recipe}
                                    else{pendingRecipe=recipe}
                                    moduleLibrary=false
                                }label:{
                                    HStack(spacing:12){moduleThumbnail(recipe);VStack(alignment:.leading,spacing:3){Text(recipe.label).font(.subheadline.weight(.medium));Text(recipe.detail).font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"plus.circle").foregroundStyle(.teal)}
                                }.buttonStyle(.plain).accessibilityIdentifier("workshop.recipe."+recipe.rawValue)
                                .disabled(problem != nil)
                            }
                        } }
                    }
                    if !WorkshopRecipe.allCases.contains(where:{matchesCatalog([$0.group,$0.label,$0.detail,$0.rawValue])}){emptySearch}
                }
                Section{Text("内置模块使用受限声明，代码与可视模式共用同一份内容；不运行任意脚本。日期、星期和刷新时刻采用设备当地时间，日历与日期点阵不访问日程，倒计时采用系统时间，折线/柱图使用手填数列，班表和月薪需在本机参数中心单独设置；不连接银行、健康或天气服务。").font(.footnote).foregroundStyle(.secondary)}
            }.searchable(text:$catalogQuery,prompt:"搜索模块或模板")
            }.navigationTitle("模块库").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.confirmationAction){Button("完成"){moduleLibrary=false}}}
        }
    }
    private func moduleKinds(_ section:String)->[ModuleKind]{
        switch section {
        case "文本与图形":return [.title,.text,.symbol,.image]
        case "日期与日历":return [.monthGrid,.weekStrip,.monthDots,.date,.weekday,.clock]
        case "班表与收入":return [.offDutyCountdown,.earnedToday]
        case "手填图表":return [.sparkline,.barChart]
        case "进度与倒计时":return [.linearProgress,.ringProgress,.countdown]
        default:return [.divider,.space]
        }
    }
    private func matchesCatalog(_ fields:[String])->Bool{
        let query=catalogQuery.trimmingCharacters(in:.whitespacesAndNewlines)
        return query.isEmpty || fields.contains{$0.localizedCaseInsensitiveContains(query)}
    }
    private func moduleKindsMatchingSection(_ kind:ModuleKind)->Bool{
        ["文本与图形","日期与日历","班表与收入","手填图表","进度与倒计时","布局辅助"].contains{moduleKinds($0).contains(kind) && matchesCatalog([$0])}
    }
    private var emptySearch:some View {
        Text("没有匹配项，试试“月历”或“手填”。").font(.footnote).foregroundStyle(.secondary)
    }
    private func moduleSummary(_ module:ModuleSpec)->String{
        if module.kind == .offDutyCountdown{return "本机班表 · 北京时间"}
        if module.kind == .earnedToday{return "组件月薪 · 本机估算"}
        if let samples=module.samples{return "手填 · \(samples.count) 个数据点"}
        if [.monthGrid,.weekStrip,.monthDots].contains(module.kind){return "系统日期 · 不读取日程"}
        return module.value?.fallback.display ?? (module.image != nil ? "本地图片":module.kind.label)
    }
    var themes:[(String,String,String)]{[("潮汐","#183A47","#A2E1DA"),("纸杏","#FFF0D7","#79442B"),("松露","#E5EEE2","#325642"),("薄暮","#302847","#D9C9FC"),("玫瑰","#F9E2E9","#783853"),("青瓷","#DDEBE4","#30594B"),("靛夜","#192B44","#B3D8FF"),("麦田","#EBEADB","#445B35")]}
    private func applyTheme(_ t:(String,String,String)){_ = change{p in
        WorkshopCodec.set(&p,\.background,.hexColor(t.1));WorkshopCodec.set(&p,\.accent,.hexColor(t.2))
        // Selecting a palette should not leave the previous gradient hiding the new base colour.
        p.template.composition?.appearance?.gradient=nil
    }}
    func slotText(_ p:ComponentPackage,_ s:Slot)->String{let b=p.template[keyPath:s.path];return b.parameterID.flatMap{id in p.parameters.first(where:{$0.id==id})?.defaultValue.display} ?? b.fallback.display}
    func fieldEditor(_ s:Slot)->some View{
        NavigationStack{
            Form{
                Section("显示内容"){TextField("输入"+s.rawValue,text:$textValue,axis:.vertical).lineLimit(1...4)}
                if let p=package,let id=p.template[keyPath:s.path].parameterID{Section("参数绑定"){Text(id).font(.caption.monospaced());Text("编辑文本参数会修改它的默认值；非文本参数如需改为固定文本，将解除此显示槽的绑定。").font(.footnote).foregroundStyle(.secondary)}}
                if action.hasPrefix("未应用修改"){Section{Label(action,systemImage:"exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)}}
            }.navigationTitle(s.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){field=nil}};ToolbarItem(placement:.confirmationAction){Button("应用"){let text=textValue;if change({WorkshopCodec.set(&$0,s.path,.string(text))}){field=nil}}}}
        }.presentationDetents([.medium,.large])
    }
    var sourceEditor:some View{
        VStack(alignment:.leading,spacing:9){
            HStack{Text("声明源文件").font(.headline);Spacer();Button("模块"){libraryTab=0;openModules()}.buttonStyle(.glass).controlSize(.small);Button("片段"){library=true}.buttonStyle(.glass).controlSize(.small);Button("格式化"){format()}.buttonStyle(.glass).controlSize(.small)}
            WorkshopTextView(text:Binding(get:{doc.text},set:{doc.text=$0}),position:$position,jump:jump,jumpID:jumpID)
                .frame(height:330).clipShape(RoundedRectangle(cornerRadius:14))
            HStack{Text("JSON · 行:列 "+position).font(.caption.monospaced());Spacer();Button("跳行"){lineInput="";lineBox=true};Button("校验"){check();if problem==nil{action="语法、字段、类型和原生渲染计划均已通过。"}}}.font(.caption)
            if doc.attachment != nil || doc.moduleImages != nil{Text("本地图片在代码中折叠为 @attached 标记；保存、导出时恢复原图字节。不要手工修改标记或模块ID。").font(.caption2).foregroundStyle(.secondary)}
            Text("本地声明，不执行 JavaScript，不访问网络。草稿在本机保留。").font(.caption2).foregroundStyle(.secondary)
        }
    }
    private var assets:some View {
        NavigationStack{
            VStack(spacing:0){selectorPreview;Divider()
            List{
                if package?.template.kind == .composition{Section{Text("以下是整体图文卡/雨窗场景，应用会替换现有组合布局；可撤销。").font(.footnote).foregroundStyle(.secondary)}}
                Section("效果与动画"){
                    asset("rainbow","连续雨窗","完整雨帧 · 小 / 中 / 大雨"){ self.rain("medium") }
                    HStack { ForEach(["小雨","中雨","大雨"],id:\.self){ t in Button(t){rain(t=="小雨" ? "light":t=="大雨" ? "heavy":"medium")}.buttonStyle(.glass).controlSize(.small) } }
                    asset("rectangle","静态指标卡","去掉场景图，保留文字和主题"){ _ = change{$0.poster=nil;$0.template.kind = .metric;$0.template.composition=nil;WorkshopCodec.set(&$0,\.animated,.flag(false))} }
                }
                Section("可组装 AI 角色素材"){
                    NavigationLink{
                        AICompanionShelfPage(converting:package?.template.kind != .composition,full:(package?.template.composition?.modules.count ?? 0)>=12,locked:package?.template.composition?.layout == .aiScene || package?.template.composition?.layout == .petScene){bytes in
                            let ok=change{p in p=try WorkshopAssembly.appending(.init(kind:.image,image:bytes,scale:.large),to:p)}
                            if ok{library=false};return ok ? nil : action
                        }
                    }label:{Label("AI 角色素材库",systemImage:"person.crop.rectangle")}
                }
                Section("背景纹理 · 离线生成"){
                    ForEach([["paper","纤维纸","doc.plaintext"],["bloom","雾紫渐变","sun.haze"],["ink","墨蓝波纹","water.waves"],["linen","青瓷细织","line.3.horizontal"],["ledger","方眼手账","square.grid.3x3"]],id:\.first){item in
                        asset(item[2],item[1],"静态背景图，不模拟系统玻璃",thumbnail:"texture:"+item[0]){try applySurface(item[0],nil)}
                    }
                }
                Section("系统符号 · 生成本地装饰图"){
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:42))]){ForEach(["moon.stars.fill","leaf.fill","cloud.sun.fill","heart.fill","gamecontroller.fill","cup.and.saucer.fill","books.vertical.fill","pawprint.fill","bolt.fill","mountain.2.fill"],id:\.self){symbol in
                        Button{do{try applySurface("ink",symbol);library=false}catch{action=error.localizedDescription}}label:{Image(systemName:symbol).frame(width:40,height:40)}.buttonStyle(.glass).accessibilityLabel(symbol)
                    }}.padding(.vertical,6)
                }
                Section{Text("插入后仍可在 JSON 中编辑。当前图形槽一次呈现一张图片或一种雨窗动效；切换会替换当前图形，可撤销。").font(.footnote).foregroundStyle(.secondary)}
            }}.navigationTitle(mode==1 ? "插入声明片段":"素材库").navigationBarTitleDisplayMode(.inline)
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
        }.buttonStyle(AppEditorPressStyle())
    }
    func applySurface(_ type:String,_ symbol:String?)throws{
        guard let art=WorkshopCodec.surface(type,symbol:symbol) else{throw HostError.invalid("无法生成本地素材")}
        try SchemaValidator.image(art)
        change{p in
            p.poster=art;p.template.kind = .metric;p.template.composition=nil
            let palette=(["paper":("#F2EBD6","#70452D"),"bloom":("#DDDBF0","#4D356D"),"linen":("#DDEBE4","#30594B"),"ledger":("#EBEADB","#445B35")])[type] ?? ("#172E42","#CCEEE9")
            WorkshopCodec.set(&p,\.background,.hexColor(palette.0));WorkshopCodec.set(&p,\.accent,.hexColor(palette.1))
        }
    }
    func rain(_ level:String){change{p in p.poster=nil;p.template.kind = .rainWindow;p.template.composition=nil;WorkshopCodec.set(&p,\.intensity,.choice(level));WorkshopCodec.set(&p,\.animated,.flag(true))};library=false}
    func boot()async{
        guard base==0,!fileBusy,let p=store.package(for:componentID),
              let row=store.instances.first(where:{$0.packageID==componentID}) else{return}
        fileBusy=true;defer{fileBusy=false}
        do{
            let captured=try WorkshopSaveAuthority(package:p,instanceID:row.id)
            let draft=try await HostRepository.performFile(WorkshopDraftInspect(componentID:componentID))
            guard !Task.isCancelled,store.package(for:componentID)==p,
                  store.instances.contains(where:{$0.id==row.id && $0.packageID==componentID}) else{throw HostError.conflict("组件已变化，请重新打开工作台")}
            initial=try WorkshopCodec.encode(p);base=p.version;ownerInstanceID=row.id;baseDeclarationSHA=captured.baseDeclarationSHA;doc=initial
            oldDraftFingerprint=draft.fingerprint
            if let existing=draft.draft,let authority{
                if existing.matches(authority){doc=existing.snapshot;action="已恢复本机草稿。"}
                else{staleDraft=true;unverifiedDraft = !existing.belongs(to:authority) || !existing.hasVerifiedBase}
            }else if draft.exists{staleDraft=true;unverifiedDraft=true}
            check()
        }catch{problem=WorkshopCodec.issue(error,doc.text)}
    }
    private func ownerStillPresent(_ authority:WorkshopSaveAuthority)->Bool{
        store.instances.contains(where:{$0.id==authority.instanceID && $0.packageID==authority.componentID})
    }
    private func draftFailed(_ reason:String){
        draftWriteBlocked=true
        action="草稿未保存，当前编辑仍留在工作台："+reason
    }
    private func didSaveDraft(_ snapshot:WorkshopCodec.Snapshot){
        guard doc==snapshot else{return}
        if draftWriteBlocked{action="本机草稿已保存；尚未应用到组件。"}
        draftWriteBlocked=false
    }
    func persist()async{
        guard let authority,base>0,!staleDraft,!busy,!abandoning,!confirmAbandon else{return}
        let original=doc,token=UUID();draftAttempt=token
        if dirty && !ownerStillPresent(authority){draftFailed("原组件已删除或重新导入，请保留当前修改。");return}
        do{
            if dirty{
                draftSavesInFlight+=1;defer{draftSavesInFlight-=1}
                // Even when the MainActor's owner check succeeded, a prior
                // command can change persisted ownership before this job
                // reaches the queue. Only the fresh, owned file path saves.
                _=try await HostRepository.performOwnedFile(WorkshopDraftSave(snapshot:original,authority:authority))
                if token==draftAttempt{didSaveDraft(original)}
            }else{_=try await HostRepository.performFile(WorkshopDraftWrite.clear(authority))}
        }catch is CancellationError{}catch{if token==draftAttempt && doc==original{draftFailed(error.localizedDescription)}}
    }
    func close(){
        guard !busy else{return}
        guard dirty else{dismiss();return}
        draftAttempt=UUID() // an older autosave's late completion cannot hide a close failure.
        guard !staleDraft,let authority,ownerStillPresent(authority) else{
            draftFailed("原组件或声明已变化，不能安全保存此草稿。可继续查看或明确放弃当前修改。")
            return
        }
        let original=doc;fileBusy=true
        Task{defer{fileBusy=false}
            do{
                _=try await HostRepository.performOwnedFile(WorkshopDraftSave(snapshot:original,authority:authority))
                didSaveDraft(original);dismiss()
            }catch{draftFailed(error.localizedDescription)}
        }
    }
    private func readOldDraft(){
        guard !busy,let authority else{return};fileBusy=true
        Task{defer{fileBusy=false};do{
            let inspect=try await HostRepository.performFile(WorkshopDraftInspect(componentID:componentID))
            guard inspect.fingerprint==oldDraftFingerprint else{throw HostError.conflict("旧草稿已变化，请重开工作台")}
            if ownerStillPresent(authority),let draft=inspect.draft,draft.belongs(to:authority){doc=draft.snapshot;mode=1;staleDraft=false;check()}
        }catch{action=error.localizedDescription}}
    }
    private func discardOldDraft(){
        guard !busy,let authority,ownerStillPresent(authority) else{return}
        guard let fingerprint=oldDraftFingerprint else{action="无法核验旧草稿的文件内容，暂不清除；请重开工作台再试。";return}
        fileBusy=true
        Task{defer{fileBusy=false};do{_=try await HostRepository.performFile(WorkshopDraftWrite.purge(componentID,expectedSHA:fingerprint));staleDraft=false;unverifiedDraft=false;oldDraftFingerprint=nil}
        catch{action="旧草稿未清除："+error.localizedDescription}}
    }
    private func validated(_ snap:WorkshopCodec.Snapshot)throws->(ComponentPackage,RenderPlan){
        guard let authority else{throw HostError.unavailable("组件不存在，请重开工作台")}
        let p=try WorkshopCodec.decode(snap)
        try authority.checkDeclaration(p)
        _=try WorkshopCodec.preview(p) // declaration/defaults also remain valid
        return (p,try store.previewWorkshopPackage(p,authority:authority))
    }
    func check(){
        do{let (p,next)=try validated(doc);package=p;plan=next;problem=nil}
        catch{problem=WorkshopCodec.issue(error,doc.text)}
    }
    func checkpoint(){if undo.last != doc {undo.append(doc);if undo.count>8{undo.removeFirst()}}}
    func popUndo(){guard !staleDraft,let prior=undo.popLast() else{return};doc=prior;check();action="已撤销上一次组装或格式化。"}
    func format(){
        do{let (p,validPlan)=try validated(doc);let next=try WorkshopCodec.encode(p);checkpoint();doc=next;package=p;plan=validPlan;problem=nil;action="已格式化。"}
        catch{problem=WorkshopCodec.issue(error,doc.text)}
    }
    @discardableResult func change(_ edit:(inout ComponentPackage)throws->Void)->Bool{
        do{
            guard let authority else{throw HostError.unavailable("组件不存在，请重开工作台")}
            var p=try WorkshopCodec.decode(doc)
            try authority.checkDeclaration(p)
            try edit(&p)
            let next=try WorkshopCodec.encode(p)
            let (checked,newPlan)=try validated(next)
            checkpoint();doc=next;package=checked;plan=newPlan;problem=nil;action="已更新预览，尚未保存。";return true
        }catch{action="未应用修改："+error.localizedDescription;return false}
    }
    private func beginConfirmation(){
        approvedSnapshot=nil
        do{
            let (next,_)=try validated(doc)
            cleanupMessage=store.package(for:componentID).flatMap{WorkshopWorkPrivacy.warning(before:$0,after:next)}
            approvedSnapshot=doc;confirm=true
        }catch{
            problem=WorkshopCodec.issue(error,doc.text);action=error.localizedDescription;Task{await persist()}
            AppEditorFeedback.failure(reduce)
        }
    }
    func commit(){
        guard !busy else{return}
        // Validate and capture the exact confirmed bytes before suspension.
        guard let snapshot=approvedSnapshot,snapshot==doc,let authority else{
            approvedSnapshot=nil;action="草稿已变化，请重新校验及确认保存";AppEditorFeedback.failure(reduce);return
        }
        approvedSnapshot=nil
        do{
            let (p,_)=try validated(snapshot)
            draftAttempt=UUID();committing=true
            Task{
                defer{committing=false}
                do{
                    try await store.replaceWorkshopPackage(p,authority:authority,clearDraft:true)
                    guard let updated=store.package(for:componentID),ownerStillPresent(authority) else{throw HostError.unavailable("保存后未找到组件")}
                    let updatedAuthority=try WorkshopSaveAuthority(package:updated,instanceID:authority.instanceID)
                    base=updated.version;baseDeclarationSHA=updatedAuthority.baseDeclarationSHA
                    initial=try WorkshopCodec.encode(updated);doc=initial;undo=[];draftWriteBlocked=false;check()
                    AppEditorFeedback.success(reduce);saved=true
                }catch{
                    action=error.localizedDescription;problem=WorkshopCodec.issue(error,doc.text)
                    committing=false;await persist();AppEditorFeedback.failure(reduce)
                }
            }
        }catch{action=error.localizedDescription;problem=WorkshopCodec.issue(error,doc.text);Task{await persist()};AppEditorFeedback.failure(reduce)}
    }

}



private func moduleIcon(_ kind:ModuleKind)->String{
    switch kind {
    case .title:return "textformat.size"
    case .text:return "text.alignleft"
    case .symbol:return "star.fill"
    case .image:return "photo"
    case .divider:return "minus"
    case .space:return "arrow.up.and.down"
    case .linearProgress:return "chart.bar.fill"
    case .ringProgress:return "chart.pie"
    case .date:return "calendar"
    case .weekday:return "calendar.day.timeline.left"
    case .clock:return "clock"
    case .monthGrid:return "calendar"
    case .weekStrip:return "calendar.day.timeline.left"
    case .monthDots:return "circle.grid.3x3.fill"
    case .sparkline:return "chart.line.uptrend.xyaxis"
    case .barChart:return "chart.bar.xaxis"
    case .offDutyCountdown:return "figure.walk"
    case .earnedToday:return "yensign.circle"
    case .countdown:return "timer"
    }
}
private func moduleDescription(_ kind:ModuleKind)->String{
    switch kind{
    case .title,.text:return "固定文字或声明参数"
    case .symbol:return "内置精选 SF Symbols"
    case .image:return "内置示例图；点图像模块更换本地PNG/JPEG"
    case .divider:return "布局分隔线"
    case .space:return "布局留白"
    case .linearProgress,.ringProgress:return "输入 0–100% · 可绑定数字"
    case .date,.weekday:return "设备本地日期，系统刷新"
    case .clock:return "组件刷新时刻，非连续时钟"
    case .monthGrid:return "本地整月日历，突出今天 · 不读取日程"
    case .weekStrip:return "本地本周七天 · 随设备周首排列"
    case .monthDots:return "以圆点显示本月日期进度，不是打卡记录"
    case .sparkline:return "趋势折线 · 1–31 个手填数字"
    case .barChart:return "正负柱图 · 1–31 个手填数字，含零基线"
    case .offDutyCountdown:return "本机班表 · 今日上下班与休息；无需日历权限"
    case .earnedToday:return "当日工资估算 · 组件月薪和当月实际工作日；不读取银行"
    case .countdown:return "设定目标日期 · 系统倒计时"
    }
}
/// Only show catalog roles and scenes. The old animal art remains readable
/// for backward compatibility but is never used as an AI-character fallback.
@MainActor private enum AICompanionThumbnails{
    static let cache:NSCache<NSString,UIImage> = {let cache=NSCache<NSString,UIImage>();cache.countLimit=24;cache.totalCostLimit=4*1_048_576;return cache}()
    static func image(_ character:AICompanionCharacter,_ scene:AICompanionScene)->UIImage?{
        guard AICompanionAssetCatalog.status(character:character,scene:scene) == .ready else{return nil}
        let key=(character.id+"/"+scene.rawValue) as NSString
        if let image=cache.object(forKey:key){return image}
        guard let bytes=AICompanionAssetCatalog.posterData(character:character,scene:scene),
              let source=CGImageSourceCreateWithData(bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:128,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
        let image=UIImage(cgImage:cg);cache.setObject(image,forKey:key,cost:cg.bytesPerRow*cg.height);return image
    }
}

private struct AICompanionShelfPage:View{
    @State private var query=""
    var replacing=false
    let converting:Bool
    let full:Bool
    var locked=false
    let select:(Data)->String?
    var body:some View{
        List{AICompanionShelfView(query:query,replacing:replacing,converting:converting,full:full,locked:locked,select:select)}
            .navigationTitle("AI 角色素材").navigationBarTitleDisplayMode(.inline)
            .searchable(text:$query,prompt:"搜索角色，如：GPT、Claude")
    }
}
private struct AICompanionShelfView:View{
    let query:String
    var replacing=false
    let converting:Bool
    let full:Bool
    var locked=false
    let select:(Data)->String?
    @State private var scene=AICompanionScene.idle
    @State private var gptAction="01"
    @State private var pending:AICompanionCharacter?
    @State private var errorText:String?

    private var visible:[AICompanionCharacter]{
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return AICompanionAppCatalog.characters.filter{character in
            q.isEmpty || [character.title,character.id].contains{$0.localizedCaseInsensitiveContains(q)}
        }
    }
    private func apply(_ character:AICompanionCharacter){
        guard AICompanionAssetCatalog.status(character:character,scene:scene) == .ready,
              let bytes=AICompanionAssetCatalog.posterData(character:character,scene:scene) else{
            errorText="该角色的此场景素材尚未导入或未通过校验。";return
        }
        do{try SchemaValidator.image(bytes);errorText=select(bytes)}catch{errorText=error.localizedDescription}
    }
    private var controlsSection:some View{
        Section{
            Picker("场景",selection:$scene){ForEach(AICompanionAppCatalog.scenes,id:\.self){s in Text(s.title).tag(s)}}
                .pickerStyle(.menu)
                .onChange(of:scene){_,_ in pending=nil;errorText=nil}
                .confirmationDialog("转为可组装布局？",isPresented:Binding(get:{pending != nil},set:{if !$0{pending=nil}}),titleVisibility:.visible,presenting:pending){c in
                    Button("转换并添加"+c.title){apply(c);pending=nil}
                    Button("取消",role:.cancel){pending=nil}
                }message:{_ in Text("会保留可用文字、原海报和参数。雨窗动效不会保留在组合里。转换后会先预览，可以撤销，保存前不改原件。")}
            if let errorText{Label(errorText,systemImage:"exclamationmark.triangle").foregroundStyle(.orange).font(.footnote)}
            if full{Text("组件已满 12 个模块。返回后可编辑现有图片以替换素材，或先移除一个模块。").font(.footnote).foregroundStyle(.secondary)}
            if locked{Text("当前精选场景的模块数量固定。可在外观中选择 AI 角色，或先切换通用布局再添加独立图像。").font(.footnote).foregroundStyle(.secondary)}
        }footer:{
            Text(replacing ? "只有已验收的真实 2D 画面能替换当前图像，点「应用」生效。":"只有已验收的真实 2D 静帧能作为独立图像模块添加。未导入场景不使用其他角色或旧动物占位；动画由组件的 AI 角色外观管理。")
        }
    }
    @ViewBuilder private var gptSection:some View{
        if visible.contains(.gptDragon){
            Section{
                let ready:Set<String> = AICompanionAppCatalog.gptDayReadyIDs()
                Text(AICompanionAppCatalog.readiness(.gptDragon)).font(.caption).foregroundStyle(.secondary)
                if !ready.isEmpty{
                    let selected:String = ready.contains(gptAction) ? gptAction:(ready.sorted().first ?? "01")
                    Picker("选择动作",selection:Binding(get:{selected},set:{gptAction=$0})){
                        ForEach(AICompanionAppCatalog.gptDayIDs.filter{ready.contains($0)},id:\.self){id in
                            Text(AICompanionAppCatalog.gptDayTitle(id)).tag(id)
                        }
                    }.pickerStyle(.menu).accessibilityIdentifier("workshop.gptDayAction")
                    if let clip=GPTDaySceneAssets.clip(selected),let data=clip.posterData(),let image=UIImage(data:data){
                        HStack(spacing:12){
                            Image(uiImage:image).resizable().scaledToFit().frame(width:72,height:72)
                            VStack(alignment:.leading,spacing:4){
                                Text(AICompanionAppCatalog.gptDayTitle(selected)).font(.subheadline.weight(.medium))
                                Text("已校验的真实静帧 · 仅预览").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }.frame(minHeight:76)
                            .accessibilityElement(children:.combine)
                            .accessibilityIdentifier("workshop.gptDayAction."+selected)
                    }else{
                        Text("当前动作静帧不可用").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }header:{
                Text("GPT 龙娘 · 工作与生活动作")
            }footer:{
                Text("仅供本人本机预览，不嵌入可分享的组件包。完整动画请在工作组件的外观内预览；自动班表不受此选择影响。")
            }
        }
    }
    private var coarseCharacters:[AICompanionCharacter]{
        visible.filter{character in
            character != .gptDragon || AICompanionAssetCatalog.status(character:character,scene:scene) == .ready
        }
    }
    private func readyCoarseRow(_ character:AICompanionCharacter,status:AICompanionAssetStatus,image:UIImage)->some View{
        let label=character.title+"、"+scene.title+"、"+status.title
        let hint=replacing ? "只替换当前图像":"作为图像模块添加"
        let identifier="workshop.character."+scene.rawValue+"."+character.id
        let row=HStack(spacing:12){
            Image(uiImage:image).resizable().scaledToFit().frame(width:62,height:62)
            VStack(alignment:.leading,spacing:4){
                Text(character.title).font(.subheadline.weight(.medium))
                Text(status.title).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName:"plus.circle").foregroundStyle(.teal)
        }.frame(minHeight:66).contentShape(Rectangle())
        return Button(action:{
            if converting{pending=character}else{apply(character)}
        },label:{row})
            .buttonStyle(AppEditorPressStyle())
            .disabled(full || locked)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityIdentifier(identifier)
    }
    private func pendingCoarseRow(_ character:AICompanionCharacter,status:AICompanionAssetStatus)->some View{
        let identifier="workshop.character.pending."+scene.rawValue+"."+character.id
        let detail=status == .ready ? "素材暂不可用":status.title
        return HStack{
            VStack(alignment:.leading,spacing:4){
                Text(character.title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("不可添加").font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical,5)
            .accessibilityElement(children:.combine)
            .accessibilityIdentifier(identifier)
    }
    @ViewBuilder private func coarseRow(_ character:AICompanionCharacter)->some View{
        let status=AICompanionAssetCatalog.status(character:character,scene:scene)
        if status == .ready,let image=AICompanionThumbnails.image(character,scene){
            readyCoarseRow(character,status:status,image:image)
        }else{
            pendingCoarseRow(character,status:status)
        }
    }
    @ViewBuilder private var coarseSection:some View{
        if visible.isEmpty{
            Section{Text("没有匹配的角色，请清除搜索试试。").font(.footnote).foregroundStyle(.secondary)}
        }else if !coarseCharacters.isEmpty{
            Section("角色 · "+scene.title){
                ForEach(coarseCharacters,id:\.id){character in
                    coarseRow(character)
                }
            }
        }
    }
    var body:some View{
        controlsSection
        gptSection
        coarseSection
    }
}

/// A photo is accepted only from the user's explicit Files picker. A bounded,
/// decoded export omits metadata; never stores or follows the URL.
private enum WorkshopLocalPhoto{
    static func load(_ url:URL)throws->Data{
        let permitted=url.startAccessingSecurityScopedResource()
        defer{if permitted{url.stopAccessingSecurityScopedResource()}}
        let values=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        let maxInput=20*1_048_576
        guard values.isRegularFile==true,values.isSymbolicLink != true,(values.fileSize ?? 0)<=maxInput else{throw HostError.invalid("请选择不超过20MiB的普通本地图片文件")}
        let handle=try FileHandle(forReadingFrom:url);defer{try? handle.close()}
        var input=Data()
        while input.count<=maxInput{
            guard let chunk=try handle.read(upToCount:min(65536,maxInput+1-input.count)),!chunk.isEmpty else{break}
            input.append(chunk)
        }
        guard input.count<=maxInput,
              let source=CGImageSourceCreateWithData(input as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source)==1,
              let type=CGImageSourceGetType(source) as String?,
              [UTType.png.identifier,UTType.jpeg.identifier].contains(type),
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,let h=(properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              w>0,h>0,w<=12000,h<=12000,Int64(w)*Int64(h)<=40_000_000,
              let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:600,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{throw PackageImportError.badPoster}
        // Encode decoded pixels rather than copying EXIF, GPS, or other metadata.
        let png=NSMutableData()
        if let dest=CGImageDestinationCreateWithData(png as CFMutableData,UTType.png.identifier as CFString,1,nil){
            CGImageDestinationAddImage(dest,cg,nil)
            if CGImageDestinationFinalize(dest), (try? SchemaValidator.image(png as Data)) != nil{return png as Data}
        }
        for quality in [0.85,0.70,0.55,0.35]{
            let output=NSMutableData()
            guard let dest=CGImageDestinationCreateWithData(output as CFMutableData,UTType.jpeg.identifier as CFString,1,nil) else{continue}
            CGImageDestinationAddImage(dest,cg,[kCGImageDestinationLossyCompressionQuality:quality] as CFDictionary)
            if CGImageDestinationFinalize(dest),(try? SchemaValidator.image(output as Data)) != nil{return output as Data}
        }
        throw HostError.invalid("图片压缩后仍超过1MiB")
    }
}
private struct WorkshopModuleEditor:View{
    @Environment(\.dismiss) private var dismiss
    @State var module:ModuleSpec
    let parameters:[ParameterDefinition]
    // nil is success; an error keeps the sheet and draft intact.
    let save:(ModuleSpec)->String?
    @State private var pickImage=false
    @State private var pickCharacter=false
    @State private var seriesDraft:String?
    @State private var errorText:String?
    private func suitableParameter(_ d:ParameterDefinition,_ path:WritableKeyPath<ModuleSpec,BindingSpec?>,_ type:ParameterType)->Bool{
        guard d.type==type else{return false}
        let value=d.defaultValue
        if path == \.caption {return value.text.map{SchemaValidator.cleanText($0,max:48,bytes:256)} ?? false}
        if path == \.tint {return value.text.map(SchemaValidator.hex) ?? false}
        switch module.kind{
        case .title:return !d.allowsGlobal && (value.text.map{SchemaValidator.cleanText($0,max:80)} ?? false)
        case .text:return value.text.map{SchemaValidator.cleanText($0,max:120)} ?? false
        case .linearProgress,.ringProgress:return value.number.map{(0...1).contains($0)} ?? false
        case .countdown:return value.text.flatMap(CompositionClock.target) != nil
        default:return true
        }
    }
    private func valueString(_ path:WritableKeyPath<ModuleSpec,BindingSpec?>)->Binding<String>{
        Binding(get:{module[keyPath:path]?.fallback.text ?? ""},set:{text in
            var b=module[keyPath:path] ?? BindingSpec(parameterID:nil,fallback:.string(""))
            b.fallback.text=text;module[keyPath:path]=b
        })
    }
    private func bindID(_ path:WritableKeyPath<ModuleSpec,BindingSpec?>,_ type:ParameterType,_ label:String)->some View{
        Picker(label,selection:Binding<String?>(get:{module[keyPath:path]?.parameterID},set:{id in
            guard var b=module[keyPath:path] else{return}
            b.parameterID=id
            // On selecting a declared parameter, use its typed default as
            // safe fallback too. Instance/component/global overrides still resolve.
            if let id,let def=parameters.first(where:{$0.id==id}){b.fallback=def.defaultValue}
            module[keyPath:path]=b
        })){
            Text("固定值").tag(String?.none)
            ForEach(parameters.filter{suitableParameter($0,path,type)}){d in Text(d.label).tag(Optional(d.id))}
        }
    }
    private var captionEditor:some View{
        Section("可选说明"){
            Toggle("显示说明",isOn:Binding(get:{module.caption != nil},set:{on in module.caption=on ? .init(parameterID:nil,fallback:.string("说明")):nil}))
            if module.caption != nil{
                bindID(\.caption,.text,"说明来源")
                TextField("说明文字（手填）",text:valueString(\.caption)).disabled(module.caption?.parameterID != nil)
            }
        }
    }
    private var seriesText:Binding<String>{
        Binding(get:{seriesDraft ?? WorkshopSeriesInput.display(module.samples ?? [])},set:{seriesDraft=$0;errorText=nil})
    }
    private var seriesEditor:some View{
        Section("手填数列"){
            TextField("例：2, -1, 0, 4",text:seriesText,axis:.vertical)
                .font(.body.monospacedDigit()).lineLimit(2...5).keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled().accessibilityLabel("图表数列").accessibilityIdentifier("workshop.series")
            if let numbers=try? WorkshopSeriesInput.parse(seriesText.wrappedValue),let lo=numbers.min(),let hi=numbers.max(){
                Text("\(numbers.count) 个点 · 范围 \(WorkshopSeriesInput.display([lo])) 至 \(WorkshopSeriesInput.display([hi]))").font(.caption).foregroundStyle(.secondary)
            }else{
                Text("数列暂不能应用，请检查空项或非数字。").font(.caption).foregroundStyle(.orange)
            }
            Text("按输入次序绘制。逗号、空格或换行分隔，最多 31 项。只保存在本组件；不会自动采集。").font(.footnote).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private var content:some View{
        switch module.kind{
        case .title,.text:
            Section("显示文字"){
                bindID(\.value,.text,"内容来源")
                TextField("输入文字",text:valueString(\.value),axis:.vertical).lineLimit(1...3).disabled(module.value?.parameterID != nil)
            }
        case .symbol:
            Section("系统符号"){
                LazyVGrid(columns:[GridItem(.adaptive(minimum:54))],spacing:10){
                    ForEach(ModuleSpec.allowedSymbols,id:\.self){name in
                        Button{
                            module.value=BindingSpec(parameterID:nil,fallback:.string(name))
                        }label:{
                            Image(systemName:name).font(.title3).frame(width:48,height:48)
                                .foregroundStyle(module.value?.fallback.text==name ? Color.teal:Color.primary)
                                .background(module.value?.fallback.text==name ? Color.teal.opacity(0.14):Color.clear,in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(.plain).accessibilityLabel(name)
                    }
                }.padding(.vertical,4)
            }
        case .image:
            Section("本地图片"){
                if let bytes=module.image,let image=UIImage(data:bytes){Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:164).frame(maxWidth:.infinity)}
                Button{pickCharacter=true}label:{Label("从 AI 角色素材库替换",systemImage:"person.crop.rectangle")}.buttonStyle(.glass)
                Button{pickImage=true}label:{Label("选择 PNG/JPEG 图片",systemImage:"photo.badge.plus")}.buttonStyle(.glass)
                Text("仅导入选中的单张图片，将缩短到600px及1MiB以内并去除元数据；大图可能转成JPEG。").font(.caption).foregroundStyle(.secondary)
            }
        case .linearProgress,.ringProgress:
            Section("进度"){
                bindID(\.value,.number,"进度来源")
                let percent=Binding<Double>(get:{(module.value?.fallback.number ?? 0)*100},set:{n in
                    var b=module.value ?? BindingSpec(parameterID:nil,fallback:.numeric(0));b.fallback = .numeric(n/100);module.value=b
                })
                Text("\(Int(max(0,min(100,percent.wrappedValue))))%").font(.title2.monospacedDigit())
                Slider(value:percent,in:0...100,step:1).disabled(module.value?.parameterID != nil)
                Text("手填完成比例，不读取消费、任务或健康记录。").font(.caption).foregroundStyle(.secondary)
            }
            captionEditor
        case .countdown:
            Section("目标日期"){
                bindID(\.value,.text,"时间来源")
                DatePicker("目标日期",selection:Binding(get:{CompositionClock.target(module.value?.fallback.text ?? "") ?? Date()},set:{date in var b=module.value ?? BindingSpec(parameterID:nil,fallback:.string(""));b.fallback = .string(CompositionClock.utcString(date));module.value=b}),displayedComponents:[.date,.hourAndMinute]).disabled(module.value?.parameterID != nil)
                Text("系统时间计算倒计时。绑定的文本必须是UTC ISO8601时间；不读取系统日历。").font(.caption).foregroundStyle(.secondary)
            }
            captionEditor
        case .sparkline,.barChart:
            seriesEditor
            captionEditor
        case .offDutyCountdown,.earnedToday:
            Section("数据来源"){
                Label("班表与时间使用北京时间",systemImage:"calendar")
                Text(module.kind == .earnedToday ? "在参数中心设置该组件的工资。未填写时显示未设置；金额为估算，不是实际入账。" : "先在参数中心 → 通用设置班表，也可为单个组件设置不同班表。节假日与调班按已收录年份计算。")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("工作台预览不读取组件私有数据；保存后在组件详情查看。").font(.footnote).foregroundStyle(.secondary)
            }
        case .monthGrid,.weekStrip,.monthDots:
            Section("日期来源"){
                Label("使用设备当地日期",systemImage:"calendar").font(.subheadline)
                Text(moduleDescription(module.kind)+"。不需日历或提醒事项权限；在桌面的刷新时间由 iOS 决定。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        case .date,.weekday,.clock:
            Section("时间来源"){Text(module.kind == .clock ? "组件刷新时的本地时间":"设备本地日期").foregroundStyle(.secondary);Text("桌面实际更新由系统组件机制决定。").font(.caption)}
        case .divider,.space:
            Section("布局辅助"){Text("不包含数据或行为").foregroundStyle(.secondary)}
        }
    }
    var body:some View{
        NavigationStack{
            Form{
                content
                if let natural=module.kind.defaultCellAlignment {
                    Section {
                        Picker("单元格对齐",selection:Binding(get:{module.alignment ?? natural},set:{module.alignment = $0 == natural ? nil:$0})){
                            ForEach(ModuleAlignment.allCases,id:\.self){a in Text(a.label).tag(a)}
                        }.pickerStyle(.segmented).accessibilityIdentifier("workshop.cell.alignment")
                        WorkshopAlignmentSample(module:module)
                    } header:{Text("单元格对齐")} footer:{Text("只调整本模块在自己这一格里的位置，不移动其他模块。预览使用模块默认值。")}
                }
                Section("样式"){
                    Picker("大小",selection:$module.scale){ForEach([ModuleScale.small,.medium,.large],id:\.rawValue){Text($0.label).tag($0)}}
                    if module.kind != .image && module.kind != .space{
                        Toggle("独立颜色",isOn:Binding(get:{module.tint != nil},set:{on in module.tint=on ? .init(parameterID:nil,fallback:.hexColor("#36746D")):nil}))
                        if module.tint != nil{
                            bindID(\.tint,.color,"颜色来源")
                            HStack{
                                ForEach(["#36746D","#365E82","#76446E","#AA673F","#F4F0EA"],id:\.self){hex in
                                    Button{module.tint=BindingSpec(parameterID:nil,fallback:.hexColor(hex))}label:{Circle().fill(ThemeColor.color(hex)).frame(width:34,height:34).overlay{Circle().strokeBorder(.primary.opacity(0.18),lineWidth:1)}}.buttonStyle(.plain).accessibilityLabel(hex)
                                }
                            }.disabled(module.tint?.parameterID != nil)
                            TextField("#RRGGBB",text:valueString(\.tint)).autocorrectionDisabled().textInputAutocapitalization(.characters).disabled(module.tint?.parameterID != nil)
                        }
                    }
                }
                if let errorText{Section{Label(errorText,systemImage:"exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)}}
            }.navigationTitle(module.kind.label).navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("应用"){
                    do{
                        if module.kind == .sparkline || module.kind == .barChart {
                            module.samples=try WorkshopSeriesInput.parse(seriesText.wrappedValue)
                        }
                        for binding in [module.value,module.caption,module.tint].compactMap({$0}){try SchemaValidator.value(binding.fallback)}
                        try SchemaValidator.image(module.image)
                        if [.linearProgress,.ringProgress].contains(module.kind),let n=module.value?.fallback.number,!(0...1).contains(n){throw HostError.invalid("进度必须在0至100%之间")}
                        if module.kind == .countdown,CompositionClock.target(module.value?.fallback.text ?? "") == nil{throw HostError.invalid("目标日期必须为UTC ISO8601")}
                        errorText=save(module)
                    }catch{errorText=error.localizedDescription}
                }}
            }
            .sheet(isPresented:$pickCharacter){
                NavigationStack{
                    AICompanionShelfPage(replacing:true,converting:false,full:false){bytes in
                        module.image=bytes;pickCharacter=false;errorText=nil;return nil
                    }.toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){pickCharacter=false}}}
                }
            }
            .fileImporter(isPresented:$pickImage,allowedContentTypes:[.png,.jpeg]){result in
                do{module.image=try WorkshopLocalPhoto.load(result.get());errorText=nil}catch{errorText=error.localizedDescription}
            }
        }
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
