import Foundation
@main enum LegacyQuarantineTest {
    static func denied(_ label:String,_ f:()throws->Void){
        do{try f();fatalError("unexpected accepted: "+label)}catch{print("PASS reject "+label)}
    }
    static func main()throws{
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        precondition(!FileManager.default.fileExists(atPath:root.path))
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let host=HostDiskStore(root:root.appendingPathComponent("host"))
        var state=HostState.initial()
        try host.save(state)
        let id=state.instances[0].id
        let staged=try state.prepareBridge(id)
        let cache=PlanCache(root:root.appendingPathComponent("legacy-cache"))
        try AtomicFiles.directory(cache.root)
        let indexURL=cache.root.appendingPathComponent("index.json")
        var idx=CacheIndex()
        idx.tombstones=[id:2]
        for _ in 0..<511{idx.tombstones?[UUID()]=2}
        precondition(idx.tombstones?.count==512)
        try idx.validate()
        let old=try WidgetCodec.encoder().encode(idx)
        try old.write(to:indexURL,options:.atomic)
        denied("513th terminal tombstone") {try cache.delete(instanceID:UUID(),revision:2)}
        let savedOld=try Data(contentsOf:indexURL);precondition(savedOld==old)
        denied("delayed pre-delete plan with retained tombstone"){
            _=try cache.commit(staged.data,expectedSHA:staged.request.sha256,expectedInstance:id,expectedRevision:staged.request.revision,expectedPublication:staged.request.publicationID)
        }
        // Deliberately emulate unsafe v1 eviction ONLY in this synthetic fixture.
        idx.tombstones?.removeValue(forKey:id)
        try WidgetCodec.encoder().encode(idx).write(to:indexURL,options:.atomic)
        let accepted=try cache.commit(staged.data,expectedSHA:staged.request.sha256,expectedInstance:id,expectedRevision:staged.request.revision,expectedPublication:staged.request.publicationID)
        precondition(accepted.revision==staged.request.revision)
        print("PASS actual v1 replay after hypothetical unsafe eviction")
        // Proposed old-cache quarantine marker: not a v2 implementation.
        var marker=CacheIndex();marker.schemaVersion=2
        let indexMarker=try WidgetCodec.encoder().encode(marker)
        try indexMarker.write(to:indexURL,options:.atomic)
        denied("legacy indexed cache after schema2 fence"){_=try cache.index()}
        denied("legacy display after schema2 fence"){_=try cache.display(instanceID:id)}
        denied("legacy commit after schema2 fence"){
            _=try cache.commit(staged.data,expectedSHA:staged.request.sha256,expectedInstance:id,expectedRevision:staged.request.revision,expectedPublication:staged.request.publicationID)
        }
        let savedIndexMarker=try Data(contentsOf:indexURL);precondition(savedIndexMarker==indexMarker)
        state.schemaVersion=2
        let markerBytes=try WidgetCodec.encoder().encode(state)
        let hostURL=host.root.appendingPathComponent("host-state.json")
        try markerBytes.write(to:hostURL,options:.atomic)
        denied("legacy HostDiskStore.load schema2"){_=try host.load()}
        denied("legacy HostDiskStore.save schema2"){_=try host.save(state)}
        let savedHostMarker=try Data(contentsOf:hostURL);precondition(savedHostMarker==markerBytes)
        let names=try host.readConfigurationCatalog()
        print("LIMIT legacy catalog projection still exposes identity metadata count=\(names.count); not entire binary disabled")
    }
}
