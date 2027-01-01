import Foundation

// Explicit allowlist: the live HostState is never encoded as a backup.
struct ProjectArchive: Codable, Equatable, Sendable {
    enum Scope: String, Codable, Sendable { case project, component }
    enum Privacy: String, Codable, Sendable { case designs, privateLocal }
    struct Item: Codable, Equatable, Sendable {
        let package: ComponentPackage
        let rowID: UUID
        let appearance: ComponentAppearance?
        let personal: Personal?
        struct Personal: Codable, Equatable, Sendable {
            let overrides: [String:ParameterValue]
            let custom: [ParameterDefinition]
            let work: LocalWorkProfile?
            let salary: String?
            let weather: WeatherStation?
            let history: [ComponentVersionRecord]?
            let alias: LegacyComponentIdentity?
        }
    }
    struct Shared: Codable, Equatable, Sendable {
        let values: [String:ParameterValue]
        let registry: [UserGlobalParameter]?
        let work: LocalWorkProfile?
    }
    let format: String
    let version: Int
    let scope: Scope
    let privacy: Privacy
    let items: [Item]
    let shared: Shared?
    static let limit = HostLimits.maxHostStateBytes + 4096

    static func capture(_ state: HostState, only id: UUID?, privacy: Privacy) throws -> Self {
        guard state.singleComponentModel == true else { throw HostError.invalid("请先完成旧组件迁移") }
        try state.validate()
        let rows = state.instances.filter { id == nil || $0.packageID == id }
        guard id == nil || rows.count == 1 else { throw HostError.invalid("组件已变更") }
        let items = try rows.map { row -> Item in
            guard let p = state.package(row.packageID) else { throw HostError.invalid("组件身份缺失") }
            let personal: Item.Personal? = privacy == .privateLocal ?
              .init(overrides:row.overrides, custom:row.customDefinitions, work:state.instanceWorkProfiles?[row.id],
                    salary:state.privateMonthlyPay?[row.id], weather:state.weatherStations?[row.id],
                    history:state.versions?[p.id], alias:state.legacyIdentity?[row.id]) : nil
            return Item(package:p,rowID:row.id,appearance:state.appearances?[row.id],personal:personal)
        }
        return .init(format:"SunWidgetProject",version:1,scope:id == nil ? .project:.component,privacy:privacy,items:items,
                     shared:privacy == .privateLocal && id == nil ? .init(values:state.globalValues,registry:state.userGlobals,work:state.sharedWorkProfile) : nil)
    }
    // Fixed magic + checksum of exact bytes prevents silent truncation/bit-flips. Not authentication.
    private static let magic = Data("SUNWIDGET-BACKUP/1\n".utf8)
    // Only the local vault can hold a recovery-sized private snapshot.
    // Portable files and normal host writes keep the original, smaller budget.
    private static func nodeLimit(privateVault:Bool)->Int {
        privateVault ? HostDiskStore.recoveryNodeLimit : HostDiskStore.writeNodeLimit
    }
    func data() throws -> Data {
        let payload = try WidgetCodec.encoder().encode(self)
        guard payload.count <= Self.limit-Self.magic.count-65 else {throw HostError.invalid("备份超过容量限制")}
        try WidgetCodec.inspectJSON(payload,maxNodes:Self.nodeLimit(privateVault:privacy == .privateLocal))
        return Self.magic + Data(WidgetCodec.sha256(payload).utf8) + Data([10]) + payload
    }
    static func read(_ bytes:Data, localPrivate:Bool) throws -> Self {
        try readForRestore(bytes,localPrivate:localPrivate).archive
    }
    static func readForRestore(_ bytes:Data, localPrivate:Bool) throws -> (archive:Self, needsSelection:Bool) {
        let n=magic.count+65
        guard bytes.count>n, bytes.count<=limit, bytes.starts(with:magic), bytes[n-1]==10 else{throw HostError.invalid("不是支持的备份版本，或文件超过限制")}
        let payload=bytes.subdata(in:n..<bytes.count)
        guard Data(bytes[magic.count..<n-1]) == Data(WidgetCodec.sha256(payload).utf8) else{throw HostError.invalid("文件已损坏，未改动数据")}
        let nodes=try WidgetCodec.inspectJSON(payload,maxNodes:nodeLimit(privateVault:localPrivate))
        let archive=try WidgetCodec.decoder().decode(Self.self,from:payload)
        let oversized=nodes > HostDiskStore.writeNodeLimit
        guard archive.format=="SunWidgetProject",archive.version==1,localPrivate || archive.privacy == .designs,
              !oversized || archive.privacy == .privateLocal,
              (archive.scope == .project || archive.items.count==1),archive.items.count<=HostLimits.maxPackages,
              Set(archive.items.map(\.package.id)).count==archive.items.count,
              Set(archive.items.map(\.rowID)).count==archive.items.count,
              (archive.shared != nil)==(archive.privacy == .privateLocal && archive.scope == .project),
              archive.items.allSatisfy({ ($0.personal != nil)==(archive.privacy == .privateLocal) })
        else{throw HostError.invalid("备份身份、范围、版本或隐私类型不合法")}
        return (archive,oversized && archive.scope == .project)
    }
    // Use the same semantics as a private single-component backup. In
    // particular, a partial restore must not change other widgets' globals.
    func component(_ id:UUID)throws->Self {
        guard privacy == .privateLocal, scope == .project,
              let item=items.first(where:{$0.package.id==id}) else {
            throw HostError.invalid("备份中没有该组件")
        }
        return .init(format:format,version:version,scope:.component,privacy:privacy,items:[item],shared:nil)
    }
    // A deleted desktop ID is deliberately terminal. Single-component files can
    // be explicitly recovered as a NEW independent component without resurrecting it.
    func asNewComponent(in state:HostState)throws->Self{
        guard scope == .component,items.count==1,let item=items.first else{throw HostError.invalid("恢复为副本需要单个组件的备份")}
        var p=item.package;p.id=UUID();p.name=state.availableName(String(p.name.prefix(42))+" · 副本")
        let s=item.personal
        let history=s?.history?.map{entry -> ComponentVersionRecord in
            var old=entry.package;old.id=p.id;return .init(savedAt:entry.savedAt,package:old)
        }
        let copy=s.map{Item.Personal(overrides:$0.overrides,custom:$0.custom,work:$0.work,salary:$0.salary,weather:$0.weather,history:history,alias:nil)}
        let cloned=Item(package:p,rowID:UUID(),appearance:item.appearance,personal:copy)
        return .init(format:format,version:version,scope:scope,privacy:privacy,items:[cloned],shared:nil)
    }
    struct Preview:HostStateEdit {
        let adds: Int, updates: Int
        let source: ProjectArchive
        let baseline: HostState
        func apply(to current:HostState)throws->HostState{
            guard Self.sameInput(baseline,current) else{throw HostError.conflict("本机组件在预览后已改变，请重新预览")}
            return try source.merged(into:current)
        }
        func applying(to current:HostState)throws->HostState{try apply(to:current)}
        private static func sameInput(_ a:HostState,_ b:HostState)->Bool {
            func stable(_ input:HostState)->HostState{
                var s=input
                s.bridgeSent=nil;s.bridgeOutbox=nil;s.pending=nil;s.lastRequest=nil;s.selected=nil
                for k in s.instances.indices{s.instances[k].revision=0}
                return s
            }
            return stable(a)==stable(b)
        }
    }
    func preview(_ state:HostState)throws->Preview{
        _=try merged(into:state)
        let updates=items.filter{state.package($0.package.id) != nil}.count
        return .init(adds:items.count-updates,updates:updates,source:self,baseline:state)
    }
    // Merge only the listed IDs; never remove unrelated local components. The same ID
    // pair must match exactly, name collisions and outstanding tombstones fail closed.
    private func merged(into state:HostState)throws->HostState{
        var next=state
        guard state.singleComponentModel==true else{throw HostError.invalid("工作室尚未完成迁移")}
        if let shared {
            next.globalValues.merge(shared.values){_,backup in backup}
            let imported=shared.registry ?? []
            guard Set(imported.map{$0.key.lowercased()}).count==imported.count else{throw HostError.invalid("全局参数重复")}
            let keys=Set(imported.map{$0.key.lowercased()})
            let all=(next.userGlobals ?? []).filter{!keys.contains($0.key.lowercased())}+imported
            next.userGlobals=all.isEmpty ? nil:all
            next.sharedWorkProfile=shared.work
            // Full private restore explicitly chooses the archived profile,
            // including nil. A later launch must not replace that decision.
            next.sharedWorkDefaultInitialized=true
        }
        for item in items {
            let id=item.package.id, r=item.rowID
            guard next.deletedComponents?[r] == nil, LocalSnapshotBridge.receipt(r)?.deleted != true, BuiltinCatalog.isEditablePair(packageID:id,instanceID:r) else{throw HostError.conflict("组件身份与删除记录或内置保留身份冲突")}
            let pi=next.packages.firstIndex{$0.id==id}, ri=next.instances.firstIndex{$0.id==r}
            guard (pi==nil)==(ri==nil), ri.map({next.instances[$0].packageID==id}) ?? true else{throw HostError.conflict("组件身份冲突，不能替换")}
            var p=item.package
            try SchemaValidator.package(p)
            var row=ri.map{next.instances[$0]} ?? InstanceRecord(id:r,packageID:id,name:p.name,overrides:[:],customDefinitions:[],revision:LocalSnapshotBridge.receipt(r)?.revision ?? 0)
            // Revisions belong to THIS installation's bridge, never imported.
            guard row.revision<999_999 else{throw HostError.conflict("组件修订号已达上限")}
            row.name=p.name
            if let s=item.personal {
                row.overrides=s.overrides;row.customDefinitions=s.custom
                set(&next.privateMonthlyPay,r,s.salary);set(&next.instanceWorkProfiles,r,s.work)
                set(&next.weatherStations,r,s.weather);set(&next.legacyIdentity,r,s.alias)
                set(&next.versions,id,s.history)
            }
            set(&next.appearances,r,item.appearance)
            if let pi,let ri {
                let old=next.packages[pi]
                var content=p;content.version=old.version
                if old != content {
                    guard old.version<999_999 else{throw HostError.conflict("组件版本已达上限")}
                    p.version=max(p.version,old.version+1)
                }else{p.version=max(old.version,p.version)}
                next.packages[pi]=p;next.instances[ri]=row
            }else{next.packages.append(p);next.instances.append(row)}
            if next.pending?.request.instanceID==r {next.pending=nil}
        }
        next.markBridgeChanges(from:state)
        try next.validate()
        guard try WidgetCodec.encoder().encode(next).count<=HostLimits.maxHostStateBytes else{throw HostError.invalid("恢复后本机容量不足")}
        return next
    }
    private func set<T>(_ map:inout [UUID:T]?,_ key:UUID,_ value:T?){
        var v=map ?? [:];v[key]=value;map=v.isEmpty ? nil:v
    }
}

struct BackupVault {
    let root: URL
    static func device()throws->Self{
        guard ProcessIdentity.isHost,let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else{throw HostError.unavailable("仅主 App 可操作备份")}
        return .init(root:base.appendingPathComponent("SunWidgetLocalBackup",isDirectory:true))
    }
    private func location(_ id:UUID)->URL{root.appendingPathComponent(id.uuidString).appendingPathExtension("sbackup")}
    func entries()throws->[UUID] {
        guard FileManager.default.fileExists(atPath:root.path) else{return []}
        try AtomicFiles.directory(root,create:false)
        return try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.creationDateKey]).filter{$0.pathExtension=="sbackup"}.sorted{
            ((timestamp($0)) ?? .distantPast) > ((timestamp($1)) ?? .distantPast)
        }.compactMap{UUID(uuidString:$0.deletingPathExtension().lastPathComponent)}
    }
    private func timestamp(_ url:URL)->Date?{try? url.resourceValues(forKeys:[.creationDateKey]).creationDate}
    func created(_ id:UUID)->Date?{timestamp(location(id))}
    func save(_ bytes:Data)throws->UUID{
        guard bytes.count<=ProjectArchive.limit else{throw HostError.invalid("备份过大")}
        var url=root;try AtomicFiles.directory(url)
        var flags=URLResourceValues();flags.isExcludedFromBackup=true;try url.setResourceValues(flags)
        let existing=try entries()
        let used=try existing.reduce(0){total,id in total+(try location(id).resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)}
        guard existing.count<8,used+bytes.count<=192*1_048_576 else{throw HostError.invalid("本机备份箱已满，请先删除不需保留的旧备份")}
        let id=UUID(),dest=location(id)
        #if os(iOS)
        try bytes.write(to:dest,options:[.atomic,.completeFileProtection])
        #else
        try bytes.write(to:dest,options:.atomic)
        #endif
        do {
            let stored=try read(id)
            guard stored == bytes else {throw HostError.io("备份写入后内容不一致")}
            _=try ProjectArchive.read(stored,localPrivate:true)
            return id
        } catch {
            // Only remove this new, unverified slot. Older backups stay intact.
            try? remove(id)
            throw error
        }
    }
    func read(_ id:UUID)throws->Data{try AtomicFiles.read(location(id),maxBytes:ProjectArchive.limit)}
    func remove(_ id:UUID)throws{try FileManager.default.removeItem(at:location(id))}
}
struct BackupDiagnostic:Encodable {
    let format="SunWidgetDiagnostic/1"
    let components:Int, queued:Int, hostSent:Int, pendingRemovals:Int
    init(_ state:HostState){components=state.packages.count;queued=state.bridgeOutbox?.count ?? 0;hostSent=state.bridgeSent?.count ?? 0;pendingRemovals=state.deletedComponents?.count ?? 0}
}
