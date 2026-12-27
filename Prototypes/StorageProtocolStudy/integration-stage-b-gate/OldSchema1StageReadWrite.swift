import Foundation
import Darwin

@main struct OldSchema1StageReadWrite {
    static func ok(_ label:String,_ test:Bool) {
        guard test else{fatalError("FAIL "+label)}
        print("PASS "+label)
    }
    static func main() throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        precondition(!FileManager.default.fileExists(atPath:root.path))
        defer{try? FileManager.default.removeItem(at:root)}
        let disk=HostDiskStore(root:root)
        let pkg=PracticalTheme.counter.make(name:"Synthetic old schema compatibility")
        let row=InstanceRecord(id:UUID(),packageID:pkg.id,name:pkg.name,overrides:[:],customDefinitions:[],revision:0)
        var state=HostState();state.singleComponentModel=true;state.packages=[pkg];state.instances=[row];state.selected=row.id
        state.bridgeOutbox=[row.id]
        let staged=try state.prepareBridge(row.id)
        let plan=try WidgetCodec.decodePlan(staged.data)
        ok("real staged plan decodes and identity matches",plan.instanceID==row.id && staged.request.revision==1)
        _=try disk.save(state)
        let file=root.appendingPathComponent("host-state.json")
        let before=try Data(contentsOf:file)
        var json=try JSONSerialization.jsonObject(with:before) as! [String:Any]
        json["proofOptionalStageReferences"]=[["instanceID":row.id.uuidString,
            "revision":staged.request.revision,"publicationID":staged.request.publicationID.uuidString,
            "byteCount":staged.request.byteCount,"sha256":staged.request.sha256,
            "file":"synthetic.stage"]]
        let withStage=try JSONSerialization.data(withJSONObject:json,options:[.sortedKeys])
        try AtomicFiles.write(withStage,to:file,maxBytes:HostLimits.maxHostStateBytes)
        let declared=try disk.load()
        ok("actual old schema1 reader accepts optional unknown stage field and preserves business model",declared==state)
        ok("actual old reader itself did not rewrite prepared state",try Data(contentsOf:file)==withStage)
        _=try disk.save(declared)
        let rewritten=try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any]
        ok("actual old schema1 writer silently drops unknown transaction pointer",rewritten["proofOptionalStageReferences"]==nil)
        ok("after old save publication revision and dirty remain; old writer did not preserve exact staged identity",try disk.load()==state)
        let next=try declared.prepareProofReplacement(row.id)
        ok("real old preparation after metadata drop allocates a new revision and publication UUID",
            next.request.revision==staged.request.revision+1 && next.request.publicationID != staged.request.publicationID)
        // Distinguish true durable process recovery from power-loss guarantees.
        let temp=root.appendingPathComponent("sync-demo")
        let fd=open(temp.path,O_CREAT|O_WRONLY|O_TRUNC|O_NOFOLLOW,mode_t(0o600))
        guard fd>=0 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        let bytes=Data("synthetic process sync".utf8)
        let written=bytes.withUnsafeBytes{write(fd,$0.baseAddress,$0.count)}
        let fileSync=fsync(fd);let fullSync=fcntl(fd,F_FULLFSYNC);let fullErr=fullSync==0 ? 0:errno
        close(fd)
        let dirFD=open(root.path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW)
        guard dirFD>=0 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        let dirSync=fsync(dirFD);let dirErr=dirSync==0 ? 0:errno;close(dirFD)
        ok("actual fsync file succeeds",written==bytes.count && fileSync==0)
        print("METRIC same-file fsync=",fileSync,"F_FULLFSYNC=",fullSync,"errno=",fullErr,"directory fsync=",dirSync,"errno=",dirErr,"— platform capability only, not sudden power-loss proof")
        print("PASS 7 actual schema1 downgrade and sync-boundary checks")
    }
}
private extension HostState {
    func prepareProofReplacement(_ id:UUID)throws->StagedPublication{var s=self;return try s.prepareBridge(id)}
}
