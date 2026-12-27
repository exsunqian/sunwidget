import Foundation
import Darwin

// Standalone experiment: no product mutation, real device Keychain, or user data.
// Uses the actual product WidgetCodec/HostState/RenderPlan validators READ-ONLY.
let probePlanLimit=4*1_048_576,probeEnvelopeLimit=8*1_048_576,probeQueueLimit=12*1_048_576
let probeCacheLimit=24*1_048_576,probeMetadataLimit=65_536,probeMembers=59
enum ProbeError:LocalizedError{
    case rejected(String)
    var errorDescription:String?{switch self{case .rejected(let s):return s}}
}
func require(_ value:Bool,_ message:String)throws{if !value{throw ProbeError.rejected(message)}}
func pidKey(_ id:UUID)->String{id.uuidString.lowercased()}
func sameHead(_ a:V2Head?,_ b:V2Head?)->Bool{a==b}

enum PDisk {
    static func exists(_ u:URL)throws->Bool{
        var st=stat()
        if u.path.withCString({Darwin.lstat($0,&st)})==0{return true}
        if errno==ENOENT{return false}
        throw ProbeError.rejected("lstat failed")
    }
    static func dir(_ u:URL)throws{
        try FileManager.default.createDirectory(at:u,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var st=stat()
        try require(u.path.withCString{Darwin.lstat($0,&st)}==0 && (st.st_mode & mode_t(S_IFMT))==mode_t(S_IFDIR),"unsafe directory")
    }
    static func read(_ u:URL,limit:Int,exact:Int?=nil)throws->Data{
        // Same actual product bounded reader: open(O_NOFOLLOW|O_NONBLOCK),
        // fstat the opened inode, regular file, size, exact bytes, restat mtime.
        try AtomicFiles.readChecked(u,maxBytes:limit,exact:exact)
    }
    static func load<T:Decodable>(_ t:T.Type,_ u:URL,limit:Int=probeMetadataLimit,nodes:Int=20_000)throws->T{
        let d=try read(u,limit:limit);try WidgetCodec.inspectJSON(d,maxNodes:nodes)
        return try WidgetCodec.decoder().decode(t,from:d)
    }
    static func size(_ u:URL)throws->Int{
        var st=stat()
        try require(u.path.withCString{Darwin.lstat($0,&st)}==0 && (st.st_mode & mode_t(S_IFMT))==mode_t(S_IFREG) && st.st_size>=0,"nonregular file")
        return Int(st.st_size)
    }
    static func flushDir(_ u:URL)throws{
        let fd=u.path.withCString{Darwin.open($0,O_RDONLY|O_DIRECTORY|O_CLOEXEC|O_NOFOLLOW)}
        try require(fd>=0,"open dir for flush");defer{Darwin.close(fd)}
        try require(Darwin.fsync(fd)==0,"directory fsync failed")
    }
    static func write(_ d:Data,_ u:URL,limit:Int,temp:URL?=nil,fault:PFault?=nil,midStage:String?=nil)throws{
        try require(!d.isEmpty && d.count<=limit,"write size bound")
        let parent=u.deletingLastPathComponent()
        let tmp=temp ?? parent.appendingPathComponent(".tmp-"+UUID().uuidString)
        // Compare real regular-directory identities, not text paths: macOS
        // /var and /private/var or doubled separators can denote one inode.
        // Passing the same leaf through an alias must never be accepted.
        let tmpParent=tmp.deletingLastPathComponent()
        var dstDirectory=stat(),tmpDirectory=stat()
        try require(parent.path.withCString{Darwin.lstat($0,&dstDirectory)}==0 &&
            tmpParent.path.withCString{Darwin.lstat($0,&tmpDirectory)}==0 &&
            (dstDirectory.st_mode & mode_t(S_IFMT))==mode_t(S_IFDIR) &&
            (tmpDirectory.st_mode & mode_t(S_IFMT))==mode_t(S_IFDIR) &&
            dstDirectory.st_dev==tmpDirectory.st_dev && dstDirectory.st_ino==tmpDirectory.st_ino &&
            tmp.lastPathComponent != u.lastPathComponent,"invalid temp location")
        let fd=tmp.path.withCString{Darwin.open($0,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC|O_NOFOLLOW,0o600)}
        try require(fd>=0,"open exclusive temp")
        var renamed=false,closed=false
        defer{if !closed{Darwin.close(fd)};if !renamed{_ = tmp.path.withCString{Darwin.unlink($0)}}}
        try d.withUnsafeBytes{ buf in
            var cursor=0,tripped=false
            while cursor<buf.count{
                let length=midStage != nil ? min(buf.count-cursor,max(1,buf.count/2)):buf.count-cursor
                let n=Darwin.write(fd,buf.baseAddress!.advanced(by:cursor),length)
                if n<0 && errno==EINTR{continue}
                try require(n>0,"temp write failed");cursor+=n
                if !tripped,let fault,let midStage,cursor<buf.count{
                    tripped=true;try require(Darwin.fsync(fd)==0,"mid-temp flush")
                    try fault.at(midStage)
                }
            }
        }
        try require(Darwin.fsync(fd)==0,"file fsync failed")
        try require(Darwin.close(fd)==0,"fd close failed");closed=true
        let result=tmp.path.withCString{src in u.path.withCString{dst in Darwin.rename(src,dst)}}
        try require(result==0,"atomic rename failed");renamed=true
        try flushDir(parent)
    }
    static func save<T:Encodable>(_ x:T,_ u:URL,limit:Int=probeMetadataLimit)throws{
        try write(WidgetCodec.encoder().encode(x),u,limit:limit)
    }
    static func strictRemove(_ u:URL)throws{
        if try !exists(u){return}
        _=try size(u) // reject symlink, directory, FIFO, never traverse
        try require(u.path.withCString{Darwin.unlink($0)}==0,"strict unlink failed")
        try require(tryAbsent(u),"strict unlink not confirmed")
        try flushDir(u.deletingLastPathComponent())
    }
    private static func tryAbsent(_ u:URL)->Bool{(try? exists(u))==false}
    static func listed(_ u:URL)throws->[URL]{try FileManager.default.contentsOfDirectory(at:u,includingPropertiesForKeys:nil)}
}
enum PLock {
    static func with<T>(_ u:URL,_ body:()throws->T)throws->T{
        let fd=u.path.withCString{Darwin.open($0,O_RDWR|O_CREAT|O_CLOEXEC|O_NOFOLLOW,0o600)}
        try require(fd>=0,"lock open");defer{Darwin.close(fd)}
        var st=stat()
        try require(Darwin.fstat(fd,&st)==0 && (st.st_mode & mode_t(S_IFMT))==mode_t(S_IFREG),"lock must be regular inode")
        while probe_flock(fd,LOCK_EX) != 0{if errno != EINTR{throw ProbeError.rejected("lock failed")}}
        defer{_ = probe_flock(fd,LOCK_UN)}
        return try body()
    }
    static func unavailable(_ u:URL)throws->Bool{
        let fd=u.path.withCString{Darwin.open($0,O_RDWR|O_CLOEXEC|O_NOFOLLOW)}
        try require(fd>=0,"nonblocking lock open");defer{Darwin.close(fd)}
        if probe_flock(fd,LOCK_EX|LOCK_NB)==0{_ = probe_flock(fd,LOCK_UN);return false}
        try require(errno==EWOULDBLOCK,"unexpected lock failure");return true
    }
}
struct PFault {
    var crash:String?=nil
    var pause:String?=nil
    var ready:URL?=nil
    var release:URL?=nil
    func at(_ stage:String)throws{
        if crash==stage{Darwin._exit(73)}
        if pause==stage,let ready,let release{
            try PDisk.write(Data("ready".utf8),ready,limit:128)
            let end=Date().addingTimeInterval(20)
            while try !PDisk.exists(release){try require(Date()<end,"test gate timeout");usleep(4_000)}
        }
    }
}
// Known product-derived privacy classes, as a deterministic bit mask
// (not an unordered Set in a canonical authority digest). Arbitrary text
// entered by users cannot be classified automatically by this probe.
func privacyMask(_ p:RenderPlan)->Int{
    var mask=0
    if let work=p.composition?.workReadout{mask|=1;if work.salaryEnabled{mask|=2}}
    if p.weatherStation != nil{mask|=4}
    return mask
}
struct V2Head:Codable,Equatable,Sendable{
    let revision:Int,pub:UUID,sha:String,bytes:Int,privacy:Int
    var sensitive:Bool{privacy != 0}
    func validate()throws{
        try require((1...999_999).contains(revision) && WidgetCodec.validSHA(sha) &&
            (1...probePlanLimit).contains(bytes) && (0...7).contains(privacy) && (privacy&2==0 || privacy&1 != 0),"bad head")
    }
}
struct V2Row:Codable,Equatable,Sendable{
    let id:UUID,package:UUID,inc:UUID
    var floor:Int=0
    var allowedPrivacy:Int=0
    var head:V2Head?=nil
    func validate()throws{
        try require((0...999_999).contains(floor) && (0...7).contains(allowedPrivacy) &&
            BuiltinCatalog.isEditablePair(packageID:package,instanceID:id),"bad row")
        if let head{try head.validate();try require(head.revision==floor && head.privacy & ~allowedPrivacy == 0,"bad floor/privacy")}
    }
}
struct V2Stamp:Codable,Equatable,Sendable{
    let epoch:UUID,generation:UInt64,digest:String
}
struct V2Authority:Codable,Equatable,Sendable{
    let version:Int,epoch:UUID,generation:UInt64,complete:Bool,revokeUnlistedPriorIncarnations:Bool
    var rows:[String:V2Row]
    init(epoch:UUID=UUID(),generation:UInt64=1,rows:[String:V2Row]){
        version=2;self.epoch=epoch;self.generation=generation;complete=true;revokeUnlistedPriorIncarnations=true;self.rows=rows
    }
    func validate()throws{
        try require(version==2 && generation>0 && complete && revokeUnlistedPriorIncarnations && rows.count<=probeMembers &&
           Set(rows.values.map(\.inc)).count==rows.count && Set(rows.values.map(\.package)).count==rows.count,"bad/incomplete authority")
        for (key,row) in rows{try require(key==pidKey(row.id),"noncanonical row key");try row.validate()}
        try require(tryEncodedCount(self)<=probeMetadataLimit,"authority bytes")
    }
    func stamp()throws->V2Stamp{.init(epoch:epoch,generation:generation,digest:WidgetCodec.sha256(try WidgetCodec.encoder().encode(self)))}
}
private func tryEncodedCount<T:Encodable>(_ v:T)->Int{(try? WidgetCodec.encoder().encode(v).count) ?? Int.max}
struct V2Envelope:Codable,Equatable,Sendable{
    let version:Int,epoch:UUID,issued:UInt64,id:UUID,package:UUID,inc:UUID,head:V2Head,data:Data
    init(authority a:V2Authority,row:V2Row,head:V2Head,data:Data){
        version=2;epoch=a.epoch;issued=a.generation;id=row.id;package=row.package;inc=row.inc;self.head=head;self.data=data
    }
    func validateData()throws{
        try head.validate()
        try require(version==2 && issued>0 && data.count==head.bytes && WidgetCodec.sha256(data)==head.sha,"bad envelope bytes/protocol")
        let plan=try WidgetCodec.decodePlan(data) // actual product validator, not arbitrary padding/non-JSON.
        try require(plan.instanceID==id && plan.packageID==package && plan.publicationID==head.pub &&
               plan.revision==head.revision && privacyMask(plan)==head.privacy &&
               BuiltinCatalog.isEditablePair(packageID:package,instanceID:id),"bad actual RenderPlan identity/privacy")
    }
    func permits(_ a:V2Authority)throws{
        try validateData()
        guard let row=a.rows[pidKey(id)] else{throw ProbeError.rejected("revoked/unknown row")}
        try require(epoch==a.epoch && issued<=a.generation && row.package==package && row.inc==inc &&
                row.head==head && head.privacy & ~row.allowedPrivacy == 0,"stale or revoked exact head")
    }
}
struct V2Ack:Codable,Equatable,Sendable{
    let stamp:V2Stamp
    let current:[String:V2Head]
    let sweepComplete:Bool
    func validate()throws{
        try require(stamp.generation>0 && WidgetCodec.validSHA(stamp.digest) && current.count<=probeMembers,"ack bounds")
        for (id,h) in current{try require(UUID(uuidString:id).map(pidKey)==id,"ack row name");try h.validate()}
        try require(tryEncodedCount(self)<=probeMetadataLimit,"ack byte bound")
    }
}
enum MockRole{case host,widget,unrelated}
struct MockAccess{
    var read=true,write=true,writeThenError=false
    static let normal=MockAccess()
}
struct MockVault {
    let root:URL
    let role:MockRole
    let access:MockAccess
    var authorityURL:URL{root.appendingPathComponent("authority-v2.json")}
    var ackURL:URL{root.appendingPathComponent("ack-v2.json")}
    var migrationURL:URL{root.appendingPathComponent("migration-v2.json")}
    var v1:URL{root.appendingPathComponent("plan-v1")}
    var v2:URL{root.appendingPathComponent("plan-v2")}
    func prepare()throws{try PDisk.dir(root);try PDisk.dir(v1);try PDisk.dir(v2)}
    private func readAuth()throws{try require(role != .unrelated && access.read,"mock ACL read denied")}
    private func writeAuth(_ expected:MockRole)throws{try require(role==expected && access.write,"mock ACL write denied")}
    func authority()throws->V2Authority?{
        try readAuth();guard try PDisk.exists(authorityURL) else{return nil}
        let raw=try PDisk.read(authorityURL,limit:probeMetadataLimit);try WidgetCodec.inspectJSON(raw)
        let a=try WidgetCodec.decoder().decode(V2Authority.self,from:raw);try a.validate()
        try require(raw==WidgetCodec.encoder().encode(a),"noncanonical authority item");return a
    }
    func setAuthority(_ a:V2Authority)throws{
        try writeAuth(.host);try a.validate();try PDisk.save(a,authorityURL)
        if access.writeThenError{throw ProbeError.rejected("mock ambiguous return after atomic item write")}
    }
    func ack()throws->V2Ack?{
        try readAuth();guard try PDisk.exists(ackURL) else{return nil}
        let raw=try PDisk.read(ackURL,limit:probeMetadataLimit);try WidgetCodec.inspectJSON(raw)
        let a=try WidgetCodec.decoder().decode(V2Ack.self,from:raw);try a.validate()
        try require(raw==WidgetCodec.encoder().encode(a),"noncanonical ACK item");return a
    }
    func setAck(_ a:V2Ack)throws{try writeAuth(.widget);try a.validate();try PDisk.save(a,ackURL)}
    func migration()throws->V2MigrationGrant?{
        try readAuth();guard try PDisk.exists(migrationURL) else{return nil}
        let raw=try PDisk.read(migrationURL,limit:probeMetadataLimit);try WidgetCodec.inspectJSON(raw)
        let g=try WidgetCodec.decoder().decode(V2MigrationGrant.self,from:raw);try g.validate()
        try require(raw==WidgetCodec.encoder().encode(g),"noncanonical migration item");return g
    }
    func setMigration(_ g:V2MigrationGrant)throws{try writeAuth(.host);try g.validate();try PDisk.save(g,migrationURL)}
    func planURL(_ id:UUID,legacy:Bool=false)->URL{(legacy ? v1:v2).appendingPathComponent(pidKey(id)+".json")}
    func envelope(_ id:UUID)throws->V2Envelope?{
        try readAuth();let u=planURL(id)
        guard try PDisk.exists(u) else{return nil}
        let e=try PDisk.load(V2Envelope.self,u,limit:probeEnvelopeLimit,nodes:20_000)
        try require(e.id==id,"mock plan account mismatch");try e.validateData();return e
    }
    private func account(_ url:URL)throws->UUID{
        let stem=url.deletingPathExtension().lastPathComponent
        guard url.pathExtension=="json",let id=UUID(uuidString:stem),pidKey(id)==stem else{throw ProbeError.rejected("unknown mock plan account")}
        return id
    }
    enum PlanLane { case legacy, current }
    func queueBytes(excluding:(lane:PlanLane,id:UUID)?=nil)throws->Int{
        try readAuth();var used=0
        // Lane comes from the explicitly enumerated account namespace. URL
        // spellings cannot determine envelope schema, or replace equivalence.
        for (lane,directory) in [(PlanLane.legacy,v1),(.current,v2)]{
            for u in try PDisk.listed(directory){
                let id=try account(u)
                if let excluding,excluding.lane==lane && excluding.id==id{continue}
                let bytes:Int
                switch lane{
                case .legacy:
                    let e=try PDisk.load(LocalBridgeEnvelope.self,u,limit:probeEnvelopeLimit)
                    try require(e.instanceID==id,"legacy account mismatch");try e.validate();bytes=e.data?.count ?? 0
                case .current:
                    let e=try PDisk.load(V2Envelope.self,u,limit:probeEnvelopeLimit)
                    try require(e.id==id,"v2 account mismatch");try e.validateData();bytes=e.data.count
                }
                try require(bytes<=probeQueueLimit-used,"existing combined queue overflow");used+=bytes
            }
        }
        return used
    }
    func send(_ e:V2Envelope,authority a:V2Authority)throws{
        try writeAuth(.host);try e.permits(a)
        let u=planURL(e.id),used=try queueBytes(excluding:(.current,e.id))
        try require(e.data.count<=probeQueueLimit-used,"combined v1/v2 raw queue full")
        try PDisk.save(e,u,limit:probeEnvelopeLimit)
    }
    func sendLegacy(_ e:LocalBridgeEnvelope)throws{
        try writeAuth(.host);try e.validate()
        let u=planURL(e.instanceID,legacy:true),used=try queueBytes(excluding:(.legacy,e.instanceID))
        try require((e.data?.count ?? 0) <= probeQueueLimit-used,"combined legacy raw queue full")
        try PDisk.save(e,u,limit:probeEnvelopeLimit)
    }
    func cleanRevokedPlans(_ a:V2Authority)throws{
        try writeAuth(.host)
        for u in try PDisk.listed(v2){
            let id=try account(u)
            guard let e=try envelope(id) else{throw ProbeError.rejected("inconsistent plan listing")}
            if (try? e.permits(a))==nil{try PDisk.strictRemove(u)}
        }
    }
    func cleanExactAcknowledged(_ a:V2Authority)throws{
        try writeAuth(.host)
        guard let ack=try ack(),ack.stamp == (try a.stamp()) else{return}
        for (key,h) in ack.current{
            guard let id=UUID(uuidString:key),a.rows[key]?.head==h,
                  let e=try envelope(id),e.head==h,(try? e.permits(a)) != nil else{continue}
            try PDisk.strictRemove(planURL(id))
        }
    }
}
struct LegacyPermit:Codable,Equatable,Sendable{
    let id:UUID,package:UUID,head:V2Head
}
struct V2MigrationGrant:Codable,Equatable,Sendable{
    let stamp:V2Stamp,sourceSHA:String,permits:[String:LegacyPermit]
    let retainVerifiedNonSensitivePrevious:Bool
    let retireOtherVerifiedPrevious:Bool
    init(stamp:V2Stamp,sourceSHA:String,permits:[String:LegacyPermit]){
        self.stamp=stamp;self.sourceSHA=sourceSHA;self.permits=permits
        retainVerifiedNonSensitivePrevious=true;retireOtherVerifiedPrevious=true
    }
    func validate()throws{
        try require(retainVerifiedNonSensitivePrevious && retireOtherVerifiedPrevious && stamp.generation==1 && WidgetCodec.validSHA(stamp.digest) && WidgetCodec.validSHA(sourceSHA) &&
            permits.count<=probeMembers && tryEncodedCount(self)<=probeMetadataLimit,"bad migration grant")
        for (k,p) in permits{try require(k==pidKey(p.id),"bad migration permit key");try p.head.validate()}
    }
}
struct V2HostRecord:Codable,Equatable,Sendable {
    let schemaVersion:Int
    var desired:V2Authority
    // nil means initial prepared cutover, not permission to recreate an
    // already-active missing authority.
    var lastPublished:V2Stamp?
    var legacyBusiness:HostState?
    var legacySHA:String?
    var permits:[String:LegacyPermit]
    init(desired:V2Authority,lastPublished:V2Stamp?=nil,legacyBusiness:HostState?=nil,legacySHA:String?=nil,permits:[String:LegacyPermit]=[:]){
        schemaVersion=2;self.desired=desired;self.lastPublished=lastPublished;self.legacyBusiness=legacyBusiness;self.legacySHA=legacySHA;self.permits=permits
    }
    func validate()throws{
        try require(schemaVersion==2 && permits.count<=probeMembers,"host v2 schema")
        try desired.validate()
        if let lastPublished{try require(lastPublished.epoch==desired.epoch && lastPublished.generation<=desired.generation &&
                                      WidgetCodec.validSHA(lastPublished.digest),"bad durable generation anchor")
            if lastPublished.generation==desired.generation{try require(lastPublished==desired.stamp(),"durable same-generation fork")}
        }
        if let legacyBusiness{
            try legacyBusiness.validate()
            try require(legacyBusiness.singleComponentModel==true && legacySHA.map(WidgetCodec.validSHA)==true &&
                      Set(legacyBusiness.instances.map{pidKey($0.id)})==Set(desired.rows.keys) &&
                      legacyBusiness.instances.allSatisfy{desired.rows[pidKey($0.id)]?.package==$0.packageID},"migrated real business identity mismatch")
        }
        for (k,p) in permits{
            try require(k==pidKey(p.id),"legacy permit ID");try p.head.validate()
        }
    }
}
struct V2LocalOutcome{let localSaved:Bool,sharedPublished:Bool}
struct ProbePaths{
    let root:URL
    var host:URL{root.appendingPathComponent("host")}
    var ext:URL{root.appendingPathComponent("extension")}
    var vault:URL{root.appendingPathComponent("mock-vault")}
    var state:URL{host.appendingPathComponent("host-state.json")}
    var prepared:URL{host.appendingPathComponent("migration-prepared.json")}
    var hlock:URL{host.appendingPathComponent("repo.lock")}
    var elock:URL{ext.appendingPathComponent("repo.lock")}
    var index:URL{ext.appendingPathComponent("cache-v2-index.json")}
    var anchor:URL{ext.appendingPathComponent("authority-highwater-anchor.json")}
    var cache:URL{ext.appendingPathComponent("cache-v2")}
    var legacy:URL{ext.appendingPathComponent("legacy-published")}
    var legacyIdx:URL{legacy.appendingPathComponent("index.json")}
    var legacyArchive:URL{ext.appendingPathComponent("legacy-index-v1.snapshot")}
    func initialize()throws{
        try PDisk.dir(root);try PDisk.dir(host);try PDisk.dir(ext);try PDisk.dir(cache);try PDisk.dir(legacy)
        try MockVault(root:vault,role:.host,access:.normal).prepare()
    }
}
struct ProbeHost {
    let paths:ProbePaths
    var vault:MockVault{.init(root:paths.vault,role:.host,access:.normal)}
    private let stateLimit=HostLimits.maxHostStateBytes
    func read()throws->V2HostRecord{
        let s=try PDisk.load(V2HostRecord.self,paths.state,limit:stateLimit,nodes:HostDiskStore.recoveryNodeLimit)
        try s.validate();return s
    }
    private func checkedStateBytes(_ s:V2HostRecord)throws->Data{
        try s.validate();let d=try WidgetCodec.encoder().encode(s)
        try require(d.count<=stateLimit,"v2 state byte budget")
        try WidgetCodec.inspectJSON(d,maxNodes:HostDiskStore.writeNodeLimit)
        return d
    }
    private func save(_ s:V2HostRecord)throws{try PDisk.write(checkedStateBytes(s),paths.state,limit:stateLimit)}
    // This research root can inspect BOTH fixture directories. Real iOS
    // host cannot inspect the extension sandbox; production needs a shared
    // persisted installation anchor and explicit recovery/re-pairing.
    private func requireFreshResearchRoot()throws{
        let prior=try vault.authority() // malformed/read-denied != absent
        let top=Set(try PDisk.listed(paths.root).map(\.lastPathComponent))
        let hostNames=Set(try PDisk.listed(paths.host).map(\.lastPathComponent))
        let extNames=Set(try PDisk.listed(paths.ext).map(\.lastPathComponent))
        let vaultNames=Set(try PDisk.listed(paths.vault).map(\.lastPathComponent))
        try require(prior==nil && top==Set(["host","extension","mock-vault"]) &&
            hostNames==Set(["repo.lock"]) && extNames==Set(["cache-v2","legacy-published"]) &&
            vaultNames==Set(["plan-v1","plan-v2"]) &&
            PDisk.listed(paths.cache).isEmpty && PDisk.listed(paths.legacy).isEmpty &&
            PDisk.listed(vault.v1).isEmpty && PDisk.listed(vault.v2).isEmpty,
            "not explicitly fresh: retained host/extension/legacy/shared trust or data")
    }
    private func requireNoPriorV2CutoverArtifacts()throws{
        let prior=try vault.authority()
        try require(prior==nil && !PDisk.exists(paths.index) && !PDisk.exists(paths.anchor) &&
            !PDisk.exists(paths.legacyArchive) && !PDisk.exists(vault.ackURL) && !PDisk.exists(vault.migrationURL) &&
            PDisk.listed(paths.cache).isEmpty && PDisk.listed(vault.v2).isEmpty,"prior v2 cutover artifacts require explicit recovery")
        if try PDisk.exists(paths.legacyIdx){_=try PlanCache(root:paths.legacy).index()} // reject old schema2 marker
    }
    func bootstrap(rows:[String:V2Row]=[:])throws{
        try PLock.with(paths.hlock){
            try requireFreshResearchRoot()
            try save(.init(desired:.init(rows:rows)))
            try publishLocked(access:.normal,fault:.init())
        }
    }
    // Frozen migration candidate separate from intact actual v1 HostState bytes.
    func prepareMigration(permits:[String:LegacyPermit])throws{
        try PLock.with(paths.hlock){
            try requireNoPriorV2CutoverArtifacts()
            let raw=try PDisk.read(paths.state,limit:stateLimit)
            try WidgetCodec.inspectJSON(raw,maxNodes:HostDiskStore.writeNodeLimit)
            let old=try WidgetCodec.decoder().decode(HostState.self,from:raw);try old.validate()
            try require(old.schemaVersion==1 && old.singleComponentModel==true,"exact migrated v1 state required")
            try require(permits.count<=probeMembers,"permit bounds")
            var rows:[String:V2Row]=[:]
            for r in old.instances{
                let k=pidKey(r.id)
                if let permit=permits[k]{
                    guard let sent=old.bridgeSent?[r.id] else{throw ProbeError.rejected("legacy permit missing real durable sent receipt")}
                    try require(permit.id==r.id && permit.package==r.packageID && sent.publicationID==permit.head.pub &&
                               sent.revision==permit.head.revision && permit.head.revision<=r.revision && sent.sha256==permit.head.sha && sent.byteCount==permit.head.bytes &&
                               old.deletedComponents?[r.id]==nil,"legacy permit not exact prior real receipt")
                }
                rows[k] = .init(id:r.id,package:r.packageID,inc:UUID(),floor:r.revision,allowedPrivacy:permits[k]?.head.privacy ?? 0)
            }
            let record=V2HostRecord(desired:.init(rows:rows),legacyBusiness:old,legacySHA:WidgetCodec.sha256(raw),permits:permits)
            try PDisk.write(checkedStateBytes(record),paths.prepared,limit:stateLimit)
            try require((try? PDisk.read(paths.state,limit:stateLimit))==raw,"prepare touched old state")
        }
    }
    func cutover(access:MockAccess = .normal,fault:PFault = .init())throws{
        try PLock.with(paths.hlock){
            try requireNoPriorV2CutoverArtifacts()
            let candidate=try PDisk.load(V2HostRecord.self,paths.prepared,limit:stateLimit,nodes:HostDiskStore.recoveryNodeLimit);try candidate.validate()
            let raw=try PDisk.read(paths.state,limit:stateLimit)
            try require(candidate.legacySHA==WidgetCodec.sha256(raw) && (try? WidgetCodec.decoder().decode(HostState.self,from:raw).validate()) != nil,
                        "legacy state changed after preparation")
            let m=MockVault(root:paths.vault,role:.host,access:access)
            let current=try m.authority()
            try require(current==nil && access.read && access.write,"before-cutover authority unavailable")
            try save(candidate);try fault.at("hostAfterSave")
            try publishLocked(access:access,fault:fault)
        }
    }
    func resume(access:MockAccess = .normal,fault:PFault = .init())throws{try PLock.with(paths.hlock){try publishLocked(access:access,fault:fault)}}
    private func publishLocked(access:MockAccess,fault:PFault)throws{
        var s=try read();let m=MockVault(root:paths.vault,role:.host,access:access)
        let desired=try s.desired.stamp(),prior=try m.authority(),current=try prior?.stamp()
        if current==desired{
            // A prior write may have succeeded before process death or an
            // ambiguous return. Exact reread is the only proof.
        }else{
            if let published=s.lastPublished{
                try require(current==published && desired.generation>published.generation,"missing/rollback/fork authority after activation")
            }else{
                try require(current==nil && s.desired.generation==1,"unexpected first authority")
            }
            do{try m.setAuthority(s.desired)}
            catch{
                guard (try? m.authority()?.stamp())==desired else{throw error}
            }
            try fault.at("hostAfterAuthority")
            try require((try m.authority()?.stamp())==desired,"authority write not verified")
        }
        if let sourceSHA=s.legacySHA,s.desired.generation==1{
            let grant=V2MigrationGrant(stamp:desired,sourceSHA:sourceSHA,permits:s.permits)
            if try m.migration() != grant{try m.setMigration(grant)}
            try require(tryMigrationMatches(m,grant),"migration grant not verified")
        }
        if s.lastPublished != desired{s.lastPublished=desired;try save(s)}
    }
    func change(access:MockAccess = .normal,fault:PFault = .init(),_ update:(inout [String:V2Row])throws->Void)throws->V2LocalOutcome{
        try changeRecord(access:access,fault:fault){_,rows in try update(&rows)}
    }
    // The trusted local domain allocates a fresh random incarnation on EVERY
    // explicit privacy revocation, even if some known categories remain.
    func revokePrivacy(_ id:UUID,retaining mask:Int,access:MockAccess = .normal)throws->V2LocalOutcome{
        try change(access:access){rows in
            guard let r=rows[pidKey(id)] else{throw ProbeError.rejected("unknown privacy target")}
            try require(mask & ~r.allowedPrivacy == 0,"not a privacy reduction")
            rows[pidKey(id)] = V2Row(id:r.id,package:r.package,inc:UUID(),floor:0,allowedPrivacy:mask)
        }
    }
    // On the migrated fixture use actual schema-one domain values as the
    // preserved business payload inside the schema-two checkpoint. The
    // original v1 history is not extended with new v2 terminal tombstones.
    func createMigrated(_ package:ComponentPackage,id:UUID)throws->V2LocalOutcome{
        try changeRecord{state,rows in
            guard var business=state.legacyBusiness else{throw ProbeError.rejected("not migrated actual business")}
            try self.requireInitialMigrationCompletion(state)
            try require(business.package(package.id)==nil && business.instance(id)==nil &&
                business.deletedComponents?[id]==nil && business.packages.count<probeMembers,"create identity/capacity")
            var p=package;p.name=business.availableName(package.name)
            business.packages.append(p)
            business.instances.append(.init(id:id,packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0))
            try business.validate();state.legacyBusiness=business
            rows[pidKey(id)] = .init(id:id,package:p.id,inc:UUID())
        }
    }
    func deleteMigrated(_ packageID:UUID)throws->V2LocalOutcome{
        try changeRecord{state,rows in
            guard var business=state.legacyBusiness,
                  let row=business.instances.first(where:{$0.packageID==packageID}) else{throw ProbeError.rejected("missing migrated component")}
            try self.requireInitialMigrationCompletion(state)
            let archived=business.deletedComponents
            business.deletedComponents=nil
            try business.removeComponent(packageID) // actual original business cleanup
            business.deletedComponents=archived // no new terminal history in v2
            try business.validate();state.legacyBusiness=business
            rows[pidKey(row.id)]=nil
        }
    }
    private func requireInitialMigrationCompletion(_ state:V2HostRecord)throws{
        if state.desired.generation==1{
            guard let ack=try vault.ack(),try ack.stamp==state.desired.stamp(),ack.sweepComplete else{
                throw ProbeError.rejected("initial migration not fully verified")
            }
        }
    }
    private func changeRecord(access:MockAccess = .normal,fault:PFault = .init(),
          _ update:(inout V2HostRecord,inout [String:V2Row])throws->Void)throws->V2LocalOutcome{
        try PLock.with(paths.hlock){
            try publishLocked(access:access,fault:.init())
            var s=try read();let old=s.desired
            if s.legacyBusiness != nil{try requireInitialMigrationCompletion(s)}
            var rows=old.rows;try update(&s,&rows)
            try require(old.generation<UInt64.max,"generation overflow")
            for (id,r) in rows{
                if let previous=old.rows[id],previous.inc==r.inc{
                    try require(previous.package==r.package && previous.floor<=r.floor &&
                        previous.allowedPrivacy & ~r.allowedPrivacy == 0,"same-inc rollback/privacy revoke needs new incarnation")
                    if let before=previous.head,let after=r.head{
                        try require(after.revision>before.revision || after==before,"same generation head conflict")
                    }else if previous.head==nil,let after=r.head{
                        try require(after.revision>previous.floor,"stale head after invalidation")
                    }
                }
            }
            s.desired=V2Authority(epoch:old.epoch,generation:old.generation+1,rows:rows)
            try save(s);try fault.at("hostAfterSave")
            do{
                try publishLocked(access:access,fault:fault)
                return .init(localSaved:true,sharedPublished:true)
            }catch{return .init(localSaved:true,sharedPublished:false)}
        }
    }
    func send(_ id:UUID,data:Data,access:MockAccess = .normal)throws->V2Envelope{
        try PLock.with(paths.hlock){
            let s=try read(),m=MockVault(root:paths.vault,role:.host,access:access),a=try m.authority()
            guard let a,try a.stamp()==s.lastPublished,try a.stamp()==s.desired.stamp(),
                  let row=a.rows[pidKey(id)],let head=row.head else{
                throw ProbeError.rejected("not authorized durable current head; local-only update pending")
            }
            try m.cleanRevokedPlans(a);try m.cleanExactAcknowledged(a)
            let e=V2Envelope(authority:a,row:row,head:head,data:data)
            try m.send(e,authority:a);return e
        }
    }
    func cleanup(access:MockAccess = .normal)throws{
        try PLock.with(paths.hlock){
            let s=try read(),m=MockVault(root:paths.vault,role:.host,access:access)
            guard let a=try m.authority(),try a.stamp()==s.lastPublished,try a.stamp()==s.desired.stamp() else{
                throw ProbeError.rejected("unverified cleanup authority or local-only update pending")
            }
            try m.cleanRevokedPlans(a);try m.cleanExactAcknowledged(a)
        }
    }
}
private func tryMigrationMatches(_ m:MockVault,_ g:V2MigrationGrant)->Bool{(try? m.migration())==g}
private func tryExists(_ u:URL)->Bool{(try? PDisk.exists(u)) ?? true}

enum CacheLocation:String,Codable,Sendable{case v2,legacy}
struct V2CacheFile:Codable,Equatable,Sendable{
    let id:UUID,package:UUID,inc:UUID,issued:UInt64,head:V2Head,location:CacheLocation
    func filename()->String{
        if location == .legacy{return "plan-"+pidKey(id)+"-"+pidKey(head.pub)+".json"}
        return "plan-"+pidKey(id)+"-"+pidKey(inc)+"-"+pidKey(head.pub)+".json"
    }
    func key()->String{location.rawValue+"/"+filename()}
    func path(_ p:ProbePaths)->URL{(location == .legacy ? p.legacy:p.cache).appendingPathComponent(filename())}
    func tempPath(_ p:ProbePaths)->URL{path(p).deletingLastPathComponent().appendingPathComponent(".staged-"+filename())}
    func validate()throws{try head.validate();try require(issued>0 && BuiltinCatalog.isEditablePair(packageID:package,instanceID:id),"bad cache provenance")}
    func authorized(_ a:V2Authority)->Bool{
        guard let r=a.rows[pidKey(id)] else{return false}
        return r.package==package && r.inc==inc && issued<=a.generation && head.privacy & ~r.allowedPrivacy == 0
    }
    func isExact(_ a:V2Authority)->Bool{authorized(a) && a.rows[pidKey(id)]?.head==head}
}
struct V2CacheRow:Codable,Equatable,Sendable{
    var current:V2CacheFile
    var previous:V2CacheFile?
    var maxRevision:Int
}
struct V2ExtRecord:Codable,Equatable,Sendable{
    var version:Int=2
    var high:V2Authority?
    var rows:[String:V2CacheRow]=[:]
    // Durable provenance BEFORE an immutable file can appear. No unknown
    // filename is accepted/deleted to make an ACK or to reclaim capacity.
    var pending:V2CacheFile?
    var garbage:[V2CacheFile]=[]
    var migratedLegacy=false,legacyUnresolved=false
    func kept()->[V2CacheFile]{rows.values.flatMap{[$0.current]+($0.previous.map{[$0]} ?? [])}}
    func validate()throws{
        try require(version==2 && rows.count<=probeMembers && garbage.count<=2*probeMembers+3,"cache bounds")
        if let high{try high.validate()}
        else{try require(rows.isEmpty && garbage.isEmpty && pending==nil,"cache without authority anchor")}
        for (id,r) in rows{
            try require(id==pidKey(r.current.id) && r.maxRevision>=r.current.head.revision && r.maxRevision<=999_999,"cache row identity")
            try r.current.validate()
            if let p=r.previous{
                try p.validate();try require(p.id==r.current.id && p.inc==r.current.inc && p.package==r.current.package &&
                    !p.head.sensitive && !r.current.head.sensitive && p.head.revision<r.maxRevision &&
                    p.head.pub != r.current.head.pub,"bad previous cache")
            }
        }
        let all=kept()+garbage+(pending.map{[$0]} ?? [])
        try require(Set(all.map{$0.key()}).count==all.count,"ambiguous cache provenance")
        for f in garbage{try f.validate()};try pending?.validate()
        try require(kept().reduce(0){$0+$1.head.bytes}<=probeCacheLimit,"logical cache capacity")
    }
}
struct ProbeExtension{
    let paths:ProbePaths
    private let indexLimit=524_288
    var vault:MockVault{.init(root:paths.vault,role:.widget,access:.normal)}
    func read(allowLegacyMigration:Bool=false)throws->V2ExtRecord{
        guard try PDisk.exists(paths.index) else{
            let anchored=try PDisk.exists(paths.anchor),archived=try PDisk.exists(paths.legacyArchive),hadLegacy=try PDisk.exists(paths.legacyIdx)
            let files=try PDisk.listed(paths.cache).filter{let n=$0.lastPathComponent;return n.hasPrefix("plan-") || n.hasPrefix(".staged-") || n.hasPrefix(".tmp-")}
            let oldFiles=try PDisk.listed(paths.legacy)
            if allowLegacyMigration,!anchored,!archived,hadLegacy,files.isEmpty{
                // Only a genuine schema-one index can be the initial
                // migration source. A quarantine marker cannot reseed.
                _=try PlanCache(root:paths.legacy).index();return V2ExtRecord()
            }
            try require(!anchored && !archived && !hadLegacy && files.isEmpty && oldFiles.isEmpty,
                        "missing v2 index with retained anchor/artifacts; explicit recovery required")
            return V2ExtRecord()
        }
        let s=try PDisk.load(V2ExtRecord.self,paths.index,limit:indexLimit);try s.validate()
        if try PDisk.exists(paths.anchor){
            let anchor=try PDisk.load(V2Stamp.self,paths.anchor)
            guard let high=s.high else{throw ProbeError.rejected("lost high-water anchor")}
            try require(WidgetCodec.validSHA(anchor.digest) && high.epoch==anchor.epoch && high.generation>=anchor.generation &&
                (high.generation>anchor.generation || high.stamp()==anchor),"index rolled back beneath fixed anchor")
        }
        return s
    }
    private func save(_ s:V2ExtRecord,fault:PFault = .init())throws{
        try s.validate()
        let current=try s.high?.stamp(),old=try PDisk.exists(paths.anchor) ? try PDisk.load(V2Stamp.self,paths.anchor):nil
        if let old{guard let current,current.epoch==old.epoch,current.generation>=old.generation,
             current.generation>old.generation || current==old else{throw ProbeError.rejected("cannot overwrite high-water anchor")}}
        // Index first, exact stamp anchor second. A crash after index but
        // before anchor leaves a newer independently validated local index.
        try PDisk.save(s,paths.index,limit:indexLimit)
        if let current,current != old{try fault.at("authorityAfterIndexBeforeAnchor");try PDisk.save(current,paths.anchor)}
    }
    private func fresh(_ a:V2Authority,_ s:V2ExtRecord)throws{
        try a.validate()
        if let prior=s.high{
            try require(a.epoch==prior.epoch && a.generation>=prior.generation,"authority rollback or foreign epoch")
            if a.generation==prior.generation{
                try require(a==prior,"same-generation fork")
                try require((try a.stamp())==(try prior.stamp()),"same-generation digest fork")
            }else{
                for (id,row) in a.rows{
                    if let earlier=prior.rows[id],earlier.inc==row.inc{
                        try require(earlier.package==row.package && earlier.floor<=row.floor &&
                           earlier.allowedPrivacy & ~row.allowedPrivacy == 0,"higher-generation same-inc domain rollback")
                        if let h=earlier.head,let n=row.head{try require(n.revision>h.revision || n==h,"higher-generation same-revision head fork")}
                        else if earlier.head==nil,let n=row.head{try require(n.revision>earlier.floor,"higher-generation stale head after invalidation")}
                    }
                }
            }
        }
    }
    private func adopt(_ a:V2Authority,_ s:inout V2ExtRecord,fault:PFault = .init())throws{
        try fresh(a,s)
        if s.high != a{var next=s;next.high=a;try save(next,fault:fault);s=next}
        else{
            let stamp=try a.stamp()
            if (try? PDisk.load(V2Stamp.self,paths.anchor)) != stamp{try save(s,fault:fault)}
        }
    }
    private func latest(_ s:inout V2ExtRecord,access:MockAccess,fault:PFault = .init())throws->V2Authority{
        let m=MockVault(root:paths.vault,role:.widget,access:access)
        guard let a=try m.authority() else{throw ProbeError.rejected("no live authority")}
        try adopt(a,&s,fault:fault)
        return a
    }
    @discardableResult private func verify(_ f:V2CacheFile)throws->Data{
        let data=try PDisk.read(f.path(paths),limit:probePlanLimit,exact:f.head.bytes)
        try require(WidgetCodec.sha256(data)==f.head.sha,"cache SHA mismatch")
        let p=try WidgetCodec.decodePlan(data)
        try require(p.instanceID==f.id && p.packageID==f.package && p.publicationID==f.head.pub &&
                    p.revision==f.head.revision && privacyMask(p)==f.head.privacy,"cache actual RenderPlan identity")
        return data
    }
    private func physicalBytes()throws->Int{
        var used=0
        for u in try PDisk.listed(paths.cache)+PDisk.listed(paths.legacy){
            let n=u.lastPathComponent
            if n.hasPrefix("plan-") || n.hasPrefix(".staged-") || n.hasPrefix(".tmp-"){
                let b=try PDisk.size(u)
                try require(b<=probeCacheLimit+probePlanLimit-used,"physical cache too large");used+=b
            }
        }
        return used
    }
    private func unresolved(_ s:V2ExtRecord)throws->Bool{
        if s.legacyUnresolved{return true}
        let known=Set((s.kept()+s.garbage+(s.pending.map{[$0]} ?? [])).map{$0.key()})
        for (dir,location) in [(paths.cache,CacheLocation.v2),(paths.legacy,CacheLocation.legacy)]{
            for u in try PDisk.listed(dir){
                let name=u.lastPathComponent
                if name.hasPrefix("plan-") || name.hasPrefix(".staged-") || name.hasPrefix(".tmp-"){
                    if !known.contains(location.rawValue+"/"+name){return true}
                }
            }
        }
        if try PDisk.exists(paths.legacyIdx),!s.migratedLegacy{return true}
        return false
    }
    private func cleanup(_ s:inout V2ExtRecord,fault:PFault = .init())throws{
        if let pending=s.pending{
            // Uncommitted file has exact durable provenance. Retire it
            // idempotently; a still authorized sender may retry exact bytes.
            s.garbage.append(pending);s.pending=nil;try save(s)
        }
        if !s.garbage.isEmpty{
            for f in s.garbage{try PDisk.strictRemove(f.path(paths));if f.location == .v2{try PDisk.strictRemove(f.tempPath(paths))}}
            try fault.at("sweepAfterFiles")
            s.garbage=[];try save(s)
        }
    }
    private func makeAck(_ s:V2ExtRecord,a:V2Authority,complete:Bool)throws->V2Ack{
        var receipts:[String:V2Head]=[:]
        for (k,row) in s.rows where row.current.isExact(a){
            if (try? verify(row.current)) != nil{receipts[k]=row.current.head}
        }
        let canSweep=complete && s.pending==nil && s.garbage.isEmpty && !(tryUnresolved(s))
        return V2Ack(stamp:try a.stamp(),current:receipts,sweepComplete:canSweep)
    }
    private func tryUnresolved(_ s:V2ExtRecord)->Bool{(try? unresolved(s)) ?? true}
    func display(_ id:UUID,access:MockAccess = .normal)throws->Data?{
        try PLock.with(paths.elock){
            var s=try read()
            let m=MockVault(root:paths.vault,role:.widget,access:access)
            // A missing, corrupt, inaccessible or lower table is not
            // evidence to delete. Only previously authenticated current
            // cache may remain. A recognized higher table is persisted
            // first; inability to persist throws rather than returning stale.
            if let fetched=(try? m.authority()) ?? nil,(try? fresh(fetched,s)) != nil{try adopt(fetched,&s)}
            guard let known=s.high,let row=s.rows[pidKey(id)],row.current.authorized(known) else{return nil}
            if let data=try? verify(row.current){return data}
            guard !row.current.head.sensitive,let prev=row.previous,!prev.head.sensitive,prev.authorized(known) else{return nil}
            return try? verify(prev)
        }
    }
    @discardableResult func receive(_ envelope:V2Envelope,access:MockAccess = .normal,fault:PFault = .init())throws->Bool{
        try PLock.with(paths.elock){
            var s=try read(),a=try latest(&s,access:access,fault:fault)
            try envelope.permits(a)
            try cleanup(&s)
            let key=pidKey(envelope.id),old=s.rows[key]
            if let old,old.current.isExact(a),old.current.head==envelope.head{
                _=try verify(old.current) // actual exact duplicate, not another write
                let observed=try latest(&s,access:access)
                guard (try? envelope.permits(observed)) != nil else{return false}
                try MockVault(root:paths.vault,role:.widget,access:access).setAck(makeAck(s,a:observed,complete:false))
                return true
            }
            if let old,old.current.inc==envelope.inc{try require(envelope.head.revision>old.maxRevision,"same-inc cache rollback")}
            let ref=V2CacheFile(id:envelope.id,package:envelope.package,inc:envelope.inc,issued:envelope.issued,head:envelope.head,location:.v2)
            var keepPrevious:V2CacheFile?
            if let old,old.current.inc==envelope.inc,!old.current.head.sensitive,!envelope.head.sensitive && (try? verify(old.current)) != nil{keepPrevious=old.current}
            var candidate=s
            candidate.rows[key]=V2CacheRow(current:ref,previous:keepPrevious,maxRevision:ref.head.revision)
            if let old{
                for f in [old.current]+(old.previous.map{[$0]} ?? []) where f != keepPrevious{
                    candidate.garbage.append(f)
                }
            }
            try candidate.validate()
            let physical=try physicalBytes()
            try require(envelope.data.count<=probeCacheLimit+probePlanLimit-physical,"physical staging budget")
            try require(!(tryExists(ref.path(paths))),"unexpected target/orphan; do not overwrite")
            // Strictly persist known admitted file provenance before actual
            // immutable payload write. This models process not power loss.
            s.pending=ref;try save(s);try fault.at("receiveAfterPending")
            try PDisk.write(envelope.data,ref.path(paths),limit:probePlanLimit,temp:ref.tempPath(paths),fault:fault,midStage:"receiveMidTemp")
            _=try verify(ref)
            try fault.at("receiveAfterFile")
            candidate.pending=nil;try save(candidate);s=candidate
            try fault.at("receiveAfterIndex")
            try cleanup(&s)
            a=try latest(&s,access:access)
            guard (try? envelope.permits(a)) != nil else{return false}
            try MockVault(root:paths.vault,role:.widget,access:access).setAck(makeAck(s,a:a,complete:false))
            return true
        }
    }
    // Explicit wire entry models an externally delayed public file relay;
    // v1 plans/envelopes cannot be interpreted as a protocol-2 authorization.
    @discardableResult func receiveWire(_ bytes:Data,access:MockAccess = .normal)throws->Bool{
        try require(!bytes.isEmpty && bytes.count<=probeEnvelopeLimit,"wire size")
        try WidgetCodec.inspectJSON(bytes)
        let envelope=try WidgetCodec.decoder().decode(V2Envelope.self,from:bytes)
        try require(bytes==WidgetCodec.encoder().encode(envelope),"noncanonical v2 wire")
        return try receive(envelope,access:access)
    }
    @discardableResult func receiveAccount(_ id:UUID,access:MockAccess = .normal,fault:PFault = .init())throws->Bool{
        let m=MockVault(root:paths.vault,role:.widget,access:access)
        guard let e=try m.envelope(id) else{throw ProbeError.rejected("no plan envelope")}
        return try receive(e,access:access,fault:fault)
    }
    @discardableResult func sweep(access:MockAccess = .normal,fault:PFault = .init())throws->Bool{
        try PLock.with(paths.elock){
            var s=try read();let a=try latest(&s,access:access,fault:fault)
            try fault.at("sweepAfterAuthority")
            let removed=s.rows.filter{!$0.value.current.authorized(a)}
            if !removed.isEmpty{
                for (id,r) in removed{
                    s.rows[id]=nil;s.garbage.append(r.current)
                    if let previous=r.previous{s.garbage.append(previous)}
                }
                try save(s)
            }
            try fault.at("sweepAfterIndex")
            try cleanup(&s,fault:fault)
            let observed=try latest(&s,access:access)
            guard (try observed.stamp())==(try a.stamp()),!(try unresolved(s)) else{return false}
            // Initial migration completion authorizes later gen1 business
            // changes only if EVERY frozen known current still verifies as
            // actual local bytes. A corrupt file is not a successful migration.
            if s.migratedLegacy,observed.generation==1{
                let m=MockVault(root:paths.vault,role:.widget,access:access)
                guard let grant=try m.migration(),try grant.stamp==observed.stamp() else{return false}
                for (id,permit) in grant.permits{
                    guard let f=s.rows[id]?.current,f.head==permit.head,f.package==permit.package,
                          f.authorized(observed),(try? verify(f)) != nil else{return false}
                }
            }
            // Strict physical cleanup is already complete. A metadata-only
            // tombstone/sweep is never a receipt.
            try MockVault(root:paths.vault,role:.widget,access:access).setAck(makeAck(s,a:observed,complete:true))
            return true
        }
    }
    func migrateLegacy(access:MockAccess = .normal,fault:PFault = .init())throws{
        try PLock.with(paths.elock){
            var s=try read(allowLegacyMigration:true);let a=try latest(&s,access:access,fault:fault),m=MockVault(root:paths.vault,role:.widget,access:access)
            guard let grant=try m.migration(),try grant.stamp==a.stamp() else{throw ProbeError.rejected("no frozen authenticated migration grant")}
            if s.migratedLegacy{return}
            // The old index remains preserved for inspection, and every
            // legacy plan file is referenced in place, not duplicated.
            let source=tryExists(paths.legacyArchive) ? paths.legacyArchive:paths.legacyIdx
            let raw=try PDisk.read(source,limit:524_288)
            try WidgetCodec.inspectJSON(raw)
            let idx=try WidgetCodec.decoder().decode(CacheIndex.self,from:raw);try idx.validate()
            if !tryExists(paths.legacyArchive){try PDisk.write(raw,paths.legacyArchive,limit:524_288)}
            var candidate=s,unknown=false,admitted=Set<String>()
            for (id,record) in idx.items{
                let k=pidKey(id)
                guard let row=a.rows[k],let permit=grant.permits[k],permit.id==id,permit.package==row.package,
                      idx.tombstones?[id]==nil,permit.head.pub==record.current.publicationID,
                      permit.head.revision==record.current.revision,permit.head.sha==record.current.sha256,
                      permit.head.bytes==record.current.byteCount,
                      permit.head.revision<=row.floor,record.maxRevision<=row.floor else{unknown=true;continue}
                let f=V2CacheFile(id:id,package:row.package,inc:row.inc,issued:a.generation,head:permit.head,location:.legacy)
                guard f.authorized(a),(try? verify(f)) != nil else{unknown=true;continue}
                if let current=candidate.rows[k],current.current != f{unknown=true;continue}
                var safePrevious:V2CacheFile?
                // Only behind the exact authorized current receipt, a
                // prior needs proof from the actual validated v1 index
                // and immutable plan bytes. No arbitrary orphan is eligible.
                if let prior=record.previous{
                    let path=paths.legacy.appendingPathComponent("plan-"+pidKey(id)+"-"+pidKey(prior.publicationID)+".json")
                    if let data=try? PDisk.read(path,limit:probePlanLimit,exact:prior.byteCount),
                       WidgetCodec.sha256(data)==prior.sha256,let plan=try? WidgetCodec.decodePlan(data),
                       plan.instanceID==id,plan.packageID==row.package,plan.publicationID==prior.publicationID,
                       plan.revision==prior.revision,prior.revision<=record.maxRevision{
                        let previous=V2CacheFile(id:id,package:row.package,inc:row.inc,issued:a.generation,
                          head:.init(revision:prior.revision,pub:prior.publicationID,sha:prior.sha256,bytes:prior.byteCount,privacy:privacyMask(plan)),location:.legacy)
                        if !previous.head.sensitive,!f.head.sensitive,previous.head.revision<f.head.revision{safePrevious=previous}
                        else if !candidate.garbage.contains(previous){candidate.garbage.append(previous)}
                    }else{unknown=true}
                }
                candidate.rows[k]=V2CacheRow(current:f,previous:safePrevious,maxRevision:record.maxRevision)
                admitted.insert(k)
            }
            candidate.legacyUnresolved=unknown || !Set(grant.permits.keys).isSubset(of:admitted)
            try candidate.validate();try require(tryPhysicalWithin(),"combined migration physical cache capacity")
            try save(candidate)
            try fault.at("migrationAfterIndex")
            var marker=idx;marker.schemaVersion=2
            // Exact old index bytes are in the preserved archive before
            // changing this marker. Old actual PlanCache.index() rejects.
            try PDisk.save(marker,paths.legacyIdx,limit:524_288)
            try fault.at("migrationAfterMarker")
            candidate.migratedLegacy=true
            if try unresolved(candidate){candidate.legacyUnresolved=true}
            try save(candidate)
        }
    }
    private func tryPhysicalWithin()->Bool{((try? physicalBytes()) ?? Int.max)<=probeCacheLimit+probePlanLimit}
}
