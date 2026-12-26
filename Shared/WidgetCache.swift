import Foundation

struct PublishedDisplay {
    let plan:RenderPlan
    let receipt:PublishedReceipt
    let isFallback:Bool
    let hasPrevious:Bool
}
struct CacheRecord:Codable,Equatable {
    var displayName:String
    var current:PublishedReceipt
    var previous:PublishedReceipt?
    var maxRevision:Int
}
struct CacheIndex:Codable,Equatable {
    var schemaVersion:Int=1
    var items:[UUID:CacheRecord]=[:]
    var tombstones:[UUID:Int]?=nil
    var receipts:[PublishedReceipt]{items.values.flatMap{r in [r.current]+(r.previous.map{[$0]} ?? [])}}
    func validate()throws{
        guard schemaVersion==1,items.count<=HostLimits.maxInstances,
              (tombstones ?? [:]).count<=512,(tombstones ?? [:]).allSatisfy({items[$0.key]==nil && (1...999_999).contains($0.value)})
        else{throw HostError.invalid("扩展缓存版本或容量")}
        var used=0
        for (id,record) in items{
            guard SchemaValidator.cleanName(record.displayName,max:48),
                  (1...999_999).contains(record.maxRevision),
                  record.current.instanceID==id,record.current.revision<=record.maxRevision
            else{throw HostError.invalid("缓存索引身份")}
            for r in [record.current]+(record.previous.map{[$0]} ?? []){
                guard r.instanceID==id,(1...record.maxRevision).contains(r.revision),
                      (1...HostLimits.publicationBytes).contains(r.byteCount),WidgetCodec.validSHA(r.sha256)
                else{throw HostError.invalid("缓存凭据")}
                guard r.byteCount<=HostLimits.maxCacheBytes-used else{throw HostError.invalid("扩展缓存容量")}
                used+=r.byteCount
            }
            if let previous=record.previous {
                guard previous.publicationID != record.current.publicationID,
                      previous.revision != record.current.revision else{throw HostError.invalid("重复缓存版本")}
            }
        }
    }
}

// This low-level transaction store is exercised with an isolated test
// directory. Production access is solely through the guarded WidgetRepository.
struct PlanCache {
    let root:URL
    private var indexURL:URL{root.appendingPathComponent("index.json")}
    private var fileLimit:Int{HostLimits.publicationBytes}
    private var indexLimit:Int{524_288}
    private func filename(_ r:PublishedReceipt)->String {
        "plan-"+r.instanceID.uuidString.lowercased()+"-"+r.publicationID.uuidString.lowercased()+".json"
    }
    private func path(_ r:PublishedReceipt)->URL{root.appendingPathComponent(filename(r))}
    private func ownedPlanName(_ name:String)->Bool {
        guard name.hasPrefix("plan-"),name.hasSuffix(".json") else{return false}
        let s=String(name.dropFirst(5).dropLast(5))
        guard s.count==73 else{return false}
        let a=String(s.prefix(36)),b=String(s.suffix(36))
        return s.dropFirst(36).first=="-" && UUID(uuidString:a)?.uuidString.lowercased()==a && UUID(uuidString:b)?.uuidString.lowercased()==b
    }
    func index()throws->CacheIndex{
        try AtomicFiles.directory(root)
        guard FileManager.default.fileExists(atPath:indexURL.path) else{return CacheIndex()}
        let data=try AtomicFiles.read(indexURL,maxBytes:indexLimit)
        try WidgetCodec.inspectJSON(data)
        let result=try WidgetCodec.decoder().decode(CacheIndex.self,from:data);try result.validate()
        return result
    }
    private func saveIndex(_ index:CacheIndex)throws{
        try index.validate();try AtomicFiles.write(WidgetCodec.encoder().encode(index),to:indexURL,maxBytes:indexLimit)
    }
    private func cleanup(_ index:CacheIndex){
        let keep=Set(index.receipts.map{filename($0)})
        // Only remove canonical files of this product's own cache that no
        // validated receipt references. Never traverse any other directory.
        guard let files=try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey]) else{return}
        for f in files where ownedPlanName(f.lastPathComponent) && !keep.contains(f.lastPathComponent){
            if let a=try? f.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),a.isRegularFile==true,a.isSymbolicLink != true{
                try? FileManager.default.removeItem(at:f)
            }
        }
    }
    private func verify(_ r:PublishedReceipt)throws->RenderPlan{
        let bytes=try AtomicFiles.read(path(r),maxBytes:fileLimit,exact:r.byteCount)
        guard WidgetCodec.sha256(bytes)==r.sha256 else{throw HostError.invalid("缓存 SHA256 不一致")}
        let p=try WidgetCodec.decodePlan(bytes)
        guard p.instanceID==r.instanceID,p.publicationID==r.publicationID,p.revision==r.revision else{throw HostError.invalid("缓存版本身份不一致")}
        return p
    }
    // An expanded work profile reveals working hours; derived daily pay can
    // also be used to estimate a monthly salary. Treat BOTH as sensitive.
    private func historical(_ r:PublishedReceipt)->RenderPlan? {
        guard let p=try? verify(r),p.composition?.workReadout==nil else{return nil}
        return p
    }
    // All entries derive their grouping from a verified current or previous
    // plan; this works for old v0.1 indexes without new metadata fields.
    func catalog()throws->[CatalogRecord] {
        let idx=try index()
        return idx.items.compactMap{ id,record in
            guard let plan=(try? verify(record.current)) ?? record.previous.flatMap(historical) else{return nil}
            return .init(packageID:plan.packageID,packageName:plan.packageName,
                         instanceID:id,instanceName:plan.instanceName)
        }
    }
    func display(instanceID:UUID)throws->PublishedDisplay?{
        let idx=try index()
        guard let r=idx.items[instanceID] else{return nil}
        if let p=try? verify(r.current){
            let hasPrev=p.composition?.workReadout==nil && r.previous.flatMap(historical) != nil
            return .init(plan:p,receipt:r.current,isFallback:false,hasPrevious:hasPrev)
        }
        if let prior=r.previous,let plan=historical(prior){
            return .init(plan:plan,receipt:prior,isFallback:true,hasPrevious:false)
        }
        throw HostError.invalid("当前与上个快照均无法校验")
    }

    // Verification, immutable file write/readback, and index pointer change
    // are one serialized transaction at WidgetRepository. Failed writes never
    // advance index; uncommitted newly-created files are removed on failure.
    @discardableResult
    func commit(_ data:Data,expectedSHA:String,expectedInstance:UUID,
                expectedRevision:Int,expectedPublication:UUID)throws->PublishedReceipt{
        guard data.count<=fileLimit,WidgetCodec.validSHA(expectedSHA),WidgetCodec.sha256(data)==expectedSHA else{throw HostError.invalid("传输SHA或大小")}
        let plan=try WidgetCodec.decodePlan(data)
        guard plan.instanceID==expectedInstance,plan.revision==expectedRevision,plan.publicationID==expectedPublication,
              BuiltinCatalog.isEditablePair(packageID:plan.packageID,instanceID:plan.instanceID) else{throw HostError.invalid("接收实例或发布身份不一致")}
        var idx=try index()
        guard idx.tombstones?[plan.instanceID]==nil else{throw HostError.conflict("组件已删除，拒绝旧计划")}
        let old=idx.items[plan.instanceID]
        if let old,old.current.publicationID==plan.publicationID,old.current.sha256==expectedSHA{
            _=try verify(old.current);return old.current // idempotent explicit retry
        }
        if let old {guard plan.revision>old.maxRevision else{throw HostError.conflict("旧版本或重复修订号")}}
        let receipt=PublishedReceipt(instanceID:plan.instanceID,revision:plan.revision,publicationID:plan.publicationID,
                                     byteCount:data.count,sha256:expectedSHA,receivedAt:Date())
        let prior=old.flatMap{r->PublishedReceipt? in
            guard plan.composition?.workReadout==nil else{return nil}
            if let p=try? verify(r.current) {return p.composition?.workReadout==nil ? r.current:nil}
            if let p=r.previous,historical(p) != nil {return p}
            return nil
        }
        // Clean previous orphan files before potentially reusing a filename.
        cleanup(idx)
        idx.items[plan.instanceID]=CacheRecord(displayName:plan.instanceName,current:receipt,previous:prior,maxRevision:plan.revision)
        try idx.validate()
        // Committed plans cap is 12MiB; temporary atomic write may use up
        // to 1MiB extra. Refuse unexpectedly large physical directories.
        let budget=HostLimits.maxCacheBytes+HostLimits.publicationBytes+indexLimit-data.count
        var physical=0
        for url in try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.fileSizeKey,.isRegularFileKey]){
            guard let a=try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey]),a.isRegularFile==true,let n=a.fileSize else{continue}
            guard n>=0,n<=budget-physical else{throw HostError.invalid("实际缓存容量不足")}
            physical+=n
        }
        let target=path(receipt)
        guard !FileManager.default.fileExists(atPath:target.path) else{throw HostError.conflict("发布文件已存在")}
        var created=false,committed=false
        defer{
            if created && !committed {try? FileManager.default.removeItem(at:target)}
        }
        // Write only an internally constructed UUID filename in own sandbox.
        try AtomicFiles.write(data,to:target,maxBytes:fileLimit);created=true
        let reread=try verify(receipt)
        guard reread==plan else{throw HostError.io("写后复验")}
        try saveIndex(idx);committed=true
        cleanup(idx)
        return receipt
    }
    func delete(instanceID:UUID,revision:Int)throws{
        guard !BuiltinCatalog.isReservedInstance(instanceID) else{throw HostError.conflict("内置组件不可删除")}
        var index=try index()
        if let prior=index.tombstones?[instanceID],prior>=revision{return}
        if let live=index.items[instanceID],revision<=live.maxRevision{throw HostError.conflict("旧删除修订")}
        guard (1...999_999).contains(revision) else{throw HostError.invalid("删除修订")}
        index.items.removeValue(forKey:instanceID)
        index.tombstones=index.tombstones ?? [:];index.tombstones?[instanceID]=revision
        try saveIndex(index);cleanup(index)
    }
    @discardableResult
    func rollback(instanceID:UUID)throws->PublishedReceipt{
        var idx=try index()
        guard var record=idx.items[instanceID],let previous=record.previous else{throw HostError.unavailable("无可回退版本")}
        guard let recovered=historical(previous) else{throw HostError.unavailable("班次或工资快照不能回退")}
        let current=try? verify(record.current)
        guard current?.composition?.workReadout==nil else{throw HostError.unavailable("班次或工资快照不能回退")}
        let currentValid=current != nil
        let former=record.current
        record.current=previous;record.previous=currentValid ? former:nil;record.displayName=recovered.instanceName
        idx.items[instanceID]=record
        try saveIndex(idx);cleanup(idx)
        return previous
    }
}

enum WidgetRepository {
    private static let q=DispatchQueue(label:"WidgetHostMVP.extension.transactions")
    private static func cache()throws->PlanCache {
        guard ProcessIdentity.isWidget else{throw HostError.unavailable("仅 WidgetKit 扩展可读取发布缓存")}
        guard let root=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else{throw HostError.io("扩展目录")}
        return PlanCache(root:root.appendingPathComponent("WidgetHostMVP",isDirectory:true).appendingPathComponent("Published",isDirectory:true))
    }
    // True only after the envelope was applied and the matching receipt saved.
    @discardableResult static func receiveLocalBridge(_ id:UUID)throws->Bool{
        try q.sync{
            guard let e=try LocalSnapshotBridge.envelope(id) else{return false}
            let c=try cache()
            if e.tombstone{try c.delete(instanceID:id,revision:e.revision)}
            else if let data=e.data,let publication=e.publicationID{
                _=try c.commit(data,expectedSHA:e.sha256,expectedInstance:id,expectedRevision:e.revision,expectedPublication:publication)
            }else{throw HostError.invalid("本地桥数据")}
            try LocalSnapshotBridge.acknowledge(.init(instanceID:id,revision:e.revision,sha256:e.sha256,deleted:e.tombstone,receivedAt:Date()))
            return true
        }
    }
    static func names()throws->[UUID:String] {
        try q.sync { try cache().index().items.mapValues(\.displayName) }
    }
    static func catalog()throws->[CatalogRecord] {
        try q.sync { try cache().catalog() }
    }
    static func display(_ id:UUID)throws->PublishedDisplay? {
        try q.sync {try cache().display(instanceID:id)}
    }
    static func isDeleted(_ id:UUID)->Bool {
        (try? q.sync {try cache().index().tombstones?[id] != nil}) ?? false
    }
    static func error(_ id:UUID)->String? {
        guard ProcessIdentity.isWidget else{return nil}
        return UserDefaults.standard.string(forKey:"widgethost.mvp.error."+id.uuidString)
    }
    static func noteError(_ id:UUID,_ message:String){
        guard ProcessIdentity.isWidget else{return}
        UserDefaults.standard.set(String(message.prefix(100)),forKey:"widgethost.mvp.error."+id.uuidString)
    }
    static func commit(_ data:Data,sha:String,instance:UUID,revision:Int,publication:UUID)throws{
        try q.sync{
            _=try cache().commit(data,expectedSHA:sha,expectedInstance:instance,expectedRevision:revision,expectedPublication:publication)
            UserDefaults.standard.removeObject(forKey:"widgethost.mvp.error."+instance.uuidString)
        }
    }
    static func rollback(_ id:UUID)throws{
        try q.sync{
            _=try cache().rollback(instanceID:id)
            UserDefaults.standard.removeObject(forKey:"widgethost.mvp.error."+id.uuidString)
        }
    }
}
