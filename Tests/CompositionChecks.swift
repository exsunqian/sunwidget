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
    static let legacyKinds:[ModuleKind]=[.title,.text,.symbol,.image,.divider,.space,.linearProgress,.ringProgress,.date,.weekday,.clock,.countdown]
    static func fixture()->ComponentPackage{
        var p=WidgetCompiler.example()
        p.name="组合测试"
        p.poster=nil
        let modules=legacyKinds.map{kind -> ModuleSpec in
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
        // Draft -> strict import -> compiler -> strict snapshot decoding uses one field.
        for kind in ModuleKind.allCases {
            var module=ModuleSpec.example(kind:kind),p=fixture()
            p.template.composition = .init(modules:[module])
            let legacyData=try WidgetCodec.encodePackage(p)
            let legacyGeometry=try make(p).composition.flatMap{CompositionGeometry.fit($0,width:250,height:130)}
            check("alignment omitted for old "+kind.rawValue,!String(decoding:legacyData,as:UTF8.self).contains("\"alignment\""))
            if let fallback=kind.defaultCellAlignment {
                check("historical position "+kind.rawValue,fallback==([.title,.text].contains(kind) ? .leading:.center))
                for alignment in ModuleAlignment.allCases {
                    module.alignment=alignment;p.template.composition?.modules=[module]
                    let round=try WidgetCodec.decodePackage(WidgetCodec.encodePackage(p))
                    let desktop=try WidgetCodec.decodePlan(WidgetCodec.encodePlan(make(round)))
                    check("roundtrip+compile "+kind.rawValue+alignment.rawValue,round.template.composition?.modules[0].alignment==alignment && desktop.composition?.modules[0].alignment==alignment)
                    check("unmoved cell "+kind.rawValue+alignment.rawValue,desktop.composition.flatMap{CompositionGeometry.fit($0,width:250,height:130)}==legacyGeometry)
                }
            }else{
                reject("unsupported alignment import "+kind.rawValue){_=try WidgetCodec.decodePackage(moduleMutation(legacyData){$0["alignment"]="leading"})}
                let snapshot=try WidgetCodec.encodePlan(make(p))
                reject("unsupported alignment snapshot "+kind.rawValue){_=try WidgetCodec.decodePlan(mutated(snapshot){obj in
                    var c=obj["composition"] as! [String:Any],ms=c["modules"] as! [[String:Any]];ms[0]["alignment"]="center";c["modules"]=ms;obj["composition"]=c
                })}
            }
        }
        let invalidAlignment=try WidgetCodec.encodePackage(fixture())
        for invalid:Any in ["diagonal",42,["leading"] as [String]] {
            reject("unknown/ill-typed alignment"){_=try WidgetCodec.decodePackage(moduleMutation(invalidAlignment){$0["alignment"]=invalid})}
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

        // Curated scene is an opt-in wire value, never inferred from module
        // shapes in pre-existing vertical/horizontal/grid packages.
        let art=ModuleSpec.example(kind:.image)
        for kind in [ModuleKind.offDutyCountdown,.earnedToday]{
            var pet=fixture()
            let pair=[ModuleSpec(kind:kind),art]
            pet.template.composition = .init(layout:.petScene,modules:pair)
            let bytes=try WidgetCodec.encodePackage(pet),decoded=try WidgetCodec.decodePackage(bytes)
            check("curated "+kind.rawValue+" portable image and typed pair",decoded==pet)
            let compiled=try make(decoded)
            check("curated template without private settings has no fabricated schedule or amount",compiled.composition?.workReadout == nil && !compiled.animationRequested)
            let profile=LocalWorkProfile(weekdays:[2,3,4,5,6],seasons:[.init(month:1,day:1,segments:[.init(start:510,end:690),.init(start:810,end:1020)])])
            let instance=InstanceRecord(id:UUID(),packageID:decoded.id,name:"伙伴",overrides:[:],customDefinitions:[],revision:1)
            let saved=try WidgetCompiler.compile(package:decoded,instance:instance,globals:[:],component:[:],
                 revision:1,publicationID:UUID(),createdAt:at,workProfile:profile,monthlyPay:"10000",workDate:at)
            check("curated real work readout appears only with locally supplied settings",saved.composition?.workReadout?.reading(at:at) != nil)
            check("salary is not disclosed on the countdown widget",saved.composition?.workReadout?.salaryEnabled == (kind == .earnedToday))
            check("curated RenderPlan round-trips",try WidgetCodec.decodePlan(WidgetCodec.encodePlan(compiled))==compiled)
            for bad in [[art],Array(pair.reversed()),pair+[art],[ModuleSpec(kind:.clock),art],[pair[0],ModuleSpec(kind:.space)]]{
                var invalid=decoded;invalid.template.composition?.modules=bad
                reject("invalid curated pair "+bad.map(\.kind.rawValue).joined(separator:",")){try SchemaValidator.package(invalid)}
            }
            var generic=decoded;generic.template.composition?.layout = .vertical
            let genericBytes=try WidgetCodec.encodePackage(generic)
            check("legacy layout with same pair stays vertical",try WidgetCodec.decodePackage(genericBytes).template.composition?.layout == .vertical)
            check("new scene never mutates old pair or module IDs",try WidgetCodec.encodePackage(decoded)==bytes && generic.template.composition?.modules==pair)
            for size:(Double,Double) in [(102,102),(158,158),(320,158),(338,360)]{
                let g=PetSceneGeometry.fit(width:size.0,height:size.1)!
                let t=g.data,a=g.illustration
                func fits(_ slot:PetSceneGeometry.Slot)->Bool{
                    let insideX = slot.x>=0 && slot.x+slot.width<=size.0+0.01
                    let insideY = slot.y>=0 && slot.y+slot.height<=size.1+0.01
                    return insideX && insideY && slot.width>0 && slot.height>0
                }
                let separated:Bool = g.wide ? t.x+t.width<=a.x : t.y+t.height<=a.y+0.01
                check("pet text and artwork have separate positive, in-bounds regions",fits(t) && fits(a) && separated)
                check("wide homescreen only puts the animal to the right",g.wide==(size.0>size.1*1.38))
            }
            for size:(Double,Double) in [(158,158),(169,169),(172,172),(320,158),(102,102)] {
                let old=PetSceneGeometry.fit(width:size.0,height:size.1,nativeMotion:true)!
                let compact=PetSceneGeometry.fit(width:size.0,height:size.1,nativeMotion:true,compactCompanionHeader:true)!
                let separated=compact.wide ? compact.data.x+compact.data.width<=compact.illustration.x+0.001 : compact.data.y+compact.data.height<=compact.illustration.y+0.001
                check("compact GPT salary layout preserves in-bounds non-overlapping content",separated &&
                      compact.illustration.y+compact.illustration.height<=size.1+0.001)
                if size.0<=230 && size.1>=125 {
                    check("compact GPT salary recovers illustration height",compact.illustration.height>old.illustration.height && compact.data.height>=35.9)
                }else{check("wide and tiny cards retain existing geometry",compact==old)}
            }
            check("reject non-finite or too narrow pet preview",PetSceneGeometry.fit(width:.nan,height:158)==nil && PetSceneGeometry.fit(width:60,height:60)==nil)
        }

        let p=fixture()
        let stored=try WidgetCodec.encodePackage(p)
        check("all twelve module kinds encode within 1MiB",stored.count<HostLimits.packageBytes && p.template.composition!.modules.count==12)
        check("composition package preserves module order and UUIDs",try WidgetCodec.decodePackage(stored)==p)
        let plan=try make(p)
        let c=plan.composition!
        check("composition plan resolved all kinds",c.modules.map(\.kind)==legacyKinds)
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
        // v0.4 adds different module kinds, not slots. Render package → plan →
        // published bytes; the 0.3 fixture above is deliberately frozen.
        let ecosystem:[ModuleKind]=[.monthGrid,.weekStrip,.monthDots,.sparkline,.barChart]
        var ep=p
        ep.template.composition = .init(layout:.vertical,modules:ecosystem.map{ModuleSpec.example(kind:$0)})
        let eb=try WidgetCodec.encodePackage(ep),er=try make(WidgetCodec.decodePackage(eb))
        let ec=er.composition!, rb=try WidgetCodec.encodePlan(er)
        check("base 17 plus work modules cover all registered kinds",Set(legacyKinds+ecosystem+[.offDutyCountdown,.earnedToday])==Set(ModuleKind.allCases))
        check("new module kinds round-trip in order",try WidgetCodec.decodePlan(rb).composition?.modules.map(\.kind)==ecosystem)
        check("user chart data unmodified through compiler",ec.modules[3].samples==ep.template.composition!.modules[3].samples)
        var onlyChart=ec
        onlyChart = .init(layout:ec.layout,spacing:ec.spacing,gradient:nil,cornerRadius:0,modules:[ec.modules[3]])
        check("offline manual charts never request a timer",CompositionClock.nextRefresh(onlyChart,after:at)==nil)
        func checkChart(_ vals:[Double],levels:[Double],zero:Double?,bars:Bool){
            let result=ChartSeries.plot(vals,bars:bars)
            check("chart \(vals) bars=\(bars)",result?.levels==levels && result?.zero==zero)
        }
        checkChart([4],levels:[0.5],zero:nil,bars:false)
        checkChart([4],levels:[1],zero:0,bars:true)
        checkChart([-4],levels:[0],zero:1,bars:true)
        checkChart([-2,0,2],levels:[0,0.5,1],zero:0.5,bars:true)
        checkChart([0,0],levels:[0.5,0.5],zero:0.5,bars:true)
        checkChart([-3,-3],levels:[0.5,0.5],zero:nil,bars:false)
        checkChart([.leastNonzeroMagnitude,0],levels:[1,0],zero:0,bars:true)
        checkChart([1.0,1.0.nextUp],levels:[0,1],zero:nil,bars:false)
        checkChart([-1e12,1e12],levels:[0,1],zero:0.5,bars:true)
        for bad in [[],[Double.nan],[Double.infinity],[-Double.infinity],[1e12 + 1],Array(repeating:1.0,count:32)] as [[Double]]{
            var badPkg=ep;badPkg.template.composition!.modules[3].samples=bad
            reject("bad numeric array rejected by declaration"){_=try WidgetCodec.encodePackage(badPkg)}
            var badMs=ec.modules;badMs[3].samples=bad
            let invalid=ResolvedComposition(layout:ec.layout,spacing:ec.spacing,gradient:nil,cornerRadius:0,modules:badMs)
            reject("bad numeric array rejected in render plan"){try CompositionValidator.resolved(invalid)}
        }
        var long=ep;long.template.composition!.modules[3].samples=Array(repeating:0,count:31)
        check("31 manual samples accepted",try make(long).composition!.modules[3].samples!.count==31)
        var outside=ep;outside.template.composition!.modules[0].samples=[1]
        reject("calendar cannot smuggle chart inputs"){_=try make(outside)}
        var missing=ep;missing.template.composition!.modules[4].samples=nil
        reject("missing bar input rejected"){_=try make(missing)}
        for raw:Any in [NSNull(),[true],["4"],[NSNull()],[["value":2]]] as [Any]{
            reject("chart JSON rejects nonnumeric or null items"){_=try WidgetCodec.decodePackage(packageMutation(eb){c in
                var ms=c["modules"] as! [[String:Any]];ms[3]["samples"]=raw;c["modules"]=ms
            })}
        }
        reject("non-chart field cannot be explicitly null"){_=try WidgetCodec.decodePackage(moduleMutation(eb){$0["samples"]=NSNull()})}
        func calendar(_ zone:String,_ first:Int)->Calendar {
            var result=Calendar(identifier:.gregorian)
            result.timeZone=TimeZone(identifier:zone)!;result.firstWeekday=first;return result
        }
        let sh=calendar("Asia/Shanghai",2), ny=calendar("America/New_York",1)
        for (str,zone,expected) in [("2026-03-08T05:00:00Z",ny,82_800.0),
                                     ("2026-11-01T04:00:00Z",ny,90_000.0),
                                     ("2026-12-24T16:00:00Z",sh,86_400.0)]{
            let t=CompositionClock.target(str)!
            for module in ec.modules.prefix(3){
                let one=ResolvedComposition(layout:.vertical,spacing:4,gradient:nil,cornerRadius:0,modules:[module])
                check("\(module.kind) next civil midnight \(str)",CompositionClock.nextRefresh(one,after:t,calendar:zone)?.timeIntervalSince(t)==expected)
            }
        }
        for (str,first,leading,days,rows) in [("2024-02-29T04:00:00Z",2,3,29,5),
                                                ("2021-02-18T04:00:00Z",2,0,28,4),
                                                ("2026-08-05T04:00:00Z",2,5,31,6),
                                                ("2027-01-01T04:00:00Z",1,5,31,6)]{
            let cm=CivilMonth.make(CompositionClock.target(str)!,calendar:calendar("Asia/Shanghai",first))!
            check("calendar \(str) week starts \(first)",cm.leading==leading && cm.days==days && cm.rowCount==rows && cm.week[cm.currentColumn]==cm.today)
        }
        let crossed=CivilMonth.make(CompositionClock.target("2027-01-01T04:00:00Z")!,calendar:sh)!
        check("week crosses month and year without dropping days",crossed.week==[28,29,30,31,1,2,3] && crossed.currentColumn==4 && crossed.weekdays[0]=="一")
        let instant=CompositionClock.target("2026-12-31T18:00:00Z")!
        check("same instant selects local year in each timezone",CivilMonth.make(instant,calendar:sh)?.year==2027 && CivilMonth.make(instant,calendar:ny)?.year==2026)
        let justMonth=ResolvedComposition(layout:.vertical,spacing:4,gradient:nil,cornerRadius:0,modules:[ec.modules[0]])
        check("a month tile fits small preview",CompositionGeometry.fit(justMonth,width:140,height:140) != nil)
        check("dense month grid rejects insufficient total height",CompositionGeometry.fit(justMonth,width:140,height:30)==nil)
        let goodReceipt=try cache.commit(rb,expectedSHA:WidgetCodec.sha256(rb),expectedInstance:er.instanceID,expectedRevision:er.revision,expectedPublication:er.publicationID)
        let malformed=try mutated(rb){obj in
            var c=obj["composition"] as! [String:Any], ms=c["modules"] as! [[String:Any]]
            ms[3]["samples"]=[];c["modules"]=ms;obj["composition"]=c
        }
        reject("invalid new payload blocked before replacing cached receipt"){
            _=try cache.commit(malformed,expectedSHA:WidgetCodec.sha256(malformed),expectedInstance:er.instanceID,expectedRevision:er.revision,expectedPublication:er.publicationID)
        }
        check("last valid ecosystem cache remains available",try cache.display(instanceID:er.instanceID)?.receipt.sha256==goodReceipt.sha256)


        // Public declaration has a module, never personal settings. Types below exist
        // only in the app-side persisted state and derived interprocess RenderPlan.
        var wp=ep;wp.template.composition = .init(modules:[.init(kind:.offDutyCountdown),.init(kind:.earnedToday)])
        let wid=UUID(),wi=InstanceRecord(id:wid,packageID:wp.id,name:"合成排班示例",overrides:[:],customDefinitions:[],revision:0)
        let wg=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:420,end:780)])])
        let wlocal=LocalWorkProfile(weekdays:[1,3,5],seasons:[.init(month:1,day:1,segments:[.init(start:475,end:820)])])
        let wt=CompositionClock.target("2026-12-21T01:20:00Z")!
        let bytes=try WidgetCodec.encodePackage(wp)
        check("work package roundtrip without raw private values",try WidgetCodec.decodePackage(bytes)==wp && !String(decoding:bytes,as:UTF8.self).contains("workReadout"))
        for name in ["workReadout","privateMonthlyPay","instanceWorkProfiles","salaryEnabled","rawSalary"]{
            reject("package rejects private field "+name){_=try WidgetCodec.decodePackage(packageMutation(bytes){$0[name]=0})}
        }
        var hs=HostState(packages:[wp],instances:[wi],sharedWorkProfile:wg,instanceWorkProfiles:[wid:wlocal],privateMonthlyPay:[wid:"3739.31"],selected:wid)
        var isolated=hs
        let wb=InstanceRecord(id:UUID(),packageID:wp.id,name:"另一个独立实例",overrides:[:],customDefinitions:[],revision:0)
        isolated.instances.append(wb)
        let plainB=try WidgetCodec.decodePlan(isolated.stageAndRequest(instanceID:wb.id,now:wt).data).composition!.workReadout!
        check("instance B uses shared profile without inheriting A salary",!plainB.salaryEnabled && plainB.days.first?.shifts.first?.start==420)
        isolated.packages[0].template.composition!.modules=[.init(kind:.offDutyCountdown)]
        isolated.pruneWorkSettings(for:wp.id)
        check("removing all earnings modules clears opt-in, keeps instance work hours",isolated.privateMonthlyPay==nil && isolated.instanceWorkProfiles?[wid]==wlocal)
        isolated.packages[0].template.composition!.modules=[.init(kind:.date)]
        isolated.pruneWorkSettings(for:wp.id)
        check("removing all work modules clears local overrides, not global",isolated.instanceWorkProfiles==nil && isolated.sharedWorkProfile==wg)
        let staged=try hs.stageAndRequest(instanceID:wid,now:wt),workplan=try WidgetCodec.decodePlan(staged.data)
        var rain=try make(WidgetCompiler.example())
        rain.weatherStation = .hangzhou
        check("weather surface still reads selected city",rain.activeWeatherStation == .hangzhou)
        var combined=workplan
        combined.weatherStation = .hangzhou
        let decoded=try WidgetCodec.decodePlan(WidgetCodec.encodePlan(combined))
        check("saved city cannot divert module timeline",decoded.weatherStation == .hangzhou && decoded.activeWeatherStation == nil)
        let beforeShift=try CivilDay(2026,12,21).midnight.addingTimeInterval(474*60)
        check("work boundary survives stored city",decoded.composition.flatMap{CompositionClock.nextRefresh($0,after:beforeShift)}==beforeShift.addingTimeInterval(60))
        var dated=try make(fixture())
        dated.weatherStation = .hangzhou
        let midnight=Calendar.current.dateInterval(of:.day,for:at)!.end
        check("midnight survives stored city",dated.activeWeatherStation == nil && dated.composition.flatMap{CompositionClock.nextRefresh($0,after:midnight.addingTimeInterval(-60))}==midnight)
        let wgReading=workplan.composition?.workReadout
        check("actual stage uses instance work profile",wgReading?.days.first?.shifts.first?.start==475)
        check("gives active work estimate only to opted-in instance",wgReading?.reading(at:wt)?.amount != nil)
        let wire=String(decoding:staged.data,as:UTF8.self)
        // Derived cumulative display values can equal the original input at
        // month end; raw amount/settings fields are never serialized.
        check("wire omits raw salary field and profile",!wire.contains("\"privateMonthlyPay\"") && !wire.contains("\"monthlyPay\"") && !wire.contains("\"rawSalary\"") && !wire.contains("\"instanceWorkProfiles\""))
        let receiptWork=try cache.commit(staged.data,expectedSHA:staged.request.sha256,expectedInstance:wid,expectedRevision:staged.request.revision,expectedPublication:staged.request.publicationID)
        var ws=hs;ws.pending=nil;ws.instanceWorkProfiles=nil;ws.privateMonthlyPay=nil
        let noPay=try WidgetCodec.decodePlan(ws.stageAndRequest(instanceID:wid,now:wt).data).composition!.workReadout!
        check("remove instance override restores shared schedule",noPay.days.first?.shifts.first?.start==420)
        check("clear explicitly erases calculated amounts",noPay.days.allSatisfy{$0.dailyEstimate==nil})
        var detached=hs;detached.pending=nil;detached.privateMonthlyPay=[UUID():"1"]
        reject("reject orphaned salary record"){try detached.validate()}
        var rawJSON=try json(staged.data)
        var compObj=rawJSON["composition"] as! [String:Any],privateObj=compObj["workReadout"] as! [String:Any]
        privateObj["privateMonthlyPay"]="0";compObj["workReadout"]=privateObj;rawJSON["composition"]=compObj
        let illegal=try JSONSerialization.data(withJSONObject:rawJSON)
        reject("forbid raw salary smuggling into resolved data"){
            _=try cache.commit(illegal,expectedSHA:WidgetCodec.sha256(illegal),expectedInstance:wid,expectedRevision:staged.request.revision,expectedPublication:staged.request.publicationID)
        }
        check("previous verified cache survives bad data",try cache.display(instanceID:wid)?.receipt.sha256==receiptWork.sha256)
        let cacheAge=try hs.stageAndRequest(instanceID:wid,now:wt.addingTimeInterval(86400))
        check("manual sync on a new date renews cached horizon",cacheAge.request.revision==staged.request.revision+1)
        let cleared=try ws.stageAndRequest(instanceID:wid,now:wt.addingTimeInterval(86400)),cr=cleared.request
        _=try cache.commit(cleared.data,expectedSHA:cr.sha256,expectedInstance:wid,expectedRevision:cr.revision,expectedPublication:cr.publicationID)
        check("after opt-out, no previous work/pay snapshot remains",try cache.display(instanceID:wid)?.hasPrevious==false && cache.index().items[wid]?.previous==nil)
        let files=try FileManager.default.contentsOfDirectory(atPath:root.path)
        check("old private file is removed after successful replacement",!files.contains(where:{$0.contains(receiptWork.publicationID.uuidString.lowercased())}))
        reject("API rollback cannot restore an old sensitive payload"){_=try cache.rollback(instanceID:wid)}
        let same=try hs.stageAndRequest(instanceID:wid,now:wt.addingTimeInterval(86401))
        check("same-day retry remains idempotent",same==cacheAge)

        print("COMPOSITION RESULT \(count) PASS / \(failures) FAIL")
        if failures>0{exit(1)}
    }
}
