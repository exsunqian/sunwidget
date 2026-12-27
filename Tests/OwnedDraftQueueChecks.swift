import Foundation
private struct FixtureState:HostFileCommand {
    let disk:HostDiskStore;let state:HostState;let clean:UUID?;let drafts:URL
    func execute()throws->Bool{try disk.save(state);if let clean{try WorkshopFile.purge(clean,root:drafts)};return true}
}
@main struct ActualOwnedDraftQueueChecks {
    static func check(_ predicate:@autoclosure ()throws->Bool,_ label:String)throws{
        guard try predicate() else{throw HostError.invalid("FAILED "+label)};print("PASS "+label)
    }
    static func denied(_ e:HostRepositoryEngine,_ c:WorkshopDraftSave)async->Bool{
        do{_=try await e.performOwnedFile(c);return false}catch{return true}
    }
    static func main()async throws{
        let parent=FileManager.default.temporaryDirectory.appendingPathComponent("owned-draft-proof-"+UUID().uuidString,isDirectory:true)
        defer{try? FileManager.default.removeItem(at:parent)}
        let disk=HostDiskStore(root:parent.appendingPathComponent("host",isDirectory:true));let drafts=parent.appendingPathComponent("drafts",isDirectory:true)
        let engine=HostRepositoryEngine(store:{disk})
        let p=PackageImport.blank(name:"Synthetic Draft")
        let old=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        let new=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        let oldAuth=try WorkshopSaveAuthority(package:p,instanceID:old.id)
        let newAuth=try WorkshopSaveAuthority(package:p,instanceID:new.id)
        let oldDoc=WorkshopCodec.Snapshot(text:"old edit",attachment:nil)
        let newDoc=WorkshopCodec.Snapshot(text:"new edit",attachment:nil)
        let oldWrite=WorkshopDraftSave(snapshot:oldDoc,authority:oldAuth,root:drafts)
        let newWrite=WorkshopDraftSave(snapshot:newDoc,authority:newAuth,root:drafts)
        let oldState=HostState(packages:[p],instances:[old],singleComponentModel:true,selected:old.id)
        let newState=HostState(packages:[p],instances:[new],singleComponentModel:true,selected:new.id)
        var rejected=await denied(engine,oldWrite)
        try check(rejected && !FileManager.default.fileExists(atPath:disk.root.path) && !WorkshopFile.hasFile(p.id,root:drafts),"missing durable state does not seed or save a draft")
        _=try await engine.performFile(FixtureState(disk:disk,state:oldState,clean:nil,drafts:drafts))
        _=try await engine.performOwnedFile(oldWrite)
        try check(WorkshopFile.retrieve(p.id,root:drafts)?.matches(oldAuth)==true,"legitimate active old owner saves true draft file")
        _=try await engine.performFile(FixtureState(disk:disk,state:HostState(singleComponentModel:true),clean:p.id,drafts:drafts))
        rejected=await denied(engine,oldWrite)
        try check(rejected && !WorkshopFile.hasFile(p.id,root:drafts),"committed deletion and purge precede late autosave; no orphan recreated")
        _=try await engine.performFile(FixtureState(disk:disk,state:newState,clean:p.id,drafts:drafts))
        rejected=await denied(engine,oldWrite)
        try check(rejected && !WorkshopFile.hasFile(p.id,root:drafts),"same package UUID and V1 reimport with new row rejects old owner before file exists")
        _=try await engine.performOwnedFile(newWrite)
        let path=try WorkshopFile.url(p.id,root:drafts);let hash=WidgetCodec.sha256(try Data(contentsOf:path))
        rejected=await denied(engine,oldWrite)
        try check(rejected && WorkshopFile.retrieve(p.id,root:drafts)?.matches(newAuth)==true && WidgetCodec.sha256(try Data(contentsOf:path))==hash,"new owner's exact draft bytes preserved")
        var v2=p;v2.version=2;v2.summary="new declaration"
        var v2state=newState;v2state.packages=[v2]
        _=try await engine.performFile(FixtureState(disk:disk,state:v2state,clean:nil,drafts:drafts))
        rejected=await denied(engine,newWrite)
        try check(rejected && WidgetCodec.sha256(try Data(contentsOf:path))==hash,"same row higher base rejects stale write and leaves old file")
        let v2auth=try WorkshopSaveAuthority(package:v2,instanceID:new.id)
        _=try await engine.performOwnedFile(WorkshopDraftSave(snapshot:.init(text:"v2 edit",attachment:nil),authority:v2auth,root:drafts))
        let hash2=WidgetCodec.sha256(try Data(contentsOf:path))
        rejected=await denied(engine,newWrite)
        try check(rejected && WidgetCodec.sha256(try Data(contentsOf:path))==hash2 && WorkshopFile.retrieve(p.id,root:drafts)?.matches(v2auth)==true,"new version draft preserved byte-for-byte")
        var variant=v2;variant.summary="tampered same version";v2state.packages=[variant]
        _=try await engine.performFile(FixtureState(disk:disk,state:v2state,clean:nil,drafts:drafts))
        let staleHashWrite=WorkshopDraftSave(snapshot:.init(text:"stale SHA",attachment:nil),authority:v2auth,root:drafts)
        rejected=await denied(engine,staleHashWrite)
        try check(rejected && WidgetCodec.sha256(try Data(contentsOf:path))==hash2,"same row and base but changed canonical declaration SHA rejects write")
        print("PASS 8 actual owned draft queue/file checks")
    }
}
