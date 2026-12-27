import Foundation

// Isolated disk store, actual Stage A transaction path. Test transport validates
// the envelope and can fail a chosen identity; it never pretends the extension ACKed.
@main enum BulkLibraryDeletionChecks{
    static func check(_ value:Bool,_ message:String){
        precondition(value,message);print("PASS",message)
    }
    static func fixture(_ root:URL,_ pending:Int=0)throws->(HostDiskStore,[HostCommandOwner]){
        let disk=HostDiskStore(root:root)
        var s=HostState(),owners=[HostCommandOwner]()
        s.singleComponentModel=true
        for i in 0..<9{
            let p=PracticalTheme.counter.make(name:"Bulk fixture \(i)")
            let row=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:i)
            s.packages.append(p);s.instances.append(row)
            owners.append(.init(packageID:p.id,instanceID:row.id,packageVersion:p.version,packageName:p.name))
        }
        if pending>0{s.deletedComponents=[:];for _ in 0..<pending{s.deletedComponents?[UUID()]=1}}
        try disk.save(s);return (disk,owners)
    }
    static func main()async throws{
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let (disk,owners)=try fixture(root.appendingPathComponent("batch"))
        let sink=root.appendingPathComponent("relay")
        try FileManager.default.createDirectory(at:sink,withIntermediateDirectories:true)
        let engine=HostRepositoryEngine(publishDeletion:{e in
            try e.validate();precondition(e.tombstone && e.sha256==WidgetCodec.sha256(Data()))
            try WidgetCodec.encoder().encode(e).write(to:sink.appendingPathComponent(e.instanceID.uuidString))
        },store:{disk})
        func refused(_ values:[HostCommandOwner],_ message:String)async throws{
            do{_=try await engine.deleteBatch(values);fatalError(message)}catch is HostCommandFailure{}
            check(try disk.load().packages.count==9,message)
            check(try FileManager.default.contentsOfDirectory(atPath:sink.path).isEmpty,"no external writes for "+message)
        }
        try await refused([],"empty selection")
        try await refused([owners[0],owners[0]],"duplicate selection")
        let protected=HostCommandOwner(packageID:BuiltinCatalog.featuredPackageID(.pig),instanceID:UUID(),packageVersion:1,packageName:"pig")
        try await refused([owners[0],protected],"internal bypass of protected built-in")
        try await refused([owners[0],.init(packageID:owners[2].packageID,instanceID:owners[2].instanceID,packageVersion:999,packageName:"obsolete")],"stale authority cancels before first item")
        let result=try await engine.deleteBatch(owners)
        check(result.removed == owners.map(\.packageID) && result.failure==nil,"nine durable commits in selection order")
        for (i,o) in owners.enumerated(){
            let e=try WidgetCodec.decoder().decode(LocalBridgeEnvelope.self,from:Data(contentsOf:sink.appendingPathComponent(o.instanceID.uuidString)))
            check(result.commit.state.deletedComponents?[o.instanceID]==i+1 && e.revision==i+1,"exact revision, pending not acknowledged \(i)")
        }
        check(result.commit.receipts.isEmpty,"publishing fabricates no extension receipts")
        check(try disk.load().packages.isEmpty,"reopen persists all nine removals")
        do{_=try await engine.deleteBatch(owners);fatalError("repeat")}catch is HostCommandFailure{}
        check(try disk.load().deletedComponents?.count==9,"repeated deletion mints no extra identities")
        let (disk2,owners2)=try fixture(root.appendingPathComponent("partial"))
        let broken=owners2[3].instanceID
        let partialEngine=HostRepositoryEngine(publishDeletion:{e in
            try e.validate();if e.instanceID==broken{throw HostError.io("injected publication failure")}
        },store:{disk2})
        let partial=try await partialEngine.deleteBatch(owners2)
        check(partial.removed==Array(owners2.prefix(3)).map(\.packageID) && partial.stoppedAt==owners2[3].packageID && partial.failure != nil,"runtime failure reports committed prefix and failed item")
        let again=try disk2.load()
        check(again.packages.map(\.id)==Array(owners2.suffix(6)).map(\.packageID) && again.deletedComponents?.count==3,"failed and untouched suffix retained after restart")
        let (disk3,owners3)=try fixture(root.appendingPathComponent("capacity"),510)
        let full=HostRepositoryEngine(publishDeletion:{_ in fatalError("capacity preflight leaked a tombstone")},store:{disk3})
        do{_=try await full.deleteBatch(owners3);fatalError("capacity")}catch is HostCommandFailure{}
        check(try disk3.load().deletedComponents?.count==510 && disk3.load().packages.count==9,"batch over 512 rejected before touching any record")
    }
}
