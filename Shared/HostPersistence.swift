import Foundation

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
enum AtomicFiles {
    static func directory(_ url:URL,create:Bool=true)throws {
        if create {try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)}
        let attrs=try url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard attrs.isDirectory==true,attrs.isSymbolicLink != true else{throw HostError.io("目录不可用")}
    }
    static func read(_ url:URL,maxBytes:Int,exact:Int?=nil)throws->Data {
        let p=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard p.isRegularFile==true,p.isSymbolicLink != true,
              let size=p.fileSize,size>0,size<=maxBytes,exact==nil || size==exact
        else{throw HostError.invalid("文件类型或大小")}
        let handle=try FileHandle(forReadingFrom:url)
        defer{try? handle.close()}
        var bytes=Data()
        bytes.reserveCapacity(size)
        while bytes.count<=maxBytes {
            let left=maxBytes+1-bytes.count
            guard let chunk=try handle.read(upToCount:min(65_536,left)),!chunk.isEmpty else{break}
            bytes.append(chunk)
            guard bytes.count<=maxBytes,bytes.count<=size else{throw HostError.invalid("文件长度变化或超限")}
        }
        guard bytes.count==size else{throw HostError.invalid("文件读取不完整")}
        return bytes
    }
    static func write(_ data:Data,to url:URL,maxBytes:Int)throws {
        guard !data.isEmpty,data.count<=maxBytes else{throw HostError.invalid("文件超限")}
        // Never take a filename from user text. Callers construct fixed or
        // validated UUID names, and use same-volume atomic replacement.
        try data.write(to:url,options:.atomic)
    }
}
struct StagedPublication:Codable,Equatable {
    let request:PublicationRequest
    let data:Data
}

// Host-side attempt status, not a delivery receipt. A missing attempt means
// the host did not observe an invocation; it cannot diagnose why WidgetKit
// did not route it. Only one small record, never raw error text or plan data.
struct PublicationAttempt:Codable,Equatable {
    enum Phase:String,Codable {
        case preparing, relayRequested, invalidSelection, invalidContent, capacity, conflict, unavailable, storage

        static func failure(_ error:Error)->Self {
            guard let host=error as? HostError else{return .storage}
            switch host {
            case .invalid(let reason):
                if ["组件ID","所选实例不属于该组件，请重新选择"].contains(reason){return .invalidSelection}
                if ["发布计划超过1MiB","文件超限","实例版本上限"].contains(reason){return .capacity}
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
struct HostState:Codable,Equatable {
    var schemaVersion:Int=1
    var packages:[ComponentPackage]=[]
    var instances:[InstanceRecord]=[]
    var globalValues:[String:ParameterValue]=[:]
    var componentValues:[UUID:[String:ParameterValue]]=[:]
    var sharedWorkProfile:LocalWorkProfile?=nil
    var instanceWorkProfiles:[UUID:LocalWorkProfile]?=nil
    var privateMonthlyPay:[UUID:String]?=nil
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

    func validate()throws {
        guard schemaVersion==1,packages.count<=HostLimits.maxPackages,instances.count<=HostLimits.maxInstances,
              Set(packages.map(\.id)).count==packages.count,Set(instances.map(\.id)).count==instances.count,
              !packages.contains(where:{BuiltinCatalog.isReservedPackage($0.id)}),
              !instances.contains(where:{BuiltinCatalog.isReservedInstance($0.id)})
        else{throw HostError.invalid("本地状态版本、数量或重复ID")}
        if let profile=sharedWorkProfile{_=try profile.engine()}
        for (id,profile) in instanceWorkProfiles ?? [:]{
            guard let i=instance(id),package(i.packageID)?.template.composition?.modules.contains(where:{$0.kind.isWork})==true else{throw HostError.invalid("无工作模块的实例班表")};_=try profile.engine()
        }
        for (id,amount) in privateMonthlyPay ?? [:]{
            guard let i=instance(id),package(i.packageID)?.template.composition?.modules.contains(where:{$0.kind == .earnedToday})==true else{throw HostError.invalid("无工资模块的实例金额")};_=try MonthlyPay(cny:amount)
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
            let plan=try WidgetCompiler.compile(package:p,instance:i,globals:globalValues,component:componentValues[p.id] ?? [:],
                                                revision:revision,publicationID:publication,createdAt:now,workProfile:instanceWorkProfiles?[i.id] ?? sharedWorkProfile,monthlyPay:privateMonthlyPay?[i.id])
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

struct HostDiskStore {
    let root:URL
    private var file:URL{root.appendingPathComponent("host-state.json")}
    func load()throws->HostState {
        try AtomicFiles.directory(root)
        if !FileManager.default.fileExists(atPath:file.path){
            // New installations start without user-created projects. Existing
            // files (including all previously imported examples) are untouched.
            let initial=HostState();try save(initial);return initial
        }
        let data=try AtomicFiles.read(file,maxBytes:HostLimits.maxHostStateBytes)
        try WidgetCodec.inspectJSON(data,maxNodes:150_000)
        var state=try WidgetCodec.decoder().decode(HostState.self,from:data)
        let migrated=try state.migrateTitleScopes()
        try state.validate()
        if migrated {try save(state)}
        return state
    }
    func save(_ state:HostState)throws {
        try state.validate()
        try AtomicFiles.directory(root)
        let data=try WidgetCodec.encoder().encode(state)
        // Single host-state transaction: parameters and staged bytes commit
        // together. Corrupt state is never replaced by seeded defaults.
        try AtomicFiles.write(data,to:file,maxBytes:HostLimits.maxHostStateBytes)
    }
}
enum HostRepository {
    private static let q=DispatchQueue(label:"WidgetHostMVP.host.transactions")
    private static func store()throws->HostDiskStore {
        guard ProcessIdentity.isHost else{throw HostError.unavailable("仅主应用可读取宿主数据")}
        guard let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else{throw HostError.io("主应用目录")}
        return HostDiskStore(root:base.appendingPathComponent("WidgetHostMVP",isDirectory:true))
    }
    static func load()throws->HostState { try q.sync{try store().load()} }
    @discardableResult static func update(_ mutate:(inout HostState)throws->Void)throws->HostState {
        try q.sync {
            let disk=try store()
            var s=try disk.load()
            try mutate(&s)
            try disk.save(s)
            return s
        }
    }
    // User-triggered direct sync avoids the separate prepare step. The
    // caller still uses a real system AppIntent continuation.
    static func stageAndRequest(instanceID:UUID,expectedPackageID:UUID?=nil)throws->StagedPublication {
        try q.sync {
            let disk=try store()
            var state=try disk.load()
            guard let instance=state.instance(instanceID),expectedPackageID==nil || instance.packageID==expectedPackageID else{throw HostError.invalid("所选实例不属于该组件，请重新选择")}
            let pending=try state.stageAndRequest(instanceID:instanceID)
            try disk.save(state)
            return pending
        }
    }
    // Called only by the public HOST AppIntent from an explicit widget button.
    // Keep the staged revision until a subsequent edit/staging operation.
    // LastRequest is not a delivery receipt.
    static func requestPublication(instanceID:UUID)throws->StagedPublication {
        try q.sync{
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
    }
}
