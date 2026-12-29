import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let sunBackup = UTType(exportedAs:ProcessIdentity.packageUTI+".backup",conformingTo:.data)
}
private struct BackupDocument:FileDocument{
    static var readableContentTypes:[UTType]{[.sunBackup,.json]}
    let data:Data
    init(_ data:Data){self.data=data}
    init(configuration:ReadConfiguration)throws{throw HostError.invalid("请使用恢复预览打开备份")}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:data)}
}

private struct BackupPreviewPresentation:Identifiable {
    let id=UUID()
    let value:ProjectArchive.Preview
}

// The preview owns its presentation and second confirmation. Navigation actions
// stay in the sheet's safe-area chrome, never inside the host's scrollable form
// or behind its floating Dock. Long lists and large Dynamic Type scroll alone.
@MainActor private struct BackupPreviewSheet:View {
    let preview:ProjectArchive.Preview
    @Binding var busy:Bool
    @Binding var status:String
    let onCancel:()->Void
    let onRestore:()->Void
    @State private var confirmRestore=false

    private var isPrivate:Bool{preview.source.privacy == .privateLocal}
    private var isProject:Bool{preview.source.scope == .project}
    private var impact:String{
        if isPrivate && isProject{return "将恢复所列组件的私密值。同名全局值和共享班表也会影响其他引用它们的组件。不会删除其他组件。"}
        if isPrivate{return "将恢复该组件的定义、外观及私密设置；继承值仍随本机全局配置。不会删除其他组件。"}
        return "只改定义和外观，保留本机已有的个人配置。不会删除其他组件。"
    }
    var body:some View{
        NavigationStack{
            ScrollView{
                VStack(alignment:.leading,spacing:16){
                    Label(isProject ? "全部组件":"单个组件",systemImage:isProject ? "square.stack.3d.up":"square")
                        .font(.headline).accessibilityIdentifier("backup.preview.scope")
                    Text(isPrivate ? "本机私密备份":"设计备份").font(.subheadline).foregroundStyle(.secondary)
                    Text("新增 \(preview.adds) 个 · 已有 \(preview.updates) 个")
                        .font(.title3.weight(.semibold)).accessibilityIdentifier("backup.preview.summary")
                    if !isProject,let item=preview.source.items.first{
                        Text(item.package.name).font(.title2.weight(.medium)).accessibilityIdentifier("backup.preview.component")
                    }
                    Label(impact,systemImage:"info.circle")
                        .font(.subheadline).foregroundStyle(.primary)
                        .accessibilityIdentifier("backup.preview.impact")
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(14).background(.thinMaterial,in:RoundedRectangle(cornerRadius:14))
                    if isProject{
                        Text("包含的组件（\(preview.source.items.count)）").font(.headline)
                        ForEach(preview.source.items,id:\.package.id){item in
                            Label(item.package.name,systemImage:"square").font(.body)
                                .frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }
                    if busy{ProgressView("正在恢复…").frame(maxWidth:.infinity)}
                    if !status.isEmpty{Text(status).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("backup.preview.status")}
                }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
            }.navigationTitle("恢复预览").navigationBarTitleDisplayMode(.inline)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){
                        Button("取消",action:onCancel).disabled(busy).accessibilityIdentifier("backup.preview.cancel")
                    }
                    ToolbarItem(placement:.confirmationAction){
                        Button("恢复…"){confirmRestore=true}.fontWeight(.semibold).tint(.red)
                            .disabled(busy).accessibilityLabel("确认恢复…").accessibilityIdentifier("backup.review")
                    }
                }
        }.presentationDetents([.large]).interactiveDismissDisabled(busy)
            .alert("恢复预览中列出的组件？",isPresented:$confirmRestore){
                Button("应用这份备份",role:.destructive,action:onRestore)
                Button("取消",role:.cancel){}
            }message:{
                Text(impact+" 仅确认后才会写入。")
            }
    }
}

@MainActor struct BackupCenter:View {
    @ObservedObject var store:HostStore
    @State private var selection:UUID?
    @State private var busy=false
    @State private var importing=false
    @State private var exporting=false
    @State private var confirmPrivate=false
    @State private var confirmDelete=false
    @State private var doc:BackupDocument?
    @State private var type:UTType = .sunBackup
    @State private var fileName="SunWidget"
    @State private var preview:BackupPreviewPresentation?
    @State private var recoveryProject:ProjectArchive?
    @State private var status=""
    @State private var ids:[UUID]=[]
    @State private var backupDates:[UUID:Date]=[:]
    @State private var listRequest=UUID()
    @State private var removing:UUID?
    @State private var asCopy=false
    var body:some View{
        Form {
            Section("制作备份"){
                Picker("范围",selection:$selection){
                    Text("全部组件").tag(nil as UUID?)
                    ForEach(store.packages){p in Text(p.name).tag(Optional(p.id))}
                }.accessibilityIdentifier("backup.scope")
                Button("导出设计备份"){exportDesign()}.accessibilityIdentifier("backup.export")
                Button("保存本机私密备份"){confirmPrivate=true}.accessibilityIdentifier("backup.private")
                Text("设计备份包含名称、素材、模板默认值和外观。请先检查自己写入的内容。工资、班表、地区和实际参数值不会导出。").font(.footnote)
            }
            Section("恢复"){
                Toggle("单个组件恢复为新副本",isOn:$asCopy).onChange(of:asCopy){_,_ in preview=nil}
                Button("选择设计备份文件"){preview=nil;importing=true}.accessibilityIdentifier("backup.import")
                ForEach(ids,id:\.self){id in
                    HStack {
                        Button{loadLocal(id)}label:{
                            VStack(alignment:.leading){
                                Text("本机私密备份")
                                if let date=backupDates[id]{Text(date.formatted(date:.abbreviated,time:.standard)).font(.caption)}
                            }
                        }.accessibilityIdentifier("backup.local")
                        Spacer()
                        Button(role:.destructive){removing=id;confirmDelete=true}label:{Image(systemName:"trash")}.buttonStyle(.borderless).accessibilityLabel("删除此备份")
                    }
                }
                Text("先预览，再决定是否恢复。同身份的组件会更新，不在备份中的组件保留。").font(.footnote)
            }
            Section("故障反馈"){
                Button("导出脱敏诊断"){exportDiagnostic()}.accessibilityIdentifier("backup.diagnostic")
                Text("只有组件与发布队列等计数，不包含名称、参数、位置、设备或组件标识。不会自动发送。").font(.footnote)
            }
            if busy{ProgressView()}
            if !status.isEmpty{Text(status).accessibilityIdentifier("backup.status")}
        }.disabled(busy).navigationTitle("备份与恢复").navigationBarTitleDisplayMode(.inline)
        .onAppear{reloadList()}
        .confirmationDialog("保存包含私人设置的本机备份？",isPresented:$confirmPrivate,titleVisibility:.visible){
            Button("仅保存到这台设备"){savePrivate()}
            Button("取消",role:.cancel){}
        }message:{Text("可能包含工资、班表、地区及自定义值。仅保存在 App 内，不进入文件共享或系统备份；不能换机迁移，卸载 App 会丢失。")}
        .sheet(item:$preview,onDismiss:{
            if status=="预览完成，尚未写入"{status="已取消预览，未改动组件"}
        }){session in
            BackupPreviewSheet(preview:session.value,busy:$busy,status:$status,onCancel:{
                guard !busy,preview?.id==session.id else{return}
                preview=nil
            },onRestore:{restore(session)})
        }
        .confirmationDialog("删除这份本机备份？",isPresented:$confirmDelete,titleVisibility:.visible){
            Button("删除备份",role:.destructive){guard let removing else{return};run{try await HostRepository.performFile(BackupDeleteInput(id:removing))}then:{_ in reloadList();preview=nil;status="备份已删除，组件未改动"}}
            Button("取消",role:.cancel){}
        }
        .confirmationDialog("选择要恢复的组件",isPresented:Binding(
            get:{recoveryProject != nil},set:{if !$0{recoveryProject=nil}}
        ),titleVisibility:.visible,presenting:recoveryProject){project in
            ForEach(project.items,id:\.package.id){item in
                Button(item.package.name){loadPreview(.component(project,item.package.id))}
            }
            Button("取消",role:.cancel){}
        }message:{_ in
            Text("这份旧备份超过整库恢复上限。可逐个预览并恢复组件的私密设置，继续使用本机全局值和共享班表。")
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.sunBackup]){result in
            if case .success(let url)=result {
                loadPreview(.external(url))
            }else if case .failure(let e)=result {status=e.localizedDescription}
        }
        .fileExporter(isPresented:$exporting,document:doc,contentType:type,defaultFilename:fileName){result in
            if case .success=result{status="文件已导出"}
            else if case .failure(let e)=result{status=e.localizedDescription}
            doc=nil
        }
    }
    private func run<T:Sendable>(_ work:@escaping @Sendable ()async throws->T,then:@escaping (T)->Void){
        guard !busy else{return};busy=true;status=""
        Task{defer{busy=false};do{let value=try await work();then(value)}catch{status=error.localizedDescription}}
    }
    private func reloadList(){
        let token=UUID();listRequest=token
        Task{do{let list=try await HostRepository.performFile(BackupListInput());guard token==listRequest else{return};ids=list.ids;backupDates=list.dates}
        catch{if token==listRequest{status=error.localizedDescription}}}
    }
    private func exportDesign(){let id=selection;run{let state=try await HostRepository.backupSnapshotAsync();return try await HostRepository.performFile(BackupExportInput(state:state,scope:id,kind:.design))}then:{doc=BackupDocument($0);type = .sunBackup;fileName="SunWidget-设计";exporting=true}}
    private func exportDiagnostic(){run{let state=try await HostRepository.backupSnapshotAsync();return try await HostRepository.performFile(BackupExportInput(state:state,scope:nil,kind:.diagnostic))}then:{doc=BackupDocument($0);type = .json;fileName="SunWidget-诊断";exporting=true}}
    private func savePrivate(){let id=selection;run{let state=try await HostRepository.backupSnapshotAsync();return try await HostRepository.performFile(BackupPrivateInput(state:state,scope:id))}then:{_ in reloadList();status="私密备份已保存到本机"}}
    private func loadLocal(_ id:UUID){loadPreview(.local(id))}
    private func loadPreview(_ source:BackupPreviewInput.Source){
        preview=nil
        let copy=asCopy
        run {
            let state=try await HostRepository.backupSnapshotAsync()
            return try await HostRepository.performFile(BackupPreviewInput(state:state,source:source,asCopy:copy))
        }then:{result in
            switch result {
            case .choose(let archive): recoveryProject=archive
            case .ready(let value): preview=BackupPreviewPresentation(value:value);status="预览完成，尚未写入"
            }
        }
    }
    private func restore(_ session:BackupPreviewPresentation){
        guard !busy,preview?.id==session.id else{return}
        let candidate=session.value
        busy=true;status=""
        Task{defer{busy=false};do{try await store.restoreArchive(candidate);status="已恢复，未删除其他组件";preview=nil}
        catch{status=error.localizedDescription}}
    }
}

// Explicit immutable local file jobs. No callback captures main-actor state on
// the repository worker; actual backup restore still rechecks its baseline in
// the same transaction as before. Export snapshots do not imply delivery.
private struct BackupPreviewInput:HostFileCommand {
    enum Source:Sendable{case external(URL),local(UUID),component(ProjectArchive,UUID)}
    enum Result:Sendable{case ready(ProjectArchive.Preview),choose(ProjectArchive)}
    let state:HostState;let source:Source;let asCopy:Bool
    func execute()throws->Result{
        let archive:ProjectArchive
        switch source{
        case .external(let url):
            let granted=url.startAccessingSecurityScopedResource();defer{if granted{url.stopAccessingSecurityScopedResource()}}
            archive=try ProjectArchive.read(AtomicFiles.read(url,maxBytes:ProjectArchive.limit),localPrivate:false)
        case .local(let id):
            let input=try ProjectArchive.readForRestore(BackupVault.device().read(id),localPrivate:true)
            if input.needsSelection{return .choose(input.archive)}
            archive=input.archive
        case let .component(project,id):archive=try project.component(id)
        }
        return .ready(try (asCopy ? archive.asNewComponent(in:state):archive).preview(state))
    }
}
private struct BackupExportInput:HostFileCommand {
    enum Kind:Sendable{case design,diagnostic}
    let state:HostState;let scope:UUID?;let kind:Kind
    func execute()throws->Data{
        switch kind{
        case .design:return try ProjectArchive.capture(state,only:scope,privacy:.designs).data()
        case .diagnostic:return try WidgetCodec.encoder().encode(BackupDiagnostic(state))
        }
    }
}
private struct BackupPrivateInput:HostFileCommand {
    let state:HostState;let scope:UUID?
    func execute()throws->UUID{try BackupVault.device().save(ProjectArchive.capture(state,only:scope,privacy:.privateLocal).data())}
}
private struct BackupDeleteInput:HostFileCommand {
    let id:UUID
    func execute()throws->Bool{try BackupVault.device().remove(id);return true}
}
private struct BackupListInput:HostFileCommand {
    struct Result:Sendable {let ids:[UUID];let dates:[UUID:Date]}
    func execute()throws->Result{
        let vault=try BackupVault.device(),ids=try vault.entries()
        return .init(ids:ids,dates:Dictionary(uniqueKeysWithValues:ids.compactMap{id in vault.created(id).map{(id,$0)}}))
    }
}
