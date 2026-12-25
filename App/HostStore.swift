import Foundation
import Combine

@MainActor
final class HostStore:ObservableObject {
    @Published private(set) var packages:[ComponentPackage]=[]
    @Published private(set) var instances:[InstanceRecord]=[]
    @Published private(set) var globalValues:[String:ParameterValue]=[:]
    @Published var selectedInstanceID:UUID?
    @Published private(set) var pendingPublication:PublicationRequest?
    @Published private(set) var lastRequest:PublicationReceipt?
    @Published var error:String?
    private var state=HostState()

    init(){refresh()}
    private func apply(_ s:HostState){
        state=s;packages=s.packages;instances=s.instances;globalValues=s.globalValues
        pendingPublication=s.pending?.request;lastRequest=s.lastRequest
        if selectedInstanceID==nil || s.instance(selectedInstanceID!)==nil {selectedInstanceID=s.selected ?? s.instances.first?.id}
        error=nil
    }
    func refresh(){
        do {apply(try HostRepository.load())} catch {self.error=error.localizedDescription}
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
    func componentOverrides(for packageID:UUID)->[String:ParameterValue]{state.componentValues[packageID] ?? [:]}
    func resolvedParameters(for instanceID:UUID)->[ResolvedParameter]{
        guard let i=state.instance(instanceID),let p=state.package(i.packageID) else{return []}
        return WidgetCompiler.resolve(package:p,instance:i,globals:state.globalValues,component:state.componentValues[p.id] ?? [:])
    }
    func renderPlan(for instanceID:UUID)->RenderPlan?{
        guard let i=state.instance(instanceID),let p=state.package(i.packageID) else{return nil}
        return try? WidgetCompiler.compile(package:p,instance:i,globals:state.globalValues,component:state.componentValues[p.id] ?? [:],
                                           revision:max(1,i.revision),publicationID:i.id,createdAt:Date(timeIntervalSinceReferenceDate:0),workProfile:state.instanceWorkProfiles?[i.id] ?? state.sharedWorkProfile,monthlyPay:state.privateMonthlyPay?[i.id],workDate:Date())
    }
    func importPackage(_ p:ComponentPackage)throws{
        try SchemaValidator.package(p)
        let id=UUID()
        try edited{s in
            guard s.package(p.id)==nil else{throw HostError.conflict("已有同一组件ID，请导入新的副本")}
            guard s.packages.count<HostLimits.maxPackages,s.instances.count<HostLimits.maxInstances else{throw HostError.invalid("组件或实例数量已满")}
            s.packages.append(p)
            s.instances.append(.init(id:id,packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0))
            s.selected=id
        }
        selectedInstanceID=id
    }
    func createExample()throws{try importPackage(WidgetCompiler.example())}
    func duplicatePackage(_ packageID:UUID)throws{
        guard var p=state.package(packageID) else{throw HostError.unavailable("组件已删除")}
        p.id=UUID();p.name=String((p.name+" 副本").prefix(48));p.version=1
        try importPackage(p)
    }
    func createInstance(packageID:UUID,name:String)throws{
        let id=UUID()
        try edited{s in
            guard s.package(packageID) != nil else{throw HostError.unavailable("组件已删除")}
            guard s.instances.count<HostLimits.maxInstances,SchemaValidator.cleanName(name,max:48) else{throw HostError.invalid("实例名或数量")}
            s.instances.append(.init(id:id,packageID:packageID,name:name,overrides:[:],customDefinitions:[],revision:0));s.selected=id
        };selectedInstanceID=id
    }
    func renameInstance(_ id:UUID,name:String)throws{
        try edited{s in
            guard SchemaValidator.cleanName(name,max:48),let index=s.instances.firstIndex(where:{$0.id==id}) else{throw HostError.invalid("实例名或ID")}
            s.instances[index].name=name
        }
    }
    func deleteInstance(_ id:UUID)throws{
        try edited{s in
            guard s.instance(id) != nil else{throw HostError.unavailable("实例已删除")}
            s.instances.removeAll{$0.id==id};s.instanceWorkProfiles?.removeValue(forKey:id);s.privateMonthlyPay?.removeValue(forKey:id)
            if s.selected==id{s.selected=s.instances.first?.id}
        }
    }
    func renamePackage(_ id:UUID,name:String)throws{
        try edited{s in
            guard SchemaValidator.cleanName(name,max:48),let index=s.packages.firstIndex(where:{$0.id==id}),s.packages[index].version<999_999 else{throw HostError.invalid("组件名、ID或版本")}
            s.packages[index].name=name;s.packages[index].version+=1
        }
    }
    func deletePackage(_ id:UUID)throws{
        try edited{s in
            guard s.package(id) != nil else{throw HostError.unavailable("组件已删除")}
            guard !s.instances.contains(where:{$0.packageID==id}) else{throw HostError.conflict("先处理此组件的独立实例（桌面旧快照需手动移除）")}
            s.packages.removeAll{$0.id==id};s.componentValues.removeValue(forKey:id);s.pruneGlobals()
        }
    }
    // nil is removal, NOT false, zero, empty string, or null sentinel.
    func setGlobal(_ id:String,value:ParameterValue?)throws{
        try edited{s in
            let defs=s.packages.flatMap(\.parameters).filter{$0.id==id && $0.allowsGlobal}
            guard !defs.isEmpty else{throw HostError.invalid("字段未声明全局共享")}
            if let value {for d in defs{try SchemaValidator.value(value,definition:d)};s.globalValues[id]=value}
            else{s.globalValues.removeValue(forKey:id)}
        }
    }
    func setComponent(packageID:UUID,id:String,value:ParameterValue?)throws{
        try edited{s in
            guard let d=s.package(packageID)?.parameters.first(where:{$0.id==id}) else{throw HostError.invalid("组件参数未定义")}
            var vals=s.componentValues[packageID] ?? [:]
            if let value{try SchemaValidator.value(value,definition:d);vals[id]=value}else{vals.removeValue(forKey:id)}
            s.componentValues[packageID]=vals
        }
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
    func removeCustomParameter(instanceID:UUID,id:String)throws{
        try edited{s in
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),s.instances[j].customDefinitions.contains(where:{$0.id==id}) else{throw HostError.invalid("不是实例自定义字段")}
            s.instances[j].customDefinitions.removeAll{$0.id==id};s.instances[j].overrides.removeValue(forKey:id)
        }
    }
    func stagePublication(instanceID:UUID)throws{
        try mutate{s in
            guard let j=s.instances.firstIndex(where:{$0.id==instanceID}),let p=s.package(s.instances[j].packageID),s.instances[j].revision<999_999 else{throw HostError.invalid("实例或版本")}
            // Validate and persist the plan before making the new revision visible.
            let i=s.instances[j];let rev=i.revision+1;let publication=UUID();let now=Date()
            let plan=try WidgetCompiler.compile(package:p,instance:i,globals:s.globalValues,component:s.componentValues[p.id] ?? [:],
                                                revision:rev,publicationID:publication,createdAt:now,workProfile:s.instanceWorkProfiles?[i.id] ?? s.sharedWorkProfile,monthlyPay:s.privateMonthlyPay?[i.id])
            let data=try WidgetCodec.encodePlan(plan)
            let r=PublicationRequest(instanceID:i.id,revision:rev,publicationID:publication,byteCount:data.count,sha256:WidgetCodec.sha256(data),stagedAt:now)
            s.instances[j].revision=rev;s.pending=StagedPublication(request:r,data:data);s.selected=i.id
        }
        selectedInstanceID=instanceID
    }
}
