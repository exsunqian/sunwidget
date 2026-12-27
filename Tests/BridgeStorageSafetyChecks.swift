import Foundation
import Darwin
@main enum BridgeStorageSafetyChecks {
    static var n=0
    static func yes(_ label:String,_ check:@autoclosure ()throws->Bool)rethrows{
        let result=try check();precondition(result,label);n+=1;print("PASS",label)
    }
    static func reject(_ label:String,_ action:()throws->Void){
        do{try action();fatalError(label+" accepted")}catch{n+=1;print("PASS",label)}
    }
    static func failsAs(_ label:String,_ kind:AtomicFileReadError,_ action:()throws->Void){
        do{try action();fatalError(label+" accepted")}catch let e as AtomicFileReadError{precondition(e==kind,label+" wrong error");n+=1;print("PASS",label)}catch{fatalError(label+" untyped error")}
    }
    static func main()throws{
        let fm=FileManager.default,root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        precondition(!fm.fileExists(atPath:root.path))
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? fm.removeItem(at:root)}
        // Actual fd reads use the same entry point that PackageImport and
        // configuration catalog consume (different buffer policies).
        let file=root.appendingPathComponent("file")
        let bytes=Data(repeating:49,count:4*1_048_576);try bytes.write(to:file)
        try yes("exact 4MiB same-fd read",AtomicFiles.readChecked(file,maxBytes:bytes.count,exact:bytes.count)==bytes)
        failsAs("4MiB plus one rejects typed size",.tooLarge){_=try AtomicFiles.readChecked(file,maxBytes:bytes.count-1)}
        failsAs("exact length mismatch typed changed",.changed){_=try AtomicFiles.readChecked(file,maxBytes:bytes.count,exact:bytes.count-1)}
        let link=root.appendingPathComponent("link")
        try fm.createSymbolicLink(at:link,withDestinationURL:file)
        failsAs("symbolic-link path cannot read",.notRegularFile){_=try AtomicFiles.readChecked(link,maxBytes:bytes.count)}
        let fifo=root.appendingPathComponent("fifo")
        precondition(fifo.path.withCString{Darwin.mkfifo($0,0o600)}==0)
        failsAs("FIFO rejects before blocking read",.notRegularFile){_=try AtomicFiles.readChecked(fifo,maxBytes:bytes.count)}
        // Two differently-sized complete file replacements. No metadata from
        // the old path may be compared against the new inode.
        let aa=Data(repeating:65,count:65_536),bb=Data(repeating:66,count:131_073)
        try aa.write(to:file,options:.atomic)
        let group=DispatchGroup()
        let sender=DispatchQueue(label:"synthetic.file.writer")
        group.enter();sender.async{
            defer{group.leave()}
            for i in 0..<900{
                do{try (i%2==0 ? bb:aa).write(to:file,options:.atomic)}catch{fatalError("synthetic writer")}
            }
        }
        var aCount=0,bCount=0
        for _ in 0..<1000{
            let d=try AtomicFiles.readChecked(file,maxBytes:bb.count)
            if d==aa{aCount+=1}else if d==bb{bCount+=1}else{fatalError("torn snapshot")}
        }
        group.wait()
        yes("1000 reads during atomic replacements return whole old/new files",aCount+bCount==1000 && aCount>0 && bCount>0)
        print("atomic snapshots",aCount,bCount)
        // A legitimate atomic replacement is safe; concurrent in-place
        // overwrite/length mutation should fail clearly rather than be
        // treated as a verified snapshot. Use a synthetic fixed-length file.
        let m=4*1_048_576,red=Data(repeating:18,count:m),blue=Data(repeating:29,count:m)
        try red.write(to:file,options:.atomic)
        let mutating=DispatchGroup();mutating.enter()
        sender.async{
            defer{mutating.leave()}
            for i in 0..<100 {
                do{
                    let writer=try FileHandle(forWritingTo:file);defer{try? writer.close()}
                    try writer.seek(toOffset:0)
                    let ink=i%2==0 ? blue:red
                    // Same length, two-part write, intentionally non-atomic.
                    try writer.write(contentsOf:ink.prefix(m/2))
                    try writer.write(contentsOf:ink.suffix(m/2))
                    if i%4==0{try writer.truncate(atOffset:UInt64(m/2));try writer.seek(toOffset:UInt64(m/2));try writer.write(contentsOf:ink.suffix(m/2))}
                }catch{fatalError("synthetic in-place writer")}
            }
        }
        var rejectedChanges=0,fullLength=0,betweenWrites=0
        for _ in 0..<250{
            do{
                let data=try AtomicFiles.readChecked(file,maxBytes:m,exact:m)
                precondition(data.count==m,"accepted length mismatch")
                fullLength+=1
                // Noncooperative writers can leave a stable, intermediate
                // same-length file before a new reader opens it. The fd
                // gate only detects changes overlapping the read; callers
                // still validate the decoded payload and/or exact digest.
                if data != red && data != blue{betweenWrites+=1}
            }catch let e as AtomicFileReadError{
                precondition(e == .changed || e == .notRegularFile || e == .io)
                rejectedChanges+=1
            }
        }
        mutating.wait()
        yes("concurrent in-place overwrite/truncate observed as typed change, no short success",rejectedChanges>0 && rejectedChanges+fullLength==250)
        print("in-place changed receipts",rejectedChanges,"whole-length",fullLength,"already intermediate",betweenWrites)

        let stamp=Date(timeIntervalSince1970:1_800_000_000)
        let p=WidgetCompiler.example()
        let a=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        let b=InstanceRecord(id:UUID(),packageID:p.id,name:"other component",overrides:[:],customDefinitions:[],revision:0)
        func make(_ i:InstanceRecord,_ rev:Int)throws->LocalBridgeEnvelope{
            let plan=try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:rev,publicationID:UUID(),createdAt:stamp)
            let d=try WidgetCodec.encodePlan(plan)
            return .init(instanceID:i.id,revision:rev,sha256:WidgetCodec.sha256(d),data:d,publicationID:plan.publicationID)
        }
        let one=try make(a,1),two=try make(a,2),other=try make(b,1)
        let cache=PlanCache(root:root.appendingPathComponent("cache"))
        func receive(_ e:LocalBridgeEnvelope)throws->PublishedReceipt{
            try cache.commit(e.data!,expectedSHA:e.sha256,expectedInstance:e.instanceID,expectedRevision:e.revision,expectedPublication:e.publicationID!)
        }
        _=try receive(one);_=try receive(other);let actual=try receive(two)
        let r2=LocalBridgeReceipt(instanceID:a.id,revision:actual.revision,sha256:actual.sha256,deleted:false,receivedAt:actual.receivedAt)
        let emptySHA=WidgetCodec.sha256(Data())
        let tombstone=LocalBridgeEnvelope(instanceID:a.id,revision:3,sha256:emptySHA,data:nil,publicationID:nil)
        let verified=try cache.display(instanceID:a.id)?.receipt
        // Codable secondsSince1970 rounds sub-microsecond NSDate fractions.
        // Delivery identity is UUID/revision/publication/byteCount/exact SHA.
        yes("real verified R2 exists and supersedes older live R1",verified?.instanceID==actual.instanceID && verified?.revision==actual.revision && verified?.publicationID==actual.publicationID && verified?.byteCount==actual.byteCount && verified?.sha256==actual.sha256 && r2.consumes(one) && !r2.matches(one))
        yes("older R1 receipt cannot retire R2 nor delete tombstone",!LocalBridgeReceipt(instanceID:a.id,revision:1,sha256:one.sha256,deleted:false,receivedAt:stamp).consumes(two) && !r2.consumes(tombstone))
        let wrong=LocalBridgeReceipt(instanceID:b.id,revision:3,sha256:other.sha256,deleted:false,receivedAt:stamp)
        yes("other identity cannot retire envelope",!wrong.consumes(one))
        let deleted=LocalBridgeReceipt(instanceID:a.id,revision:3,sha256:emptySHA,deleted:true,receivedAt:stamp)
        try deleted.validate()
        yes("only exact deleted ack retires tombstone; terminal receipt cannot regress",deleted.matches(tombstone) && !r2.supersedes(deleted))
        let directory=PendingBridgeDeletions(revisions:[a.id:3]);try directory.validate()
        yes("pending list approves only actual same-ID same-revision tombstone",directory.accepts(tombstone) && !directory.accepts(two))
        let stale=LocalBridgeEnvelope(instanceID:a.id,revision:2,sha256:emptySHA,data:nil,publicationID:nil)
        yes("directory rejects stale deletion",!directory.accepts(stale))
        yes("host deletion cleanup requires exact receipt and current exact or absent payload",
            deleted.confirmsDeletion(instance:a.id,revision:3,pending:tombstone) &&
            deleted.confirmsDeletion(instance:a.id,revision:3,pending:nil) &&
            !deleted.confirmsDeletion(instance:a.id,revision:3,pending:stale) &&
            !deleted.confirmsDeletion(instance:a.id,revision:3,pending:two) &&
            !r2.confirmsDeletion(instance:a.id,revision:3,pending:nil))
        let prefix="plan-"+a.id.uuidString.lowercased()+"-"
        let orphan=cache.root.appendingPathComponent(prefix+UUID().uuidString.lowercased()+".json")
        try Data([1,2,3]).write(to:orphan)
        let unrelated=cache.root.appendingPathComponent("user-file-untouched.txt");try Data([2]).write(to:unrelated)
        let blocker=cache.root.appendingPathComponent(prefix+UUID().uuidString.lowercased()+".json")
        try fm.createDirectory(at:blocker,withIntermediateDirectories:false)
        reject("strict deletion cannot acknowledge blocked canonical destination"){try cache.delete(instanceID:a.id,revision:3)}
        try yes("committed tombstone prevents render/replay yet real cleanup is incomplete",cache.display(instanceID:a.id)==nil && !cache.confirmedDeletion(instanceID:a.id,revision:3))
        reject("older dead plan cannot resurrect even during pending cleanup"){_=try receive(two)}
        try yes("unrelated live component preserved",cache.display(instanceID:b.id)?.plan.instanceID==b.id && fm.fileExists(atPath:unrelated.path))
        try fm.removeItem(at:blocker)
        try cache.delete(instanceID:a.id,revision:3)
        try yes("retry of same revision actually clears all owned files",cache.confirmedDeletion(instanceID:a.id,revision:3) && !fm.fileExists(atPath:orphan.path))
        try cache.delete(instanceID:a.id,revision:3)
        try yes("matching deletion is idempotent after real removal",cache.confirmedDeletion(instanceID:a.id,revision:3))
        var entries:[UUID:Int]=[:]
        for _ in 0..<512{entries[UUID()]=1}
        let many=PendingBridgeDeletions(revisions:entries);try many.validate()
        var found=Set<UUID>(),cursor:UUID?
        for _ in 0..<32{let ids=many.batch(after:cursor);yes("bounded batch has 16 IDs",ids.count==16);found.formUnion(ids);cursor=ids.last}
        yes("all 512 pending IDs visited once despite stale earlier pages",found.count==512)
        entries[UUID()]=1;reject("directory fails closed beyond 512"){try PendingBridgeDeletions(revisions:entries).validate()}
        let full=PlanCache(root:root.appendingPathComponent("full"));_=try full.index()
        // A valid, full old index: no silent tombstone eviction or resurrection.
        var fullIndex=CacheIndex();fullIndex.tombstones=many.revisions;try fullIndex.validate()
        let indexBytes=try WidgetCodec.encoder().encode(fullIndex);try indexBytes.write(to:full.root.appendingPathComponent("index.json"),options:.atomic)
        reject("cache 513th deletion fails closed"){try full.delete(instanceID:UUID(),revision:1)}
        try yes("full index exact old bytes survive refusal",Data(contentsOf:full.root.appendingPathComponent("index.json"))==indexBytes)
        yes("verified older display plus new delivery failure receives recovery",WidgetRecoveryWindow.reason(selection:.current,hasPlan:true,hasID:true,canSync:true,deliveryFailed:true) == .delivery)
        yes("healthy cached plan does not poll",WidgetRecoveryWindow.reason(selection:.current,hasPlan:true,hasID:true,canSync:true)==nil)
        yes("preview never consumes recovery attempts",WidgetRecoveryWindow.reason(selection:.current,hasPlan:true,hasID:true,canSync:true,isPreview:true,deliveryFailed:true)==nil)
        print("PASS \(n) bridge/storage safety assertions (synthetic; no real Keychain/WidgetKit claims)")
    }
}
