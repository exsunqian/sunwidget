import Foundation
import Combine
import WidgetKit

@MainActor
final class HostStore:ObservableObject {
    @Published private(set) var packages:[ComponentPackage]=[]
    @Published private(set) var instances:[InstanceRecord]=[]
    @Published private(set) var globalValues:[String:ParameterValue]=[:]
    @Published var selectedInstanceID:UUID?
    @Published private(set) var pendingPublication:PublicationRequest?
    @Published private(set) var lastRequest:PublicationReceipt?
    @Published private(set) var currentlyPlacedPackageIDs:Set<UUID>=[]
    @Published private(set) var hasLoaded=false
    @Published private(set) var isRefreshing=false
    @Published private(set) var isCommitting=false
    @Published private(set) var catalogSendFailed=false
    @Published var error:String?
    private var placementRequest=UUID()
    private var refreshRequest=UUID()
    private var state=HostState()
    private var cachedReceipts:[UUID:LocalBridgeReceipt]=[:]
    private var order=HostResultGate()

    // Constructing an observable store never reads storage or publishes. The
    // host lifecycle performs its initial load asynchronously.
    init(){}
    @discardableResult private func apply(_ commit:HostCommit)->Bool{
        let accepted=order.acceptState(session:commit.session,sequence:commit.sequence)
        guard accepted.state else{return false}
        let s=commit.state
        state=s;cachedReceipts=commit.receipts;catalogSendFailed=commit.catalogSendFailed
        packages=s.packages;instances=s.instances;globalValues=s.globalValues
        pendingPublication=s.pending?.request;lastRequest=s.lastRequest
        currentlyPlacedPackageIDs.formIntersection(Set(s.packages.map(\.id)))
        if selectedInstanceID==nil || s.instance(selectedInstanceID!)==nil {selectedInstanceID=s.selected ?? s.instances.first?.id}
        hasLoaded=true
        if accepted.status{
            let reduction=commit.storageNeedsReduction ? "旧数据超出结构预算，当前仅允许减少记录或导出，自动同步暂停；减量到安全范围后恢复。":nil
            let warnings=[commit.fileWarning,reduction].compactMap{$0}
            error=warnings.isEmpty ? nil:warnings.joined(separator:"\n")
        }
        return true
    }
    func refresh()async{
        let token=UUID();refreshRequest=token;isRefreshing=true
        defer{if refreshRequest==token{isRefreshing=false}}
        do{let commit=try await HostRepository.perform(.load,followup:WorkshopDraftCleanup.refresh);apply(commit)}
        catch let failure as HostCommandFailure{
            if order.acceptFailure(session:failure.session,sequence:failure.sequence),refreshRequest==token{error=failure.localizedDescription}
        }catch is CancellationError{}catch{if refreshRequest==token{self.error=error.localizedDescription}}
    }
    // At most one user-confirmed write from this store may be outstanding.
    // Disable conflicting UI rather than enqueueing two taps as two edits.
    // A queued operation still resolves to its actual durable result even if
    // the originating sheet disappears. Repository owns atomic checks/order.
    private func beginWrite()throws{
        guard hasLoaded else{throw HostError.unavailable("组件库尚未加载，请稍后重试")}
        guard !isCommitting else{throw HostError.conflict("正在保存上一项修改，请稍后重试")}
        isCommitting=true
    }
    private func perform(_ command:HostCommand,expectedOwner:HostCommandOwner?=nil,followup:(any HostCommitFollowup)?=nil,select:UUID?=nil)async throws{
        try beginWrite();defer{isCommitting=false}
        do{
            let commit=try await HostRepository.perform(command,expectedOwner:expectedOwner,followup:followup)
            apply(commit)
            // A newer refresh may be delivered first. It must not replace
            // the durable state with this older snapshot; the user's one
            // in-flight explicit create/copy selection is still valid only
            // if the accepted current state really contains the new row.
            if commit.session==order.session,let select,state.instance(select) != nil{selectedInstanceID=select}
        }catch let failure as HostCommandFailure{
            _=order.acceptFailure(session:failure.session,sequence:failure.sequence);throw failure
        }
    }
    func restoreArchive(_ preview:ProjectArchive.Preview)async throws{
        try beginWrite();defer{isCommitting=false}
        do{apply(try await HostRepository.performEdit(preview))}
        catch let failure as HostCommandFailure{
            _=order.acceptFailure(session:failure.session,sequence:failure.sequence);throw failure
        }
    }

    func sharedWorkProfile()->LocalWorkProfile? {state.sharedWorkProfile}
    func instanceWorkProfile(_ id:UUID)->LocalWorkProfile? {state.instanceWorkProfiles?[id]}
    func monthlyPayText(_ id:UUID)->String? {state.privateMonthlyPay?[id]}
    func setSharedWorkProfile(_ profile:LocalWorkProfile?)async throws{try await perform(.setSharedWorkProfile(profile))}
    func setInstanceWorkSettings(_ id:UUID,profile:LocalWorkProfile?,monthlyPay:String?)async throws{
        try await perform(.setInstanceWorkSettings(id,profile:profile,monthlyPay:monthlyPay))
    }
    func package(for id:UUID)->ComponentPackage?{state.package(id)}
    func isFeatured(packageID:UUID)->Bool{BuiltinCatalog.isFeaturedPackage(packageID)}
    var featuredComponents:[ComponentPackage]{
        FeaturedComponent.allCases.compactMap{state.package(BuiltinCatalog.featuredPackageID($0))}
    }
    func confirmedOwner(for package:ComponentPackage,instanceID:UUID?=nil)->HostCommandOwner?{
        guard let row=state.instances.first(where:{$0.packageID==package.id && (instanceID==nil || $0.id==instanceID)}) else{return nil}
        return .init(packageID:package.id,instanceID:row.id,packageVersion:package.version,packageName:package.name)
    }
    private func owner(_ packageID:UUID,confirmed:Bool=false)throws->HostCommandOwner{
        guard let p=state.package(packageID),let row=state.instances.first(where:{$0.packageID==packageID}) else{throw HostError.unavailable("组件已删除")}
        return .init(packageID:packageID,instanceID:row.id,packageVersion:confirmed ? p.version:nil,packageName:confirmed ? p.name:nil)
    }
    func resetFeatured(packageID:UUID,expectedOwner:HostCommandOwner?=nil)async throws{
        try await perform(.resetFeatured(packageID),expectedOwner:try expectedOwner ?? owner(packageID,confirmed:true))
    }
    func componentOverrides(for packageID:UUID)->[String:ParameterValue]{
        state.instances.first(where:{$0.packageID==packageID})?.overrides ?? [:]
    }
    func componentID(for instanceID:UUID)->UUID?{state.instance(instanceID)?.packageID}
    func isCurrentlyPlaced(packageID:UUID)->Bool{currentlyPlacedPackageIDs.contains(packageID)}
    func clearDesktopPlacements(){
        placementRequest=UUID()
        currentlyPlacedPackageIDs=[]
    }
    func refreshDesktopPlacements()async{
        clearDesktopPlacements()
        let request=placementRequest
        guard ProcessIdentity.isHost else{return}
        do {
            let widgets=try await WidgetCenter.shared.currentConfigurations()
            guard request==placementRequest,!Task.isCancelled else{return}
            // WidgetCenter reports configurations for this app only. In
            // addition, accept exact supported kinds and our concrete intent
            // class before extracting IDs. Do not retain names, settings or
            // the WidgetInfo objects themselves.
            let threeKinds=PersonalGlassDeployment.isThreeKindBuild
            var placed=Set<UUID>()
            for widget in widgets {
                guard ConfiguredDesktopComponent.supports(kind:widget.kind,baseKind:ProcessIdentity.widgetKind,threeKinds:threeKinds),
                      [.systemSmall,.systemMedium,.systemLarge].contains(widget.family),
                      let config=widget.widgetConfigurationIntent(of:HostWidgetConfiguration.self) else{continue}
                let identity=ConfiguredDesktopComponent(kind:widget.kind,selectedID:config.selectedComponent?.id,
                    legacyPackageID:config.component?.id,legacyInstanceID:config.instance?.id,fallbackID:config.fallbackID)
                if let packageID=identity.packageID(in:state,baseKind:ProcessIdentity.widgetKind,threeKinds:threeKinds){placed.insert(packageID)}
            }
            currentlyPlacedPackageIDs=placed
        }catch{
            // Error or unavailable metadata is unknown, not a positive claim.
            if request==placementRequest{currentlyPlacedPackageIDs=[]}
        }
    }
    func weatherStation(for id:UUID)->WeatherStation?{state.weatherStations?[id]}
    func setWeatherStation(_ id:UUID,_ station:WeatherStation?)async throws{
        try await perform(.setWeatherStation(id,station))
        if let station{Task{await HostWeatherPreview.shared.refresh(station)}}
    }
    // Explicitly configured cities only; never infer a station from prose,
    // private parameters, IP, or location. The preview monitor deduplicates
    // copies and the service applies its existing cache/backoff policy.
    func refreshWeatherPreviews()async{
        let active=state.instances.compactMap{row -> WeatherStation? in
            guard let p=state.package(row.packageID),p.template.kind != .composition else{return nil}
            return state.weatherStations?[row.id]
        }
        await HostWeatherPreview.shared.refreshConfigured(active.sorted{$0.code<$1.code})
    }
    func appearance(for id:UUID)->ComponentAppearance{state.appearances?[id] ?? .init()}
    func revisions(for id:UUID)->[ComponentVersionRecord]{state.versions?[id] ?? []}
    func deletedComponents()->[UUID:Int]{state.deletedComponents ?? [:]}
    func setAppearance(_ id:UUID,_ appearance:ComponentAppearance)async throws{try await perform(.setAppearance(id,appearance))}
    func restoreVersion(componentID:UUID,version:Int,expectedOwner:HostCommandOwner?=nil)async throws{try await perform(.restoreVersion(componentID,version),expectedOwner:try expectedOwner ?? owner(componentID,confirmed:true))}
    func resolvedParameters(for instanceID:UUID)->[ResolvedParameter]{
        guard let i=state.instance(instanceID),let p=state.package(i.packageID) else{return []}
        return WidgetCompiler.resolve(package:p,instance:i,globals:state.effectiveGlobals(for:p),component:state.componentValues[p.id] ?? [:])
    }
    func renderPlan(for instanceID:UUID,applyingSavedBackground:Bool=true)->RenderPlan?{
        guard let i=state.instance(instanceID),let p=state.package(i.packageID) else{return nil}
        guard var plan=try? WidgetCompiler.compile(package:p,instance:i,globals:state.effectiveGlobals(for:p),component:state.componentValues[p.id] ?? [:],
                                           revision:max(1,i.revision),publicationID:i.id,createdAt:Date(timeIntervalSinceReferenceDate:0),workProfile:state.instanceWorkProfiles?[i.id] ?? state.sharedWorkProfile,monthlyPay:state.privateMonthlyPay?[i.id],workDate:Date()) else{return nil}
        plan.appearance=state.appearances?[i.id];plan.legacyPackageID=state.legacyIdentity?[i.id]?.packageID;plan.weatherStation=state.weatherStations?[i.id]
        return applyingSavedBackground ? plan.withDesktopBackground(plan.appearance?.background):plan
    }
    // Hypothetical value uses the same complete real instance and exact
    // encoded publication budget as the repository. No write, revision
    // exposure, bridge delivery, or network request on the preview path.
    func previewRenderPlan(for instanceID:UUID,parameterID:String,value:ParameterValue?,expectedDefinition:ParameterDefinition?=nil)throws->RenderPlan{
        var candidate=state
        guard let j=candidate.instances.firstIndex(where:{$0.id==instanceID}),
              let p=candidate.package(candidate.instances[j].packageID),
              let definition=(p.parameters+candidate.instances[j].customDefinitions).first(where:{$0.id==parameterID})
        else{throw HostError.unavailable("组件或参数已变化，请重新打开编辑")}
        if let expectedDefinition,definition != expectedDefinition{throw HostError.conflict("参数定义已变化，请重新打开编辑")}
        if let value{
            try SchemaValidator.value(value,definition:definition)
            candidate.instances[j].overrides[parameterID]=value
        }else{candidate.instances[j].overrides.removeValue(forKey:parameterID)}
        let staged=try candidate.prepareBridge(instanceID,now:Date())
        let plan=try WidgetCodec.decodePlan(staged.data)
        return plan.withDesktopBackground(plan.appearance?.background)
    }
    func previewWorkshopPackage(_ proposed:ComponentPackage,authority:WorkshopSaveAuthority)throws->RenderPlan{
        var candidate=try authority.applying(proposed,to:state)
        let staged=try candidate.prepareBridge(authority.instanceID,now:Date())
        let plan=try WidgetCodec.decodePlan(staged.data)
        return plan.withDesktopBackground(plan.appearance?.background)
    }
    func replaceWorkshopPackage(_ proposed:ComponentPackage,authority:WorkshopSaveAuthority,clearDraft:Bool=false)async throws{
        // Frozen authority and actual immutable proposal; repository rechecks
        // freshly loaded owner/base/version and effective plan in transaction.
        try await perform(.replaceWorkshopPackage(proposed,authority),followup:clearDraft ? WorkshopDraftCleanup.saved(authority):nil)
    }
    func importPackage(_ p:ComponentPackage)async throws{
        let id=UUID()
        try await perform(.importPackage(p,instanceID:id),followup:WorkshopDraftCleanup.imported(p.id),select:id)
    }
    func applyPractical(_ id:UUID,action:PracticalTheme.Action,at:Date=Date())async throws{try await perform(.applyPractical(id,action,at))}
    func createExample()async throws{try await importPackage(WidgetCompiler.example())}
    func duplicatePackage(_ packageID:UUID,includeSensitivePay:Bool=false,name:String?=nil,expectedOwner:HostCommandOwner?=nil)async throws{
        let iid=UUID(),newPackageID=UUID()
        try await perform(.duplicatePackage(packageID,includeSensitivePay:includeSensitivePay,name:name,instanceID:iid,newPackageID:newPackageID),expectedOwner:try expectedOwner ?? owner(packageID,confirmed:true),select:iid)
    }
    func createInstance(packageID:UUID,name:String,expectedOwner:HostCommandOwner?=nil)async throws{try await duplicatePackage(packageID,name:name,expectedOwner:expectedOwner)}
    func renameInstance(_ id:UUID,name:String,expectedOwner:HostCommandOwner?=nil)async throws{
        guard let packageID=state.instance(id)?.packageID else{throw HostError.unavailable("组件已删除")}
        try await perform(.renameInstance(id,name),expectedOwner:try expectedOwner ?? owner(packageID,confirmed:true))
    }
    func deleteInstance(_ id:UUID)async throws{
        guard let packageID=state.instance(id)?.packageID,let p=state.package(packageID),let expected=confirmedOwner(for:p,instanceID:id) else{throw HostError.unavailable("组件已删除")}
        try await perform(.deleteInstance(id),expectedOwner:expected,followup:WorkshopDraftCleanup.deleted(packageID))
    }
    func renamePackage(_ id:UUID,name:String,expectedOwner:HostCommandOwner?=nil)async throws{try await perform(.renamePackage(id,name),expectedOwner:try expectedOwner ?? owner(id,confirmed:true))}
    func deleteSelection(_ owners:[HostCommandOwner])async throws->LibraryDeleteBatchResult{
        try beginWrite();defer{isCommitting=false}
        var cleanups:[UUID:any HostCommitFollowup]=[:]
        for owner in owners{cleanups[owner.packageID]=WorkshopDraftCleanup.deleted(owner.packageID)}
        do{
            let batch=try await HostRepository.deleteBatch(owners,followups:cleanups)
            apply(batch.commit)
            return batch
        }catch let failure as HostCommandFailure{
            _=order.acceptFailure(session:failure.session,sequence:failure.sequence);throw failure
        }
    }
    func deletePackage(_ id:UUID,expectedOwner:HostCommandOwner?=nil)async throws{try await perform(.deletePackage(id),expectedOwner:try expectedOwner ?? owner(id,confirmed:true),followup:WorkshopDraftCleanup.deleted(id))}
    func retryAutomatic(_ id:UUID)async throws{try await perform(.retryAutomatic(id))}
    func bridgeReceipt(_ id:UUID)->LocalBridgeReceipt?{cachedReceipts[id]}
    func bridgeSent(_ id:UUID)->PublicationReceipt?{state.bridgeSent?[id]}
    func bridgePending(_ id:UUID)->Bool{state.bridgeOutbox?.contains(id)==true}
    func componentDeletionPending()->Int{state.deletedComponents?.count ?? 0}
    // nil is removal, NOT false, zero, empty string, or null sentinel.
    var userGlobalParameters:[UserGlobalParameter]{(state.userGlobals ?? []).sorted{$0.label.localizedStandardCompare($1.label) == .orderedAscending}}
    func globalUsage(_ entry:UserGlobalParameter)->GlobalParameterUsage{state.usage(of:entry)}
    func effectiveGlobals(for p:ComponentPackage)->[String:ParameterValue]{state.effectiveGlobals(for:p)}
    func saveUserGlobal(_ entry:UserGlobalParameter,editing key:String?)async throws{try await perform(.saveUserGlobal(entry,editing:key))}
    func removeUserGlobal(_ key:String)async throws{try await perform(.removeUserGlobal(key))}
    func setGlobal(_ id:String,value:ParameterValue?,expectedDefinition:ParameterDefinition?=nil)async throws{
        try await perform(.setGlobal(id,value,expectedDefinition:expectedDefinition))
    }
    func setComponent(packageID:UUID,id:String,value:ParameterValue?,expectedDefinition:ParameterDefinition?=nil,expectedInstanceID:UUID?=nil)async throws{
        let identity=try expectedInstanceID.map{HostCommandOwner(packageID:packageID,instanceID:$0)} ?? owner(packageID)
        try await perform(.setComponent(packageID:packageID,id:id,value:value,expectedDefinition:expectedDefinition),expectedOwner:identity)
    }
    func setInstance(instanceID:UUID,id:String,value:ParameterValue?,expectedDefinition:ParameterDefinition?=nil)async throws{
        try await perform(.setInstance(instanceID,id,value,expectedDefinition:expectedDefinition))
    }
    func addCustomParameter(instanceID:UUID,definition:ParameterDefinition)async throws{try await perform(.addCustomParameter(instanceID,definition))}
    func removeCustomParameter(instanceID:UUID,expectedDefinition:ParameterDefinition)async throws{try await perform(.removeCustomParameter(instanceID,expectedDefinition))}
    func stagePublication(instanceID:UUID)async throws{try await perform(.stagePublication(instanceID),select:instanceID)}
}
