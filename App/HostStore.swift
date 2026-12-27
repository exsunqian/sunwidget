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
    // Memory only; clearing or failing the WidgetKit query never means that
    // a component was deleted, nor that a publication receipt is a placement.
    @Published private(set) var currentlyPlacedPackageIDs:Set<UUID>=[]
    private var placementRequest=UUID()
    @Published var error:String?
    private var state=HostState()

    init(){refresh()}
    private func apply(_ s:HostState){
        state=s;packages=s.packages;instances=s.instances;globalValues=s.globalValues
        pendingPublication=s.pending?.request;lastRequest=s.lastRequest
        currentlyPlacedPackageIDs.formIntersection(Set(s.packages.map(\.id)))
        if selectedInstanceID==nil || s.instance(selectedInstanceID!)==nil {selectedInstanceID=s.selected ?? s.instances.first?.id}
        error=HostRepository.storageNeedsReduction
            ? "旧数据超出结构预算，当前仅允许减少记录或导出，自动同步暂停；减量到安全范围后恢复。":nil
    }
    func refresh(){
        do {
            let loaded=try HostRepository.load()
            apply(loaded)
            do{try WorkshopFile.purgeKnownDeleted(active:Set(loaded.packages.map(\.id)),deletedOwners:Set((loaded.deletedComponents ?? [:]).keys))}
            catch{self.error="本机孤立草稿清理失败；不会加载到其他组件。"}
        } catch {self.error=error.localizedDescription}
    }
    private func mutate(_ change:(inout HostState)throws->Void)throws {
        let s=try HostRepository.update(change)
        apply(s)
    }
    private func edited(_ change:(inout HostState)throws->Void)throws {
        try mutate{s in try change(&s);s.pending=nil }
    }

    func sharedWorkProfile()->LocalWorkProfile? {state.sharedWorkProfile}
    func instanceWorkProfile(_ id:UUID)->LocalWorkProfile? {state.instanceWorkProfiles?[id]}
    func monthlyPayText(_ id:UUID)->String? {state.privateMonthlyPay?[id]}
    func setSharedWorkProfile(_ profile:LocalWorkProfile?)throws{
        if let profile{_=try profile.engine()}
        try edited{$0.sharedWorkProfile=profile}
    }
    func setInstanceWorkSettings(_ id:UUID,profile:LocalWorkProfile?,monthlyPay:String?)throws{
        if let profile{_=try profile.engine()}
        if let monthlyPay{_=try MonthlyPay(cny:monthlyPay)}
        try edited{s in
            guard let instance=s.instance(id),let p=s.package(instance.packageID) else{throw HostError.invalid("找不到实例")}
            if profile != nil && p.template.composition?.modules.contains(where:{$0.kind.isWork}) != true {
                throw HostError.invalid("未添加工作模块，不能保存实例班表")
            }
            if monthlyPay != nil && p.template.composition?.modules.contains(where:{$0.kind == .earnedToday}) != true{
                throw HostError.invalid("未添加今日工资估算，不能保存其金额")
            }
            var local=s.instanceWorkProfiles ?? [:],pay=s.privateMonthlyPay ?? [:]
            local[id]=profile;pay[id]=monthlyPay
            s.instanceWorkProfiles=local.isEmpty ? nil:local;s.privateMonthlyPay=pay.isEmpty ? nil:pay
        }
    }
    func package(for id:UUID)->ComponentPackage?{state.package(id)}
    func isFeatured(packageID:UUID)->Bool{BuiltinCatalog.isFeaturedPackage(packageID)}
    var featuredComponents:[ComponentPackage]{
        FeaturedComponent.allCases.compactMap{state.package(BuiltinCatalog.featuredPackageID($0))}
    }
    func resetFeatured(packageID:UUID)throws{
        guard let item=FeaturedComponent.allCases.first(where:{BuiltinCatalog.featuredPackageID($0)==packageID})
        else{throw HostError.invalid("此组件不是内置精选")}
        let defaults=try BuiltinCatalog.editableDefault(item)
        // This scoped reset must not clear a different component's staged
        // explicit fallback relay. HostState invalidates only its own pending.
        try mutate{try $0.resetFeatured(defaults)}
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
    func setWeatherStation(_ id:UUID,_ station:WeatherStation?)throws{
        if let station,!station.isValid{throw HostError.invalid("天气站")}
        try edited{s in guard s.instance(id) != nil else{throw HostError.unavailable("组件不存在")};s.weatherStations=s.weatherStations ?? [:];s.weatherStations?[id]=station}
        if let station{Task{await HostWeatherPreview.shared.refresh(station)}}
    }
    // Explicitly configured cities only; never infer a station from prose,
    // private parameters, IP, or location. The preview monitor deduplicates
    // copies and the service applies its existing cache/backoff policy.
    func refreshWeatherPreviews()async{
        await HostWeatherPreview.shared.refreshConfigured(Array((state.weatherStations ?? [:]).values).sorted{$0.code<$1.code})
    }
    func appearance(for id:UUID)->ComponentAppearance{state.appearances?[id] ?? .init()}
    func revisions(for id:UUID)->[ComponentVersionRecord]{state.versions?[id] ?? []}
    func deletedComponents()->[UUID:Int]{state.deletedComponents ?? [:]}
    func setAppearance(_ id:UUID,_ appearance:ComponentAppearance)throws{
        try appearance.validate()
        try edited{s in
            guard s.instance(id) != nil else{throw HostError.unavailable("组件不存在")}
            s.appearances = s.appearances ?? [:];s.appearances?[id]=appearance
        }
    }
    func restoreVersion(componentID:UUID,version:Int)throws{
        try edited{s in try s.restoreDeclaration(componentID,oldVersion:version)}
    }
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
    func previewRenderPlan(for instanceID:UUID,parameterID:String,value:ParameterValue?)throws->RenderPlan{
        var candidate=state
        guard let j=candidate.instances.firstIndex(where:{$0.id==instanceID}),
              let p=candidate.package(candidate.instances[j].packageID),
              let definition=(p.parameters+candidate.instances[j].customDefinitions).first(where:{$0.id==parameterID})
        else{throw HostError.unavailable("组件或参数已变化，请重新打开编辑")}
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
    func replaceWorkshopPackage(_ proposed:ComponentPackage,authority:WorkshopSaveAuthority)throws{
        // The authority is checked against the freshly loaded disk state
        // inside the same serialized update as the declaration replacement.
        // Never accept an ID (or a version) chosen by the edited JSON.
        try mutate{s in s=try authority.applying(proposed,to:s)}
    }
    func importPackage(_ p:ComponentPackage)throws{
        try SchemaValidator.package(p)
        guard !BuiltinCatalog.isReservedPackage(p.id) else{throw HostError.conflict("内置组件身份不可导入覆盖，请复制为独立组件")}
        let id=UUID()
        try edited{s in
            guard s.package(p.id)==nil else{throw HostError.conflict("已有同一组件ID，请导入新的副本")}
            guard s.packages.count<HostLimits.maxPackages,s.instances.count<HostLimits.maxInstances else{throw HostError.invalid("组件或实例数量已满")}
            var copy=p;copy.name=s.availableName(p.name)
            s.packages.append(copy)
            s.instances.append(.init(id:id,packageID:copy.id,name:copy.name,overrides:[:],customDefinitions:[],revision:0))
            s.selected=id
        }
        // A declaration can be imported with a formerly deleted package
        // UUID. Its newly generated row identity must not inherit an old
        // uncommitted workbench file. The import itself already succeeded.
        do{try WorkshopFile.purge(p.id)}catch{self.error="组件已导入，但旧草稿清理失败；旧身份草稿不会恢复。"}
        selectedInstanceID=id
    }
    func applyPractical(_ id:UUID,action:PracticalTheme.Action,at:Date=Date())throws{
        try edited{s in
            guard let n=s.instances.firstIndex(where:{$0.id==id}),let p=s.package(s.instances[n].packageID),let theme=PracticalTheme.match(p) else{throw HostError.unavailable("组件不支持此操作")}
            let fields=WidgetCompiler.resolve(package:p,instance:s.instances[n],globals:s.effectiveGlobals(for:p),component:s.componentValues[p.id] ?? [:])
            let values=Dictionary(uniqueKeysWithValues:fields.map{($0.id,$0.value)})
            let edits=try theme.delta(action,values:values,at:at)
            for (key,value) in edits{
                guard let d=p.parameters.first(where:{$0.id==key}) else{throw HostError.invalid("未声明的参数")}
                try SchemaValidator.value(value,definition:d);s.instances[n].overrides[key]=value
            }
        }
    }
    func createExample()throws{try importPackage(WidgetCompiler.example())}
    func duplicatePackage(_ packageID:UUID,includeSensitivePay:Bool=false,name:String?=nil)throws{
        let iid=UUID()
        try edited{s in
            guard var p=s.package(packageID),let old=s.instances.first(where:{$0.packageID==packageID}),
                  s.instances.count<HostLimits.maxInstances,s.packages.count<HostLimits.maxPackages else{throw HostError.unavailable("组件不存在或数量已满")}
            p.id=UUID();p.name=s.availableName(name ?? p.name+" 副本");p.version=1
            var i=old;i.id=iid;i.packageID=p.id;i.name=p.name;i.revision=0
            s.packages.append(p);s.instances.append(i);s.selected=iid
            if let own=s.instanceWorkProfiles?[old.id]{s.instanceWorkProfiles=s.instanceWorkProfiles ?? [:];s.instanceWorkProfiles?[iid]=own}
            if let appearance=s.appearances?[old.id]{s.appearances=s.appearances ?? [:];s.appearances?[iid]=appearance}
            if let station=s.weatherStations?[old.id]{s.weatherStations=s.weatherStations ?? [:];s.weatherStations?[iid]=station}
            if includeSensitivePay,let pay=s.privateMonthlyPay?[old.id]{s.privateMonthlyPay=s.privateMonthlyPay ?? [:];s.privateMonthlyPay?[iid]=pay}
        }
        selectedInstanceID=iid
    }
    func createInstance(packageID:UUID,name:String)throws{try duplicatePackage(packageID,name:name)}
    func renameInstance(_ id:UUID,name:String)throws{
        guard let p=state.instance(id)?.packageID else{throw HostError.unavailable("组件已删除")}
        try renamePackage(p,name:name)
    }
    func deleteInstance(_ id:UUID)throws{
        guard let p=state.instance(id)?.packageID else{throw HostError.unavailable("组件已删除")}
        try deletePackage(p)
    }
    func renamePackage(_ id:UUID,name:String)throws{
        try edited{s in
            guard SchemaValidator.cleanName(name,max:48),let index=s.packages.firstIndex(where:{$0.id==id}),
                let row=s.instances.firstIndex(where:{$0.packageID==id}),s.packages[index].version<999_999 else{throw HostError.invalid("组件名称或版本")}
            guard s.availableName(name,except:id)==name else{throw HostError.conflict("已有同名组件")}
            if s.packages[index].name != name{s.packages[index].name=name;s.instances[row].name=name;s.packages[index].version+=1}
        }
    }
    func deletePackage(_ id:UUID)throws{
        let updated=try HostRepository.deleteComponent(id)
        apply(updated)
        // Do not delete a draft on a failed host transaction/tombstone.
        do{try WorkshopFile.purge(id)}catch{self.error="组件已删除，但本机草稿清理失败；旧身份草稿不会恢复。"}
    }
    func retryAutomatic(_ id:UUID)throws{apply(try HostRepository.retryBridge(id))}
    func bridgeReceipt(_ id:UUID)->LocalBridgeReceipt?{LocalSnapshotBridge.receipt(id)}
    func bridgeSent(_ id:UUID)->PublicationReceipt?{state.bridgeSent?[id]}
    func bridgePending(_ id:UUID)->Bool{state.bridgeOutbox?.contains(id)==true}
    func componentDeletionPending()->Int{state.deletedComponents?.count ?? 0}
    // nil is removal, NOT false, zero, empty string, or null sentinel.
    var userGlobalParameters:[UserGlobalParameter]{(state.userGlobals ?? []).sorted{$0.label.localizedStandardCompare($1.label) == .orderedAscending}}
    func globalUsage(_ entry:UserGlobalParameter)->GlobalParameterUsage{state.usage(of:entry)}
    func effectiveGlobals(for p:ComponentPackage)->[String:ParameterValue]{state.effectiveGlobals(for:p)}
    func saveUserGlobal(_ entry:UserGlobalParameter,editing key:String?)throws{
        try mutate{s in
            let previous=s
            try s.saveUserGlobal(entry,editing:key)
            if let id=s.pending?.request.instanceID,let i=s.instance(id),let p=s.package(i.packageID),
               previous.effectiveGlobals(for:p) != s.effectiveGlobals(for:p){s.pending=nil}
        }
    }
    func removeUserGlobal(_ key:String)throws{
        try mutate{s in
            let previous=s
            try s.removeUserGlobal(key)
            if let id=s.pending?.request.instanceID,let i=s.instance(id),let p=s.package(i.packageID),
               previous.effectiveGlobals(for:p) != s.effectiveGlobals(for:p){s.pending=nil}
        }
    }
    func setGlobal(_ id:String,value:ParameterValue?)throws{
        try edited{s in
            let defs=s.packages.flatMap(\.parameters).filter{$0.id==id && $0.allowsGlobal}
            guard !defs.isEmpty else{throw HostError.invalid("字段未声明全局共享")}
            if let value {for d in defs{try SchemaValidator.value(value,definition:d)};s.globalValues[id]=value}
            else{s.globalValues.removeValue(forKey:id)}
        }
    }
    func setComponent(packageID:UUID,id:String,value:ParameterValue?)throws{
        guard let i=state.instances.first(where:{$0.packageID==packageID}) else{throw HostError.unavailable("组件不存在")}
        try setInstance(instanceID:i.id,id:id,value:value)
    }
    func setInstance(instanceID:UUID,id:String,value:ParameterValue?)throws{
        try edited{s in
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),let p=s.package(s.instances[j].packageID),
                  let d=(p.parameters+s.instances[j].customDefinitions).first(where:{$0.id==id}) else{throw HostError.invalid("实例参数未定义")}
            if let value{try SchemaValidator.value(value,definition:d);s.instances[j].overrides[id]=value}
            else{s.instances[j].overrides.removeValue(forKey:id)}
        }
    }
    func addCustomParameter(instanceID:UUID,definition:ParameterDefinition)throws{
        try SchemaValidator.definition(definition,custom:true)
        try edited{s in
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),let p=s.package(s.instances[j].packageID) else{throw HostError.unavailable("实例不存在")}
            guard s.instances[j].customDefinitions.count<HostLimits.maxCustom,
                  !(p.parameters+s.instances[j].customDefinitions).contains(where:{$0.id==definition.id || $0.key==definition.key}) else{throw HostError.conflict("重复参数或自定义数量上限")}
            s.instances[j].customDefinitions.append(definition)
        }
    }
    func removeCustomParameter(instanceID:UUID,expectedDefinition:ParameterDefinition)throws{
        try edited{s in
            let id=expectedDefinition.id
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),
                  s.instances[j].customDefinitions.contains(expectedDefinition)
            else{throw HostError.conflict("自定义字段已变化，请重新确认删除")}
            s.instances[j].customDefinitions.removeAll{$0.id==id};s.instances[j].overrides.removeValue(forKey:id)
        }
    }
    func stagePublication(instanceID:UUID)throws{
        try mutate{s in
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),let p=s.package(s.instances[j].packageID),s.instances[j].revision<999_999 else{throw HostError.invalid("实例或版本")}
            // Validate and persist the plan before making the new revision visible.
            let i=s.instances[j];let rev=i.revision+1;let publication=UUID();let now=Date()
            var plan=try WidgetCompiler.compile(package:p,instance:i,globals:s.effectiveGlobals(for:p),component:s.componentValues[p.id] ?? [:],
                                                revision:rev,publicationID:publication,createdAt:now,workProfile:s.instanceWorkProfiles?[i.id] ?? s.sharedWorkProfile,monthlyPay:s.privateMonthlyPay?[i.id])
            plan.appearance=s.appearances?[i.id];plan.legacyPackageID=s.legacyIdentity?[i.id]?.packageID;plan.weatherStation=s.weatherStations?[i.id]
            let data=try WidgetCodec.encodePlan(plan)
            let r=PublicationRequest(instanceID:i.id,revision:rev,publicationID:publication,byteCount:data.count,sha256:WidgetCodec.sha256(data),stagedAt:now)
            s.instances[j].revision=rev;s.pending=StagedPublication(request:r,data:data);s.selected=i.id
        }
        selectedInstanceID=instanceID
    }
}
