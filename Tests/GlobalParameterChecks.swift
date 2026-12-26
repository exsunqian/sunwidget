import Foundation
@main enum GlobalParameterChecks {
    static var checks=0
    static func ok(_ cond:Bool,_ msg:String){precondition(cond,msg);checks+=1}
    static func rejected(_ f:()throws->Void){do{try f();fatalError("invalid input accepted")}catch{checks+=1}}
    static func main()throws{
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("sunwidget-global-tests-"+UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:root)}
        let disk=HostDiskStore(root:root)
        var old=HostState.initial()
        old.globalValues=["common.background":.hexColor("#112233")]
        try disk.save(old)
        let raw=try Data(contentsOf:root.appendingPathComponent("host-state.json"))
        ok(!String(decoding:raw,as:UTF8.self).contains("userGlobals"),"legacy representation")
        var s=try disk.load()
        ok(s.userGlobals==nil && s.globalValues==old.globalValues,"legacy migration no loss")
        s.bridgeOutbox=[] // Legacy migration enqueues existing widgets; isolate subsequent edits.
        let p=s.packages[0],i=s.instances[0]
        var e=UserGlobalParameter(key:"accent",label:"墨蓝",value:.hexColor("#123456"))
        try s.saveUserGlobal(e)
        ok(s.effectiveGlobals(for:p)["common.accent"]==e.value && s.usage(of:e).used==1,"key to field mapping")
        func plan(_ state:HostState,_ row:InstanceRecord)throws->RenderPlan{
            try WidgetCompiler.compile(package:p,instance:row,globals:state.effectiveGlobals(for:p),component:[:],revision:1,publicationID:row.id,createdAt:Date())
        }
        let bound=try plan(s,i)
        ok(bound.accent=="#123456","real renderer binding")
        var override=i;override.overrides["common.accent"] = .hexColor("#ABCDEF");s.instances[0]=override
        ok(try plan(s,override).accent=="#ABCDEF" && s.usage(of:e).overridden==1,"independent wins")
        var updated=e;updated.label="海蓝";updated.value = .hexColor("#2468AC")
        let before=s;try s.saveUserGlobal(updated,editing:e.key);s.markBridgeChanges(from:before)
        ok(s.bridgeOutbox?.contains(i.id) != true,"overridden widget not republished")
        s.instances[0]=i;try disk.save(s);s=try disk.load()
        ok(try s.userGlobals==[updated] && plan(s,i).accent=="#2468AC","persist and reload")
        rejected{try s.saveUserGlobal(updated)}
        var duplicate=e;duplicate.key="ACCENT";rejected{try s.saveUserGlobal(duplicate)}
        var invalid=e;invalid.key="1bad";rejected{try s.saveUserGlobal(invalid)}
        invalid=e;invalid.label="   ";rejected{try s.saveUserGlobal(invalid,editing:e.key)}
        invalid=e;invalid.value = .flag(false);rejected{try s.saveUserGlobal(invalid,editing:e.key)}
        invalid=e;invalid.key="renamed";rejected{try s.saveUserGlobal(invalid,editing:e.key)}
        let local=UserGlobalParameter(key:"journal",label:"笔记",value:.string("synthetic-unbound-marker"))
        let stateBefore=s;try s.saveUserGlobal(local);s.markBridgeChanges(from:stateBefore)
        ok(s.usage(of:local).description=="未关联组件" && s.bridgeOutbox?.contains(i.id) != true,"unbound stays local")
        let noLeak=String(decoding:try WidgetCodec.encodePlan(plan(s,i)),as:UTF8.self)
        ok(!noLeak.contains("synthetic-unbound-marker"),"unbound value not serialized")
        var mismatch=p;var fi=mismatch.parameters.firstIndex{$0.key=="accent"}!
        mismatch.parameters[fi].type = .text
        ok(s.effectiveGlobals(for:mismatch)["common.accent"]==nil,"mismatched type ignored")
        mismatch=p;mismatch.parameters[fi].allowsGlobal=false
        ok(s.effectiveGlobals(for:mismatch)["common.accent"]==nil,"opt out")
        mismatch=p;fi=mismatch.parameters.firstIndex{$0.key=="mood"}!;mismatch.parameters[fi].allowsGlobal=true
        let mood=UserGlobalParameter(key:"mood",label:"日记",value:.string(String(repeating:"a",count:81)))
        try s.saveUserGlobal(mood);ok(s.effectiveGlobals(for:mismatch)["rain.mood"]==nil,"constraint mismatch")
        s.globalValues["common.accent"] = .hexColor("#111122")
        ok(try s.usage(of:updated).overridden==1 && plan(s,i).accent=="#111122","original direct global retained")
        s.globalValues.removeValue(forKey:"common.accent")
        s.instances[0]=override;try s.removeUserGlobal(e.key)
        ok(try plan(s,override).accent=="#ABCDEF" && s.globalValues==old.globalValues,"delete preserves overrides and legacy global")
        ok(try plan(s,i).accent==p.parameters.first{$0.key=="accent"}!.defaultValue.text,"delete restores schema")
        for v:ParameterValue in [.numeric(0),.flag(false),.dateString("2028-02-29"),.choice("ok"),.string(""),.hexColor("#112233AA")] {
            e = .init(key:"demo_"+v.type.rawValue,label:"示例",value:v);try s.saveUserGlobal(e);ok(s.userGlobals?.contains(e)==true,"typed value")
        }
        try s.validate();try disk.save(s)
        print("PASS \(checks) custom global library checks")
    }
}
