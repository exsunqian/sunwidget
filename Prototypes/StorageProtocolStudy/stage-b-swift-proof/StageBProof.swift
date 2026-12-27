import Foundation
import Darwin
import CoreFoundation

// Isolated native file/transaction proof, NOT linked into SunWidget.
// Real Build42 HostState/HostCommand/RenderPlan/validator; fake file bridge only.
private let rawLimit = 12 * 1_048_576
private let fixedTime = Date(timeIntervalSince1970: 1_798_352_000.123456)
private func bad(_ message:String)->HostError { .invalid(message) }
private func require(_ test:@autoclosure ()throws->Bool,_ why:String)throws { if try !test(){throw bad(why)} }
private func digest(_ data:Data)->String {WidgetCodec.sha256(data)}
private func uuid(_ id:UUID)->String{id.uuidString.lowercased()}
private func statInfo(_ url:URL)throws->stat {var x=stat();guard url.path.withCString({Darwin.lstat($0,&x)})==0 else{throw bad("lstat")};return x}
private func regular(_ url:URL)throws{let i=try statInfo(url);try require((i.st_mode & mode_t(S_IFMT))==mode_t(S_IFREG),"not regular: "+url.lastPathComponent)}
private func available(_ dir:URL)throws->Int64{
    guard let n=try FileManager.default.attributesOfFileSystem(forPath:dir.path)[.systemFreeSize] as? NSNumber else{throw bad("available disk space unknown")};return n.int64Value
}
private func tempDestination(_ name:String)->String?{
    let prefix=".swb-tmp-";guard name.hasPrefix(prefix) else{return nil}
    let tail=Array(name.dropFirst(prefix.count));guard tail.count>37,tail[36]=="-",let id=UUID(uuidString:String(tail[0..<36])),String(tail[0..<36])==uuid(id) else{return nil}
    return String(tail[37...])
}
private func canonicalUUIDJSON(_ name:String)->Bool{guard name.hasSuffix(".json"),let id=UUID(uuidString:String(name.dropLast(5))) else{return false};return name==uuid(id)+".json"}
private func canonicalStage(_ name:String)->Bool{
    let p=URL(fileURLWithPath:name);let stem=p.deletingPathExtension().lastPathComponent,a=Array(stem)
    guard name.hasPrefix("swb1-"),a.count>42,let batch=UUID(uuidString:String(a[5..<41])),String(a[5..<41])==uuid(batch),a[41]=="-" else{return false}
    if p.pathExtension=="plan"{
        guard a.count==180,a[78]=="-",a[115]=="-",let id=UUID(uuidString:String(a[42..<78])),let pub=UUID(uuidString:String(a[79..<115])) else{return false}
        let sha=String(a[116...]);return WidgetCodec.validSHA(sha) && name=="swb1-"+uuid(batch)+"-"+uuid(id)+"-"+uuid(pub)+"-"+sha+".plan"
    }
    if p.pathExtension=="state"{
        let suffix=String(a[42...]);guard let hyphen=suffix.firstIndex(of:"-") else{return false}
        let kind=String(suffix[..<hyphen]),sha=String(suffix[suffix.index(after:hyphen)...]);return ["prepared","fold","business"].contains(kind) && WidgetCodec.validSHA(sha) && name=="swb1-"+uuid(batch)+"-"+kind+"-"+sha+".state"
    }
    return false
}
private func exists(_ url:URL)->Bool{var i=stat();return url.path.withCString{Darwin.lstat($0,&i)}==0}
private func syncDir(_ url:URL)throws{let fd=url.path.withCString{Darwin.open($0,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)};guard fd>=0 else{throw bad("directory open")};defer{Darwin.close(fd)};guard Darwin.fsync(fd)==0 else{throw bad("directory fsync errno \(errno)")}}
private struct IOCounter:Codable {var calls=0;var bytes=0;var replaces=0;var committedBytes=0}
private final class IO {
    var totals:[String:IOCounter]=[:]
    let fault:String?
    init(_ f:String?){fault=f}
    func hit(_ point:String){if fault==point{FileHandle.standardError.write(Data(("FAULT "+point+"\n").utf8));Darwin._exit(91)}}
    func write(_ bytes:Data,to url:URL,group:String,beforeRename:String?=nil)throws{
        try require(!bytes.isEmpty,"empty write")
        if exists(url){try regular(url)}
        let dir=url.deletingLastPathComponent();try require(try available(dir)>=Int64(bytes.count)+65_536,"insufficient measured filesystem space for temporary write");let temp=dir.appendingPathComponent(".swb-tmp-"+uuid(UUID())+"-"+url.lastPathComponent)
        let fd=temp.path.withCString{Darwin.open($0,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,mode_t(0o600))};guard fd>=0 else{throw bad("open temp")}
        var closed=false,renamed=false
        defer{if !closed{Darwin.close(fd)};if !renamed{_ = temp.path.withCString{Darwin.unlink($0)}}}
        var m=totals[group] ?? IOCounter();m.calls+=1;totals[group]=m
        try bytes.withUnsafeBytes{b in
            var off=0
            while off<b.count{
                let n=Darwin.write(fd,b.baseAddress!.advanced(by:off),b.count-off)
                if n<0 && errno==EINTR{continue};guard n>0 else{throw bad("short/stalled write")}
                off+=n;totals[group]!.bytes+=n
            }
        }
        guard Darwin.fsync(fd)==0 else{throw bad("file fsync")};guard Darwin.close(fd)==0 else{throw bad("close")};closed=true
        if let beforeRename{hit(beforeRename)}
        let code=temp.path.withCString{a in url.path.withCString{b in Darwin.rename(a,b)}};guard code==0 else{throw bad("atomic rename")};renamed=true
        totals[group]!.replaces+=1;totals[group]!.committedBytes+=bytes.count
        try syncDir(dir)
    }
    func delete(_ url:URL)throws{if !exists(url){return};try regular(url);guard url.path.withCString({Darwin.unlink($0)})==0 else{throw bad("unlink")};try syncDir(url.deletingLastPathComponent())}
}
private struct ExactState:Codable,Equatable {let name:String;let sha:String;let size:Int}
private struct PlanRef:Codable,Equatable {
    let request:PublicationRequest
    let previousRevision:Int
    var id:UUID{request.instanceID}
    func name(_ batch:UUID)->String{"swb1-"+uuid(batch)+"-"+uuid(id)+"-"+uuid(request.publicationID)+"-"+request.sha256+".plan"}
    var receipt:PublicationReceipt{.init(instanceID:id,revision:request.revision,publicationID:request.publicationID,byteCount:request.byteCount,sha256:request.sha256,requestedAt:request.stagedAt)}
}
private struct Journal:Codable {
    enum Phase:String,Codable{case ready,fold,invalidate}
    let format:String
    let batch:UUID
    var phase:Phase
    var fromSHA:String
    var headSHA:String
    var head:ExactState?
    var refs:[PlanRef]
    var next:ExactState?
    var successes:[UUID]
    static func ready(batch:UUID,from:String,headSHA:String,head:ExactState?,refs:[PlanRef])->Self{.init(format:"SWB1-JOURNAL/1",batch:batch,phase:.ready,fromSHA:from,headSHA:headSHA,head:head,refs:refs,next:nil,successes:[])}
    var kept:Set<String>{Set(refs.map{$0.name(batch)}+[head?.name,next?.name].compactMap{$0})}
    func stateName(_ kind:String,_ sha:String)->String{"swb1-"+uuid(batch)+"-"+kind+"-"+sha+".state"}
    func validate()throws{
        try require(format=="SWB1-JOURNAL/1" && WidgetCodec.validSHA(fromSHA) && WidgetCodec.validSHA(headSHA),"bad journal")
        try require(!refs.isEmpty && refs.count<=HostLimits.maxInstances && Set(refs.map(\.id)).count==refs.count && Set(refs.map{$0.request.publicationID}).count==refs.count,"journal identities")
        try require(refs.allSatisfy{r in (1...HostLimits.publicationBytes).contains(r.request.byteCount) && WidgetCodec.validSHA(r.request.sha256) && (0...999_998).contains(r.previousRevision) && r.request.revision==r.previousRevision+1},"journal plan bounds")
        try require(refs.reduce(0){$0+$1.request.byteCount}<=rawLimit,"journal aggregate bounds")
        if let head{try require(head.sha==headSHA && head.name==stateName("prepared",head.sha) && (1...HostLimits.maxHostStateBytes).contains(head.size),"journal prepared state ref")}
        else{try require(headSHA==fromSHA,"journal missing transition snapshot")}
        switch phase{
        case .ready:try require(next==nil && successes.isEmpty,"ready fields")
        case .fold:
            guard let next else{throw bad("missing fold state")}
            try require(next.name==stateName("fold",next.sha) && WidgetCodec.validSHA(next.sha) && (1...HostLimits.maxHostStateBytes).contains(next.size),"fold ref")
            try require(!successes.isEmpty && Set(successes).count==successes.count && Set(successes).isSubset(of:Set(refs.map(\.id))),"fold success refs")
        case .invalidate:
            guard let next else{throw bad("missing new business state")}
            try require(next.name==stateName("business",next.sha) && WidgetCodec.validSHA(next.sha) && (1...HostLimits.maxHostStateBytes).contains(next.size) && successes.isEmpty,"business invalidate ref")
        }
    }
}
private struct BridgeHeader:Codable {let id:UUID;let revision:Int;let pub:UUID?;let sha:String;let bytes:Int}
private final class MockBridge {
    let root:URL,io:IO
    init(_ root:URL,_ io:IO){self.root=root;self.io=io}
    func file(_ id:UUID)->URL{root.appendingPathComponent(uuid(id)+".json")}
    func read(_ id:UUID)throws->LocalBridgeEnvelope?{
        let p=file(id);if !exists(p){return nil}
        let bytes=try AtomicFiles.read(p,maxBytes:2*HostLimits.publicationBytes);try WidgetCodec.inspectJSON(bytes,maxNodes:32_000)
        let env=try WidgetCodec.decoder().decode(LocalBridgeEnvelope.self,from:bytes);try env.validate();try require(env.instanceID==id && !env.tombstone,"mock account wrong identity")
        return env
    }
    func headers()throws->[UUID:BridgeHeader]{
        let names=try FileManager.default.contentsOfDirectory(atPath:root.path)
        var out:[UUID:BridgeHeader]=[:]
        for n in names{
            if let target=tempDestination(n),canonicalUUIDJSON(target){try regular(root.appendingPathComponent(n));continue}
            guard n.hasSuffix(".json"),let id=UUID(uuidString:String(n.dropLast(5))),n==uuid(id)+".json",let e=try read(id),let data=e.data else{throw bad("unknown mock shared account")}
            out[id] = .init(id:id,revision:e.revision,pub:e.publicationID,sha:e.sha256,bytes:data.count)
        }
        try require(out.values.reduce(0){$0+$1.bytes}<=rawLimit,"mock existing capacity corrupt")
        return out
    }
    func matches(_ ref:PlanRef,data:Data)throws->Bool{
        guard let old=try read(ref.id) else{return false}
        return old.revision==ref.request.revision && old.publicationID==ref.request.publicationID && old.sha256==ref.request.sha256 && old.data==data
    }
    func send(_ ref:PlanRef,data:Data)throws{
        try require(data.count==ref.request.byteCount && digest(data)==ref.request.sha256,"mock staged mismatch")
        if try matches(ref,data:data){return} // exact retry, no replacement.
        if let prior=try read(ref.id){try require(prior.revision<ref.request.revision,"old/equal mismatched mock send")}
        let current=try headers();try require(current.filter{$0.key != ref.id}.values.reduce(0){$0+$1.bytes}+data.count<=rawLimit,"mock capacity full")
        let e=LocalBridgeEnvelope(instanceID:ref.id,revision:ref.request.revision,sha256:ref.request.sha256,data:data,publicationID:ref.request.publicationID);try e.validate()
        let bytes=try WidgetCodec.encoder().encode(e);try require(bytes.count<=2*HostLimits.publicationBytes,"encoded mock envelope too large")
        try io.write(bytes,to:file(ref.id),group:"bridge")
        try require(try matches(ref,data:data),"readback did not prove mock send")
    }
}
private final class Store {
    let root:URL,disk:HostDiskStore,staging:URL,journalFile:URL,io:IO,bridge:MockBridge
    let lockFD:Int32
    var stagePeakBytes=0
    private func stageOccupancy()throws->Int{
        var used=0
        for n in try FileManager.default.contentsOfDirectory(atPath:staging.path) where canonicalStage(n){let p=staging.appendingPathComponent(n);try regular(p);used+=Int(try statInfo(p).st_size)}
        return used
    }
    private func reserveStage(_ bytes:Int,checkpoint:Bool=false)throws{
        let budget=2*HostLimits.maxHostStateBytes+rawLimit
        let used=try stageOccupancy();try require(bytes>=0 && used<=budget && bytes<=budget-used,"staging/checkpoint logical cap")
        let hostMargin=checkpoint ? bytes:0
        try require(try available(staging)>=Int64(bytes+hostMargin+65_536),"insufficient measured staging+host write space")
        stagePeakBytes=max(stagePeakBytes,used+bytes)
    }
    init(_ root:URL,fault:String?=nil)throws{
        self.root=root;disk=HostDiskStore(root:root.appendingPathComponent("host",isDirectory:true));staging=root.appendingPathComponent("stage",isDirectory:true);journalFile=root.appendingPathComponent("batch-journal.json");io=IO(fault)
        let shared=root.appendingPathComponent("bridge",isDirectory:true);bridge=MockBridge(shared,io)
        for d in [root,disk.root,staging,shared]{try AtomicFiles.directory(d)}
        let lock=root.appendingPathComponent("batch.lock");let fd=lock.path.withCString{Darwin.open($0,O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,mode_t(0o600))}
        guard fd>=0 else{throw bad("stable lock open")};var i=stat();guard Darwin.fstat(fd,&i)==0 && (i.st_mode & mode_t(S_IFMT))==mode_t(S_IFREG),Darwin.lockf(fd,F_LOCK,0)==0 else{Darwin.close(fd);throw bad("stable lock")};lockFD=fd
    }
    deinit{_ = Darwin.lockf(lockFD,F_ULOCK,0);Darwin.close(lockFD)}
    var hostFile:URL{disk.root.appendingPathComponent("host-state.json")}
    func decodeState(_ bytes:Data)throws->HostState{
        _=try WidgetCodec.inspectJSON(bytes,maxNodes:HostDiskStore.recoveryNodeLimit)
        let s=try WidgetCodec.decoder().decode(HostState.self,from:bytes);try s.validate();try require(s.schemaVersion==1 && s.singleComponentModel==true,"schema1/migrated only");return s
    }
    func readState(allowLegacy:Bool=false)throws->(HostState,Data){
        let bytes=try AtomicFiles.read(hostFile,maxBytes:HostLimits.maxHostStateBytes)
        if !allowLegacy{_ = try WidgetCodec.inspectJSON(bytes,maxNodes:HostDiskStore.writeNodeLimit)}
        return (try decodeState(bytes),bytes)
    }
    func encoded(_ s:HostState)throws->Data{let x=try disk.preflight(s);try require(!x.requiresReduction,"no overbudget stage operation");return x.data}
    func host(_ bytes:Data,point:String?=nil)throws{_ = try decodeState(bytes);try io.write(bytes,to:hostFile,group:"host",beforeRename:point)}
    func loadJournal()throws->Journal?{
        guard exists(journalFile) else{return nil}
        let bytes=try AtomicFiles.read(journalFile,maxBytes:65_536);try WidgetCodec.inspectJSON(bytes,maxNodes:8_192)
        let j=try WidgetCodec.decoder().decode(Journal.self,from:bytes);try j.validate();return j
    }
    func put(_ j:Journal)throws{try j.validate();let data=try WidgetCodec.encoder().encode(j);try require(data.count<=65_536,"journal encoded cap");try io.write(data,to:journalFile,group:"journal")}
    func snapshot(_ bytes:Data,j:Journal,kind:String)throws->ExactState{
        let hash=digest(bytes);let ref=ExactState(name:j.stateName(kind,hash),sha:hash,size:bytes.count)
        let path=staging.appendingPathComponent(ref.name)
        if exists(path){try require(try AtomicFiles.read(path,maxBytes:HostLimits.maxHostStateBytes,exact:ref.size)==bytes,"immutable state snapshot collision")}
        else{try reserveStage(bytes.count,checkpoint:true);try io.write(bytes,to:path,group:"stateCheckpoint")}
        try require(try AtomicFiles.read(path,maxBytes:HostLimits.maxHostStateBytes,exact:ref.size)==bytes,"state snapshot readback")
        return ref
    }
    func snapshotBytes(_ ref:ExactState)throws->Data{
        let data=try AtomicFiles.read(staging.appendingPathComponent(ref.name),maxBytes:HostLimits.maxHostStateBytes,exact:ref.size);try require(digest(data)==ref.sha,"state snapshot hash mismatch");_ = try decodeState(data);return data
    }
    func plan(_ ref:PlanRef,_ batch:UUID)throws->Data{
        let data=try AtomicFiles.read(staging.appendingPathComponent(ref.name(batch)),maxBytes:HostLimits.publicationBytes,exact:ref.request.byteCount)
        try require(digest(data)==ref.request.sha256,"staged plan hash")
        let p=try WidgetCodec.decodePlan(data);try require(p.instanceID==ref.id && p.publicationID==ref.request.publicationID && p.revision==ref.request.revision,"staged actual plan identity")
        return data
    }
    func validateActive(_ state:HostState,_ j:Journal)throws{
        // Never regenerate plan bytes. Every active pointer binds existing
        // durable revision, package, exact payload and pending dirty member.
        for ref in j.refs{
            guard let row=state.instance(ref.id),let package=state.package(row.packageID) else{throw bad("active stage owner missing")}
            let p=try WidgetCodec.decodePlan(plan(ref,j.batch));try require(state.bridgeOutbox?.contains(ref.id)==true && row.revision==ref.request.revision && p.packageID==package.id && p.packageVersion==package.version,"active staged owner/revision/dirty mismatch")
        }
    }
    func preparedFrom(_ old:HostState,_ j:Journal)throws->HostState{
        var s=old
        for r in j.refs{
            guard let n=s.instances.firstIndex(where:{$0.id==r.id}),s.bridgeOutbox?.contains(r.id)==true,s.instances[n].revision==r.previousRevision else{throw bad("prepared progression mismatch")}
            s.instances[n].revision=r.request.revision
            if s.pending?.request.instanceID==r.id{s.pending=nil}
        }
        return s
    }
    func folded(_ state:HostState,_ j:Journal)throws->HostState{
        var s=state
        for r in j.refs where j.successes.contains(r.id){
            try require(try bridge.matches(r,data:plan(r,j.batch)),"fold lacks exact real mock send")
            s.bridgeSent=s.bridgeSent ?? [:];s.bridgeSent?[r.id]=r.receipt;s.bridgeOutbox?.remove(r.id)
        }
        return s
    }
    private func ownTemp(_ name:String,dir:URL)->Bool{
        guard let target=tempDestination(name) else{return false}
        if dir==disk.root{return target=="host-state.json"}
        if dir==root{return target=="batch-journal.json"}
        if dir==bridge.root{return canonicalUUIDJSON(target)}
        if dir==staging{return canonicalStage(target)}
        return false
    }
    func cleanup(_ keep:Set<String>)throws{
        // Known own name+content only. Unknown regular files untouched;
        // canonical-looking unsafe file/hash stops recovery, never blindly delete.
        for n in try FileManager.default.contentsOfDirectory(atPath:staging.path) where !keep.contains(n){
            let p=staging.appendingPathComponent(n)
            if ownTemp(n,dir:staging){try regular(p);try io.delete(p);continue}
            if !n.hasPrefix("swb1-"){continue}
            let pathExt=p.pathExtension, stem=p.deletingPathExtension().lastPathComponent
            if pathExt=="plan"{
                // Parse canonical names with fixed-length UUIDs, not loose text matching.
                let a=Array(stem);guard a.count==5+36+1+36+1+36+1+64 else{continue}
                let b=String(a[5..<41]),idText=String(a[42..<78]),pubText=String(a[79..<115]),sha=String(a[116...])
                guard let batch=UUID(uuidString:b),let id=UUID(uuidString:idText),let pub=UUID(uuidString:pubText),WidgetCodec.validSHA(sha),n=="swb1-"+uuid(batch)+"-"+uuid(id)+"-"+uuid(pub)+"-"+sha+".plan" else{continue}
                try regular(p);let data=try AtomicFiles.read(p,maxBytes:HostLimits.publicationBytes);let decoded=try WidgetCodec.decodePlan(data)
                try require(digest(data)==sha && decoded.instanceID==id && decoded.publicationID==pub,"orphan stage failed exact ownership proof");try io.delete(p)
            }else if pathExt=="state"{
                let a=Array(stem);guard a.count>42 else{continue};let b=String(a[5..<41]);guard let batch=UUID(uuidString:b) else{continue}
                let suffix=String(a[42...]);guard let hyphen=suffix.firstIndex(of:"-") else{continue}
                let kind=String(suffix[..<hyphen]),sha=String(suffix[suffix.index(after:hyphen)...]);guard ["prepared","fold","business"].contains(kind),WidgetCodec.validSHA(sha),n=="swb1-"+uuid(batch)+"-"+kind+"-"+sha+".state" else{continue}
                try regular(p);let data=try AtomicFiles.read(p,maxBytes:HostLimits.maxHostStateBytes);try require(digest(data)==sha,"orphan state hash mismatch");_ = try decodeState(data);try io.delete(p)
            }
        }
        for dir in [root,disk.root,bridge.root]{for n in try FileManager.default.contentsOfDirectory(atPath:dir.path) where ownTemp(n,dir:dir){let p=dir.appendingPathComponent(n);try regular(p);try io.delete(p)}}
    }
    // A journal that is missing, rather than malformed, is not by itself
    // evidence that an old publication is no longer authoritative. Before
    // deleting *anything*, prove every canonical orphan is uncommitted or
    // durably retired from its exact bytes and the current real host state.
    private func verifyOrphansWithoutJournal(_ state:HostState,raw:Data)throws{
        let names=try FileManager.default.contentsOfDirectory(atPath:staging.path).filter(canonicalStage)
        // Verify all owned temp targets before any sweep, including unsafe links.
        for dir in [root,disk.root,bridge.root,staging]{
            for n in try FileManager.default.contentsOfDirectory(atPath:dir.path) where ownTemp(n,dir:dir){
                try regular(dir.appendingPathComponent(n))
            }
        }
        guard !names.isEmpty else{return}
        let headers=try bridge.headers(),hostSHA=digest(raw)
        var uncommitted:[String:[RenderPlan]]=[:]
        for n in names where n.hasSuffix(".plan"){
            let url=staging.appendingPathComponent(n);try regular(url)
            let a=Array(url.deletingPathExtension().lastPathComponent)
            let batch=String(a[5..<41]),id=UUID(uuidString:String(a[42..<78]))!,pub=UUID(uuidString:String(a[79..<115]))!,sha=String(a[116...])
            let data=try AtomicFiles.read(url,maxBytes:HostLimits.publicationBytes);let plan=try WidgetCodec.decodePlan(data)
            try require(digest(data)==sha && plan.instanceID==id && plan.publicationID==pub,"orphan staged identity/hash mismatch")
            let sent=state.bridgeSent?[id]
            // Exact *sent* receipt is a private-stage retirement proof only,
            // never a desktop ACK or permission to remove a shared envelope.
            if let sent,sent.instanceID==id,sent.revision==plan.revision,sent.publicationID==pub,sent.sha256==sha,sent.byteCount==data.count {
                guard let row=state.instance(id),row.revision>=plan.revision else{throw bad("orphan exact receipt lacks durable revision")}
                continue
            }
            guard let row=state.instance(id),let package=state.package(row.packageID),row.revision+1==plan.revision,
                  row.packageID==plan.packageID,package.version==plan.packageVersion,
                  state.bridgeOutbox?.contains(id)==true,(headers[id]?.revision ?? 0)<plan.revision else{
                // Equal/unknown/older revision without exact fold, even a
                // missing row, is ambiguous. Preserve every surviving byte.
                throw bad("missing journal: orphan revision may already be committed; preserve exact stage")
            }
            uncommitted[batch,default:[]].append(plan)
        }
        for n in names where n.hasSuffix(".state"){
            let url=staging.appendingPathComponent(n);try regular(url)
            let a=Array(url.deletingPathExtension().lastPathComponent),batch=String(a[5..<41])
            let parts=String(a[42...]).split(separator:"-",maxSplits:1),kind=String(parts[0]),sha=String(parts[1])
            let bytes=try AtomicFiles.read(url,maxBytes:HostLimits.maxHostStateBytes)
            try require(digest(bytes)==sha,"orphan checkpoint hash mismatch")
            let candidate=try decodeState(bytes)
            if kind=="prepared"{
                // A prepared checkpoint equal to the current host is
                // ambiguous even if every plan file has separately vanished.
                guard sha != hostSHA, let plans=uncommitted[batch],!plans.isEmpty,Set(plans.map(\.instanceID)).count==plans.count else{
                    throw bad("missing journal: prepared checkpoint cannot prove uncommitted state")
                }
                var projected=state
                for plan in plans{
                    guard let ix=projected.instances.firstIndex(where:{$0.id==plan.instanceID}) else{throw bad("orphan plan owner")}
                    projected.instances[ix].revision=plan.revision
                    if projected.pending?.request.instanceID==plan.instanceID{projected.pending=nil}
                }
                try require(projected==candidate,"missing journal: prepared checkpoint has unexplained changes")
            }else{
                // Our normal retirement removes old stages while the
                // journal is still durable; only a checkpoint matching the
                // actual already-committed next host remains after unlink.
                try require(sha==hostSHA && candidate==state,"missing journal: unproven retirement checkpoint")
            }
        }
    }
    private func retire(_ next:ExactState,phase:String)throws{
        // Caller already proved that exact successor is the durable host.
        // Retain the journal and next checkpoint until obsolete artifacts
        // are gone. The journal therefore remains an authority over cleanup
        // on restart; a crash after unlink leaves only the proven successor.
        try cleanup([next.name])
        io.hit("before-\(phase)-journal-unlink")
        try io.delete(journalFile)
        io.hit("after-\(phase)-journal-unlink")
        try cleanup([])
    }
    // Recovery never assumes a pointer rename alone made host state durable.
    // The exact saved head/fold bytes and SHA identify a committed boundary.
    // No inference from elapsed time, no new publicationUUID on retry.
    func recover()throws->Journal?{
        var (s,raw)=try readState()
        guard var j=try loadJournal() else{
            try verifyOrphansWithoutJournal(s,raw:raw)
            try cleanup([]);return nil
        }
        let sha=digest(raw)
        if j.phase == .ready {
            if let head=j.head{_ = try snapshotBytes(head)}
            if sha==j.fromSHA && sha != j.headSHA{
                guard let head=j.head else{throw bad("missing prepared snapshot")}
                let data=try snapshotBytes(head),candidate=try decodeState(data)
                try require(try preparedFrom(s,j)==candidate,"prepared snapshot diffs beyond revisions")
                try validateActive(candidate,j);try host(data,point:"recover-before-pointer-state");s=candidate;raw=data
                io.hit("recover-after-pointer-state")
            }
            try require(digest(raw)==j.headSHA,"foreign/old writer or torn host SHA, fail closed")
            try validateActive(s,j);try cleanup(j.kept);return j
        }
        guard let next=j.next else{throw bad("missing transition checkpoint")}
        let exact=try snapshotBytes(next),candidate=try decodeState(exact)
        if j.phase == .invalidate {
            if sha==j.headSHA {
                // Confirmed business never reached its host rename: preserve
                // previous exact stage refs, do not auto-replay non-idempotent edit.
                j.phase = .ready;j.next=nil;j.successes=[];try validateActive(s,j);try put(j);try cleanup(j.kept);return j
            }
            try require(sha==next.sha && s==candidate,"invalidation host state mismatch")
            try retire(next,phase:"invalidate");return nil
        }
        if sha==j.headSHA {
            try validateActive(s,j);try require(try folded(s,j)==candidate,"fold checkpoint changed non-receipt state")
            try host(exact,point:"recover-before-fold-state");s=candidate;raw=exact
            io.hit("recover-after-fold-state")
        }
        try require(digest(raw)==next.sha && s==candidate,"foreign/old writer or torn fold SHA")
        // Actual folded state is now durable, with exact sent receipts; no
        // desktop ACK exists here. Keep only remaining failed stage refs.
        let remaining=j.refs.filter{!j.successes.contains($0.id)}
        if remaining.isEmpty{try retire(next,phase:"fold");return nil}
        let compact=Journal.ready(batch:j.batch,from:next.sha,headSHA:next.sha,head:nil,refs:remaining)
        try validateActive(s,compact);try put(compact);try cleanup(compact.kept);return compact
    }
    func business(_ command:HostCommand,owner:HostCommandOwner?=nil,cancelBefore:Bool=false)throws->HostState{
        if cancelBefore{throw CancellationError()}
        // Explicit business commands DO NOT coalesce. First finish recovery
        // of earlier already-authorized work, then validate this one command.
        let j=try settleAlreadySent();let (previous,_)=try readState();var s=previous
        try command.validateTarget(owner);try owner?.validate(previous);try command.apply(to:&s)
        try s.validateRenderableChanges(from:previous,now:fixedTime);try s.recordVersions(from:previous,now:fixedTime);s.markBridgeChanges(from:previous)
        try commitBusinessState(s,journal:j)
        return s // only after actual disk replacement.
    }
    private func commitBusinessState(_ s:HostState,journal j:Journal?)throws{
        if let pending=j{
            // Authorization and render validation already succeeded. If this
            // command literally leaves durable business state unchanged, do
            // not treat a different dictionary-serialization order as a new
            // transaction or accidentally discard an exact pending retry.
            let (current,raw)=try readState()
            try require(digest(raw)==pending.headSHA,"stale no-op decision")
            if current==s{return}
        }
        let bytes=try encoded(s)
        if var pending=j{
            // A newer durable business edit can invalidate old retry stages,
            // but a failed/uncommitted edit cannot silently drop old refs.
            let next=try snapshot(bytes,j:pending,kind:"business");pending.phase = .invalidate;pending.next=next
            try put(pending);io.hit("after-invalidate-intent")
        }
        try host(bytes,point:"before-business-rename");io.hit("after-business")
        if j != nil{
            try require(try recover()==nil,"business invalidation did not retire")
        }
    }
    func backupBarrier()throws->HostState{_ = try recover();return try readState().0}
    func ownedBarrier(_ authority:WorkshopSaveAuthority,_ file:URL,_ data:Data)throws{
        _=try recover();let s=try readState().0;try authority.validateDraftBase(in:s);try io.write(data,to:file,group:"ownedDraft")
    }
    func manualBarrier(_ id:UUID,at:Date)throws->StagedPublication{
        let j=try settleAlreadySent();var (s,_)=try readState();let p=try s.stageAndRequest(instanceID:id,now:at)
        try commitBusinessState(s,journal:j);return p
    }
    func makeDirty(_ id:UUID,at:Date=fixedTime)throws->HostState{
        // Isolated explicit fixture assist, not product delete or intent.
        let (_,bytes)=try readState();var s=try decodeState(bytes);s.bridgeOutbox=(s.bridgeOutbox ?? []).union([id]);try host(try encoded(s));return s
    }
    func prepare(priority:UUID?=nil,maxRows:Int=59,padTo:Int?=nil)throws->Journal?{
        try require(1...HostLimits.maxInstances ~= maxRows,"bounded rows")
        let (old,raw)=try readState();var s=old
        guard !(s.bridgeOutbox ?? []).isEmpty else{return nil}
        var queued=try bridge.headers().mapValues{$0.bytes},refs:[PlanRef]=[],stageBytes=0
        let batch=UUID(),from=digest(raw)
        let ids=(s.bridgeOutbox ?? []).sorted{a,b in if a==priority{return b != priority};if b==priority{return false};return uuid(a)<uuid(b)}
        for id in ids{
            if refs.count>=maxRows{break}
            var trial=s
            let staged:StagedPublication
            do{staged=try trial.prepareBridge(id,now:fixedTime)}catch{continue}
            var data=staged.data
            if let padTo,padTo>=data.count{data.append(Data(repeating:32,count:padTo-data.count))} // only transport boundary fixture; benchmark no padding
            let r=staged.request,request=PublicationRequest(instanceID:r.instanceID,revision:r.revision,publicationID:r.publicationID,byteCount:data.count,sha256:digest(data),stagedAt:r.stagedAt)
            guard (1...HostLimits.publicationBytes).contains(data.count),stageBytes+data.count<=rawLimit,queued.filter({$0.key != id}).values.reduce(0,+)+data.count<=rawLimit else{continue}
            let ref=PlanRef(request:request,previousRevision:r.revision-1)
            try reserveStage(data.count);try io.write(data,to:staging.appendingPathComponent(ref.name(batch)),group:"stage");try require(try plan(ref,batch)==data,"stage readback mismatch")
            refs.append(ref);stageBytes+=data.count;queued[id]=data.count;s=trial
            io.hit("stage-\(refs.count)")
        }
        guard !refs.isEmpty else{return nil}
        let bytes=try encoded(s),headSHA=digest(bytes)
        var j=Journal.ready(batch:batch,from:from,headSHA:headSHA,head:nil,refs:refs)
        io.hit("after-stage-tail")
        j.head=try snapshot(bytes,j:j,kind:"prepared");io.hit("after-prepared-before-journal")
        try put(j);io.hit("after-pointer")
        // No mock shared write before exact state revision is durable.
        try host(bytes,point:"before-pointer-state-rename");io.hit("after-pointer-state")
        return j
    }
    private func foldExact(_ ready:Journal,success:[UUID],state:HostState)throws->Journal?{
        guard !success.isEmpty else{return ready}
        var j=ready;j.phase = .fold;j.successes=success
        let candidate=try folded(state,j),bytes=try encoded(candidate)
        j.next=try snapshot(bytes,j:j,kind:"fold");try put(j);io.hit("after-fold-intent")
        try host(bytes,point:"before-fold-rename");io.hit("after-fold-state")
        return try recover()
    }
    private func settleAlreadySent()throws->Journal?{
        guard let j=try recover() else{return nil}
        let (s,raw)=try readState();try require(digest(raw)==j.headSHA,"stale journal before business barrier")
        // Only fold sends already proved by actual matching mock account bytes;
        // do not publish any new plan merely because a new edit was requested.
        var success:[UUID]=[]
        for r in j.refs{if try bridge.matches(r,data:plan(r,j.batch)){success.append(r.id)}}
        return try foldExact(j,success:success,state:s)
    }
    func pump(priority:UUID?=nil,maxRows:Int=59,padTo:Int?=nil,failID:UUID?=nil)throws->Bool{
        guard let j=try recover() ?? prepare(priority:priority,maxRows:maxRows,padTo:padTo) else{return false}
        let (s,raw)=try readState();try require(digest(raw)==j.headSHA,"stale batch before actual send");try validateActive(s,j)
        var success:[UUID]=[]
        for (ix,ref) in j.refs.enumerated(){
            if ref.id==failID{continue}
            do{try bridge.send(ref,data:plan(ref,j.batch));success.append(ref.id);io.hit("send-\(ix+1)")}
            catch{FileHandle.standardError.write(Data(("mock send remains pending\n").utf8))}
        }
        guard !success.isEmpty else{return false}
        _=try foldExact(j,success:success,state:s);return true
    }
    func legacy(_ command:HostCommand)throws->HostState{
        var s=try business(command)
        for id in (s.bridgeOutbox ?? []).sorted(by:{uuid($0)<uuid($1)}){
            let ready=try s.prepareBridge(id,now:fixedTime);let r=ready.request
            let ref=PlanRef(request:r,previousRevision:r.revision-1)
            try host(try encoded(s)) // actual current-style prepare full state.
            try bridge.send(ref,data:ready.data)
            s.bridgeSent=s.bridgeSent ?? [:];s.bridgeSent?[id]=ref.receipt;s.bridgeOutbox?.remove(id)
            try host(try encoded(s)) // actual current-style sent full state.
        }
        try host(try encoded(s));return s // current footer save.
    }
    func compare(_ other:URL)throws{
        var s=try readState().0,t=try decodeState(AtomicFiles.read(other.appendingPathComponent("host/host-state.json"),maxBytes:HostLimits.maxHostStateBytes))
        let left=s.bridgeSent ?? [:],right=t.bridgeSent ?? [:]
        try require(Set(left.keys)==Set(right.keys) && left.count==s.instances.count,"same set sent")
        s.bridgeSent=nil;t.bridgeSent=nil;try require(s==t,"business/identity/history/work/private differences between old and batch")
        func normalized(_ url:URL,_ id:UUID,_ receipt:PublicationReceipt)throws->NSDictionary{
            let bytes=try AtomicFiles.read(url.appendingPathComponent(uuid(id)+".json"),maxBytes:2*HostLimits.publicationBytes)
            let env=try WidgetCodec.decoder().decode(LocalBridgeEnvelope.self,from:bytes);try env.validate()
            try require(env.instanceID==receipt.instanceID && env.revision==receipt.revision && env.publicationID==receipt.publicationID && env.sha256==receipt.sha256 && env.data?.count==receipt.byteCount,"real receipt and plan mismatch")
            var object=try JSONSerialization.jsonObject(with:env.data!) as! [String:Any];object.removeValue(forKey:"publicationID");return object as NSDictionary
        }
        for id in left.keys{
            try require(left[id]?.revision==right[id]?.revision && left[id]?.byteCount==right[id]?.byteCount,"pair revision/size difference")
            try require(try normalized(bridge.root,id,left[id]!)==normalized(other.appendingPathComponent("bridge"),id,right[id]!),"actual plan content differs beyond independent UUID")
        }
    }
    func summary()throws->[String:Any]{
        let (s,bytes)=try readState(allowLegacy:true),j=try loadJournal()
        let records=try bridge.headers();let rowState=s.instances.sorted{uuid($0.id)<uuid($1.id)}.map{r in ["id":uuid(r.id),"revision":r.revision,"package":uuid(r.packageID)] as [String:Any]}
        let output:[String:Any]=["sha":digest(bytes),"stateBytes":bytes.count,"nodes":try WidgetCodec.inspectJSON(bytes,maxNodes:HostDiskStore.recoveryNodeLimit),"dirty":(s.bridgeOutbox ?? []).map(uuid).sorted(),"rows":rowState,"sent":(s.bridgeSent ?? [:]).values.map{["id":uuid($0.instanceID),"revision":$0.revision,"pub":uuid($0.publicationID),"sha":$0.sha256,"bytes":$0.byteCount] as [String:Any]}.sorted{($0["id"] as! String)<($1["id"] as! String)},"bridge":records.values.sorted{uuid($0.id)<uuid($1.id)}.map{["id":uuid($0.id),"revision":$0.revision,"pub":$0.pub.map(uuid) ?? "","sha":$0.sha,"bytes":$0.bytes] as [String:Any]},"journalPhase":j?.phase.rawValue ?? "none","journalRefs":j?.refs.map{["id":uuid($0.id),"revision":$0.request.revision,"pub":uuid($0.request.publicationID),"sha":$0.request.sha256,"bytes":$0.request.byteCount,"file":$0.name(j!.batch)] as [String:Any]} ?? [],"stageFiles":try FileManager.default.contentsOfDirectory(atPath:staging.path).sorted(),"accent":s.globalValues["common.accent"]?.display ?? "", "ackCount":0]
        return output
    }
}
private func domainProof(_ store:Store)throws->[String]{
    var checks:[String]=[]
    func ok(_ value:@autoclosure ()throws->Bool,_ label:String)throws{try require(try value(),label);checks.append(label)}
    let before=try store.readState().0
    let anchor=before.instances[0];let package=before.package(anchor.packageID)!
    let owner=HostCommandOwner(packageID:package.id,instanceID:anchor.id,packageVersion:package.version,packageName:package.name)
    let hostURL=store.hostFile
    var sha=digest(try Data(contentsOf:hostURL));var denied=false
    let count=store.io.totals["host"]?.replaces ?? 0
    do{_=try store.business(.renamePackage(package.id,"must not commit"),owner:owner,cancelBefore:true)}catch is CancellationError{denied=true}
    try ok(denied && digest(try Data(contentsOf:hostURL))==sha && (store.io.totals["host"]?.replaces ?? 0)==count,"cancel before admission no file writes")
    denied=false;do{_=try store.business(.renamePackage(package.id,"stale"),owner:.init(packageID:package.id,instanceID:UUID(),packageVersion:package.version,packageName:package.name))}catch{denied=true}
    try ok(denied && digest(try Data(contentsOf:hostURL))==sha,"stale real owner rejects without host write")
    let newVersion=try store.business(.renamePackage(package.id,"name after confirmation"),owner:owner)
    try ok(newVersion.package(package.id)?.version==package.version+1 && newVersion.versions?[package.id]?.first?.package==package,"first confirmed command durable history")
    sha=digest(try Data(contentsOf:hostURL));denied=false
    do{_=try store.business(.renamePackage(package.id,"not old owner version"),owner:owner)}catch{denied=true}
    try ok(denied && digest(try Data(contentsOf:hostURL))==sha,"second stale-name/version confirmation rejected")
    let counter=PracticalTheme.counter.make(name:"synthetic counter"),iid=UUID()
    _=try store.business(.importPackage(counter,instanceID:iid))
    let startWrites=store.io.totals["host"]!.replaces
    let first=try store.business(.applyPractical(iid,.step(1),fixedTime)),second=try store.business(.applyPractical(iid,.step(1),fixedTime))
    let key=PracticalTheme.counter.key("count")
    try ok(first.instance(iid)?.overrides[key]?.number==1 && second.instance(iid)?.overrides[key]?.number==2 && store.io.totals["host"]!.replaces==startWrites+2,"distinct confirmed counter commands each have real independent commit")
    var foot=WidgetCompiler.example();foot.name="synthetic valid footer"
    let def=ParameterDefinition(id:"proof.footer",key:"proofFooter",label:"original footer",type:.text,defaultValue:.string("saved"),allowsGlobal:true,constraint:.init(maxLength:160))
    foot.parameters.append(def);foot.template.footer = .init(parameterID:def.id,fallback:.string("saved"))
    let fi=UUID();_=try store.business(.importPackage(foot,instanceID:fi))
    sha=digest(try Data(contentsOf:hostURL));denied=false;let writes=store.io.totals["host"]!.replaces
    do{_=try store.business(.setInstance(fi,def.id,.string(String(repeating:"x",count:101)),expectedDefinition:def))}catch{denied=true}
    try ok(denied && digest(try Data(contentsOf:hostURL))==sha && store.io.totals["host"]!.replaces==writes,"actual effective render footer101 rejected before disk and stage")
    _=try store.business(.setInstance(fi,def.id,.string(String(repeating:"x",count:100)),expectedDefinition:def))
    var current=try store.readState().0.package(foot.id)!;let authority=try WorkshopSaveAuthority(package:current,instanceID:fi)
    let draftFile=store.root.appendingPathComponent("owned-proof-draft")
    try store.ownedBarrier(authority,draftFile,Data("first draft".utf8))
    current.parameters[current.parameters.firstIndex{$0.id==def.id}!].label="new exact definition"
    _=try store.business(.replaceWorkshopPackage(current,authority))
    sha=digest(try Data(contentsOf:hostURL));denied=false
    do{_=try store.business(.setInstance(fi,def.id,.string("valid text"),expectedDefinition:def))}catch{denied=true}
    try ok(denied && digest(try Data(contentsOf:hostURL))==sha,"old exact definition rejects legal value after separate command")
    denied=false;do{try store.ownedBarrier(authority,draftFile,Data("stale overwrite".utf8))}catch{denied=true}
    try ok(denied && Data(contentsOf:draftFile)==Data("first draft".utf8),"owned draft barrier sees durable newer declaration; no stale file overwrite")
    let backup=try store.backupBarrier();try ok(backup==store.readState().0 && backup.instance(fi)?.overrides[def.id]?.text?.count==100,"backup barrier reads current real committed state")
    let archive=try ProjectArchive.capture(backup,only:nil,privacy:.privateLocal);let payload=try archive.data()
    try ok(try ProjectArchive.read(payload,localPrivate:true)==archive && archive.items.count==backup.instances.count,"actual private backup format and complete identity roundtrip")
    // Manual timeline request remains its own host transaction and its own
    // exact pending plan; it is not merged into automatic batch refs.
    let day1=Date(timeIntervalSince1970:1_798_352_000.123456),day2=day1.addingTimeInterval(86400)
    let manual1=try store.manualBarrier(anchor.id,at:day1),manual2=try store.manualBarrier(anchor.id,at:day1),manual3=try store.manualBarrier(anchor.id,at:day2)
    try ok(manual1==manual2 && manual3.request.revision==manual1.request.revision+1 && manual3.request.publicationID != manual1.request.publicationID && store.readState().0.pending==manual3,"same-day exact manual retry and next-day work horizon separate")
    // Exact transport boundary: actual legal plan padded with JSON whitespace;
    // normal benchmark always uses unmodified prepareBridge output.
    var exact=manual3.data;exact.append(Data(repeating:32,count:HostLimits.publicationBytes-exact.count))
    try ok(try WidgetCodec.decodePlan(exact).publicationID==manual3.request.publicationID,"actual RenderPlan decode exact 4 MiB transport")
    denied=false;do{_=try WidgetCodec.decodePlan(exact+Data([32]))}catch{denied=true};try ok(denied,"actual RenderPlan 4 MiB+1 rejected")
    return checks
}
private func fixture(_ count:Int,days:Int)throws->HostState {
    let day=try CivilDay(2026,1,1),segments=(0..<8).map{LocalWorkSegment(start:330+$0*60,end:360+$0*60)}
    let overrides=try (0..<days).map{offset -> LocalWorkException in let date=CivilDay.calendar.date(byAdding:.day,value:offset,to:day.midnight)!;return .init(date:try CivilDay(at:date).description,working:true,regularSegments:segments)}
    let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:segments)],overrides:overrides)
    var s=HostState();s.singleComponentModel=true;s.instanceWorkProfiles=[:]
    for index in 0..<count {
        var p=WidgetCompiler.example();p.name="synthetic stage B \(index)";p.template.kind = .composition;p.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
        let row=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        s.packages.append(p);s.instances.append(row);s.instanceWorkProfiles?[row.id]=profile
    }
    try s.validate();return s
}
private func edit(_ hex:String)->HostCommand{.setGlobal("common.accent",.hexColor(hex))}
private func json(_ value:Any)throws{let data=try JSONSerialization.data(withJSONObject:value,options:[.sortedKeys]);print(String(decoding:data,as:UTF8.self))}
private func metrics(_ store:Store,_ start:Double)throws->[String:Any]{
    let encoded=try JSONEncoder().encode(store.io.totals);let raw=try JSONSerialization.jsonObject(with:encoded)
    var usage=rusage();getrusage(RUSAGE_SELF,&usage)
    return ["logicalFileIO":raw,"seconds":CFAbsoluteTimeGetCurrent()-start,"peakRSSBytes":usage.ru_maxrss,"peakKnownStageLogicalBytes":store.stagePeakBytes]
}
@main private enum StageBProof {
    @MainActor static func main()async{
        do{try await run()}catch{
            FileHandle.standardError.write(Data(("REJECT "+error.localizedDescription+"\n").utf8));Darwin.exit(2)
        }
    }
    @MainActor static func run()async throws{
        setvbuf(stdout,nil,_IONBF,0)
        let args=CommandLine.arguments;guard args.count>=3 else{throw bad("usage mode isolated-root")}
        let mode=args[1],root=URL(fileURLWithPath:args[2],isDirectory:true)
        let fault=args.dropFirst(3).first(where:{$0.hasPrefix("fault=")}).map{String($0.dropFirst(6))}
        let maxRows=args.dropFirst(3).first(where:{$0.hasPrefix("rows=")}).flatMap{Int($0.dropFirst(5))} ?? 59
        let pad=args.contains("pad4") ? HostLimits.publicationBytes:(args.contains("padOver") ? HostLimits.publicationBytes+1:nil)
        if mode=="batchAsync"{
            let begin=CFAbsoluteTimeGetCurrent();var completed=false,ticks=0,last=begin,maxGap=0.0
            let worker=Task{defer{completed=true};return try await Task.detached(priority:.userInitiated){()->Data in
                let start=CFAbsoluteTimeGetCurrent(),store=try Store(root)
                _=try store.business(edit("#112233"));for _ in 0..<59{if try !store.pump(maxRows:maxRows){break}}
                var value=try store.summary();value["metrics"]=try metrics(store,start);return try JSONSerialization.data(withJSONObject:value,options:[.sortedKeys])
            }.value}
            while !completed{try await Task.sleep(for:.milliseconds(5));let now=CFAbsoluteTimeGetCurrent();ticks+=1;maxGap=max(maxGap,now-last);last=now}
            let data=try await worker.value;var value=try JSONSerialization.jsonObject(with:data) as! [String:Any]
            var m=value["metrics"] as! [String:Any];m["MainActorTicks"]=ticks;m["maxTickGapMs"]=maxGap*1000;m["wallSeconds"]=CFAbsoluteTimeGetCurrent()-begin;value["metrics"]=m;try json(value);return
        }
        let start=CFAbsoluteTimeGetCurrent(),store=try Store(root,fault:fault)
        var checks:[String]=[]
        switch mode{
        case "seed":
            let n=args.count>3 ? Int(args[3]) ?? 3:3,days=args.count>4 ? Int(args[4]) ?? 5:5
            let s=try fixture(n,days:days)
            if days>140{let bytes=try WidgetCodec.encoder().encode(s);try require(try WidgetCodec.inspectJSON(bytes,maxNodes:HostDiskStore.recoveryNodeLimit)>HostDiskStore.writeNodeLimit,"fixture not oversized");try store.io.write(bytes,to:store.hostFile,group:"host")}
            else{try store.host(try store.encoded(s))}
        case "edit":_ = try store.business(edit("#112233"))
        case "editB":_ = try store.business(edit("#445566"))
        case "editpump":_ = try store.business(edit("#112233"));_ = try store.pump(maxRows:maxRows,padTo:pad)
        case "pump":
            let (s,_)=try store.readState();let ordered=s.instances.map(\.id).sorted{uuid($0)<uuid($1)}
            let fail=args.contains("failSecond") && ordered.count>1 ? ordered[1]:nil
            let priority=args.contains("priorityLast") ? ordered.last:nil
            _ = try store.pump(priority:priority,maxRows:maxRows,padTo:pad,failID:fail)
        case "recover":_ = try store.recover()
        case "legacy":_ = try store.legacy(edit("#112233"))
        case "batch":_ = try store.business(edit("#112233"));for _ in 0..<59{if try !store.pump(maxRows:maxRows){break}}
        case "domain":checks=try domainProof(store)
        case "compare":try store.compare(URL(fileURLWithPath:args[3],isDirectory:true));checks=["actual schema1 business states equal and all legal plans equal except independent publication UUID"]
        case "dirtyFirst":let p=try store.bridge.headers();if let id=p.keys.sorted(by:{uuid($0)<uuid($1)}).first{_=try store.makeDirty(id)}
        case "oldwriter":var (s,_)=try store.readState();s.selected=s.instances.last?.id;try store.disk.save(s) // actual schema1 old writer, ignores journal.
        case "oldread":let before=try Data(contentsOf:store.hostFile);_ = try store.disk.load();try require(try Data(contentsOf:store.hostFile)==before,"old reader changed bytes")
        case "consumeOne":
            try require(try store.recover()==nil,"mock capacity release prohibited while any journal active")
            let data=try store.bridge.headers(),state=try store.readState().0
            if let first=data.keys.sorted(by:{uuid($0)<uuid($1)}).first,let h=data[first],let receipt=state.bridgeSent?[first]{
                try require(receipt.revision==h.revision && receipt.publicationID==h.pub && receipt.sha256==h.sha && receipt.byteCount==h.bytes,"mock capacity release lacks folded exact send")
                try store.io.delete(store.bridge.file(first))
            } // synthetic capacity release, NOT a desktop ACK.
        case "inspect":break
        default:throw bad("unknown mode")
        }
        var result=try store.summary();result["metrics"]=try metrics(store,start);result["checks"]=checks;try json(result)
    }
}
