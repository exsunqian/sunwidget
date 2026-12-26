import Foundation

@main struct PracticalThemeChecks {
 static func main()throws{
    let t=Date(timeIntervalSince1970:1_798_236_000),zone=TimeZone(secondsFromGMT:8*3600)!
    var checks=0
    func check(_ v:Bool,_ message:String){precondition(v,message);checks+=1}
    for theme in PracticalTheme.allCases{
        let p=theme.make(name:"我的"+theme.label);try SchemaValidator.package(p);check(PracticalTheme.match(p)==theme,"marker")
        let data=try JSONEncoder().encode(p);_ = try PackageImport.decode(data)
        var i=InstanceRecord(id:UUID(),packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0)
        func act(_ a:PracticalTheme.Action,_ date:Date=t)throws{
            let vals=Dictionary(uniqueKeysWithValues:WidgetCompiler.resolve(package:p,instance:i,globals:[:],component:[:]).map{($0.id,$0.value)})
            let edits=try theme.delta(a,values:vals,at:date,zone:zone)
            for (k,v) in edits{try SchemaValidator.value(v,definition:p.parameters.first{$0.id==k});i.overrides[k]=v}
        }
        func plan()throws->RenderPlan{try WidgetCompiler.compile(package:p,instance:i,globals:[:],component:[:],revision:1,publicationID:i.id,createdAt:t,workDate:t)}
        func contains(_ text:String)throws->Bool{try plan().composition!.modules.contains{($0.value?.display ?? "").contains(text) || ($0.caption ?? "").contains(text)}}
        func rejects(_ a:PracticalTheme.Action)->Bool{do{try act(a);return false}catch{return true}}
        switch theme{
        case .counter:
            check(try contains("0"),"real zero");check(rejects(.step(-1)),"floor")
            try act(.step(1));try act(.step(1));try act(.step(-1));check(i.overrides[theme.key("count")]?.number==1,"step")
            i.overrides[theme.key("count")]=ParameterValue.numeric(999_999);check(rejects(.step(1)),"ceiling");check(try contains("999999"),"six digit render")
        case .checklist:
            check(try contains("还没有事项"),"empty");check(rejects(.add("  ")),"empty rejected");check(rejects(.add(String(repeating:"字",count:33))),"bounded")
            for n in 0..<5{try act(.add("事项\(n)"))};check(rejects(.add("多余")),"full")
            try act(.toggle(0));check(try contains("1/5"),"ratio");check(try contains("事项1"),"next")
            try act(.remove(0));try act(.add("补入"));check(try contains("0/5"),"no stale check")
            for n in 0..<5{try act(.toggle(n))};check(try contains("清单已完成"),"all done");check(rejects(.toggle(6)),"bounds")
        case .habit:
            check(try contains("尚未打卡"),"empty");try act(.markToday);try act(.markToday);check(theme.days(i.overrides).count==1,"idempotent")
            for n in 1...20{try act(.markToday,t.addingTimeInterval(Double(n)*86400))}
            check(theme.days(i.overrides).count==14,"bounded rolling history")
            let end=t.addingTimeInterval(20*86400);check(theme.lastWeek(i.overrides,at:end,zone:zone)==Array(repeating:true,count:7),"full week")
            check(theme.lastWeek(i.overrides,at:end.addingTimeInterval(7*86400),zone:zone)==Array(repeating:false,count:7),"old week expires")
            let before=Date(timeIntervalSince1970:1_767_110_340);let localKey=PracticalTheme.dateKey(before,zone:zone);check(SchemaValidator.date(localKey),"local civil date")
        }
        let read=try JSONDecoder().decode(InstanceRecord.self,from:JSONEncoder().encode(i));check(read==i,"round trip")
        let rendered=try plan();try SchemaValidator.plan(rendered);check(rendered.instanceID==i.id,"identity")
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("practical-qa-"+UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:root)}
        let disk=HostDiskStore(root:root);var state=try disk.load();state.packages=[p];state.instances=[i];state.selected=i.id
        try disk.save(state);var reopened=try disk.load()
        check(reopened.instance(i.id)?.overrides==i.overrides,"relaunch retains activity")
        let packet=try reopened.prepareBridge(i.id,now:t)
        let fromBytes=try WidgetCodec.decodePlan(packet.data)
        check(fromBytes.instanceID==i.id && fromBytes.composition==rendered.composition,"real bridge data equals preview")
        var clean=i;clean.id=UUID();clean.overrides=[:]
        let virgin=try WidgetCompiler.compile(package:p,instance:clean,globals:[:],component:[:],revision:1,publicationID:clean.id,createdAt:t,workDate:t)
        check(virgin.composition != rendered.composition,"separate state and declaration data")

    }
    print("Practical templates: \(checks) functional checks passed")
 }
}
