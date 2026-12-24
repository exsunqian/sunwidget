import Foundation

@main struct CompositionChecks {
    static var count=0
    static var failures=0
    static func check(_ name:String,_ result:@autoclosure () throws->Bool){
        do{if try result(){count+=1;print("PASS "+name)}else{failures+=1;print("FAIL "+name)}}
        catch{failures+=1;print("FAIL "+name+": "+error.localizedDescription)}
    }
    static func reject(_ name:String,_ body:()throws->Void){
        do{try body();failures+=1;print("FAIL "+name+": accepted")}
        catch{count+=1;print("PASS "+name)}
    }
    static func constant(_ v:ParameterValue)->BindingSpec{.init(parameterID:nil,fallback:v)}
    static func json(_ data:Data)throws->[String:Any]{
        guard let dict=try JSONSerialization.jsonObject(with:data) as? [String:Any] else{fatalError("invalid test fixture")}
        return dict
    }
    static func mutated(_ data:Data,_ edit:(inout [String:Any])->Void)throws->Data{
        var object=try json(data);edit(&object);return try JSONSerialization.data(withJSONObject:object)
    }
    static func packageMutation(_ data:Data,_ edit:(inout [String:Any])->Void)throws->Data{
        try mutated(data){object in
            var template=object["template"] as! [String:Any],c=template["composition"] as! [String:Any]
            edit(&c);template["composition"]=c;object["template"]=template
        }
    }
    static func moduleMutation(_ data:Data,_ edit:(inout [String:Any])->Void)throws->Data{
        try packageMutation(data){c in
            var modules=c["modules"] as! [[String:Any]],m=modules[0]
            edit(&m);modules[0]=m;c["modules"]=modules
        }
    }
    static func fixture()->ComponentPackage{
        var p=WidgetCompiler.example()
        p.name="组合测试"
        p.poster=nil
        let modules=ModuleKind.allCases.map{kind -> ModuleSpec in
            if kind == .countdown {return .init(kind:kind,value:constant(.string("2030-12-31T12:00:00Z")),caption:constant(.string("自定义目标")))}
            return ModuleSpec.example(kind:kind)
        }
        p.template.kind = .composition
        p.template.composition=CompositionSpec(layout:.grid,spacing:4,appearance:.init(
            gradient:[constant(.hexColor("#234D54")),constant(.hexColor("#E6F0EC"))],cornerRadius:12),modules:modules)
        return p
    }
    static func main()throws{
        let at=CompositionClock.target("2027-01-01T00:00:00Z")!
        func make(_ p:ComponentPackage,_ instance:InstanceRecord?=nil,globals:[String:ParameterValue]=[:],component:[String:ParameterValue]=[:],rev:Int=1)throws->RenderPlan{
            let i=instance ?? .init(id:UUID(),packageID:p.id,name:"组合实例",overrides:[:],customDefinitions:[],revision:0)
            return try WidgetCompiler.compile(package:p,instance:i,globals:globals,component:component,revision:rev,publicationID:UUID(),createdAt:at)
        }
        let legacy=WidgetCompiler.example()
        let legacyBytes=try WidgetCodec.encodePackage(legacy)
        check("old v1 rain roundtrip with absent optional composition",try WidgetCodec.decodePackage(legacyBytes)==legacy)
        check("old package JSON shape unchanged",(try json(legacyBytes)["template"] as? [String:Any])?["composition"]==nil)
        let oldPlan=try make(legacy)
        let oldPlanBytes=try WidgetCodec.encodePlan(oldPlan)
        check("old rain plan supported, all sixteen complete frames",oldPlan.frames.count==16 && oldPlan.animationAvailable)
        check("old plan JSON omits composition",try json(oldPlanBytes)["composition"]==nil)
        check("old rain RenderPlan roundtrip",try WidgetCodec.decodePlan(oldPlanBytes)==oldPlan)
        for name in ["Piggy","Penguin","Otter"]{
            let bytes=try Data(contentsOf:URL(fileURLWithPath:"App/Resources/"+name+".wpack"))
            let p=try WidgetCodec.decodePackage(bytes)
            check("legacy "+name+" poster and schema",p.template.kind == .metric && p.poster != nil && p.template.composition==nil)
            check("legacy "+name+" metric plan unchanged",try make(p).composition==nil)
        }

        let p=fixture()
        let stored=try WidgetCodec.encodePackage(p)
        check("all twelve module kinds encode within 1MiB",stored.count<HostLimits.packageBytes && p.template.composition!.modules.count==12)
        check("composition package preserves module order and UUIDs",try WidgetCodec.decodePackage(stored)==p)
        let plan=try make(p)
        let c=plan.composition!
        check("composition plan resolved all kinds",c.modules.map(\.kind)==ModuleKind.allCases)
        check("composition preserves ordered module IDs",c.modules.map(\.id)==p.template.composition!.modules.map(\.id))
        check("composition has no poster/rain/cyclic animation",plan.poster==nil && plan.frames.isEmpty && !plan.animationRequested && !plan.animationAvailable)
        check("resolved gradient and radius",c.gradient==["#234D54","#E6F0EC"] && c.cornerRadius==12)
        check("progress remains typed numeric",c.modules.first(where:{$0.kind == .linearProgress})?.value?.number==0.65)
        check("original fixture image retained exactly",c.modules.first(where:{$0.kind == .image})?.image==ModuleSpec.sampleImage)
        let planBytes=try WidgetCodec.encodePlan(plan)
        check("resolved plan roundtrip and within budget",try WidgetCodec.decodePlan(planBytes)==plan && planBytes.count<=HostLimits.publicationBytes)
        var reordered=p;reordered.template.composition!.modules.reverse()
        check("reordering persists original module identities",try make(reordered).composition!.modules.map(\.id)==Array(c.modules.map(\.id).reversed()))

        // Same semantic field at all legal scopes; compiler preserves actual
        // numerical value (not display string or arbitrary JavaScript).
        var scoped=p
        let d=ParameterDefinition(id:"progress.ratio",key:"ratio",label:"进度",type:.number,defaultValue:.numeric(0.1),allowsGlobal:true,constraint:.init(minimum:0,maximum:1))
        scoped.parameters.append(d)
        scoped.template.composition!.modules[6].value = .init(parameterID:d.id,fallback:.numeric(0.2))
        let a=InstanceRecord(id:UUID(),packageID:scoped.id,name:"A",overrides:[d.id:.numeric(0.9)],customDefinitions:[],revision:0)
        let b=InstanceRecord(id:UUID(),packageID:scoped.id,name:"B",overrides:[:],customDefinitions:[],revision:0)
        func ratio(_ r:RenderPlan)->Double?{r.composition?.modules[6].value?.number}
        check("module instance override wins",try ratio(make(scoped,a,globals:[d.id:.numeric(0.3)],component:[d.id:.numeric(0.6)]))==0.9)
        check("module component value wins over global",try ratio(make(scoped,b,globals:[d.id:.numeric(0.3)],component:[d.id:.numeric(0.6)]))==0.6)
        check("module inherits compatible global",try ratio(make(scoped,b,globals:[d.id:.numeric(0.3)]))==0.3)
        check("schema default is actual bound value",try ratio(make(scoped,b))==0.1)
        var custom=scoped;custom.template.composition!.modules[6].value = .init(parameterID:"instance.custom.ratio",fallback:.numeric(0.2))
        check("missing optional custom binding uses declared fallback",try ratio(make(custom,b))==0.2)
        var cb=b
        cb.customDefinitions=[.init(id:"instance.custom.ratio",key:"ratio",label:"本实例进度",type:.number,defaultValue:.numeric(0.4),allowsGlobal:false,constraint:.init(minimum:0,maximum:1))]
        cb.overrides["instance.custom.ratio"] = .numeric(0)
        check("custom zero is a real value",try ratio(make(custom,cb))==0)
        cb.customDefinitions=[.init(id:"instance.custom.ratio",key:"ratio",label:"错误类型",type:.text,defaultValue:.string("0.5"),allowsGlobal:false,constraint:.init())]
        cb.overrides=[:]
        reject("custom type mismatch fails compilation"){_=try make(custom,cb)}

        var q=p;q.template.composition!.modules.append(ModuleSpec.example(kind:.text))
        reject("thirteenth module rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules=[]
        reject("empty composition rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[1].id=q.template.composition!.modules[0].id
        reject("duplicate module UUID rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.spacing=150
        reject("excessive spacing rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.appearance!.cornerRadius = .infinity
        reject("nonfinite radius rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.appearance!.gradient=[constant(.hexColor("#223344"))]
        reject("one-color gradient rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.appearance!.gradient=[constant(.string("#223344")),constant(.hexColor("#445566"))]
        reject("noncolor gradient rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.kind = .metric
        reject("old template cannot hide composition payload"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.poster=ModuleSpec.sampleImage
        reject("composition cannot hide legacy poster"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition=nil
        reject("missing composition rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[6].value=constant(.numeric(1.001))
        reject("out-of-range progress rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[7].value=constant(.numeric(.nan))
        reject("nonfinite progress rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[6].value=constant(.string("0.65"))
        reject("string is not numeric progress"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[2].value=constant(.string("unknown.sf.symbol"))
        reject("nonwhitelist SF Symbol rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[3].image=Data([1,2,3])
        reject("invalid image bytes rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[3].image=nil
        reject("missing image rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[3].image=Data(count:HostLimits.imageBytes+1)
        reject("overbudget image rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[0].image=ModuleSpec.sampleImage
        reject("nonimage module cannot hide image"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[4].value=constant(.string("unexpected"))
        reject("divider cannot hide value"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[5].tint=constant(.hexColor("#445566"))
        reject("space cannot hide color"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[0].caption=constant(.string("unexpected"))
        reject("title cannot hide caption"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[0].value=constant(.string(String(repeating:"a",count:81)))
        reject("overlong title rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[0].value=constant(.string("control\u{0001}text"))
        reject("control characters rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.parameters.append(.init(id:"shared.badtitle",key:"badtitle",label:"不合法的共享版标题",type:.text,defaultValue:.string("标题"),allowsGlobal:true,constraint:.init()))
        q.template.composition!.modules[0].value = .init(parameterID:"shared.badtitle",fallback:.string("标题"))
        reject("composition title cannot use global shared field"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[0].value = .init(parameterID:"not.declared",fallback:.string("标题"))
        reject("undeclared module binding rejected"){_=try WidgetCodec.encodePackage(q)}
        q=p;q.template.composition!.modules[11].value=constant(.string("2027-01-01T00:00:00+08:00"))
        reject("ambiguous countdown offset not accepted"){_=try WidgetCodec.encodePackage(q)}

        reject("unknown nested module instruction rejected"){_=try WidgetCodec.decodePackage(moduleMutation(stored){$0["onTap"]="javascript:)"} )}
        reject("unknown nested binding property rejected"){_=try WidgetCodec.decodePackage(moduleMutation(stored){
            var value=$0["value"] as! [String:Any];value["url"]="https://example.invalid";$0["value"]=value
        })}
        reject("unknown composition appearance field rejected"){_=try WidgetCodec.decodePackage(packageMutation(stored){
            var a=$0["appearance"] as! [String:Any];a["script"]="return 1";$0["appearance"]=a
        })}
        reject("unknown plan module field rejected"){_=try WidgetCodec.decodePlan(mutated(planBytes){
            var c=$0["composition"] as! [String:Any],ms=c["modules"] as! [[String:Any]]
            ms[0]["path"]="/private/anything";c["modules"]=ms;$0["composition"]=c
        })}
        reject("unexpected animation in resolved composition rejected"){_=try WidgetCodec.decodePlan(mutated(planBytes){$0["animationRequested"]=true})}
        reject("wrong numeric plan value rejected"){_=try WidgetCodec.decodePlan(mutated(planBytes){
            var c=$0["composition"] as! [String:Any],ms=c["modules"] as! [[String:Any]]
            var v=ms[6]["value"] as! [String:Any];v["number"]=1.5;ms[6]["value"]=v;c["modules"]=ms;$0["composition"]=c
        })}
        let duplicate=Data(String(data:stored,encoding:.utf8)!.replacingOccurrences(of:"\"spacing\":4",with:"\"spacing\":4,\"\\u0073pacing\":4").utf8)
        reject("escape-equivalent duplicate module structure rejected"){_=try WidgetCodec.decodePackage(duplicate)}
        reject("whole composition package size bound"){_=try WidgetCodec.decodePackage(Data(count:HostLimits.packageBytes+1))}
        reject("whole resolved plan size bound"){_=try WidgetCodec.decodePlan(Data(count:HostLimits.publicationBytes+1))}

        check("canonical leap day valid",CompositionClock.target("2028-02-29T12:34:56Z") != nil)
        for target in ["2027-02-29T00:00:00Z","2027-01-01T24:00:00Z","2027-04-31T01:00:00Z","2027-01-01T00:00:60Z","2027-01-01T00:00:00.1Z","2027-01-01T00:00:00+00:00","2101-01-01T00:00:00Z","invalid"] {
            check("invalid target "+target,CompositionClock.target(target)==nil)
        }
        check("UTC target canonical roundtrip",CompositionClock.utcString(at)=="2027-01-01T00:00:00Z")
        check("countdown does not become negative or count up after expiry",CompositionClock.remaining(at,at:at.addingTimeInterval(2))==0)
        check("countdown active real remaining seconds",CompositionClock.remaining(at.addingTimeInterval(15),at:at)==15)
        let onlyClock=ResolvedComposition(layout:.vertical,spacing:4,gradient:nil,cornerRadius:0,modules:c.modules.filter{$0.kind == .clock})
        check("clock requests fifteen minute refresh, no per-second pump",CompositionClock.nextRefresh(onlyClock,after:at)==at.addingTimeInterval(900))
        var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(identifier:"Asia/Shanghai")!
        let nearDay=CompositionClock.target("2027-01-01T15:58:00Z")!
        let day=ResolvedComposition(layout:.vertical,spacing:4,gradient:nil,cornerRadius:0,modules:c.modules.filter{$0.kind == .date || $0.kind == .weekday})
        check("date requests actual next local midnight",CompositionClock.nextRefresh(day,after:nearDay,calendar:cal)==CompositionClock.target("2027-01-01T16:00:00Z"))
        check("weekday uses supplied real timezone and date",CompositionClock.display(.weekday,at:at,calendar:cal,locale:Locale(identifier:"en_US"))=="Friday")
        let noTime=ResolvedComposition(layout:.vertical,spacing:4,gradient:nil,cornerRadius:0,modules:[c.modules[0]])
        check("static layout does not request periodic reload",CompositionClock.nextRefresh(noTime,after:at)==nil)

        if let grid=CompositionGeometry.fit(c,width:320,height:360){
            check("all twelve grid modules kept in order",grid.rows.flatMap{$0}==Array(0..<12))
            check("computed spaces and rows fit available height",abs(grid.rowHeights.reduce(0,+)+4*Double(grid.rows.count-1)-360)<0.00001)
        }else{check("large layout fits",false)}
        check("oversized composition returns explicit no-fit instead of discarding modules",CompositionGeometry.fit(c,width:100,height:70)==nil)
        check("invalid nonfinite geometry fails safely",CompositionGeometry.fit(c,width:.infinity,height:200)==nil)
        let horizontal=ResolvedComposition(layout:.horizontal,spacing:4,gradient:nil,cornerRadius:0,modules:c.modules.prefix(4).map{$0})
        check("horizontal adapts to wrapped rows with stable order",CompositionGeometry.fit(horizontal,width:160,height:180)?.rows==[[0,1],[2,3]])

        let root=FileManager.default.temporaryDirectory.appendingPathComponent("sunwidget-composition-tests-"+UUID().uuidString,isDirectory:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let cache=PlanCache(root:root)
        let receipt=try cache.commit(planBytes,expectedSHA:WidgetCodec.sha256(planBytes),expectedInstance:plan.instanceID,expectedRevision:plan.revision,expectedPublication:plan.publicationID)
        check("real cache receipt and composition roundtrip",try cache.display(instanceID:plan.instanceID)?.plan==plan && receipt.sha256==WidgetCodec.sha256(planBytes))
        let oldReceipt=try cache.commit(oldPlanBytes,expectedSHA:WidgetCodec.sha256(oldPlanBytes),expectedInstance:oldPlan.instanceID,expectedRevision:oldPlan.revision,expectedPublication:oldPlan.publicationID)
        check("new and old layouts coexist in independent cache entries",try cache.display(instanceID:oldPlan.instanceID)?.plan==oldPlan && oldReceipt.byteCount==oldPlanBytes.count)
        print("COMPOSITION RESULT \(count) PASS / \(failures) FAIL")
        if failures>0{exit(1)}
    }
}
