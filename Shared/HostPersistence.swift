import Foundation
import Darwin
#if os(iOS)
import Security
import WidgetKit
#endif

// Product-specific directories. They do not touch any experimental defaults,
// files, or independently signed app IDs.
enum ProcessIdentity {
    // The same project-owned build settings are expanded into BOTH bundle
    // plists. No runtime identity is accepted from component packages.
    private static func configured(_ key:String, fallback:String)->String {
        guard let value=Bundle.main.object(forInfoDictionaryKey:key) as? String,
              !value.isEmpty,!value.contains("$(") else{return fallback}
        return value
    }
    static let hostBundleID=configured("SunWidgetHostBundleID",fallback:"com.example.sunwidget")
    static let widgetBundleID=hostBundleID+".widget"
    static var isHost:Bool { Bundle.main.bundleIdentifier==hostBundleID }
    static var isWidget:Bool { Bundle.main.bundleIdentifier==widgetBundleID }
    static let widgetKind=configured("SunWidgetWidgetKind",fallback:"com.example.sunwidget.render")
    static let packageUTI=configured("SunWidgetPackageUTI",fallback:"com.example.sunwidget.wpack")
    static let configProbeKind=configured("SunWidgetConfigProbeKind",fallback:"com.example.sunwidget.debug.configFile")
}
// App and widget agree on exact candidate identity and OS. Public builds do
// not enable this capability; simulators do not mutate real descriptors.
enum PersonalGlassDeployment{
    static func receiptKey(_ prefix:String,build:String)->String {
        // Separate formal receipts from every lab build, including recycled version numbers.
        #if DEBUG && SUNWIDGET_GLASS_FORMAL
        return prefix+".formal-v1."+build
        #else
        return prefix+"."+build
        #endif
    }
    static var isThreeKindBuild:Bool{
        #if os(iOS) && DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL) && !targetEnvironment(simulator)
        guard ProcessIdentity.isHost || ProcessIdentity.isWidget else{return false}
        #if SUNWIDGET_GLASS_FORMAL
        return PersonalGlassPolicy.formalIdentity(hostID:ProcessIdentity.hostBundleID,kind:ProcessIdentity.widgetKind,
            uti:ProcessIdentity.packageUTI,processID:Bundle.main.bundleIdentifier ?? "",widget:ProcessIdentity.isWidget,
            build:Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "",
            approval:Bundle.main.object(forInfoDictionaryKey:"SunWidgetFormalGlassApproval") as? String ?? "")
        #else
        return PersonalGlassPolicy.identity(hostID:ProcessIdentity.hostBundleID,kind:ProcessIdentity.widgetKind,
            processID:Bundle.main.bundleIdentifier ?? "",widget:ProcessIdentity.isWidget)
        #endif
        #else
        return false
        #endif
    }
    static var authorized:Bool{
        #if os(iOS) && DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL) && !targetEnvironment(simulator)
        guard ProcessIdentity.isHost || ProcessIdentity.isWidget else{return false}
        return isThreeKindBuild && PersonalGlassPolicy.testedOS(ProcessInfo.processInfo.operatingSystemVersion)
        #else
        return false
        #endif
    }
}

enum AtomicFileReadError:LocalizedError,Equatable{
    case notRegularFile,tooLarge,changed,io
    var errorDescription:String?{
        switch self{
        case .notRegularFile:return "请选择普通文件（空文件或链接不支持）"
        case .tooLarge:return "文件超限"
        case .changed:return "文件读取期间长度变化或与清单不一致，请重试"
        case .io:return "文件读取失败"
        }
    }
}
enum AtomicFiles {
    static func directory(_ url:URL,create:Bool=true)throws {
        if create {try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)}
        let attrs=try url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard attrs.isDirectory==true,attrs.isSymbolicLink != true else{throw HostError.io("目录不可用")}
    }
    static func read(_ url:URL,maxBytes:Int,exact:Int?=nil)throws->Data {
        do{return try readChecked(url,maxBytes:maxBytes,exact:exact)}
        catch let e as AtomicFileReadError{
            if e == .io{throw HostError.io(e.errorDescription ?? "文件读取失败")}
            throw HostError.invalid(e == .tooLarge ? "文件超限":(e.errorDescription ?? "文件无效"))
        }
    }
    static func readChecked(_ url:URL,maxBytes:Int,exact:Int?=nil)throws->Data {
        // Open the inode first; resourceValues(path) followed by open(path)
        // races the host's perfectly legal atomic replacement during a query.
        // NOFOLLOW rejects a substituted final symlink; NONBLOCK never hangs
        // on a FIFO before fstat confirms this is an ordinary file.
        guard url.isFileURL,maxBytes>0,maxBytes<Int.max else{throw AtomicFileReadError.notRegularFile}
        let fd=url.path.withCString{Darwin.open($0,O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)}
        if fd<0{
            let code=errno
            throw [ELOOP,ENOENT,ENOTDIR].contains(code) ? AtomicFileReadError.notRegularFile:AtomicFileReadError.io
        }
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? handle.close()}
        var info=stat()
        guard Darwin.fstat(fd,&info)==0 else{throw AtomicFileReadError.io}
        guard (info.st_mode & mode_t(S_IFMT))==mode_t(S_IFREG),info.st_size>0 else{throw AtomicFileReadError.notRegularFile}
        guard info.st_size<=Int64(maxBytes) else{throw AtomicFileReadError.tooLarge}
        guard exact==nil || Int(info.st_size)==exact else{throw AtomicFileReadError.changed}
        let size=Int(info.st_size)
        var bytes=Data();bytes.reserveCapacity(size)
        while bytes.count<=maxBytes {
            let left=maxBytes+1-bytes.count
            let piece:Data?
            do{piece=try handle.read(upToCount:min(65_536,left))}catch{throw AtomicFileReadError.io}
            guard let chunk=piece,!chunk.isEmpty else{break}
            bytes.append(chunk)
            guard bytes.count<=maxBytes else{throw AtomicFileReadError.tooLarge}
            guard bytes.count<=size else{throw AtomicFileReadError.changed}
        }
        var after=stat()
        // Atomic replacement changes the directory entry, not the already
        // opened inode's content mtime. Detect ordinary in-place modification
        // too, including same-length writes (not a cryptographic snapshot of
        // an actively adversarial file that forges timestamps).
        guard Darwin.fstat(fd,&after)==0,after.st_size==info.st_size,bytes.count==size,
              after.st_dev==info.st_dev,after.st_ino==info.st_ino,
              after.st_mtimespec.tv_sec==info.st_mtimespec.tv_sec,after.st_mtimespec.tv_nsec==info.st_mtimespec.tv_nsec else{
            throw AtomicFileReadError.changed
        }
        return bytes
    }
    static func write(_ data:Data,to url:URL,maxBytes:Int)throws {
        guard !data.isEmpty,data.count<=maxBytes else{throw HostError.invalid("文件超限")}
        // Never take a filename from user text. Callers construct fixed or
        // validated UUID names, and use same-volume atomic replacement.
        try data.write(to:url,options:.atomic)
    }
}
struct StagedPublication:Codable,Equatable,Sendable {
    let request:PublicationRequest
    let data:Data
}

// Host-side attempt status, not a delivery receipt. A missing attempt means
// the host did not observe an invocation; it cannot diagnose why WidgetKit
// did not route it. Only one small record, never raw error text or plan data.
struct PublicationAttempt:Codable,Equatable {
    enum Phase:String,Codable {
        case preparing, relayRequested, bridgeQueued, bridgeFailed, invalidSelection, invalidContent, capacity, conflict, unavailable, storage

        static func failure(_ error:Error)->Self {
            guard let host=error as? HostError else{return .storage}
            switch host {
            case .invalid(let reason):
                if ["组件ID","所选实例不属于该组件，请重新选择"].contains(reason){return .invalidSelection}
                if ["发布计划超过1MiB","发布计划超过4MiB","文件超限","实例版本上限","本地共享队列已满，等待桌面接收","本地共享内容超限"].contains(reason){return .capacity}
                return .invalidContent
            case .conflict:return .conflict
            case .unavailable:return .unavailable
            case .io:return .storage
            }
        }
    }
    let attemptID:UUID
    let instanceID:UUID
    let startedAt:Date
    let updatedAt:Date
    let phase:Phase
    var revision:Int?=nil

    var statusText:String {
        switch phase{
        case .preparing:return "宿主正在准备快照"
        case .bridgeQueued:return "本地共享已发送，等待桌面接收"
        case .bridgeFailed:return "自动更新未完成，请重试或使用系统同步"
        case .relayRequested:return revision.map{"宿主已请求 R\($0) 接力，待桌面收据"} ?? "宿主已请求接力，待桌面收据"
        case .invalidSelection:return "所选组件与实例不匹配，请重新选择"
        case .invalidContent:return "内容或参数未通过发布校验，请检查组件与实例设置"
        case .capacity:return "快照或存储超限，请减少素材后同步"
        case .conflict:return "快照或版本冲突，请重新打开实例再同步"
        case .unavailable:return "实例不存在或宿主不可用，请重新选择"
        case .storage:return "宿主准备或存储失败，请重试"
        }
    }
}
enum HostPublicationDiagnostics {
    private static let key="sunwidget.host.lastPublicationAttempt"
    private static let lock=NSLock()
    static func latest(instanceID:UUID?=nil)->PublicationAttempt?{
        guard ProcessIdentity.isHost else{return nil}
        lock.lock();defer{lock.unlock()}
        guard let data=UserDefaults.standard.data(forKey:key),data.count<=2048,
              let value=try? WidgetCodec.decoder().decode(PublicationAttempt.self,from:data),
              instanceID==nil || value.instanceID==instanceID else{return nil}
        return value
    }
    static func record(_ attempt:PublicationAttempt){
        guard ProcessIdentity.isHost else{return}
        lock.lock();defer{lock.unlock()}
        // Independent instance buttons can overlap. An older attempt must not
        // overwrite the newest attempt when its relay finishes later.
        if let data=UserDefaults.standard.data(forKey:key),data.count<=2048,
           let current=try? WidgetCodec.decoder().decode(PublicationAttempt.self,from:data),
           current.attemptID != attempt.attemptID,current.startedAt>=attempt.startedAt{return}
        if let data=try? WidgetCodec.encoder().encode(attempt),data.count<=2048{
            UserDefaults.standard.set(data,forKey:key)
        }
    }
}
// Device-only app-specific signed access group, experimentally proven with
// synthesized 1MiB payloads. Keep in-transit payloads bounded. Extension
// only consumes exact validated envelopes; replies contain no user values.
struct LocalBridgeEnvelope:Codable,Equatable{
    let instanceID:UUID
    let revision:Int
    let sha256:String
    let data:Data?
    let publicationID:UUID?
    var tombstone:Bool{data==nil}
    func validate()throws{
        guard (1...999_999).contains(revision),WidgetCodec.validSHA(sha256),
              BuiltinCatalog.canPublish(instanceID) else{throw HostError.invalid("本地桥身份")}
        if let data{
            guard let publicationID,(1...HostLimits.publicationBytes).contains(data.count),
                  WidgetCodec.sha256(data)==sha256 else{throw HostError.invalid("本地桥摘要")}
            let plan=try WidgetCodec.decodePlan(data)
            guard plan.instanceID==instanceID,plan.revision==revision,plan.publicationID==publicationID,
                  BuiltinCatalog.isEditablePair(packageID:plan.packageID,instanceID:plan.instanceID) else{throw HostError.invalid("本地桥修订")}
        }else{
            guard !BuiltinCatalog.isReservedInstance(instanceID),publicationID==nil,sha256==WidgetCodec.sha256(Data()) else{throw HostError.invalid("删除墓碑")}
        }
    }
}
struct LocalBridgeReceipt:Codable,Equatable,Sendable {
    let instanceID:UUID
    let revision:Int
    let sha256:String
    let deleted:Bool
    let receivedAt:Date
    func matches(_ envelope:LocalBridgeEnvelope)->Bool{
        instanceID==envelope.instanceID && revision==envelope.revision && sha256==envelope.sha256 && deleted==envelope.tombstone
    }
    func validate()throws{
        guard BuiltinCatalog.canPublish(instanceID),(1...999_999).contains(revision),
              WidgetCodec.validSHA(sha256),receivedAt.timeIntervalSince1970.isFinite,
              !deleted || (!BuiltinCatalog.isReservedInstance(instanceID) && sha256==WidgetCodec.sha256(Data()))
        else{throw HostError.invalid("本地桥回执不合法")}
    }
    // A verified receipt for an actually applied newer revision can retire an
    // older live payload. A deletion requires EXACT deleted revision and hash.
    func consumes(_ envelope:LocalBridgeEnvelope)->Bool{
        matches(envelope) || (instanceID==envelope.instanceID && revision>envelope.revision && !envelope.tombstone)
    }
    func confirmsDeletion(instance:UUID,revision expected:Int,pending:LocalBridgeEnvelope?)->Bool{
        (try? validate()) != nil && instanceID==instance && revision==expected && deleted &&
            (pending == nil || pending.map{ $0.tombstone && (try? $0.validate()) != nil && matches($0) }==true)
    }
    func supersedes(_ previous:LocalBridgeReceipt)->Bool{
        instanceID==previous.instanceID &&
            (revision>previous.revision || (revision==previous.revision && sha256==previous.sha256 && deleted==previous.deleted)) &&
            (!previous.deleted || deleted)
    }
}
// A bounded host-published index: the small directory is neither a deletion
// command nor a receipt. Consumers must still load and verify the exact
// independently signed envelope, commit the deletion and verify files gone.
struct PendingBridgeDeletions:Codable,Equatable{
    static let capacity=512
    static let batchLimit=16
    let revisions:[UUID:Int]
    func validate()throws{
        guard revisions.count<=Self.capacity,revisions.allSatisfy({!BuiltinCatalog.isReservedInstance($0.key) && (1...999_999).contains($0.value)}) else{
            throw HostError.invalid("删除目录不合法")
        }
    }
    var ordered:[UUID]{revisions.keys.sorted{$0.uuidString<$1.uuidString}}
    func batch(after cursor:UUID?)->[UUID]{
        let ids=ordered
        guard let cursor else{return Array(ids.prefix(Self.batchLimit))}
        let start=ids.firstIndex(where:{$0.uuidString>cursor.uuidString}) ?? 0
        return Array((Array(ids[start...])+Array(ids[..<start])).prefix(Self.batchLimit))
    }
    func accepts(_ e:LocalBridgeEnvelope)->Bool{
        (try? e.validate()) != nil && e.tombstone && revisions[e.instanceID]==e.revision
    }
}
enum LocalSnapshotBridge{
    static let queueLimit=12*1_048_576
    private static let catalogFailureKey="sunwidget.host.catalogSendFailed"
    static var catalogSendFailed:Bool{ProcessIdentity.isHost && UserDefaults.standard.bool(forKey:catalogFailureKey)}
    static func recordCatalogFailure(_ failed:Bool){if ProcessIdentity.isHost{UserDefaults.standard.set(failed,forKey:catalogFailureKey)}}
    static var canAttempt:Bool{
        #if os(iOS)
        return group != nil && (ProcessIdentity.isHost || ProcessIdentity.isWidget)
        #else
        return false
        #endif
    }
    #if os(iOS)
    private static var group:String?{
        guard let g=Bundle.main.object(forInfoDictionaryKey:"SunWidgetBridgeAccessGroup") as? String,
          !g.contains("$("),g.hasSuffix("."+ProcessIdentity.hostBundleID+".snapshotbridge") else{return nil}
        return g
    }
    private static var service:String{ProcessIdentity.hostBundleID+".snapshotbridge.v1"}
    private static func query(_ account:String?=nil)throws->[String:Any]{
        guard canAttempt,let group else{throw HostError.unavailable("本地共享授权不可用")}
        var q:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,
           kSecAttrAccessGroup as String:group,kSecAttrSynchronizable as String:false]
        if let account{q[kSecAttrAccount as String]=account};return q
    }
    private static func read<T:Decodable>(_ type:T.Type,_ account:String,max:Int)throws->T?{
        var q=try query(account);q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var result:CFTypeRef?;let status=SecItemCopyMatching(q as CFDictionary,&result)
        if status==errSecItemNotFound{return nil}
        guard status==errSecSuccess else{throw HostError.unavailable("本地共享接收不可用（\(status)）")}
        guard let bytes=result as? Data,bytes.count<=max else{throw HostError.invalid("本地桥数据范围")}
        try WidgetCodec.inspectJSON(bytes,maxNodes:20_000)
        return try WidgetCodec.decoder().decode(T.self,from:bytes)
    }
    private static func store<T:Encodable>(_ value:T,_ account:String,max:Int,planBytes:Int=0)throws{
        let bytes=try WidgetCodec.encoder().encode(value)
        guard bytes.count<=max else{throw HostError.invalid("本地共享内容超限")}
        if account.hasPrefix("plan:"){
            var list=try query();list[kSecReturnAttributes as String]=true;list[kSecMatchLimit as String]=kSecMatchLimitAll
            var result:CFTypeRef?;let status=SecItemCopyMatching(list as CFDictionary,&result)
            guard status==errSecSuccess || status==errSecItemNotFound else{throw HostError.unavailable("共享容量检查失败")}
            var used=0
            for row in result as? [[String:Any]] ?? []{
                guard let name=row[kSecAttrAccount as String] as? String,name.hasPrefix("plan:"),name != account else{continue}
                guard let data=row[kSecAttrGeneric as String] as? Data,let n=Int(String(decoding:data,as:UTF8.self)),
                      (0...HostLimits.publicationBytes).contains(n),n<=queueLimit-used else{throw HostError.invalid("共享待处理容量")}
                used+=n
            }
            guard planBytes<=queueLimit-used else{throw HostError.invalid("本地共享队列已满，等待桌面接收")}
        }
        var q=try query(account)
        let length=Data(String(planBytes).utf8)
        let fields:[String:Any]=[kSecValueData as String:bytes,kSecAttrGeneric as String:length]
        let updated=SecItemUpdate(q as CFDictionary,fields as CFDictionary)
        if updated==errSecSuccess{return}
        guard updated==errSecItemNotFound else{throw HostError.unavailable("本地共享写入不可用（\(updated)）")}
        fields.forEach{q[$0.key]=$0.value};q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status=SecItemAdd(q as CFDictionary,nil)
        guard status==errSecSuccess else{throw HostError.unavailable("本地共享写入不可用（\(status)）")}
    }
    private static func remove(_ account:String)throws{
        let status=SecItemDelete(try query(account) as CFDictionary)
        guard status==errSecSuccess || status==errSecItemNotFound else{throw HostError.unavailable("本地共享清理失败")}
    }
    #endif
    private static func key(_ prefix:String,_ id:UUID)->String{prefix+":"+id.uuidString}
    static func publish(_ e:LocalBridgeEnvelope)throws{
        try e.validate()
        #if os(iOS)
        guard ProcessIdentity.isHost else{throw HostError.unavailable("仅主应用可发送")}
        if let prior=try envelope(e.instanceID){
            guard e.revision>prior.revision || e==prior else{throw HostError.conflict("共享队列修订过期")}
            if prior.tombstone && !e.tombstone{throw HostError.conflict("组件已删除")}
        }
        if let ack=receipt(e.instanceID) {
            guard e.revision>=ack.revision,!(ack.deleted && !e.tombstone) else{throw HostError.conflict("接收修订过期或已删除")}
        }
        try store(e,key("plan",e.instanceID),max:2*HostLimits.publicationBytes,planBytes:e.data?.count ?? 0)
        #else
        throw HostError.unavailable("非iOS共享环境")
        #endif
    }
    static func envelope(_ id:UUID)throws->LocalBridgeEnvelope?{
        #if os(iOS)
        guard let e=try read(LocalBridgeEnvelope.self,key("plan",id),max:2*HostLimits.publicationBytes) else{return nil}
        guard e.instanceID==id else{throw HostError.invalid("本地桥实例")}
        try e.validate();return e
        #else
        return nil
        #endif
    }
    static func acknowledge(_ receipt:LocalBridgeReceipt)throws{
        #if os(iOS)
        guard ProcessIdentity.isWidget else{throw HostError.unavailable("仅扩展可回执")}
        try receipt.validate()
        if let prior=try read(LocalBridgeReceipt.self,key("ack",receipt.instanceID),max:2048){
            try prior.validate()
            guard prior.instanceID==receipt.instanceID else{throw HostError.invalid("本地桥回执身份")}
            // A delayed file relay must never lower, replace or resurrect a real receipt.
            if !receipt.supersedes(prior){return}
        }
        try store(receipt,key("ack",receipt.instanceID),max:2048)
        #endif
    }
    static func receipt(_ id:UUID)->LocalBridgeReceipt?{
        #if os(iOS)
        guard let r=try? read(LocalBridgeReceipt.self,key("ack",id),max:2048),r.instanceID==id,(try? r.validate()) != nil else{return nil};return r
        #else
        return nil
        #endif
    }
    static func cleanupAcknowledged(_ id:UUID)throws{
        #if os(iOS)
        guard ProcessIdentity.isHost,let e=try envelope(id),let r=receipt(id),r.consumes(e) else{return}
        try remove(key("plan",id)) // retain the tiny receipt, never delete another component
        #endif
    }
    static func cleanupDeletionAcknowledged(_ id:UUID,revision:Int)throws{
        #if os(iOS)
        guard ProcessIdentity.isHost,let r=receipt(id) else{throw HostError.unavailable("删除尚无真实回执")}
        let pending=try envelope(id)
        guard r.confirmsDeletion(instance:id,revision:revision,pending:pending) else{
            throw HostError.conflict("删除回执与当前信封不一致")
        }
        if pending != nil{
            try remove(key("plan",id))
            guard try envelope(id)==nil else{throw HostError.io("删除信封仍存在")}
        }
        #else
        throw HostError.unavailable("非iOS共享环境")
        #endif
    }
    @discardableResult static func publishPendingDeletions(_ revisions:[UUID:Int])throws->Bool{
        let pending=PendingBridgeDeletions(revisions:revisions);try pending.validate()
        #if os(iOS)
        guard ProcessIdentity.isHost else{throw HostError.unavailable("仅主应用可发送删除目录")}
        // An unchanged directory does not need another global WidgetKit
        // reload. On upgrade, publishing old pending deletes for the first
        // time wakes any still-configured consumer.
        if let previous=try? read(PendingBridgeDeletions.self,"pending-deletions",max:65_536),previous==pending{return false}
        try store(pending,"pending-deletions",max:65_536)
        return !revisions.isEmpty
        #else
        return false
        #endif
    }
    static func pendingDeletions()throws->PendingBridgeDeletions?{
        #if os(iOS)
        guard ProcessIdentity.isWidget else{throw HostError.unavailable("仅扩展可接收删除目录")}
        guard let pending=try read(PendingBridgeDeletions.self,"pending-deletions",max:65_536) else{return nil}
        try pending.validate();return pending
        #else
        return nil
        #endif
    }
    static func publishCatalog(_ records:[CatalogRecord])throws{
        #if os(iOS)
        guard ProcessIdentity.isHost,records.count<=HostLimits.maxInstances,
              records.allSatisfy({BuiltinCatalog.isEditablePair(packageID:$0.packageID,instanceID:$0.instanceID)}) else{throw HostError.invalid("本地目录容量")}
        try store(records,"catalog",max:65_536)
        #endif
    }
    static func catalog()throws->[CatalogRecord]?{
        #if os(iOS)
        guard let records=try read([CatalogRecord].self,"catalog",max:65_536) else{return nil}
        guard records.count<=HostLimits.maxInstances,Set(records.map(\.instanceID)).count==records.count,
              records.allSatisfy({BuiltinCatalog.isEditablePair(packageID:$0.packageID,instanceID:$0.instanceID) &&
                 SchemaValidator.cleanName($0.packageName,max:48) && SchemaValidator.cleanName($0.instanceName,max:48)}) else{throw HostError.invalid("本地目录不合法")}
        return records
        #else
        return nil
        #endif
    }
    static func requestReloads(){
        #if os(iOS)
        for material in DesktopMaterial.allCases{WidgetCenter.shared.reloadTimelines(ofKind:material.kind(base:ProcessIdentity.widgetKind))}
        #endif
    }
}
// Preserve exactly the configured identity, including a legacy selection.
// No catalog state, last edited component or UI focus participates.
struct WidgetSelectionIdentity:Equatable {
    enum Reason:String {case current, legacyInstance, legacyFallback, missing, malformed, invalidLegacyParent}
    let instanceID:UUID?
    let packageID:UUID?
    let reason:Reason
    static func uuid(_ raw:String?)->UUID?{
        guard let raw,raw.utf8.count==36 else{return nil}
        return UUID(uuidString:raw)
    }
    static func resolve(selected:String?,parent:String?,instance:String?,fallback:String?)->Self {
        let oldParent=selected == nil ? uuid(parent):nil
        if selected==nil,parent != nil,oldParent==nil {
            return .init(instanceID:nil,packageID:nil,reason:.invalidLegacyParent)
        }
        let raw=selected ?? instance ?? fallback?.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let raw else{return .init(instanceID:nil,packageID:oldParent,reason:.missing)}
        guard let id=uuid(raw) else{return .init(instanceID:nil,packageID:oldParent,reason:.malformed)}
        return .init(instanceID:id,packageID:oldParent,reason:selected != nil ? .current:instance != nil ? .legacyInstance:.legacyFallback)
    }
}
// A valid requested UUID survives a failed or not-yet-populated catalog.
// Only its own title may be used. Malformed identifiers are never substituted.
struct WidgetEntityRecovery {
    struct Entry:Equatable,Sendable {let id:String;let title:String}
    struct Lookup:Sendable {let entries:[Entry];let catalogAvailable:Bool;let usedFallback:Bool}
    static func entry(_ r:CatalogRecord)->Entry{
        .init(id:r.instanceID.uuidString,title:r.packageName==r.instanceName ? r.packageName:r.packageName+" · "+r.instanceName)
    }
    static func resolve(_ identifiers:[String],read:()throws->[CatalogRecord])->Lookup{
        let ids=identifiers.compactMap(WidgetSelectionIdentity.uuid)
        guard !ids.isEmpty else{return .init(entries:[],catalogAvailable:false,usedFallback:false)}
        let catalog=try? read()
        let entries=ids.map{id in
            catalog?.first{$0.instanceID==id}.map(entry) ?? .init(id:id.uuidString,title:"待加载组件")
        }
        let missing=ids.contains{id in catalog?.contains{$0.instanceID==id} != true}
        return .init(entries:entries,catalogAvailable:catalog != nil,usedFallback:missing)
    }
}
// Two WidgetKit-requested retries per recovery window, then stop.
// Unscheduled later configuration/App reloads may start a fresh window
// after cooldown; no repeating timers or calls to reloadTimelines here.
// Duplicate requests before the deadline share it and don't burn the budget.
struct WidgetRecoveryWindow:Codable,Equatable {
    enum Reason:String {case configuration,delivery}
    static func reason(selection:WidgetSelectionIdentity.Reason,hasPlan:Bool,hasID:Bool,canSync:Bool,isPreview:Bool=false,deliveryFailed:Bool=false)->Reason?{
        if isPreview{return nil}
        if deliveryFailed && hasID && canSync{return .delivery} // a verified older cache must not suppress bounded recovery
        if hasPlan{return nil} // healthy cached plans keep their ordinary timelines
        if selection == .missing{return .configuration}
        if hasID && canSync{return .delivery}
        return nil // malformed, deleted or mismatched selections never retry
    }
    let requests:Int
    let due:Date?
    let exhaustedAt:Date?
    static let interval:TimeInterval=15*60
    static let cooldown:TimeInterval=60*60
    static func advance(previous:Self?,now:Date,persistedUnreadable:Bool=false)->Self{
        // Absence is a new window. An existing but unreadable record is not.
        if persistedUnreadable{return .init(requests:2,due:nil,exhaustedAt:now)}
        if let p=previous {
            // Invalid persisted state cannot increase or perpetually extend the allowance.
            guard (1...2).contains(p.requests),
                  ((p.due != nil && p.exhaustedAt == nil && p.due!.timeIntervalSince1970.isFinite) ||
                   (p.due == nil && p.exhaustedAt != nil && p.requests == 2 && p.exhaustedAt!.timeIntervalSince1970.isFinite)) else {
                return .init(requests:2,due:nil,exhaustedAt:now)
            }
            if let stop=p.exhaustedAt,now.timeIntervalSince(stop)<cooldown{return p}
            if p.exhaustedAt==nil {
                if let due=p.due,due>now{return p}
                if p.requests>=2{return .init(requests:2,due:nil,exhaustedAt:now)}
                return .init(requests:p.requests+1,due:now.addingTimeInterval(interval),exhaustedAt:nil)
            }
        }
        return .init(requests:1,due:now.addingTimeInterval(interval),exhaustedAt:nil)
    }
}
// A read-only projection of the public WidgetInfo configuration. This is
// deliberately independent of publication receipts, focus, or cache state.
// Only a currently registered WidgetKit configuration for an extant local
// component can justify the "当前使用" badge.
struct ConfiguredDesktopComponent {
    let kind:String
    let selectedID:String?
    let legacyPackageID:String?
    let legacyInstanceID:String?
    let fallbackID:String?

    static func supports(kind:String,baseKind:String,threeKinds:Bool)->Bool {
        let allowed=threeKinds ? DesktopMaterial.allCases.map{$0.kind(base:baseKind)} : [baseKind]
        return allowed.contains(kind)
    }
    func packageID(in state:HostState,baseKind:String,threeKinds:Bool)->UUID? {
        guard Self.supports(kind:kind,baseKind:baseKind,threeKinds:threeKinds) else{return nil}
        let identity=WidgetSelectionIdentity.resolve(selected:selectedID,parent:legacyPackageID,instance:legacyInstanceID,fallback:fallbackID)
        let oldPackage=identity.packageID
        guard let id=identity.instanceID,state.deletedComponents?[id]==nil,
              let row=state.instance(id),state.package(row.packageID) != nil,
              BuiltinCatalog.isEditablePair(packageID:row.packageID,instanceID:id) else{return nil}
        if let oldPackage{
            if BuiltinCatalog.isReservedPackage(oldPackage) || BuiltinCatalog.isReservedInstance(id){
                guard BuiltinCatalog.isEditablePair(packageID:oldPackage,instanceID:id) else{return nil}
            }
            guard oldPackage==row.packageID || oldPackage==state.legacyIdentity?[id]?.packageID else{return nil}
        }
        return row.packageID
    }
}

struct LegacyComponentIdentity:Codable,Equatable,Sendable {
    let packageID:UUID
    let packageName:String
    let instanceName:String
}
struct ComponentVersionRecord:Codable,Equatable,Identifiable,Sendable {
    let savedAt:Date
    let package:ComponentPackage
    var id:Int{package.version}
}
// Local-only registry; it is not part of a package, render plan, bridge catalog or backup export.
struct UserGlobalParameter: Codable, Equatable, Identifiable,Sendable {
    var key:String
    var label:String
    var value:ParameterValue
    var id:String {key}

    func validate() throws {
        guard key.range(of:"^[A-Za-z][A-Za-z0-9_]{0,47}$",options:.regularExpression) != nil,
              !["constructor","prototype","__proto__"].contains(key.lowercased()),
              SchemaValidator.cleanName(label,max:40)
        else {throw HostError.invalid("参数名称不能为空；键须以字母开头，最多 48 个字母、数字或下划线，且不可使用保留键")}
        try SchemaValidator.value(value)
    }
    func matches(_ field:ParameterDefinition)->Bool {
        field.allowsGlobal && field.key==key && field.type==value.type &&
        (try? SchemaValidator.value(value,definition:field)) != nil
    }
}

struct GlobalParameterUsage:Equatable {
    var used=0,overridden=0,unused=0,incompatible=0
    var description:String{
        let parts=[used>0 ? "已关联 · "+String(used)+" 个组件采用" : nil,
                   overridden>0 ? String(overridden)+" 个已有单独设置" : nil,
                   unused>0 ? String(unused)+" 个模板未引用" : nil,
                   incompatible>0 ? String(incompatible)+" 个类型或约束不符" : nil].compactMap{$0}
        return parts.isEmpty ? "未关联组件":parts.joined(separator:" · ")
    }
}

struct HostState:Codable,Equatable,Sendable {
    var schemaVersion:Int=1
    var packages:[ComponentPackage]=[]
    var instances:[InstanceRecord]=[]
    var globalValues:[String:ParameterValue]=[:]
    // Optional to decode every existing local state without a migration rewrite.
    var userGlobals:[UserGlobalParameter]?=nil
    var componentValues:[UUID:[String:ParameterValue]]=[:]
    var sharedWorkProfile:LocalWorkProfile?=nil
    // Optional for legacy decode. A nil profile after this marker is set
    // means the user explicitly cleared/restored it, not a missing default.
    var sharedWorkDefaultInitialized:Bool?=nil
    var instanceWorkProfiles:[UUID:LocalWorkProfile]?=nil
    var privateMonthlyPay:[UUID:String]?=nil
    // Optional fields decode the untouched 0.6 state without data loss.
    var singleComponentModel:Bool?=nil
    var featuredCatalogVersion:Int?=nil
    var legacyIdentity:[UUID:LegacyComponentIdentity]?=nil
    var appearances:[UUID:ComponentAppearance]?=nil
    var weatherStations:[UUID:WeatherStation]?=nil
    var versions:[UUID:[ComponentVersionRecord]]?=nil
    var deletedComponents:[UUID:Int]?=nil
    var bridgeOutbox:Set<UUID>?=nil
    var bridgeSent:[UUID:PublicationReceipt]?=nil
    var selected:UUID?
    var pending:StagedPublication?
    var lastRequest:PublicationReceipt?
    static func initial()->Self {
        let p=WidgetCompiler.example()
        let i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        return .init(packages:[p],instances:[i],selected:i.id)
    }
    func package(_ id:UUID)->ComponentPackage? {packages.first{$0.id==id}}
    func instance(_ id:UUID)->InstanceRecord? {instances.first{$0.id==id}}

    mutating func saveUserGlobal(_ entry:UserGlobalParameter,editing existing:String?=nil)throws {
        try entry.validate()
        var entries=userGlobals ?? []
        if let existing {
            guard let index=entries.firstIndex(where:{$0.key==existing}) else{throw HostError.unavailable("该参数已删除")}
            guard existing==entry.key,entries[index].value.type==entry.value.type else{throw HostError.invalid("已建立的参数键和类型不能更改")}
            entries[index]=entry
        }else{
            guard entries.count<64 else{throw HostError.invalid("自定义全局参数最多 64 项")}
            guard !entries.contains(where:{$0.key.caseInsensitiveCompare(entry.key) == .orderedSame}) else{throw HostError.conflict("该参数键已存在")}
            entries.append(entry)
        }
        userGlobals=entries
    }
    mutating func removeUserGlobal(_ key:String)throws{
        guard var entries=userGlobals,let index=entries.firstIndex(where:{$0.key==key}) else{throw HostError.unavailable("该参数已删除")}
        entries.remove(at:index);userGlobals=entries.isEmpty ? nil:entries
    }
    // Only project into declared opt-in field IDs; arbitrary local keys never enter a plan.
    // Existing ID-specific global values are more specific than a cross-package key.
    func effectiveGlobals(for package:ComponentPackage)->[String:ParameterValue] {
        var projected:[String:ParameterValue]=[:]
        for field in package.parameters where field.allowsGlobal {
            if let legacy=globalValues[field.id]{projected[field.id]=legacy}
            else if let entry=userGlobals?.first(where:{$0.matches(field)}){projected[field.id]=entry.value}
        }
        return projected
    }
    private func referencedIDs(_ package:ComponentPackage)->Set<String>{
        let t=package.template
        var bindings=[t.title,t.metric,t.subtitle,t.footer,t.accent,t.background,t.intensity,t.animated]
        for module in t.composition?.modules ?? []{bindings.append(contentsOf:[module.value,module.caption,module.tint].compactMap{$0})}
        // Composition backgrounds are render inputs too (not merely editor decorations).
        bindings.append(contentsOf:t.composition?.appearance?.gradient ?? [])
        return Set(bindings.compactMap(\.parameterID))
    }
    func usage(of entry:UserGlobalParameter)->GlobalParameterUsage{
        var result=GlobalParameterUsage()
        for package in packages{
            guard let field=package.parameters.first(where:{$0.key==entry.key && $0.allowsGlobal}) else{continue}
            guard entry.matches(field) else{result.incompatible+=1;continue}
            guard referencedIDs(package).contains(field.id) else{result.unused+=1;continue}
            let row=instances.first(where:{$0.packageID==package.id})
            if row?.overrides[field.id] != nil || componentValues[package.id]?[field.id] != nil || globalValues[field.id] != nil{result.overridden+=1}
            else{result.used+=1}
        }
        return result
    }
    private func inheritedRenderValues(_ row:InstanceRecord)->[String:ParameterValue] {
        guard let p=package(row.packageID) else{return [:]}
        let ids=referencedIDs(p)
        return effectiveGlobals(for:p).filter{ids.contains($0.key) && row.overrides[$0.key]==nil && componentValues[p.id]?[$0.key]==nil}
    }
    func validate()throws {
        guard schemaVersion==1,packages.count<=HostLimits.maxPackages,instances.count<=HostLimits.maxInstances,
              Set(packages.map(\.id)).count==packages.count,Set(instances.map(\.id)).count==instances.count,
              instances.allSatisfy({BuiltinCatalog.isEditablePair(packageID:$0.packageID,instanceID:$0.id)})
        else{throw HostError.invalid("本地状态版本、数量或重复ID")}
        let reservedPackages=Set(packages.filter{BuiltinCatalog.isReservedPackage($0.id)}.map(\.id))
        let reservedRows=Set(instances.filter{BuiltinCatalog.isReservedInstance($0.id)}.map(\.id))
        if featuredCatalogVersion == 1{
            guard singleComponentModel==true,
                  reservedPackages==Set(BuiltinCatalog.featuredRecords.map(\.packageID)),
                  reservedRows==Set(BuiltinCatalog.featuredRecords.map(\.instanceID)) else{throw HostError.invalid("内置组件身份不完整")}
        }else{
            guard featuredCatalogVersion==nil,reservedPackages.isEmpty,reservedRows.isEmpty else{throw HostError.invalid("内置组件身份冲突")}
        }
        if singleComponentModel == true {
            guard packages.count==instances.count,
                  Set(instances.map(\.packageID))==Set(packages.map(\.id)),
                  Set(packages.map(\.name)).count==packages.count,
                  instances.allSatisfy({i in package(i.packageID)?.name==i.name}),
                  componentValues.isEmpty else{throw HostError.invalid("单组件身份或旧共享值")}
        }
        for (id,station) in weatherStations ?? [:]{guard instance(id) != nil,station.isValid else{throw HostError.invalid("组件天气站")} }
        for (id,a) in appearances ?? [:]{guard instance(id) != nil else{throw HostError.invalid("孤立外观")};try a.validate()}
        for (id,_) in legacyIdentity ?? [:]{guard instance(id) != nil else{throw HostError.invalid("孤立历史身份")}}
        for (id,r) in versions ?? [:]{
            guard let current=package(id),r.count<=5,Set(r.map(\.id)).count==r.count else{throw HostError.invalid("组件历史")}
            for old in r{guard old.package.id==id,old.package.version<current.version else{throw HostError.invalid("历史版本身份")};try SchemaValidator.package(old.package)}
        }
        guard (bridgeOutbox ?? []).allSatisfy({instance($0) != nil}), (bridgeSent ?? [:]).allSatisfy({instance($0.key) != nil && $0.value.instanceID==$0.key}),
              (deletedComponents ?? [:]).count<=512, (deletedComponents ?? [:]).allSatisfy({!BuiltinCatalog.isReservedInstance($0.key) && instance($0.key)==nil && (1...999_999).contains($0.value)}) else{throw HostError.invalid("删除墓碑")}
        if let profile=sharedWorkProfile{_=try profile.engine()}
        for (id,profile) in instanceWorkProfiles ?? [:]{
            guard let i=instance(id),package(i.packageID)?.template.composition?.modules.contains(where:{$0.kind.isWork})==true else{throw HostError.invalid("无工作模块的实例班表")};_=try profile.engine()
        }
        for (id,amount) in privateMonthlyPay ?? [:]{
            guard let i=instance(id),package(i.packageID)?.template.composition?.modules.contains(where:{$0.kind == .earnedToday})==true else{throw HostError.invalid("无工资模块的实例金额")};_=try MonthlyPay(cny:amount)
        }
        if let entries=userGlobals{
            guard entries.count<=64,Set(entries.map{$0.key.lowercased()}).count==entries.count else{throw HostError.invalid("自定义全局参数重复或超限")}
            for entry in entries{try entry.validate()}
        }
        var declarations:[String:ParameterDefinition]=[:]
        for p in packages{
            try SchemaValidator.package(p)
            for d in p.parameters where d.allowsGlobal{
                if let prior=declarations[d.id] {
                    guard prior.type==d.type,prior.constraint==d.constraint else{throw HostError.conflict("全局参数类型或约束不一致："+d.id)}
                }
                declarations[d.id]=d
            }
            for (id,v) in componentValues[p.id] ?? [:]{
                guard let d=p.parameters.first(where:{$0.id==id}) else{throw HostError.invalid("未知组件参数")}
                try SchemaValidator.value(v,definition:d)
            }
        }
        guard componentValues.keys.allSatisfy({id in packages.contains(where:{$0.id==id})}) else{throw HostError.invalid("孤立组件覆盖")}
        for (id,v) in globalValues{
            guard let d=declarations[id] else{throw HostError.invalid("未声明的全局参数")}
            try SchemaValidator.value(v,definition:d)
        }
        for i in instances{
            guard let p=package(i.packageID),SchemaValidator.cleanName(i.name,max:48),
                  (0...999_999).contains(i.revision),i.customDefinitions.count<=HostLimits.maxCustom,
                  Set(i.customDefinitions.map(\.id)).count==i.customDefinitions.count,
                  Set(i.customDefinitions.map(\.key)).count==i.customDefinitions.count
            else{throw HostError.invalid("实例或自定义参数")}
            for d in i.customDefinitions {try SchemaValidator.definition(d,custom:true)}
            let defs=p.parameters+i.customDefinitions
            guard Set(defs.map(\.id)).count==defs.count else{throw HostError.invalid("实例参数重名")}
            for (key,v) in i.overrides{
                guard let d=defs.first(where:{$0.id==key}) else{throw HostError.invalid("未定义实例覆盖")}
                try SchemaValidator.value(v,definition:d)
            }
        }
        if let selected,instance(selected)==nil{throw HostError.invalid("选中实例已缺失")}
        if let pending {
            let p=try WidgetCodec.decodePlan(pending.data)
            let r=pending.request
            guard let i=instance(r.instanceID),p.instanceID==i.id,p.packageID==i.packageID,
                  p.publicationID==r.publicationID,p.revision==i.revision,p.revision==r.revision,
                  pending.data.count==r.byteCount,WidgetCodec.sha256(pending.data)==r.sha256 else{throw HostError.invalid("待发布快照不一致")}
        }
    }

    // Migrate once in the atomic host-state transaction. Preserve the durable
    // internal ID referenced by already placed widgets, and parameter precedence.
    @discardableResult mutating func migrateSingleComponents()throws->Bool{
        guard singleComponentModel != true else{return false}
        var nextPackages:[ComponentPackage]=[],nextInstances:[InstanceRecord]=[]
        var aliases=legacyIdentity ?? [:],used=Set<String>()
        func unique(_ base:String)->String{
            let safe=String(base.prefix(48));if used.insert(safe).inserted{return safe}
            var n=2
            while true{let suffix=" · "+String(n),candidate=String(base.prefix(max(1,48-suffix.count)))+suffix
                if used.insert(candidate).inserted{return candidate};n+=1}
        }
        for original in packages{
            let rows=instances.filter{$0.packageID==original.id}
            let sources=rows.isEmpty ? [InstanceRecord(id:UUID(),packageID:original.id,name:original.name,overrides:[:],customDefinitions:[],revision:0)]:rows
            for (offset,old) in sources.enumerated(){
                var p=original;var i=old
                aliases[old.id]=LegacyComponentIdentity(packageID:original.id,packageName:original.name,instanceName:old.name)
                if offset>0{p.id=UUID();i.packageID=p.id}
                let name=unique(original.name==old.name ? original.name:original.name+" · "+old.name)
                p.name=name;i.name=name
                var vals=componentValues[original.id] ?? [:]
                vals.merge(old.overrides,uniquingKeysWith:{_,rhs in rhs});i.overrides=vals
                nextPackages.append(p);nextInstances.append(i)
            }
        }
        packages=nextPackages;instances=nextInstances;componentValues=[:];legacyIdentity=aliases.isEmpty ? nil:aliases;singleComponentModel=true
        if let selected,instance(selected)==nil{self.selected=instances.first?.id}
        pending=nil // old staged package ID/name is no longer current; existing receipts stay.
        bridgeOutbox=Set(instances.map(\.id))
        try validate();return true
    }
    /// One atomic migration. Older editable copies retain their original IDs,
    /// names and private settings. The three legacy *desktop-only* UUIDs
    /// become real editable components, with no fabricated business data.
    @discardableResult mutating func migrateEditableFeatured(_ defaults:[BuiltinExample])throws->Bool{
        guard featuredCatalogVersion==nil,!defaults.isEmpty else{return false}
        guard singleComponentModel==true,defaults.count==3,
              Set(defaults.map{$0.package.id})==Set(BuiltinCatalog.featuredRecords.map(\.packageID)),
              defaults.allSatisfy({BuiltinCatalog.isFeaturedPackage($0.package.id) &&
                  BuiltinCatalog.isEditablePair(packageID:$0.package.id,instanceID:$0.instance.id) &&
                  package($0.package.id)==nil && instance($0.instance.id)==nil}) else{throw HostError.invalid("内置组件默认身份")}
        var updated=self
        for item in defaults{
            var p=item.package,i=item.instance
            // Never rename a pre-existing user component to make room.
            p.name=updated.availableName(p.name)==p.name ? p.name:updated.availableName(p.name+" · 内置")
            i.name=p.name
            updated.packages.append(p);updated.instances.append(i)
            updated.bridgeOutbox=updated.bridgeOutbox ?? [];updated.bridgeOutbox?.insert(i.id)
        }
        updated.featuredCatalogVersion=1
        if updated.selected==nil{updated.selected=updated.instances.first?.id}
        try updated.validate();self=updated;return true
    }
    /// Migrate only exact, untouched stock titles on the three reserved identities.
    /// Old templates, private inputs, explicit overrides, material, user names
    /// and original image bytes stay recoverable. Re-publish renamed defaults
    /// via the ordinary validated revision and bridge path.
    @discardableResult mutating func migrateAICompanionLabels()throws->Bool{
        guard featuredCatalogVersion==1 else{return false}
        var updated=self
        var changed=false
        for item in FeaturedComponent.allCases {
            let pid=BuiltinCatalog.featuredPackageID(item),iid=BuiltinCatalog.featuredInstanceID(item)
            let oldName:String
            switch item{
            case .pig:oldName="小猪存钱罐"
            case .penguin:oldName="小企鹅回家"
            case .otter:oldName="水獭天气日记"
            }
            // The workday card is role-independent. Its former stock name may
            // include the generated " · 内置" collision suffix, and the
            // previous AI default also existed on both new and upgraded hosts.
            // Only the reserved salary identity and these exact names qualify;
            // edits to the art/appearance do not make a default name custom.
            let workdayAliases:Set<String>=[oldName,oldName+" · 内置",
                "GPT 龙娘 · 今日工资","GPT 龙娘 · 今日工资 · 内置"]
            guard let p=updated.packages.firstIndex(where:{row in
                row.id==pid && (item == .pig
                    ? row.version<999_999 && workdayAliases.contains(row.name)
                    : row.version==1 && row.name==oldName)
            }),let i=updated.instances.firstIndex(where:{
                $0.id==iid && $0.packageID==pid && $0.name==updated.packages[p].name && $0.revision<999_999
            }) else{continue}
            let original=updated.packages[p]
            if item == .pig{
                guard let composition=original.template.composition,
                      [.petScene,.aiScene].contains(composition.layout),
                      composition.modules.first?.kind == .earnedToday else{continue}
            }else if item == .otter{
                guard NativePetSpecies.legacyPoster(original.poster) == .otter else{continue}
            }else{
                guard original.template.composition?.layout == .petScene,
                      NativePetSpecies.curatedImage(original.template.composition?.modules.last?.image)==NativePetSpecies.penguin else{continue}
            }
            let next:String
            if item == .pig,updated.availableName(item.title,except:pid) != item.title{
                // Match clean-seed collision handling; never rename a user's own card.
                next=updated.availableName(item.title+" · 内置",except:pid)
            }else{next=updated.availableName(item.title,except:pid)}
            updated.packages[p].name=next;updated.packages[p].version=original.version+1
            updated.instances[i].name=next
            // Change an exact untouched stock heading as well, never a user override.
            let stockHeading=item == .pig ? "猪伙伴":item == .penguin ? "企鹅伙伴":oldName
            let previousHeading=original.template.title.fallback
            if previousHeading == .string(stockHeading) ||
                (item == .pig && (previousHeading == .string("GPT 龙娘") || workdayAliases.contains(where:{previousHeading == .string($0)}))){
                updated.packages[p].template.title.fallback = .string(item == .penguin ? "GPT 龙娘":item.title)
                if let id=original.template.title.parameterID,
                   let j=updated.packages[p].parameters.firstIndex(where:{parameter in
                       parameter.id==id && (parameter.defaultValue == .string(oldName) ||
                           (item == .pig && workdayAliases.contains(where:{alias in parameter.defaultValue == .string(alias)})))
                   }){
                    updated.packages[p].parameters[j].defaultValue = .string(item.title)
                }
            }
            changed=true
        }
        guard changed else{return false}
        try updated.validateRenderableChanges(from:self)
        try updated.recordVersions(from:self)
        updated.markBridgeChanges(from:self)
        self=updated
        return true
    }
    /// Seed the newly requested common schedule once. Existing shared and
    /// per-component settings remain exact. Publish only actual inherited
    /// work changes through the existing validated, durable outbox path.
    @discardableResult mutating func migrateSharedWorkDefault(now:Date=Date())throws->Bool{
        guard sharedWorkDefaultInitialized != true else{return false}
        var updated=self
        updated.sharedWorkDefaultInitialized=true
        if updated.sharedWorkProfile==nil{
            updated.sharedWorkProfile = .sharedWinterSummer
            try updated.validateRenderableChanges(from:self,now:now)
            updated.markBridgeChanges(from:self)
        }else{try updated.validate()}
        self=updated;return true
    }
    mutating func resetFeatured(_ defaults:BuiltinExample)throws{
        guard featuredCatalogVersion==1,BuiltinCatalog.isFeaturedPackage(defaults.package.id),
              let j=packages.firstIndex(where:{$0.id==defaults.package.id}),
              let i=instances.firstIndex(where:{$0.id==defaults.instance.id && $0.packageID==defaults.package.id}),
              packages[j].version<999_999 else{throw HostError.unavailable("内置组件不存在或版本已达上限")}
        var updated=self,restored=defaults.package
        restored.name=packages[j].name;restored.version=packages[j].version+1
        let modules=restored.template.composition?.modules ?? []
        guard privateMonthlyPay?[defaults.instance.id]==nil || modules.contains(where:{$0.kind == .earnedToday}) else{throw HostError.conflict("恢复默认设计会移除已有工资模块，请先处理该组件工资设置")}
        guard instanceWorkProfiles?[defaults.instance.id]==nil || modules.contains(where:{$0.kind.isWork}) else{throw HostError.conflict("恢复默认设计会移除已有班表模块，请先处理该组件班表设置")}
        updated.packages[j]=restored
        updated.instances[i].overrides=[:];updated.instances[i].customDefinitions=[]
        updated.appearances?.removeValue(forKey:updated.instances[i].id)
        if updated.pending?.request.instanceID==updated.instances[i].id {updated.pending=nil}
        // A reset must not orphan any existing global value, nor drop
        // saved work/pay or weather. Refuse invalid migrations atomically.
        let allowed=Set(updated.packages.flatMap(\.parameters).filter(\.allowsGlobal).map(\.id))
        guard updated.globalValues.keys.allSatisfy({allowed.contains($0)}) else{throw HostError.conflict("恢复默认会移除独有的全局参数定义，请先调整全局参数")}
        try updated.validate();self=updated
    }
    func availableName(_ proposed:String,except:UUID?=nil)->String{
        let occupied=Set(packages.filter{$0.id != except}.map(\.name))
        let base=String(proposed.prefix(48));if !occupied.contains(base){return base}
        var n=2
        while true{let suffix=" · "+String(n),candidate=String(base.prefix(max(1,48-suffix.count)))+suffix
            if !occupied.contains(candidate){return candidate};n+=1}
    }
    mutating func recordVersions(from previous:HostState,now:Date=Date())throws{
        guard singleComponentModel == true else{return}
        var history=versions ?? [:]
        for old in previous.packages{
            guard let current=package(old.id) else{history.removeValue(forKey:old.id);continue}
            if old != current,current.version>old.version {
                var entries=history[old.id] ?? []
                if !entries.contains(where:{$0.id==old.version}){entries.insert(.init(savedAt:now,package:old),at:0)}
                history[old.id]=Array(entries.prefix(5))
            }
        }
        // Bound the entire history by serialized bytes; discard oldest only
        // after recording the new declaration. Never store actual private inputs.
        while (try WidgetCodec.encoder().encode(history)).count>8*1_048_576 {
            guard let oldest=history.flatMap({id,rows in rows.map{(id,$0)}}).min(by:{$0.1.savedAt<$1.1.savedAt}) else{break}
            history[oldest.0]?.removeAll{$0.id==oldest.1.id}
            if history[oldest.0]?.isEmpty == true{history.removeValue(forKey:oldest.0)}
        }
        versions=history.isEmpty ? nil:history
    }
    mutating func restoreDeclaration(_ packageID:UUID,oldVersion:Int)throws{
        guard let index=packages.firstIndex(where:{$0.id==packageID}),let old=versions?[packageID]?.first(where:{$0.id==oldVersion}),
              packages[index].version < 999_999 else{throw HostError.unavailable("历史版本不存在或达到上限")}
        let active=packages[index]
        var restored=old.package
        restored.id=active.id;restored.name=active.name;restored.version=active.version+1
        let work=restored.template.composition?.modules ?? []
        for i in instances where i.packageID==packageID{
            if privateMonthlyPay?[i.id] != nil,!work.contains(where:{$0.kind == .earnedToday}){throw HostError.conflict("该版本会移除现有工资设置，请先调整组件")}
            if instanceWorkProfiles?[i.id] != nil,!work.contains(where:{$0.kind.isWork}){throw HostError.conflict("该版本会移除现有班表，请先调整组件")}
        }
        packages[index]=restored;pending=nil
        try validate() // incompatible current overrides are never discarded silently
    }
    mutating func removeComponent(_ id:UUID)throws{
        guard !BuiltinCatalog.isFeaturedPackage(id) else{throw HostError.conflict("内置组件不可删除，可恢复默认设计")}
        guard let p=package(id),let i=instances.first(where:{$0.packageID==p.id}),i.revision<999_999 else{throw HostError.unavailable("组件不存在或达到修订上限")}
        var tombstones=deletedComponents ?? [:];tombstones[i.id]=max(1,i.revision+1)
        guard tombstones.count<=512 else{throw HostError.conflict("待清理删除记录已达上限，请先清理桌面旧缓存")}
        deletedComponents=tombstones
        packages.removeAll{$0.id==id};instances.removeAll{$0.id==i.id};componentValues.removeValue(forKey:id)
        versions?.removeValue(forKey:id);legacyIdentity?.removeValue(forKey:i.id);appearances?.removeValue(forKey:i.id);weatherStations?.removeValue(forKey:i.id)
        instanceWorkProfiles?.removeValue(forKey:i.id);privateMonthlyPay?.removeValue(forKey:i.id)
        if selected==i.id{selected=instances.first?.id}
        if lastRequest?.instanceID==i.id{lastRequest=nil}
        bridgeOutbox?.remove(i.id);bridgeSent?.removeValue(forKey:i.id)
        pending=nil;pruneGlobals()
    }
    // Shared dependency comparison: the exact same affected set drives the
    // eager render validation and the subsequent publication outbox.
    func affectedRenderIDs(from old:Self)->Set<UUID> {
        var changed=Set<UUID>()
        for i in instances{
            var now=i,prior=old.instance(i.id);now.revision=0;prior?.revision=0
            let needsWork=package(i.packageID)?.template.composition?.modules.contains(where:{$0.kind.isWork})==true
            let usedWorkProfile=needsWork ? (instanceWorkProfiles?[i.id] ?? sharedWorkProfile):nil
            let oldWorkProfile=needsWork ? (old.instanceWorkProfiles?[i.id] ?? old.sharedWorkProfile):nil
            if prior != now || package(i.packageID) != old.package(i.packageID) ||
                inheritedRenderValues(i) != old.inheritedRenderValues(i) ||
                componentValues[i.packageID] != old.componentValues[i.packageID] ||
                usedWorkProfile != oldWorkProfile || privateMonthlyPay?[i.id] != old.privateMonthlyPay?[i.id] ||
                appearances?[i.id] != old.appearances?[i.id] || weatherStations?[i.id] != old.weatherStations?[i.id] ||
                legacyIdentity?[i.id]?.packageID != old.legacyIdentity?[i.id]?.packageID{
                changed.insert(i.id)
            }
        }
        return changed
    }
    // Validate the actual resolved declaration, including render-specific
    // semantic constraints and the receiver's size/JSON shape gate, BEFORE
    // any disk write, version/history update or publication side effect.
    // Do not recompile an unrelated, unchanged legacy widget.
    func validateRenderableChanges(from previous:Self,now:Date=Date())throws {
        try validate()
        for id in affectedRenderIDs(from:previous).sorted(by:{$0.uuidString<$1.uuidString}){
            guard let i=instance(id),let p=package(i.packageID),i.revision<999_999 else{
                throw HostError.invalid("受影响组件的发布修订号已达上限")
            }
            var plan=try WidgetCompiler.compile(package:p,instance:i,globals:effectiveGlobals(for:p),component:componentValues[p.id] ?? [:],
                revision:i.revision+1,publicationID:UUID(),createdAt:now,workProfile:instanceWorkProfiles?[id] ?? sharedWorkProfile,monthlyPay:privateMonthlyPay?[id])
            plan.appearance=appearances?[id];plan.legacyPackageID=legacyIdentity?[id]?.packageID;plan.weatherStation=weatherStations?[id]
            let bytes=try WidgetCodec.encodePlan(plan)
            _=try WidgetCodec.decodePlan(bytes)
        }
    }
    mutating func markBridgeChanges(from old:Self){
        let affected=affectedRenderIDs(from:old)
        // An unlisted widget can inherit restored globals or a shared schedule.
        // Invalidate its manual relay even if the automatic bridge is unavailable.
        if let id=pending?.request.instanceID,affected.contains(id){pending=nil}
        let dirty=(bridgeOutbox ?? []).union(affected)
        bridgeOutbox=Set(dirty.filter{instance($0) != nil})
    }
    mutating func prepareBridge(_ id:UUID,now:Date=Date())throws->StagedPublication{
        guard let index=instances.firstIndex(where:{$0.id==id}),let p=package(instances[index].packageID) else{throw HostError.unavailable("组件不存在")}
        let i=instances[index];guard i.revision<999_999 else{throw HostError.invalid("修订号上限")}
        let revision=i.revision+1,publication=UUID()
        var plan=try WidgetCompiler.compile(package:p,instance:i,globals:effectiveGlobals(for:p),component:componentValues[p.id] ?? [:],revision:revision,publicationID:publication,createdAt:now,workProfile:instanceWorkProfiles?[id] ?? sharedWorkProfile,monthlyPay:privateMonthlyPay?[id])
        plan.appearance=appearances?[id];plan.legacyPackageID=legacyIdentity?[id]?.packageID;plan.weatherStation=weatherStations?[id]
        let data=try WidgetCodec.encodePlan(plan)
        let req=PublicationRequest(instanceID:id,revision:revision,publicationID:publication,byteCount:data.count,sha256:WidgetCodec.sha256(data),stagedAt:now)
        instances[index].revision=revision
        if pending?.request.instanceID==id{pending=nil}
        return .init(request:req,data:data)
    }
    // v0.1 permitted a title binding to opt into global sharing. Preserve
    // its existing effective value in the component layer before removing
    // that permission; never change IDs, instance overrides, cached or
    // pending publication bytes. Other explicit non-title shared fields
    // retain the old global value when they legitimately depend on it.
    @discardableResult mutating func migrateTitleScopes()throws->Bool{
        var changed=false
        for index in packages.indices{
            guard let titleID=packages[index].template.title.parameterID,
                  let j=packages[index].parameters.firstIndex(where:{$0.id==titleID && $0.allowsGlobal}) else{continue}
            let packageID=packages[index].id
            let d=packages[index].parameters[j]
            if let value=globalValues[titleID],componentValues[packageID]?[titleID]==nil {
                try SchemaValidator.value(value,definition:d)
                componentValues[packageID,default:[:]][titleID]=value
            }
            packages[index].parameters[j].allowsGlobal=false
            changed=true
        }
        if changed {pruneGlobals()}
        return changed
    }
    // Compile and persist the actual selected instance on the explicit
    // user action. Reuse an unchanged pending revision for safe retry.
    mutating func stageAndRequest(instanceID:UUID,now:Date=Date())throws->StagedPublication{
        guard let j=instances.firstIndex(where:{$0.id==instanceID}),let p=package(instances[j].packageID) else{
            throw HostError.unavailable("该实例不存在，请返回主应用确认")
        }
        let staged:StagedPublication
        // For a work widget, an explicit sync on a later Shanghai day must
        // produce a fresh bounded horizon. Ordinary same-day retries stay idempotent.
        let work=p.template.composition?.modules.contains(where:{$0.kind.isWork})==true
        if let current=pending,current.request.instanceID==instanceID,
           !work || CivilDay.calendar.isDate(current.request.stagedAt,inSameDayAs:now){
            staged=current
        }else{
            let i=instances[j]
            guard i.revision<999_999 else{throw HostError.invalid("实例版本上限")}
            let revision=i.revision+1, publication=UUID()
            var plan=try WidgetCompiler.compile(package:p,instance:i,globals:effectiveGlobals(for:p),component:componentValues[p.id] ?? [:],
                                                revision:revision,publicationID:publication,createdAt:now,workProfile:instanceWorkProfiles?[i.id] ?? sharedWorkProfile,monthlyPay:privateMonthlyPay?[i.id])
            plan.appearance=appearances?[i.id];plan.legacyPackageID=legacyIdentity?[i.id]?.packageID;plan.weatherStation=weatherStations?[i.id]
            let bytes=try WidgetCodec.encodePlan(plan)
            let r=PublicationRequest(instanceID:i.id,revision:revision,publicationID:publication,byteCount:bytes.count,sha256:WidgetCodec.sha256(bytes),stagedAt:now)
            staged=StagedPublication(request:r,data:bytes)
            instances[j].revision=revision
            pending=staged
        }
        let r=staged.request
        lastRequest=PublicationReceipt(instanceID:r.instanceID,revision:r.revision,publicationID:r.publicationID,byteCount:r.byteCount,sha256:r.sha256,requestedAt:now)
        return staged
    }
    // Called only after saving a visual/raw layout edit. If a package no
    // longer declares the corresponding sensitive module, do not keep an
    // invisible per-instance salary or let adding it back re-enable sharing.
    mutating func pruneWorkSettings(for packageID:UUID){
        let mods=package(packageID)?.template.composition?.modules ?? []
        let keepPay=mods.contains{$0.kind == .earnedToday},keepLocal=mods.contains{$0.kind.isWork}
        for i in instances where i.packageID==packageID {
            if !keepPay{privateMonthlyPay?.removeValue(forKey:i.id)}
            if !keepLocal{instanceWorkProfiles?.removeValue(forKey:i.id)}
        }
        if privateMonthlyPay?.isEmpty==true {privateMonthlyPay=nil}
        if instanceWorkProfiles?.isEmpty==true {instanceWorkProfiles=nil}
    }
    mutating func pruneGlobals(){
        let allowed=Set(packages.flatMap(\.parameters).filter(\.allowsGlobal).map(\.id))
        globalValues=globalValues.filter{allowed.contains($0.key)}
    }
}

struct HostDiskStore:Sendable {
    // Save and the ordinary loading path share the exact same node/byte
    // budget. A bounded legacy read admits previously persisted valid
    // states that exceeded the old read gate; it never authorizes new writes.
    static let writeNodeLimit=720_000
    static let recoveryNodeLimit=1_600_000
    struct Loaded { let state:HostState;let requiresReduction:Bool }
    let root:URL
    var featuredDefaults:[BuiltinExample]=[]
    // HostRepository enables the actual App provisioning policy. Isolated
    // fixture/import/catalog stores retain their explicit no-seed behavior.
    var initializeSharedWorkDefault=false
    private var file:URL{root.appendingPathComponent("host-state.json")}
    // Intents must not load/seed/migrate the full repository or trigger its
    // publication queue. Read only identity/name fields from its atomic file.
    private struct CatalogProjection:Decodable{
        struct Package:Decodable{let id:UUID;let name:String}
        struct Row:Decodable{let id:UUID;let packageID:UUID;let name:String}
        let packages:[Package]
        let instances:[Row]
    }
    func readConfigurationCatalog()throws->[CatalogRecord]{
        guard FileManager.default.fileExists(atPath:file.path) else{return []}
        let data=try AtomicFiles.read(file,maxBytes:HostLimits.maxHostStateBytes)
        try WidgetCodec.inspectJSON(data,maxNodes:Self.recoveryNodeLimit)
        let projection=try WidgetCodec.decoder().decode(CatalogProjection.self,from:data)
        guard projection.packages.count<=HostLimits.maxPackages,projection.instances.count<=HostLimits.maxInstances,
              Set(projection.packages.map(\.id)).count==projection.packages.count,
              Set(projection.instances.map(\.id)).count==projection.instances.count,
              projection.packages.allSatisfy({SchemaValidator.cleanName($0.name,max:48)}) else{
            throw HostError.invalid("桌面选择目录不合法")
        }
        let names=Dictionary(uniqueKeysWithValues:projection.packages.map{($0.id,$0.name)})
        return try projection.instances.map{r in
            guard let name=names[r.packageID],SchemaValidator.cleanName(r.name,max:48),
                  BuiltinCatalog.isEditablePair(packageID:r.packageID,instanceID:r.id) else{
                throw HostError.invalid("桌面选择身份不合法")
            }
            return .init(packageID:r.packageID,packageName:name,instanceID:r.id,instanceName:r.name)
        }
    }
    // Draft authority must read a real, already-committed state. In
    // particular, a missing file is not permission to seed a repository,
    // migrate identity, or accept a dangling editor. No writes/publication.
    func readExistingForOwnedFile()throws->HostState{
        try AtomicFiles.directory(root,create:false)
        let bytes=try AtomicFiles.read(file,maxBytes:HostLimits.maxHostStateBytes)
        try WidgetCodec.inspectJSON(bytes,maxNodes:Self.recoveryNodeLimit)
        let state=try WidgetCodec.decoder().decode(HostState.self,from:bytes)
        try state.validate()
        guard state.singleComponentModel==true else{throw HostError.conflict("本机组件尚未完成身份迁移，请重新打开工作台")}
        return state
    }
    func load()throws->HostState{try loadWithStatus().state}
    func loadWithStatus()throws->Loaded {
        try AtomicFiles.directory(root)
        if !FileManager.default.fileExists(atPath:file.path){
            var initial=HostState();initial.singleComponentModel=true
            try initial.migrateEditableFeatured(featuredDefaults)
            if initializeSharedWorkDefault{try initial.migrateSharedWorkDefault()}
            try save(initial)
            return .init(state:initial,requiresReduction:false)
        }
        let data=try AtomicFiles.read(file,maxBytes:HostLimits.maxHostStateBytes)
        let nodes=try WidgetCodec.inspectJSON(data,maxNodes:Self.recoveryNodeLimit)
        var state=try WidgetCodec.decoder().decode(HostState.self,from:data)
        // These states were validly written by earlier builds but could not
        // pass their normal read gate. Never auto-migrate or overwrite their
        // bytes, nor enqueue automatic publication until size is reduced.
        if nodes>Self.writeNodeLimit{
            try state.validate()
            return .init(state:state,requiresReduction:true)
        }
        let migrated=try state.migrateTitleScopes()
        try state.validate()
        let split=try state.migrateSingleComponents()
        let featured=try state.migrateEditableFeatured(featuredDefaults)
        let companionLabels=try state.migrateAICompanionLabels()
        let sharedDefault=initializeSharedWorkDefault ? try state.migrateSharedWorkDefault():false
        if migrated || split || featured || companionLabels || sharedDefault {try save(state)}
        return .init(state:state,requiresReduction:false)
    }
    struct Prepared {
        let data:Data
        let requiresReduction:Bool
    }
    func preflight(_ state:HostState,allowLegacyReduction:Bool=false)throws->Prepared {
        try state.validate()
        let data=try WidgetCodec.encoder().encode(state)
        guard !data.isEmpty,data.count<=HostLimits.maxHostStateBytes else{
            throw HostError.invalid("宿主状态文件超限，请先减少数据；原记录未修改")
        }
        // Read and save the identical serialized node structure. A normal
        // write must pass 720k. Only an explicit user reduction of a real
        // validated legacy file can remain within the wider recovery gate.
        let nodes=try WidgetCodec.inspectJSON(data,maxNodes:Self.recoveryNodeLimit)
        if nodes<=Self.writeNodeLimit {return .init(data:data,requiresReduction:false)}
        guard allowLegacyReduction,FileManager.default.fileExists(atPath:file.path) else{
            throw HostError.invalid("宿主结构节点超限，请减少数据；原记录未修改")
        }
        let previous=try AtomicFiles.read(file,maxBytes:HostLimits.maxHostStateBytes)
        let priorNodes=try WidgetCodec.inspectJSON(previous,maxNodes:Self.recoveryNodeLimit)
        let old=try WidgetCodec.decoder().decode(HostState.self,from:previous);try old.validate()
        guard priorNodes>Self.writeNodeLimit,nodes<priorNodes,data.count<=previous.count else{
            throw HostError.invalid("旧数据超结构预算。请逐步减少班表或数据、或导出备份；本次未写入")
        }
        return .init(data:data,requiresReduction:true)
    }
    @discardableResult func save(_ state:HostState,allowLegacyReduction:Bool=false)throws->Bool {
        let prepared=try preflight(state,allowLegacyReduction:allowLegacyReduction)
        try AtomicFiles.directory(root)
        try AtomicFiles.write(prepared.data,to:file,maxBytes:HostLimits.maxHostStateBytes)
        return prepared.requiresReduction
    }

}

// Value-only commands execute against the current persisted state INSIDE the
// same serial repository transaction; a UI closure or stale state is never a command.
struct HostCommandOwner:Sendable {
    let packageID:UUID
    let instanceID:UUID
    let packageVersion:Int?
    let packageName:String?
    init(packageID:UUID,instanceID:UUID,packageVersion:Int?=nil,packageName:String?=nil){
        self.packageID=packageID;self.instanceID=instanceID
        self.packageVersion=packageVersion;self.packageName=packageName
    }
    func validate(_ state:HostState)throws{
        guard let package=state.package(packageID),state.instance(instanceID)?.packageID==packageID else{
            throw HostError.conflict("组件已删除或重新导入，请重新打开编辑")
        }
        guard (packageVersion==nil || package.version==packageVersion),
              (packageName==nil || package.name==packageName) else{
            throw HostError.conflict("组件名称或版本已变化，请重新确认")
        }
    }
}
// Frozen at confirmation. Batch orchestration is intentionally not a new storage protocol.
struct LibraryDeleteBatchResult:Sendable {
    let commit:HostCommit
    let removed:[UUID]
    let stoppedAt:UUID?
    let failure:String?
    let cleanupWarnings:[String]
}
enum HostCommand:Sendable {
    case load
    case setSharedWorkProfile(LocalWorkProfile?)
    case setInstanceWorkSettings(UUID,profile:LocalWorkProfile?,monthlyPay:String?)
    case resetFeatured(UUID)
    case setWeatherStation(UUID,WeatherStation?)
    case setAppearance(UUID,ComponentAppearance)
    case restoreVersion(UUID,Int)
    case replaceWorkshopPackage(ComponentPackage,WorkshopSaveAuthority)
    case importPackage(ComponentPackage,instanceID:UUID)
    case applyPractical(UUID,PracticalTheme.Action,Date)
    case duplicatePackage(UUID,includeSensitivePay:Bool,name:String?,instanceID:UUID,newPackageID:UUID)
    case renamePackage(UUID,String)
    case renameInstance(UUID,String)
    case deletePackage(UUID)
    case deleteInstance(UUID)
    case retryAutomatic(UUID)
    case saveUserGlobal(UserGlobalParameter,editing:String?)
    case removeUserGlobal(String)
    case setGlobal(String,ParameterValue?,expectedDefinition:ParameterDefinition?=nil)
    case setInstance(UUID,String,ParameterValue?,expectedDefinition:ParameterDefinition?=nil)
    case setComponent(packageID:UUID,id:String,value:ParameterValue?,expectedDefinition:ParameterDefinition?=nil)
    case addCustomParameter(UUID,ParameterDefinition)
    case removeCustomParameter(UUID,ParameterDefinition)
    case stagePublication(UUID)

    // The optional sheet authority must protect THIS target, not just
    // prove some unrelated component still exists.
    func validateTarget(_ owner:HostCommandOwner?)throws{
        guard let owner else{return}
        let packageID:UUID?,instanceID:UUID?
        switch self{
        case .resetFeatured(let id),.restoreVersion(let id,_),.duplicatePackage(let id,_,_,_,_),
             .renamePackage(let id,_),.deletePackage(let id),.setComponent(let id,_,_,_):
            packageID=id;instanceID=nil
        case .setInstanceWorkSettings(let id,_,_),.setWeatherStation(let id,_),.setAppearance(let id,_),
             .applyPractical(let id,_,_),.renameInstance(let id,_),.deleteInstance(let id),.retryAutomatic(let id),
             .setInstance(let id,_,_,_),.addCustomParameter(let id,_),.removeCustomParameter(let id,_),.stagePublication(let id):
            packageID=nil;instanceID=id
        case .replaceWorkshopPackage(_,let authority):
            packageID=authority.componentID;instanceID=authority.instanceID
        case .load,.setSharedWorkProfile,.importPackage,.saveUserGlobal,.removeUserGlobal,.setGlobal:
            // Global operations have no single target package. A supplied
            // owner may still be checked by the ordinary latest-state gate.
            return
        }
        guard (packageID==nil || packageID==owner.packageID),
              (instanceID==nil || instanceID==owner.instanceID) else{throw HostError.conflict("编辑授权与命令目标不一致，请重新打开组件")}
    }
    private func rename(_ id:UUID,name:String,in s:inout HostState)throws{
        guard SchemaValidator.cleanName(name,max:48),let index=s.packages.firstIndex(where:{$0.id==id}),
              let row=s.instances.firstIndex(where:{$0.packageID==id}),s.packages[index].version<999_999 else{throw HostError.invalid("组件名称或版本")}
        guard s.availableName(name,except:id)==name else{throw HostError.conflict("已有同名组件")}
        if s.packages[index].name != name{s.packages[index].name=name;s.instances[row].name=name;s.packages[index].version+=1}
    }
    private func setInstance(_ instanceID:UUID,id:String,value:ParameterValue?,expectedDefinition:ParameterDefinition?,in s:inout HostState)throws{
        guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),let p=s.package(s.instances[j].packageID),
              let d=(p.parameters+s.instances[j].customDefinitions).first(where:{$0.id==id}) else{throw HostError.invalid("实例参数未定义")}
        if let expectedDefinition,expectedDefinition != d{throw HostError.conflict("参数定义已变化，请重新打开编辑")}
        if let value{try SchemaValidator.value(value,definition:d);s.instances[j].overrides[id]=value}
        else{s.instances[j].overrides.removeValue(forKey:id)}
    }
    func apply(to s:inout HostState)throws{
        // Old HostStore.edited invalidated the explicit fallback relay; these
        // scoped operations preserve precisely their original behavior.
        switch self {
        case .load,.deletePackage,.deleteInstance,.retryAutomatic:
            throw HostError.invalid("此命令不是普通编辑")
        case .resetFeatured(let packageID):
            guard let item=FeaturedComponent.allCases.first(where:{BuiltinCatalog.featuredPackageID($0)==packageID})
            else{throw HostError.invalid("此组件不是内置精选")}
            try s.resetFeatured(BuiltinCatalog.editableDefault(item));return
        case let .replaceWorkshopPackage(proposed,authority):
            s=try authority.applying(proposed,to:s);return
        case let .saveUserGlobal(entry,key):
            let previous=s
            try s.saveUserGlobal(entry,editing:key)
            if let id=s.pending?.request.instanceID,let i=s.instance(id),let p=s.package(i.packageID),
               previous.effectiveGlobals(for:p) != s.effectiveGlobals(for:p){s.pending=nil}
            return
        case .removeUserGlobal(let key):
            let previous=s
            try s.removeUserGlobal(key)
            if let id=s.pending?.request.instanceID,let i=s.instance(id),let p=s.package(i.packageID),
               previous.effectiveGlobals(for:p) != s.effectiveGlobals(for:p){s.pending=nil}
            return
        case .stagePublication(let id):
            let staged=try s.prepareBridge(id,now:Date())
            s.pending=staged;s.selected=id;return
        case .setSharedWorkProfile(let profile):
            if let profile{_=try profile.engine()}
            s.sharedWorkProfile=profile
            // Both an explicit custom value and a confirmed clear settle
            // the first-run policy. Never inject it at the next launch.
            s.sharedWorkDefaultInitialized=true
        case let .setInstanceWorkSettings(id,profile,monthlyPay):
            if let profile{_=try profile.engine()}
            if let monthlyPay{_=try MonthlyPay(cny:monthlyPay)}
            guard let instance=s.instance(id),let p=s.package(instance.packageID) else{throw HostError.invalid("找不到实例")}
            if profile != nil && p.template.composition?.modules.contains(where:{$0.kind.isWork}) != true {
                throw HostError.invalid("未添加工作模块，不能保存实例班表")
            }
            if monthlyPay != nil && p.template.composition?.modules.contains(where:{$0.kind == .earnedToday}) != true{
                throw HostError.invalid("未添加今日工资估算，不能保存其金额")
            }
            var local=s.instanceWorkProfiles ?? [:],pay=s.privateMonthlyPay ?? [:]
            local[id]=profile;pay[id]=monthlyPay
            s.instanceWorkProfiles=local.isEmpty ? nil:local;s.privateMonthlyPay=pay.isEmpty ? nil:pay
        case let .setWeatherStation(id,station):
            if let station,!station.isValid{throw HostError.invalid("天气站")}
            guard s.instance(id) != nil else{throw HostError.unavailable("组件不存在")}
            s.weatherStations=s.weatherStations ?? [:];s.weatherStations?[id]=station
        case let .setAppearance(id,appearance):
            try appearance.validate()
            guard s.instance(id) != nil else{throw HostError.unavailable("组件不存在")}
            s.appearances=s.appearances ?? [:];s.appearances?[id]=appearance
        case let .restoreVersion(id,version):
            try s.restoreDeclaration(id,oldVersion:version)
        case let .importPackage(p,iid):
            try SchemaValidator.package(p)
            guard !BuiltinCatalog.isReservedPackage(p.id) else{throw HostError.conflict("内置组件身份不可导入覆盖，请复制为独立组件")}
            guard s.package(p.id)==nil else{throw HostError.conflict("已有同一组件ID，请导入新的副本")}
            guard s.packages.count<HostLimits.maxPackages,s.instances.count<HostLimits.maxInstances else{throw HostError.invalid("组件或实例数量已满")}
            guard s.instance(iid)==nil,s.deletedComponents?[iid]==nil,!BuiltinCatalog.isReservedInstance(iid)
            else{throw HostError.conflict("新组件身份已占用")}
            var copy=p;copy.name=s.availableName(p.name)
            s.packages.append(copy)
            s.instances.append(.init(id:iid,packageID:copy.id,name:copy.name,overrides:[:],customDefinitions:[],revision:0))
            s.selected=iid
        case let .applyPractical(id,action,at):
            guard let n=s.instances.firstIndex(where:{$0.id==id}),let p=s.package(s.instances[n].packageID),let theme=PracticalTheme.match(p) else{throw HostError.unavailable("组件不支持此操作")}
            let fields=WidgetCompiler.resolve(package:p,instance:s.instances[n],globals:s.effectiveGlobals(for:p),component:s.componentValues[p.id] ?? [:])
            let values=Dictionary(uniqueKeysWithValues:fields.map{($0.id,$0.value)})
            let edits=try theme.delta(action,values:values,at:at)
            for (key,value) in edits{
                guard let d=p.parameters.first(where:{$0.id==key}) else{throw HostError.invalid("未声明的参数")}
                try SchemaValidator.value(value,definition:d);s.instances[n].overrides[key]=value
            }
        case let .duplicatePackage(packageID,includeSensitivePay,name,iid,newPackageID):
            guard var p=s.package(packageID),let old=s.instances.first(where:{$0.packageID==packageID}),
                  s.instances.count<HostLimits.maxInstances,s.packages.count<HostLimits.maxPackages else{throw HostError.unavailable("组件不存在或数量已满")}
            guard s.package(newPackageID)==nil,!BuiltinCatalog.isReservedPackage(newPackageID),
                  s.instance(iid)==nil,s.deletedComponents?[iid]==nil,!BuiltinCatalog.isReservedInstance(iid)
            else{throw HostError.conflict("新组件身份已占用")}
            p.id=newPackageID;p.name=s.availableName(name ?? p.name+" 副本");p.version=1
            var i=old;i.id=iid;i.packageID=p.id;i.name=p.name;i.revision=0
            s.packages.append(p);s.instances.append(i);s.selected=iid
            if let own=s.instanceWorkProfiles?[old.id]{s.instanceWorkProfiles=s.instanceWorkProfiles ?? [:];s.instanceWorkProfiles?[iid]=own}
            if let appearance=s.appearances?[old.id]{s.appearances=s.appearances ?? [:];s.appearances?[iid]=appearance}
            if let station=s.weatherStations?[old.id]{s.weatherStations=s.weatherStations ?? [:];s.weatherStations?[iid]=station}
            if includeSensitivePay,let pay=s.privateMonthlyPay?[old.id]{s.privateMonthlyPay=s.privateMonthlyPay ?? [:];s.privateMonthlyPay?[iid]=pay}
        case let .renamePackage(id,name):
            try rename(id,name:name,in:&s)
        case let .renameInstance(id,name):
            guard let p=s.instance(id)?.packageID else{throw HostError.unavailable("组件已删除")}
            try rename(p,name:name,in:&s)
        case let .setGlobal(id,value,expectedDefinition):
            let defs=s.packages.flatMap(\.parameters).filter{$0.id==id && $0.allowsGlobal}
            guard !defs.isEmpty else{throw HostError.invalid("字段未声明全局共享")}
            if let expectedDefinition,!defs.contains(expectedDefinition){throw HostError.conflict("共享参数定义已变化，请重新打开编辑")}
            if let value {for d in defs{try SchemaValidator.value(value,definition:d)};s.globalValues[id]=value}
            else{s.globalValues.removeValue(forKey:id)}
        case let .setInstance(instanceID,id,value,expectedDefinition):
            try setInstance(instanceID,id:id,value:value,expectedDefinition:expectedDefinition,in:&s)
        case let .setComponent(packageID,id,value,expectedDefinition):
            guard let i=s.instances.first(where:{$0.packageID==packageID}) else{throw HostError.unavailable("组件不存在")}
            try setInstance(i.id,id:id,value:value,expectedDefinition:expectedDefinition,in:&s)
        case let .addCustomParameter(instanceID,definition):
            try SchemaValidator.definition(definition,custom:true)
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),let p=s.package(s.instances[j].packageID) else{throw HostError.unavailable("实例不存在")}
            guard s.instances[j].customDefinitions.count<HostLimits.maxCustom,
                  !(p.parameters+s.instances[j].customDefinitions).contains(where:{$0.id==definition.id || $0.key==definition.key}) else{throw HostError.conflict("重复参数或自定义数量上限")}
            s.instances[j].customDefinitions.append(definition)
        case let .removeCustomParameter(instanceID,expectedDefinition):
            let id=expectedDefinition.id
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),
                  s.instances[j].customDefinitions.contains(expectedDefinition)
            else{throw HostError.conflict("自定义字段已变化，请重新确认删除")}
            s.instances[j].customDefinitions.removeAll{$0.id==id};s.instances[j].overrides.removeValue(forKey:id)
        }
        s.pending=nil
    }
}

// App-only restore and draft/file operations can be typed values without
// leaking an escaping UI closure into the shared repository. Implementations
// MUST NOT re-enter the repository from inside a queued command/followup.
protocol HostStateEdit:Sendable {func applying(to state:HostState)throws->HostState}
protocol HostFileCommand:Sendable {
    associatedtype Output:Sendable
    func execute()throws->Output
}
// A write that belongs to a live editor is deliberately NOT a generic
// HostFileCommand: the queue must authorize its current durable owner.
protocol HostOwnedFileCommand:Sendable {
    associatedtype Output:Sendable
    var authority:WorkshopSaveAuthority{get}
    func execute()throws->Output
}
protocol HostCommitFollowup:Sendable {func afterCommit(_ state:HostState)->String?}
struct HostCommit:Sendable {
    let state:HostState
    let session:UUID
    let sequence:UInt64
    let storageNeedsReduction:Bool
    // Actual Keychain receipts, captured off-main. Sent != delivered.
    let receipts:[UUID:LocalBridgeReceipt]
    let catalogSendFailed:Bool
    let fileWarning:String?
}
struct HostCommandFailure:LocalizedError,Sendable {
    let session:UUID
    let sequence:UInt64
    let message:String
    var errorDescription:String?{message}
}

// Only this reference type needs unchecked Sendable, since the compiler
// cannot infer a DispatchQueue's confinement. All domain snapshots and
// commands above are checked value Sendable; q exclusively owns state,
// sequence, provider calls, and every bridge publication. No disk schema change.
final class HostRepositoryEngine:@unchecked Sendable {
    private let q=DispatchQueue(label:"WidgetHostMVP.host.transactions",qos:.userInitiated)
    private let recoveryLock=NSLock()
    private var recoveringLargeState=false
    private var lastAutoPass=Date.distantPast
    private let session=UUID()
    private var sequence:UInt64=0
    private let storeProvider:@Sendable ()throws->HostDiskStore
    private let publishDeletion:@Sendable (LocalBridgeEnvelope)throws->Void
    init(publishDeletion:@escaping @Sendable (LocalBridgeEnvelope)throws->Void = {try LocalSnapshotBridge.publish($0)},
         store:@escaping @Sendable ()throws->HostDiskStore){storeProvider=store;self.publishDeletion=publishDeletion}
    private func store()throws->HostDiskStore{try storeProvider()}
    var storageNeedsReduction:Bool{
        recoveryLock.lock();defer{recoveryLock.unlock()};return recoveringLargeState
    }
    private func recordReduction(_ value:Bool){
        recoveryLock.lock();defer{recoveryLock.unlock()};recoveringLargeState=value
    }
    // Cancellation prior to admission prevents any work. Once admitted,
    // waiting cancellation never rolls back a real commit or drops its result.
    private func enqueue<T:Sendable>(_ operation:@escaping @Sendable (HostRepositoryEngine)throws->T)async throws->T{
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation{continuation in
            q.async{
                do{continuation.resume(returning:try operation(self))}
                catch{continuation.resume(throwing:error)}
            }
        }
    }
    private func tagged(_ work:()throws->HostState,followup:(any HostCommitFollowup)?=nil)throws->HostCommit{
        guard sequence<UInt64.max else{throw HostError.unavailable("本次仓储会话序号已达上限，请重新打开 App")}
        sequence+=1
        let order=sequence
        do{
            let s=try work()
            let warning=followup?.afterCommit(s)
            var receipts:[UUID:LocalBridgeReceipt]=[:]
            if LocalSnapshotBridge.canAttempt{
                for i in s.instances{receipts[i.id]=LocalSnapshotBridge.receipt(i.id)}
            }
            return .init(state:s,session:session,sequence:order,storageNeedsReduction:storageNeedsReduction,
                         receipts:receipts,catalogSendFailed:LocalSnapshotBridge.catalogSendFailed,fileWarning:warning)
        }catch{
            throw HostCommandFailure(session:session,sequence:order,message:error.localizedDescription)
        }
    }
    func perform(_ command:HostCommand,expectedOwner:HostCommandOwner?=nil,followup:(any HostCommitFollowup)?=nil)async throws->HostCommit{
        try await enqueue{engine in
            try engine.tagged({
                try command.validateTarget(expectedOwner)
                switch command{
                case .load:return try engine.loadLocked()
                case .deletePackage(let id):
                    if let expectedOwner,expectedOwner.packageID != id{throw HostError.conflict("组件身份不匹配")}
                    return try engine.deleteComponentLocked(id,expectedOwner:expectedOwner)
                case .deleteInstance(let id):
                    let disk=try engine.store(),state=try disk.load()
                    try expectedOwner?.validate(state)
                    if let expectedOwner,expectedOwner.instanceID != id{throw HostError.conflict("组件身份不匹配")}
                    guard let p=state.instance(id)?.packageID else{throw HostError.unavailable("组件已删除")}
                    return try engine.deleteComponentLocked(p,expectedOwner:expectedOwner ?? .init(packageID:p,instanceID:id))
                case .retryAutomatic(let id):return try engine.retryBridgeLocked(id,expectedOwner:expectedOwner)
                default:return try engine.updateLocked{s in try expectedOwner?.validate(s);try command.apply(to:&s)}
                }
            },followup:followup)
        }
    }
    // Reserve the whole confirmed plan on the serial queue. Durability is still per item:
    // check all identities/capacity first, stop at the first runtime failure, keep the suffix.
    // Other queued commands never interleave. The UI sees one final state, never nine repaints.
    func deleteBatch(_ owners:[HostCommandOwner],followups:[UUID:any HostCommitFollowup]=[:]) async throws->LibraryDeleteBatchResult {
        try await enqueue{engine in
            var removed=[UUID](),stopped:UUID?,failure:String?,warnings=[String]()
            let commit=try engine.tagged({
                guard !owners.isEmpty, owners.count<=HostLimits.maxPackages,
                      Set(owners.map(\.packageID)).count==owners.count,
                      Set(owners.map(\.instanceID)).count==owners.count else{throw HostError.invalid("请选择不同的自建组件")}
                let disk=try engine.store()
                var state=try disk.load(), proposed=state
                for o in owners {
                    guard !BuiltinCatalog.isFeaturedPackage(o.packageID),o.packageName != nil,o.packageVersion != nil else{
                        throw HostError.conflict("内置组件或未确认的组件不能批量删除")
                    }
                    try o.validate(proposed)
                    try proposed.removeComponent(o.packageID)
                }
                _=try disk.preflight(proposed,allowLegacyReduction:true)
                for o in owners {
                    do{
                        state=try engine.deleteComponentLocked(o.packageID,expectedOwner:o,deferBridgeFlush:true)
                        removed.append(o.packageID)
                        if let warning=followups[o.packageID]?.afterCommit(state){warnings.append(warning)}
                    }catch{
                        stopped=o.packageID;failure=error.localizedDescription
                        break
                    }
                }
                if !removed.isEmpty{
                    if !engine.storageNeedsReduction{engine.syncBridge(&state,disk:disk,notify:false)}
                    else{_=try? LocalSnapshotBridge.publishPendingDeletions(state.deletedComponents ?? [:])}
                    LocalSnapshotBridge.requestReloads()
                }
                return state
            })
            return .init(commit:commit,removed:removed,stoppedAt:stopped,failure:failure,cleanupWarnings:warnings)
        }
    }
    func performEdit<E:HostStateEdit>(_ edit:E)async throws->HostCommit{
        try await enqueue{engine in try engine.tagged({try engine.updateLocked{s in s=try edit.applying(to:s)}})}
    }
    func performFile<C:HostFileCommand>(_ command:C)async throws->C.Output{
        try await enqueue{_ in try command.execute()}
    }
    func performOwnedFile<C:HostOwnedFileCommand>(_ command:C)async throws->C.Output{
        try await enqueue{engine in
            let current=try engine.store().readExistingForOwnedFile()
            try command.authority.validateDraftBase(in:current)
            return try command.execute()
        }
    }
    func backupSnapshotAsync()async throws->HostState{
        try await enqueue{engine in try engine.store().load()}
    }
    func stageAndRequestAsync(instanceID:UUID,expectedPackageID:UUID?=nil)async throws->StagedPublication{
        try await enqueue{engine in try engine.stageAndRequestLocked(instanceID:instanceID,expectedPackageID:expectedPackageID)}
    }
    func requestPublicationAsync(instanceID:UUID)async throws->StagedPublication{
        try await enqueue{engine in try engine.requestPublicationLocked(instanceID:instanceID)}
    }

    // Original durability and bridge transaction order. Stage A does not
    // batch writes, compact tombstones, change Keychain, or migrate schema.
    private func loadLocked()throws->HostState{
        let disk=try store();let loaded=try disk.loadWithStatus();var s=loaded.state
        recordReduction(loaded.requiresReduction)
        if !loaded.requiresReduction,Date().timeIntervalSince(lastAutoPass)>30{syncBridge(&s,disk:disk)}
        return s
    }
    private func syncBridge(_ s:inout HostState,disk:HostDiskStore,priority:UUID?=nil,notify:Bool=true){
        lastAutoPass=Date()
        guard LocalSnapshotBridge.canAttempt else{return}
        for i in s.instances{
            if let p=s.package(i.packageID),p.template.composition?.modules.contains(where:{$0.kind.isWork})==true,
               let last=s.bridgeSent?[i.id],Date().timeIntervalSince(last.requestedAt)>48*3600{
                s.bridgeOutbox=s.bridgeOutbox ?? [];s.bridgeOutbox?.insert(i.id)
            }
        }
        // Cleanup only payloads whose exact revision+hash were consumed.
        for id in Array(s.bridgeSent?.keys ?? Dictionary<UUID,PublicationReceipt>().keys){try? LocalSnapshotBridge.cleanupAcknowledged(id)}
        for (id,revision) in s.deletedComponents ?? [:]{
            if let ack=LocalSnapshotBridge.receipt(id),ack.revision==revision,ack.deleted,
               ack.sha256==WidgetCodec.sha256(Data()){
                // Never release a pending deletion when acknowledged-payload
                // cleanup failed. The consumer must have verified removal.
                do{try LocalSnapshotBridge.cleanupDeletionAcknowledged(id,revision:revision);s.deletedComponents?.removeValue(forKey:id)}catch{}
            }
        }
        let records=s.instances.compactMap{i -> CatalogRecord? in
            guard let p=s.package(i.packageID) else{return nil}
            return .init(packageID:p.id,packageName:p.name,instanceID:i.id,instanceName:i.name)
        }
        var changed=false
        do{
            try LocalSnapshotBridge.publishCatalog(records)
            changed=try LocalSnapshotBridge.publishPendingDeletions(s.deletedComponents ?? [:])
            LocalSnapshotBridge.recordCatalogFailure(false)
        }catch{LocalSnapshotBridge.recordCatalogFailure(true)}
        let ready=(s.bridgeOutbox ?? []).sorted{a,b in
            if a==priority{return b != priority}
            if b==priority{return false}
            return a.uuidString<b.uuidString
        }
        for id in ready{
            let attempt=UUID(),now=Date()
            do{
                let staged=try s.prepareBridge(id,now:now)
                // Persist revision before exposing it to the other process.
                try disk.save(s)
                let r=staged.request
                let e=LocalBridgeEnvelope(instanceID:id,revision:r.revision,sha256:r.sha256,data:staged.data,publicationID:r.publicationID)
                try LocalSnapshotBridge.publish(e)
                s.bridgeSent=s.bridgeSent ?? [:]
                s.bridgeSent?[id]=PublicationReceipt(instanceID:id,revision:r.revision,publicationID:r.publicationID,byteCount:r.byteCount,sha256:r.sha256,requestedAt:now)
                s.bridgeOutbox?.remove(id)
                try disk.save(s);changed=true
                HostPublicationDiagnostics.record(.init(attemptID:attempt,instanceID:id,startedAt:now,updatedAt:Date(),phase:.bridgeQueued,revision:r.revision))
            }catch{
                let reason=PublicationAttempt.Phase.failure(error)
                HostPublicationDiagnostics.record(.init(attemptID:attempt,instanceID:id,startedAt:now,updatedAt:Date(),phase:reason == .capacity ? .capacity:.bridgeFailed))
            }
        }
        _=try? disk.save(s)
        if changed && notify{LocalSnapshotBridge.requestReloads()}
    }
    private func retryBridgeLocked(_ id:UUID,expectedOwner:HostCommandOwner?=nil)throws->HostState {
        let disk=try store();var s=try disk.load()
        try expectedOwner?.validate(s)
        guard s.instance(id) != nil else{throw HostError.unavailable("组件不存在")}
        s.bridgeOutbox=s.bridgeOutbox ?? [];s.bridgeOutbox?.insert(id)
        try disk.save(s);syncBridge(&s,disk:disk,priority:id);return s
    }
    private func deleteComponentLocked(_ componentID:UUID,expectedOwner:HostCommandOwner?=nil,deferBridgeFlush:Bool=false)throws->HostState {
        let disk=try store();var s=try disk.load()
        try expectedOwner?.validate(s)
        guard !BuiltinCatalog.isFeaturedPackage(componentID) else{throw HostError.conflict("内置组件不可删除，可恢复默认设计")}
        guard let row=s.instances.first(where:{$0.packageID==componentID}),row.revision<999_999 else{throw HostError.unavailable("组件不存在")}
        // Refuse to remove host data if we cannot create a signed
        // tombstone. The previous private snapshot remains visible until
        // extension has truly acknowledged its removal.
        let next=max(1,row.revision+1)
        let deletion=LocalBridgeEnvelope(instanceID:row.id,revision:next,sha256:WidgetCodec.sha256(Data()),data:nil,publicationID:nil)
        // Preflight the *complete* new state before any shared side effect.
        // If the eventual atomic disk write fails, the same revision/digest
        // can be retried safely; do not claim the host record was removed.
        var updated=s
        try updated.removeComponent(componentID)
        _=try disk.preflight(updated,allowLegacyReduction:true)
        try publishDeletion(deletion)
        let reduction:Bool
        do{reduction=try disk.save(updated,allowLegacyReduction:true)}
        catch{
            LocalSnapshotBridge.requestReloads()
            throw HostError.io("桌面删除已请求，但本机记录未保存。请重试删除；不会恢复旧桌面数据")
        }
        s=updated;recordReduction(reduction)
        if deferBridgeFlush{return s}
        if !reduction{syncBridge(&s,disk:disk)}
        else{_=try? LocalSnapshotBridge.publishPendingDeletions(s.deletedComponents ?? [:])}
        LocalSnapshotBridge.requestReloads();return s
    }
    private func updateLocked(_ mutate:(inout HostState)throws->Void)throws->HostState {
        let disk=try store()
        var s=try disk.load();let previous=s
        try mutate(&s)
        try s.validateRenderableChanges(from:previous)
        try s.recordVersions(from:previous)
        s.markBridgeChanges(from:previous)
        let reduction=try disk.save(s,allowLegacyReduction:true)
        recordReduction(reduction)
        if !reduction{syncBridge(&s,disk:disk)}
        return s
    }
    private func stageAndRequestLocked(instanceID:UUID,expectedPackageID:UUID?=nil)throws->StagedPublication {
        let disk=try store()
        var state=try disk.load()
        guard let instance=state.instance(instanceID),expectedPackageID==nil || instance.packageID==expectedPackageID || state.legacyIdentity?[instanceID]?.packageID==expectedPackageID else{throw HostError.invalid("所选实例不属于该组件，请重新选择")}
        let pending=try state.stageAndRequest(instanceID:instanceID)
        try disk.save(state)
        return pending
    }
    private func requestPublicationLocked(instanceID:UUID)throws->StagedPublication {
        let disk=try store()
        var s=try disk.load()
        guard let pending=s.pending,pending.request.instanceID==instanceID else {
            throw HostError.unavailable("没有该实例的待发布版本，请先在主应用暂存")
        }
        let r=pending.request
        s.lastRequest=PublicationReceipt(instanceID:r.instanceID,revision:r.revision,publicationID:r.publicationID,
                                        byteCount:r.byteCount,sha256:r.sha256,requestedAt:Date())
        try disk.save(s)
        return pending
    }

    #if !os(iOS)
    // Isolated native domain benchmark only; no synchronous writer in the
    // iOS product repository. The old q.sync pattern is retained for a fair
    // same-workload comparison without loading production data.
    func syncUpdate(_ mutate:(inout HostState)throws->Void)throws->HostState{try q.sync{try updateLocked(mutate)}}
    #endif
}
enum HostRepository{
    private static let engine=HostRepositoryEngine(store:{try store()})
    private static let builtinDefaults=Result{try BuiltinCatalog.editableDefaults()}
    private static func store()throws->HostDiskStore {
        guard ProcessIdentity.isHost else{throw HostError.unavailable("仅主应用可读取宿主数据")}
        guard let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else{throw HostError.io("主应用目录")}
        return HostDiskStore(root:base.appendingPathComponent("WidgetHostMVP",isDirectory:true),featuredDefaults:try builtinDefaults.get(),initializeSharedWorkDefault:true)
    }
    // The immutable read is outside the mutation queue. Atomic file replacement
    // guarantees either the old or the new snapshot; never save/sync in a query.
    static func configurationCatalog()throws->[CatalogRecord]{
        guard ProcessIdentity.isHost,let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else{
            throw HostError.unavailable("仅主应用可读取宿主目录")
        }
        return try HostDiskStore(root:base.appendingPathComponent("WidgetHostMVP",isDirectory:true)).readConfigurationCatalog()
    }

    static func perform(_ command:HostCommand,expectedOwner:HostCommandOwner?=nil,followup:(any HostCommitFollowup)?=nil)async throws->HostCommit{
        try await engine.perform(command,expectedOwner:expectedOwner,followup:followup)
    }
    static func deleteBatch(_ owners:[HostCommandOwner],followups:[UUID:any HostCommitFollowup])async throws->LibraryDeleteBatchResult{
        try await engine.deleteBatch(owners,followups:followups)
    }
    static func performEdit<E:HostStateEdit>(_ edit:E)async throws->HostCommit{try await engine.performEdit(edit)}
    static func performFile<C:HostFileCommand>(_ command:C)async throws->C.Output{try await engine.performFile(command)}
    static func performOwnedFile<C:HostOwnedFileCommand>(_ command:C)async throws->C.Output{try await engine.performOwnedFile(command)}
    static func backupSnapshotAsync()async throws->HostState{try await engine.backupSnapshotAsync()}
    static func stageAndRequestAsync(instanceID:UUID,expectedPackageID:UUID?=nil)async throws->StagedPublication{
        try await engine.stageAndRequestAsync(instanceID:instanceID,expectedPackageID:expectedPackageID)
    }
    static func requestPublicationAsync(instanceID:UUID)async throws->StagedPublication{
        try await engine.requestPublicationAsync(instanceID:instanceID)
    }

}
