import Foundation
import CoreFoundation
import Darwin

// Actual repository and storage paths, using solely an isolated synthetic
// disk root (no product ProcessIdentity, device Keychain, or user values).
struct QueueCheckFile:HostFileCommand {
    let url:URL
    func execute()throws->Bool{
        guard !Thread.isMainThread else{throw HostError.io("文件命令在主线程执行")}
        try Data("synthetic".utf8).write(to:url,options:.atomic);return true
    }
}
struct QueueCheckFollowup:HostCommitFollowup {
    let stateURL:URL
    let marker:URL
    func afterCommit(_ state:HostState)->String?{
        guard !Thread.isMainThread else{return "followup executed on main"}
        do{
            let onDisk=try WidgetCodec.decoder().decode(HostState.self,from:Data(contentsOf:stateURL))
            guard onDisk.packages==state.packages && onDisk.instances==state.instances else{return "followup before real persistence"}
            try Data("after real local commit".utf8).write(to:marker,options:.atomic);return nil
        }catch{return error.localizedDescription}
    }
}
struct QueuePauseFollowup:HostCommitFollowup {
    let entered:DispatchSemaphore
    let release:DispatchSemaphore
    func afterCommit(_ state:HostState)->String?{
        guard !Thread.isMainThread else{return "paused on main"}
        entered.signal()
        return release.wait(timeout:.now()+10) == .success ? nil:"test gate timeout"
    }
}
struct QueueRestoreName:HostStateEdit {
    let owner:HostCommandOwner
    let name:String
    func applying(to state:HostState)throws->HostState{
        var next=state
        try owner.validate(next)
        try HostCommand.renamePackage(owner.packageID,name).apply(to:&next)
        return next
    }
}
struct QueueWarningFollowup:HostCommitFollowup {
    func afterCommit(_ state:HostState)->String?{"synthetic post-commit cleanup warning"}
}
struct QueueOwnedDraftWrite:HostOwnedFileCommand {
    let authority:WorkshopSaveAuthority
    let url:URL
    let text:String
    func execute()throws->Bool{
        guard !Thread.isMainThread else{throw HostError.io("owned draft command on main")}
        try Data(text.utf8).write(to:url,options:.atomic)
        return true
    }
}
// Test-only durable delete transition: non-iOS domain runner cannot publish
// a true Keychain tombstone. Never claims real device deletion.
struct QueueSyntheticRemove:HostStateEdit {
    let packageID:UUID
    func applying(to state:HostState)throws->HostState{
        var updated=state;try updated.removeComponent(packageID);return updated
    }
}
struct QueueSyntheticDraftPurge:HostCommitFollowup {
    let url:URL
    func afterCommit(_ state:HostState)->String?{
        do{
            if FileManager.default.fileExists(atPath:url.path){try FileManager.default.removeItem(at:url)}
            return nil
        }catch{return error.localizedDescription}
    }
}
struct QueueReductionEdit:HostStateEdit {
    let ids:[UUID]
    func applying(to state:HostState)throws->HostState{
        var result=state
        for id in ids{result.instanceWorkProfiles?.removeValue(forKey:id)}
        return result
    }
}
@main enum AsyncRepositoryChecks {
    @MainActor static var checks=0
    @MainActor static func ok(_ label:String,_ value:Bool){
        guard value else{FileHandle.standardError.write(Data(("FAIL "+label+"\n").utf8));exit(1)}
        checks+=1;FileHandle.standardError.write(Data(("PASS "+label+"\n").utf8))
    }
    @MainActor static func rejected(_ label:String,session:UUID,_ body:()async throws->HostCommit)async->HostCommandFailure{
        do{_=try await body();fatalError("FAIL "+label)}
        catch let failure as HostCommandFailure{
            ok(label,failure.session==session && failure.sequence>0 && !failure.message.isEmpty);return failure
        }catch{fatalError("untagged failure: "+error.localizedDescription)}
    }
    @MainActor static func rejectOwned(_ label:String,_ work:()async throws->Bool)async{
        do{_=try await work();FileHandle.standardError.write(Data(("FAIL "+label+"\n").utf8));exit(1)}
        catch{ok(label,true)}
    }
    static func fixture(days:Int=140)throws->HostState{
        let day=try CivilDay(2026,1,1)
        let segments=(0..<8).map{LocalWorkSegment(start:330+$0*60,end:360+$0*60)}
        let overrides=try (0..<days).map{offset -> LocalWorkException in
            let date=CivilDay.calendar.date(byAdding:.day,value:offset,to:day.midnight)!
            return .init(date:try CivilDay(at:date).description,working:true,regularSegments:segments)
        }
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:segments)],overrides:overrides)
        var state=HostState();state.singleComponentModel=true;state.instanceWorkProfiles=[:]
        for index in 0..<52{
            var pack=WidgetCompiler.example();pack.name="synthetic async \(index)"
            pack.template.kind = .composition
            pack.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
            let row=InstanceRecord(id:UUID(),packageID:pack.id,name:pack.name,overrides:[:],customDefinitions:[],revision:0)
            state.packages.append(pack);state.instances.append(row);state.instanceWorkProfiles?[row.id]=profile
        }
        try state.validate();return state
    }
    @MainActor static func main()async throws{
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        setvbuf(stdout,nil,_IONBF,0)
        precondition(!FileManager.default.fileExists(atPath:root.path))
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let disk=HostDiskStore(root:root.appendingPathComponent("host"))
        let engine=HostRepositoryEngine(store:{disk})
        let stateFile=disk.root.appendingPathComponent("host-state.json")
        let first=try await engine.perform(.load)
        ok("actual async repository cold load",first.state.schemaVersion==1 && first.sequence==1 && !first.storageNeedsReduction)
        let package=PracticalTheme.counter.make(name:"synthetic counter"),id=UUID()
        let marker=root.appendingPathComponent("followup-marker")
        let hook=QueueCheckFollowup(stateURL:stateFile,marker:marker)
        let created=try await engine.perform(.importPackage(package,instanceID:id),followup:hook)
        ok("typed import after durable save, same queue followup",created.state.selected==id && created.state.package(package.id) != nil &&
           created.fileWarning==nil && FileManager.default.fileExists(atPath:marker.path) && created.session==first.session && created.sequence==2)
        let b=try Data(contentsOf:stateFile)
        let unused=root.appendingPathComponent("failed-followup")
        let rejectedHook=QueueCheckFollowup(stateURL:stateFile,marker:unused)
        let owner=HostCommandOwner(packageID:package.id,instanceID:id)
        let bad=await rejected("typed invalid name fails with ordered real error",session:first.session){
            try await engine.perform(.renamePackage(package.id,""),expectedOwner:owner,followup:rejectedHook)
        }
        ok("failed command preserves exact bytes and no followup",try Data(contentsOf:stateFile)==b && !FileManager.default.fileExists(atPath:unused.path) && bad.sequence>created.sequence)
        let stale=await rejected("stale package row ABA rejected in actual queue",session:first.session){
            try await engine.perform(.renamePackage(package.id,"wrong owner"),expectedOwner:.init(packageID:package.id,instanceID:UUID()))
        }
        ok("stale row never changes disk",try Data(contentsOf:stateFile)==b && stale.sequence>bad.sequence)
        let exact=try await engine.performEdit(QueueRestoreName(owner:owner,name:"Restored synthetic"))
        ok("typed restore latest state, preserves owner",exact.state.package(package.id)?.name=="Restored synthetic" && exact.state.instance(id)?.id==id)
        let priorOwner=HostCommandOwner(packageID:package.id,instanceID:id,packageVersion:package.version,packageName:package.name)
        let priorBytes=try Data(contentsOf:stateFile)
        let staleName=await rejected("stale confirmed displayed name/version rejected after later edit",session:first.session){
            try await engine.perform(.renamePackage(package.id,"stale sheet"),expectedOwner:priorOwner)
        }
        let staleDelete=await rejected("stale confirmed deletion denied before bridge phase",session:first.session){
            try await engine.perform(.deletePackage(package.id),expectedOwner:priorOwner)
        }
        ok("stale rename/delete preserve true current file and return conflict",try Data(contentsOf:stateFile)==priorBytes &&
           staleName.message.contains("名称或版本已变化") && staleDelete.message.contains("名称或版本已变化"))
        let count=30
        let replies=try await withThrowingTaskGroup(of:HostCommit.self,returning:[HostCommit].self){ group in
            for _ in 0..<count{group.addTask{try await engine.perform(.applyPractical(id,.step(1),Date()))}}
            var results:[HostCommit]=[];for try await reply in group{results.append(reply)};return results
        }
        let sorted=replies.sorted{$0.sequence<$1.sequence}
        let after=try await engine.backupSnapshotAsync()
        let key=PracticalTheme.counter.key("count")
        ok("30 concurrent real typed increments serialized without lost updates",
           replies.count==count && Set(replies.map(\.sequence)).count==count &&
           sorted.last?.state.instance(id)?.overrides[key]?.number==Double(count) && after.instance(id)?.overrides[key]?.number==Double(count))
        var applied:HostCommit?
        for response in sorted.reversed() where response.sequence>(applied?.sequence ?? 0){applied=response}
        ok("reverse result arrival picks newest success",applied?.sequence==sorted.last?.sequence && applied?.state.instance(id)?.overrides[key]?.number==Double(count))
        // Actual pre-admission cancellation does not call the repository.
        let beforeCancel=try Data(contentsOf:stateFile)
        let pre=Task{() async throws->HostCommit in
            try? await Task.sleep(nanoseconds:1_000_000_000)
            return try await engine.perform(.renamePackage(package.id,"must not commit"))
        }
        pre.cancel()
        do{_=try await pre.value;fatalError("cancelled command admitted")}catch is CancellationError{}
        ok("cancel before queue admission keeps original bytes",try Data(contentsOf:stateFile)==beforeCancel)
        // Cancellation once a real disk transaction has committed and
        // while its same-queue followup is running cannot discard the result.
        let entered=DispatchSemaphore(value:0),release=DispatchSemaphore(value:0)
        let operation=Task{try await engine.perform(.renamePackage(package.id,"Saved despite wait cancellation"),expectedOwner:owner,
                         followup:QueuePauseFollowup(entered:entered,release:release))}
        let isEntered:Bool=await withCheckedContinuation{c in
            DispatchQueue.global().async{c.resume(returning:entered.wait(timeout:.now()+10) == .success)}
        }
        guard isEntered else{release.signal();fatalError("queue followup not reached")}
        operation.cancel();release.signal()
        let committed=try await operation.value
        let actualCommitted=try disk.load()
        ok("cancel after real commit does not roll back or suppress commit",committed.state.package(package.id)?.name=="Saved despite wait cancellation" &&
            committed.fileWarning==nil && actualCommitted.package(package.id)?.name=="Saved despite wait cancellation")
        // Typed file command runs on repository actor/queue, not UI.
        let typedFile=root.appendingPathComponent("typed-file")
        let f=try await engine.performFile(QueueCheckFile(url:typedFile))
        ok("file command actually off main",f && FileManager.default.fileExists(atPath:typedFile.path))
        let prepared=try await engine.stageAndRequestAsync(instanceID:id,expectedPackageID:package.id)
        let requested=try await engine.requestPublicationAsync(instanceID:id)
        let snapshot=try await engine.backupSnapshotAsync()
        // Exact bytes/identity are authoritative; Foundation Date JSON
        // sub-microsecond roundtrip is not an identity field.
        ok("async stage/request preserves exact durable revision and hash",prepared.data==requested.data &&
           prepared.request.revision==requested.request.revision && prepared.request.publicationID==requested.request.publicationID &&
           prepared.request.sha256==requested.request.sha256 && snapshot.pending?.request.publicationID==prepared.request.publicationID &&
           snapshot.pending?.data==prepared.data && snapshot.lastRequest?.sha256==prepared.request.sha256 &&
           snapshot.lastRequest?.revision==prepared.request.revision && WidgetCodec.sha256(prepared.data)==prepared.request.sha256)
        ok("offline result does not invent bridge acknowledgement",committed.receipts.isEmpty)
        // Real write failure (not a stub): make isolated storage directory
        // read-only, atomically replace will fail; existing file remains exact.
        let original=try Data(contentsOf:stateFile)
        try FileManager.default.setAttributes([.posixPermissions:0o555],ofItemAtPath:disk.root.path)
        let diskFailure=await rejected("actual atomic disk write fails while directory read-only",session:first.session){
            try await engine.perform(.renamePackage(package.id,"must not overwrite"),expectedOwner:owner)
        }
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:disk.root.path)
        ok("failed real file write retains exact state bytes",try Data(contentsOf:stateFile)==original && diskFailure.sequence>committed.sequence)
        let recovered=try await engine.perform(.renamePackage(package.id,"Recovered after I/O"),expectedOwner:owner)
        ok("serial queue accepts next command after real failure",recovered.state.package(package.id)?.name=="Recovered after I/O" &&
            recovered.sequence>diskFailure.sequence)
        let warning=try await engine.perform(.renamePackage(package.id,"Saved with cleanup warning"),expectedOwner:owner,followup:QueueWarningFollowup())
        ok("post-commit cleanup warning is not fake local failure",warning.fileWarning=="synthetic post-commit cleanup warning" &&
           warning.state.package(package.id)?.name=="Saved with cleanup warning")
        // An earlier parameter sheet must not write a different definition
        // reusing its ID after a concurrent declaration edit.
        let second=WidgetCompiler.example(),secondID=UUID()
        let installed=try await engine.perform(.importPackage(second,instanceID:secondID))
        let realSecond=installed.state.package(second.id)!
        let secondOwner=HostCommandOwner(packageID:second.id,instanceID:secondID)
        let oldDefinition=realSecond.parameters.first{$0.id=="common.accent"}!
        let crossBefore=try Data(contentsOf:stateFile)
        let wrongPackage=await rejected("unrelated live owner cannot rename a different component",session:first.session){
            try await engine.perform(.renamePackage(second.id,"unauthorized other"),expectedOwner:owner)
        }
        let wrongInstance=await rejected("unrelated live owner cannot edit a different row",session:first.session){
            try await engine.perform(.setInstance(secondID,oldDefinition.id,.hexColor("#123456"),expectedDefinition:oldDefinition),expectedOwner:owner)
        }
        ok("cross-target owner guard applies before any storage write",try Data(contentsOf:stateFile)==crossBefore &&
           wrongPackage.message.contains("命令目标不一致") && wrongInstance.message.contains("命令目标不一致"))
        let authority=try WorkshopSaveAuthority(package:realSecond,instanceID:secondID)
        var changedSecond=realSecond
        let definitionIndex=changedSecond.parameters.firstIndex{$0.id==oldDefinition.id}!
        changedSecond.parameters[definitionIndex].label="New accent"
        let declaration=try await engine.perform(.replaceWorkshopPackage(changedSecond,authority))
        let beforeDefinition=try Data(contentsOf:stateFile)
        for staleCommand in [
            HostCommand.setInstance(secondID,oldDefinition.id,.hexColor("#123456"),expectedDefinition:oldDefinition),
            HostCommand.setComponent(packageID:second.id,id:oldDefinition.id,value:.hexColor("#123456"),expectedDefinition:oldDefinition),
            HostCommand.setGlobal(oldDefinition.id,.hexColor("#123456"),expectedDefinition:oldDefinition)
        ]{
            _=await rejected("stale parameter definition rejected before persistence",session:first.session){try await engine.perform(staleCommand,expectedOwner:secondOwner)}
        }
        ok("three stale field writes retain actual post-declaration bytes",try Data(contentsOf:stateFile)==beforeDefinition)
        let fresh=declaration.state.package(second.id)!.parameters.first{$0.id==oldDefinition.id}!
        let appliedDefinition=try await engine.perform(.setInstance(secondID,fresh.id,.hexColor("#123456"),expectedDefinition:fresh),expectedOwner:secondOwner)
        ok("new exact parameter definition accepted",appliedDefinition.state.instance(secondID)?.overrides[fresh.id] == .hexColor("#123456"))

        // App alone cannot delete when non-iOS test bridge is unavailable.
        let preDelete=try Data(contentsOf:stateFile)
        _=await rejected("real deletion preserves original unavailable-bridge guard",session:first.session){
            try await engine.perform(.deletePackage(package.id),expectedOwner:owner)
        }
        ok("unavailable bridge does not remove original host data",try Data(contentsOf:stateFile)==preDelete)

        // Same real Swift workload on this Mac. Not iPhone performance,
        // no Keychain on this test target. Only foreground responsiveness,
        // not Stage B write-reduction (number of writes intentionally unchanged).
        let fixture=try fixture()
        let oldDisk=HostDiskStore(root:root.appendingPathComponent("sync")),asyncDisk=HostDiskStore(root:root.appendingPathComponent("async"))
        try oldDisk.save(fixture);try asyncDisk.save(fixture)
        let oldEngine=HostRepositoryEngine(store:{oldDisk}),asyncEngine=HostRepositoryEngine(store:{asyncDisk})
        let color=ParameterValue.hexColor("#112233"),edit=HostCommand.setGlobal("common.accent",color)
        let start=CFAbsoluteTimeGetCurrent()
        let baseline=try oldEngine.syncUpdate{ s in try edit.apply(to:&s) }
        let syncDuration=CFAbsoluteTimeGetCurrent()-start
        var finished=false
        let begin=CFAbsoluteTimeGetCurrent()
        let work=Task{defer{finished=true};return try await asyncEngine.perform(edit)}
        var ticks=0,maxDelay=0.0,last=begin
        while !finished{
            try await Task.sleep(nanoseconds:5_000_000)
            let now=CFAbsoluteTimeGetCurrent()
            ticks+=1;maxDelay=max(maxDelay,now-last);last=now
            // Test timeout is diagnostic only; don't abandon an actual commit.
            if now-begin>60{fatalError("isolated transaction timed out")}
        }
        let asyncResult=try await work.value
        let dur=CFAbsoluteTimeGetCurrent()-begin
        let size=try Data(contentsOf:asyncDisk.root.appendingPathComponent("host-state.json")).count
        let nodes=try WidgetCodec.inspectJSON(WidgetCodec.encoder().encode(asyncResult.state),maxNodes:HostDiskStore.recoveryNodeLimit)
        ok("52-component real Swift async/old sync business results identical",asyncResult.state==baseline &&
           asyncResult.state.bridgeOutbox?.count==52 && ticks>1 && asyncResult.state.schemaVersion==1)
        print(String(format:"METRIC 52 work components real local fixture bytes=%d nodes=%d sync=%.4fs async=%.4fs MainActorTicks=%d maxTick=%.3fms (Mac-only, no shared bridge; unchanged write frequency)",size,nodes,syncDuration,dur,ticks,maxDelay*1000))
        // Actual preexisting over-720k legacy bytes: recovery mode travels
        // with each commit, never a global flag from a later operation.
        let recoveryDisk=HostDiskStore(root:root.appendingPathComponent("legacy-recovery"))
        let oversized=try Self.fixture(days:500)
        let oldBytes=try WidgetCodec.encoder().encode(oversized)
        let oldNodes=try WidgetCodec.inspectJSON(oldBytes,maxNodes:HostDiskStore.recoveryNodeLimit)
        try AtomicFiles.directory(recoveryDisk.root)
        let legacyFile=recoveryDisk.root.appendingPathComponent("host-state.json")
        try oldBytes.write(to:legacyFile,options:.atomic)
        let recovery=HostRepositoryEngine(store:{recoveryDisk})
        let over=try await recovery.perform(.load)
        ok("async old-budget recovery reports exact saved snapshot unchanged",
           oldNodes>HostDiskStore.writeNodeLimit && over.storageNeedsReduction && over.state==oversized && (try? Data(contentsOf:legacyFile))==oldBytes)
        let one=try await recovery.performEdit(QueueReductionEdit(ids:[oversized.instances[0].id]))
        ok("async monotonic reduction still reports recovery on its own snapshot",one.storageNeedsReduction && one.state.instances.count==52)
        let enough=try await recovery.performEdit(QueueReductionEdit(ids:oversized.instances.prefix(6).dropFirst().map{$0.id}))
        ok("later successful reduction cannot overwrite earlier result flag",!enough.storageNeedsReduction && over.storageNeedsReduction &&
           enough.state.instances.count==52 && one.sequence<enough.sequence)
        // Actual queue + actual temporary durable state + file side
        // effect, not a mocked UI state check. Captured old authorities
        // below model delayed admission after a different committed edit.
        let ownedDisk=HostDiskStore(root:root.appendingPathComponent("owned-host"))
        let ownedEngine=HostRepositoryEngine(store:{ownedDisk})
        let ownedState=ownedDisk.root.appendingPathComponent("host-state.json")
        let draftURL=root.appendingPathComponent("owned-draft.json")
        let draftPackage=PracticalTheme.counter.make(name:"synthetic draft")
        let oldRow=UUID(),newRow=UUID()
        let ins=try await ownedEngine.perform(.importPackage(draftPackage,instanceID:oldRow))
        let oldBase=try WorkshopSaveAuthority(package:ins.state.package(draftPackage.id)!,instanceID:oldRow)
        let beforeOwnedSave=try Data(contentsOf:ownedState)
        let firstOwned=try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:oldBase,url:draftURL,text:"old owner"))
        ok("owned draft real save validates durable base, no host write",firstOwned &&
           (try? Data(contentsOf:draftURL))==Data("old owner".utf8) && (try? Data(contentsOf:ownedState))==beforeOwnedSave)
        _=try await ownedEngine.performEdit(QueueSyntheticRemove(packageID:draftPackage.id))
        let deletedBytes=try Data(contentsOf:ownedState)
        await rejectOwned("delayed former draft cannot write after committed synthetic deletion"){
            try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:oldBase,url:draftURL,text:"must not overwrite old file"))
        }
        ok("missing owner rejects before draft or committed state changes",
           (try? Data(contentsOf:draftURL))==Data("old owner".utf8) && (try? Data(contentsOf:ownedState))==deletedBytes)
        let reimport=try await ownedEngine.perform(.importPackage(draftPackage,instanceID:newRow),followup:QueueSyntheticDraftPurge(url:draftURL))
        let newBase=try WorkshopSaveAuthority(package:reimport.state.package(draftPackage.id)!,instanceID:newRow)
        ok("same package UUID and version reimport gets different real row",newBase.componentID==oldBase.componentID &&
           newBase.baseVersion==oldBase.baseVersion && newBase.baseDeclarationSHA==oldBase.baseDeclarationSHA &&
           newBase.instanceID != oldBase.instanceID && !FileManager.default.fileExists(atPath:draftURL.path))
        let savedNew=try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:newBase,url:draftURL,text:"new owner"))
        let afterReimport=try Data(contentsOf:ownedState)
        await rejectOwned("late old same-package same-version authority cannot overwrite new owner"){
            try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:oldBase,url:draftURL,text:"stale overwrite"))
        }
        ok("new owner's actual draft and state survive late old save",savedNew &&
           (try? Data(contentsOf:draftURL))==Data("new owner".utf8) && (try? Data(contentsOf:ownedState))==afterReimport)
        let changed=try await ownedEngine.perform(.renamePackage(draftPackage.id,"new version"),
                      expectedOwner:.init(packageID:draftPackage.id,instanceID:newRow))
        let versionBase=try WorkshopSaveAuthority(package:changed.state.package(draftPackage.id)!,instanceID:newRow)
        _=try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:versionBase,url:draftURL,text:"new version"))
        let versionBytes=try Data(contentsOf:ownedState)
        await rejectOwned("same-row draft with old base version rejected in actual queue"){
            try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:newBase,url:draftURL,text:"obsolete version"))
        }
        ok("new-version draft and host file unchanged by old base", (try? Data(contentsOf:draftURL))==Data("new version".utf8) &&
           (try? Data(contentsOf:ownedState))==versionBytes)
        // A synthetic persisted same-version changed declaration must also
        // fail based on the canonical package SHA (not version/row only).
        var tampered=changed.state
        let packageIndex=tampered.packages.firstIndex{$0.id==draftPackage.id}!
        tampered.packages[packageIndex].summary="different canonical declaration"
        try ownedDisk.save(tampered)
        let differentSHABytes=try Data(contentsOf:ownedState)
        await rejectOwned("same UUID/row/version with different canonical SHA rejected"){
            try await ownedEngine.performOwnedFile(QueueOwnedDraftWrite(authority:versionBase,url:draftURL,text:"stale declaration"))
        }
        ok("exact hash mismatch leaves actual draft and state untouched",(try? Data(contentsOf:draftURL))==Data("new version".utf8) &&
            (try? Data(contentsOf:ownedState))==differentSHABytes)
        let absentDisk=HostDiskStore(root:root.appendingPathComponent("not-created"))
        let absentEngine=HostRepositoryEngine(store:{absentDisk})
        let absentDraft=root.appendingPathComponent("must-not-create-draft")
        let absentAuthority=QueueOwnedDraftWrite(authority:oldBase,url:absentDraft,text:"must not run")
        await rejectOwned("owned-file guard rejects a wholly missing state without initializer"){try await absentEngine.performOwnedFile(absentAuthority)}
        ok("no directory or draft created by missing-root guard",!FileManager.default.fileExists(atPath:absentDisk.root.path) &&
           !FileManager.default.fileExists(atPath:absentDraft.path))
        try AtomicFiles.directory(absentDisk.root)
        let absentState=absentDisk.root.appendingPathComponent("host-state.json")
        await rejectOwned("owned-file guard rejects empty existing repository directory"){try await absentEngine.performOwnedFile(absentAuthority)}
        ok("empty root remains unseeded and draft absent",!FileManager.default.fileExists(atPath:absentState.path) &&
           !FileManager.default.fileExists(atPath:absentDraft.path))
        let corrupt=Data("{invalid synthetic state".utf8)
        try corrupt.write(to:absentState,options:.atomic)
        await rejectOwned("owned-file guard rejects corrupted persisted state"){try await absentEngine.performOwnedFile(absentAuthority)}
        ok("corrupt state original bytes and missing draft preserved",(try? Data(contentsOf:absentState))==corrupt &&
           !FileManager.default.fileExists(atPath:absentDraft.path))
        // Old valid schema-one state requiring migration: the owned-file
        // guard must not auto-transform the owner's identity.
        let preMigration=HostState.initial(),preBytes=try WidgetCodec.encoder().encode(preMigration)
        try preBytes.write(to:absentState,options:.atomic)
        let preAuthority=try WorkshopSaveAuthority(package:preMigration.packages[0],instanceID:preMigration.instances[0].id)
        await rejectOwned("owned-file guard rejects old-state migration rather than rewriting identities"){
            try await absentEngine.performOwnedFile(QueueOwnedDraftWrite(authority:preAuthority,url:absentDraft,text:"must not migrate"))
        }
        ok("pre-migration bytes remain exact and draft absent",(try? Data(contentsOf:absentState))==preBytes &&
           !FileManager.default.fileExists(atPath:absentDraft.path))
        print("PASS TOTAL",checks)
    }
}
