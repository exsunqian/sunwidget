import Foundation
import Darwin

struct FixturePlan {
    let row:V2Row,head:V2Head,data:Data
}
enum VF {
    static let day=try! CivilDay(2026,12,27).midnight
    static let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:510,end:690),.init(start:810,end:1020)])])
    static let station=WeatherStation(code:"TEST1",province:"Synthetic province",city:"Synthetic city")
    static func package(_ row:V2Row,privacy:Int=0,name:String="Synthetic component",version:Int=1)->ComponentPackage{
        var p=WidgetCompiler.example();p.id=row.package;p.name=name;p.version=version
        if privacy&1 != 0{
            p.template.kind = .composition;p.template.composition = .init(modules:[.init(kind:privacy&2 != 0 ? .earnedToday:.offDutyCountdown)])
        }else{p.template.kind = .metric;p.template.composition=nil}
        return p
    }
    static func row()->V2Row{.init(id:UUID(),package:UUID(),inc:UUID())}
    static func plan(_ row:V2Row,revision:Int,privacy:Int=0,package given:ComponentPackage?=nil,pad:Int?=nil)throws->FixturePlan{
        let p=given ?? package(row,privacy:privacy)
        let instance=InstanceRecord(id:row.id,packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:revision)
        var rendered=try WidgetCompiler.compile(package:p,instance:instance,globals:[:],component:[:],revision:revision,
            publicationID:UUID(),createdAt:day,workProfile:privacy&1 != 0 ? profile:nil,
            monthlyPay:privacy&2 != 0 ? "10000":nil,workDate:day)
        if privacy&4 != 0{rendered.weatherStation=station}
        var data=try WidgetCodec.encodePlan(rendered)
        if let pad{try require(data.count<=pad,"padding source exceeds target");data.append(Data(repeating:32,count:pad-data.count))}
        let checked=try WidgetCodec.decodePlan(data)
        try require(privacyMask(checked)==privacy,"fixture actual privacy classification")
        let head=V2Head(revision:revision,pub:checked.publicationID,sha:WidgetCodec.sha256(data),bytes:data.count,privacy:privacy)
        var r=row;r.floor=revision;r.head=head;r.allowedPrivacy|=privacy
        return FixturePlan(row:r,head:head,data:data)
    }
    static func fromFile(_ u:URL)throws->FixturePlan{
        let d=try PDisk.read(u,limit:probePlanLimit),p=try WidgetCodec.decodePlan(d)
        let h=V2Head(revision:p.revision,pub:p.publicationID,sha:WidgetCodec.sha256(d),bytes:d.count,privacy:privacyMask(p))
        return .init(row:.init(id:p.instanceID,package:p.packageID,inc:UUID(),floor:p.revision,allowedPrivacy:h.privacy,head:h),head:h,data:d)
    }
    static func remap(_ source:Data)throws->FixturePlan{
        let p=try WidgetCodec.decodePlan(source),id=UUID(),package=UUID(),pub=UUID()
        let new=RenderPlan(schemaVersion:p.schemaVersion,instanceID:id,packageID:package,packageVersion:p.packageVersion,
            publicationID:pub,revision:1,createdAt:day,instanceName:p.instanceName,packageName:p.packageName,title:p.title,
            metric:p.metric,subtitle:p.subtitle,footer:p.footer,accent:p.accent,background:p.background,kind:p.kind,
            intensity:p.intensity,animationRequested:p.animationRequested,frames:p.frames,poster:p.poster,composition:p.composition,
            appearance:p.appearance,legacyPackageID:p.legacyPackageID,weatherStation:p.weatherStation)
        var data=try WidgetCodec.encodePlan(new);data.append(Data(repeating:32,count:probePlanLimit-data.count))
        _=try WidgetCodec.decodePlan(data)
        let h=V2Head(revision:1,pub:pub,sha:WidgetCodec.sha256(data),bytes:data.count,privacy:privacyMask(new))
        return .init(row:.init(id:id,package:package,inc:UUID(),floor:1,allowedPrivacy:h.privacy,head:h),head:h,data:data)
    }
    static func legacy(_ f:FixturePlan)->LocalBridgeEnvelope{
        .init(instanceID:f.row.id,revision:f.head.revision,sha256:f.head.sha,data:f.data,publicationID:f.head.pub)
    }
    static func receipt(_ f:FixturePlan)->PublicationReceipt{
        .init(instanceID:f.row.id,revision:f.head.revision,publicationID:f.head.pub,byteCount:f.head.bytes,sha256:f.head.sha,requestedAt:day)
    }
}
@main enum V2Checks {
    static var count=0
    static func pass(_ label:String,_ condition: @autoclosure ()throws->Bool)throws{
        guard try condition() else{throw ProbeError.rejected("ASSERTION: "+label)}
        count+=1;FileHandle.standardOutput.write(Data(("PASS "+label+"\n").utf8))
    }
    static func reject(_ label:String,_ body:()throws->Void)throws{
        var denied=false
        do{try body()}catch{denied=true}
        try pass(label,denied)
    }
    static func sandbox(_ base:URL,_ name:String)throws->ProbePaths{
        let p=ProbePaths(root:base.appendingPathComponent(name));try p.initialize();return p
    }
    static func fileSHA(_ u:URL,limit:Int=HostLimits.maxHostStateBytes)throws->String{WidgetCodec.sha256(try PDisk.read(u,limit:limit))}
    static func child(_ args:[String])throws->Process{
        let p=Process();p.executableURL=URL(fileURLWithPath:CommandLine.arguments[0]);p.arguments=["child"]+args
        try p.run();return p
    }
    static func waitReady(_ marker:URL)throws{
        let end=Date().addingTimeInterval(20)
        while try !PDisk.exists(marker){try require(Date()<end,"child ready timeout");usleep(5_000)}
    }
    static func runCrash(_ args:[String])throws{let p=try child(args);p.waitUntilExit();try require(p.terminationStatus==73,"child did not die at requested durable stage")}
    static func childMode(_ args:[String])throws{
        let mode=args[0],paths=ProbePaths(root:URL(fileURLWithPath:args[1],isDirectory:true))
        let h=ProbeHost(paths:paths),e=ProbeExtension(paths:paths)
        switch mode{
        case "host-delete":
            let id=UUID(uuidString:args[2])!
            _=try h.change(fault:.init(crash:args[3])){$0[pidKey(id)]=nil}
        case "receive":
            _=try e.receiveAccount(UUID(uuidString:args[2])!,fault:.init(crash:args[3]))
        case "sweep":_=try e.sweep(fault:.init(crash:args[2]))
        case "cutover":try h.cutover(fault:.init(crash:args[2]))
        case "migrate":try e.migrateLegacy(fault:.init(crash:args[2]))
        case "receive-gate":
            let id=UUID(uuidString:args[2])!,ready=paths.root.appendingPathComponent("child-ready"),release=paths.root.appendingPathComponent("child-release")
            let did=try e.receiveAccount(id,fault:.init(pause:"receiveAfterFile",ready:ready,release:release))
            try require(!did,"late revoked payload falsely acknowledged")
        case "hold-lock":
            let lock=args[2]=="host" ? paths.hlock:paths.elock
            try PLock.with(lock){
                try PDisk.write(Data("ready".utf8),paths.root.appendingPathComponent("lock-ready"),limit:128)
                while true{usleep(20_000)}
            }
        case "increment":
            let counter=paths.root.appendingPathComponent("counter")
            for _ in 0..<Int(args[2])!{try PLock.with(paths.hlock){
                let value=Int(String(decoding:try PDisk.read(counter,limit:256),as:UTF8.self))!
                try PDisk.write(Data(String(value+1).utf8),counter,limit:256)
            }}
        default:throw ProbeError.rejected("unknown child mode")
        }
    }
    static func basic(_ base:URL)throws{
        let p=try sandbox(base,"basic"),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        let one=try VF.plan(VF.row(),revision:1),other=try VF.plan(VF.row(),revision:1)
        let id=one.row.id,k=pidKey(id),otherKey=pidKey(other.row.id)
        try h.bootstrap(rows:[k:one.row,otherKey:other.row])
        let firstAuthority=try h.read().desired
        let initialAuthorityBytes=try PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit)
        let unrelated=MockVault(root:p.vault,role:.unrelated,access:.normal),widget=e.vault
        try reject("mock ACL unrelated reader denied"){_=try unrelated.authority()}
        try reject("mock ACL unrelated writer denied"){try unrelated.setAuthority(firstAuthority)}
        try reject("mock role widget cannot publish authority"){try widget.setAuthority(firstAuthority)}
        let env=try h.send(id,data:one.data),envOther=try h.send(other.row.id,data:other.data)
        try pass("real valid RenderPlan/actual file received for two independent rows",try e.receive(env) && e.receive(envOther))
        try pass("actual display exact current payloads",try e.display(id)==one.data && e.display(other.row.id)==other.data)
        let ack=try h.vault.ack()!
        try reject("mock role host cannot synthesize actual ACK"){try h.vault.setAck(ack)}
        try h.cleanup()
        try pass("exact current real ACK clears matching valid transport accounts",try h.vault.queueBytes()==0)
        let oldAck=try PDisk.read(h.vault.ackURL,limit:probeMetadataLimit),oldIndex=try PDisk.read(p.index,limit:524_288),hostSHA=try fileSHA(p.state)
        try PDisk.write(Data("[]".utf8),p.vault.appendingPathComponent("ordinary-catalog.json"),limit:128)
        try pass("empty ordinary catalog is not deletion authority",try e.display(id)==one.data)
        let denied=MockAccess(read:false,write:false)
        try pass("permission failure retains previously verified current",try e.display(id,access:denied)==one.data)
        try reject("read denied prevents new admission"){_=try e.receive(env,access:denied)}
        try reject("read denied prevents sweep"){_=try e.sweep(access:denied)}
        try pass("permission failure leaves cache/ack exact",try PDisk.read(p.index,limit:524_288)==oldIndex && PDisk.read(h.vault.ackURL,limit:probeMetadataLimit)==oldAck)
        try PDisk.strictRemove(h.vault.authorityURL)
        try pass("actually absent table preserves previously verified current",try e.display(id)==one.data)
        try reject("missing authority rejects fresh receive"){_=try e.receive(env)}
        try reject("missing authority cannot sweep"){_=try e.sweep()}
        try reject("activated host never reseeds missing authority"){try h.resume()}
        try pass("missing table unchanged durable host and cache",try fileSHA(p.state)==hostSHA && PDisk.read(p.index,limit:524_288)==oldIndex)
        try PDisk.write(Data("{broken".utf8),h.vault.authorityURL,limit:probeMetadataLimit)
        try pass("malformed authority retains verified prior",try e.display(id)==one.data)
        try reject("malformed authority cannot sweep"){_=try e.sweep()}
        try reject("host may not overwrite malformed authority"){try h.resume()}
        try pass("corrupt item remains untouched",try PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit)==Data("{broken".utf8))
        try PDisk.write(initialAuthorityBytes,h.vault.authorityURL,limit:probeMetadataLimit)
        let fork=V2Authority(epoch:firstAuthority.epoch,generation:firstAuthority.generation,rows:[otherKey:other.row])
        try PDisk.save(fork,h.vault.authorityURL)
        try pass("same-generation different digest does not revoke accepted display",try e.display(id)==one.data)
        try reject("same-generation fork cannot sweep"){_=try e.sweep()}
        try reject("same-generation fork cannot become host current"){try h.resume()}
        try PDisk.write(initialAuthorityBytes,h.vault.authorityURL,limit:probeMetadataLimit)
        _=try h.change{rows in rows[otherKey]?.head=nil}
        try pass("unchanged exact older issuance remains admissible after other row change",try e.receive(env))
        let second=try VF.plan(one.row,revision:2)
        _=try h.change{$0[k]=second.row}
        let env2=try h.send(id,data:second.data)
        try h.cleanup()
        try pass("stale real ACK cannot free exact new transport",try h.vault.envelope(id)?.head==second.head)
        try reject("R1 cannot replay after R2 authorized"){_=try e.receive(env)}
        try reject("actual legacy v1 envelope late wire rejected before cache"){_=try e.receiveWire(WidgetCodec.encoder().encode(VF.legacy(one)))}
        try reject("actual bare v1 IntentFile plan late wire rejected"){_=try e.receiveWire(one.data)}
        let f=try sandbox(base,"fresh-receiver")
        try PDisk.write(PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit),f.vault.appendingPathComponent("authority-v2.json"),limit:probeMetadataLimit)
        let fresh=ProbeExtension(paths:f)
        try reject("fresh consumer same authority but no old cache still rejects R1"){_=try fresh.receive(env)}
        try pass("fresh current exact head received",try fresh.receive(env2))
        try pass("R2 accepted with verified nonsensitive previous",try e.receive(env2) && e.read().rows[k]?.previous?.head==one.head)
        let r2Index=try PDisk.read(p.index,limit:524_288),r2Auth=try PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit)
        try PDisk.write(initialAuthorityBytes,h.vault.authorityURL,limit:probeMetadataLimit)
        try pass("lower authority retains R2, not R1",try e.display(id)==second.data)
        try reject("lower generation cannot sweep"){_=try e.sweep()}
        try reject("host rejects lower authority rollback"){try h.resume()}
        try PDisk.write(r2Auth,h.vault.authorityURL,limit:probeMetadataLimit)
        try PDisk.write(oldIndex,p.index,limit:524_288)
        try reject("rolled-back index rejected below durable highwater anchor"){_=try e.display(id)}
        try pass("rollback index refusal preserves raw bytes",try PDisk.read(p.index,limit:524_288)==oldIndex)
        try PDisk.write(r2Index,p.index,limit:524_288)
        try PDisk.strictRemove(p.index)
        try reject("lost index with retained anchor/files cannot reseed"){_=try e.receive(env2)}
        try pass("lost-index guard creates no replacement index",try !PDisk.exists(p.index))
        try PDisk.write(r2Index,p.index,limit:524_288)
        var bad=try e.read();bad.version=9
        let wrong=try WidgetCodec.encoder().encode(bad);try PDisk.write(wrong,p.index,limit:524_288)
        try reject("wrong decoded extension schema rejected"){_=try e.display(id)}
        try pass("wrong schema not silently repaired",try PDisk.read(p.index,limit:524_288)==wrong)
        try PDisk.write(r2Index,p.index,limit:524_288)
        _=try h.change{$0[k]?.head=nil}
        try pass("same-inc invalidated head retains verified current",try e.display(id)==second.data)
        try reject("invalidated head rejects new old R2 reception"){_=try e.receive(env2)}
        let newest=try h.read().desired
        var downgraded=newest.rows;downgraded[k]=one.row
        try PDisk.save(V2Authority(epoch:newest.epoch,generation:newest.generation+1,rows:downgraded),h.vault.authorityURL)
        try reject("higher-generation same-inc floor rollback independently denied"){_=try e.sweep()}
        try pass("erroneous higher generation cannot downgrade view",try e.display(id)==second.data)
        try PDisk.save(newest,h.vault.authorityURL)
        let oldFiles=try e.read().rows[k]!
        let sentinel=p.cache.appendingPathComponent("unrelated.txt");try PDisk.write(Data("keep".utf8),sentinel,limit:128)
        _=try h.change{$0[k]=nil}
        let deleteA=try h.read().desired
        try pass("explicit complete valid revocation stops display before physical sweep",try e.display(id)==nil)
        try reject("delayed R2 after deletion denied"){_=try e.receive(env2)}
        try pass("actual strict sweep complete",try e.sweep())
        try pass("current and previous gone; unrelated component/file retained",try !PDisk.exists(oldFiles.current.path(p)) && !PDisk.exists(oldFiles.previous!.path(p)) && e.display(other.row.id)==other.data && PDisk.read(sentinel,limit:128)==Data("keep".utf8))
        let new=try VF.plan(V2Row(id:id,package:one.row.package,inc:UUID()),revision:1)
        _=try h.change{$0[k]=new.row};let en=try h.send(id,data:new.data)
        try reject("old same logical UUID cannot revive across fresh incarnation"){_=try e.receive(env2)}
        try pass("same UUID explicit new incarnation displays new plan",try e.receive(en) && e.display(id)==new.data)
        let current=try PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit)
        try PDisk.save(deleteA,h.vault.authorityURL)
        try reject("old deletion table cannot clear new incarnation"){_=try e.sweep()}
        try pass("new incarnation survives old table replay",try e.display(id)==new.data)
        try PDisk.write(current,h.vault.authorityURL,limit:probeMetadataLimit)
        let corrupt=try sandbox(base,"bootstrap-corrupt"),ch=ProbeHost(paths:corrupt)
        try PDisk.write(Data("{invalid".utf8),ch.vault.authorityURL,limit:128)
        try reject("fresh bootstrap never overwrites corrupt preexisting authority"){try ch.bootstrap()}
        try pass("corrupt item and absent host state unchanged",try !PDisk.exists(corrupt.state) && PDisk.read(ch.vault.authorityURL,limit:128)==Data("{invalid".utf8))
        let (residual,rf,_)=try seeded(base,"bootstrap-retained-artifacts",accepted:true)
        let rh=ProbeHost(paths:residual),re=ProbeExtension(paths:residual)
        let oldRef=try re.read().rows[pidKey(rf.row.id)]!.current
        let idxSHA=try fileSHA(residual.index,limit:524_288),anchorSHA=try fileSHA(residual.anchor),ackSHA=try fileSHA(rh.vault.ackURL)
        // Deliberately lose the two synthetic host/share files while the
        // actual independent extension/ACK/payload evidence remains.
        try PDisk.strictRemove(residual.state);try PDisk.strictRemove(rh.vault.authorityURL)
        try reject("missing host and shared authority with retained extension/ACK cannot bootstrap"){try rh.bootstrap()}
        try pass("fresh-only refusal preserves surviving exact anchor/index/ACK/payload and no reseed",
            try !PDisk.exists(residual.state) && !PDisk.exists(rh.vault.authorityURL) &&
            fileSHA(residual.index,limit:524_288)==idxSHA && fileSHA(residual.anchor)==anchorSHA &&
            fileSHA(rh.vault.ackURL)==ackSHA && PDisk.read(oldRef.path(residual),limit:probePlanLimit)==rf.data)
        // Structural metadata-only upper shape; no mock receipt is written,
        // these synthetic hashes do not represent accepted payloads.
        var fullRows:[String:V2Row]=[:],heads:[String:V2Head]=[:],permits:[String:LegacyPermit]=[:]
        for _ in 0..<probeMembers {
            let head=V2Head(revision:999_999,pub:UUID(),sha:String(repeating:"f",count:64),bytes:probePlanLimit,privacy:7)
            let row=V2Row(id:UUID(),package:UUID(),inc:UUID(),floor:999_999,allowedPrivacy:7,head:head),key=pidKey(row.id)
            fullRows[key]=row;heads[key]=head;permits[key] = LegacyPermit(id:row.id,package:row.package,head:head)
        }
        let fullest=V2Authority(generation:UInt64.max,rows:fullRows)
        let widestAck=V2Ack(stamp:try fullest.stamp(),current:heads,sweepComplete:false)
        let grant=V2MigrationGrant(stamp:try V2Authority(epoch:fullest.epoch,generation:1,rows:fullRows).stamp(),sourceSHA:String(repeating:"a",count:64),permits:permits)
        try fullest.validate();try widestAck.validate();try grant.validate()
        let ad=try WidgetCodec.encoder().encode(fullest),kd=try WidgetCodec.encoder().encode(widestAck),gd=try WidgetCodec.encoder().encode(grant)
        try pass("59 full heads + metadata-only ACK + migration grant independently ≤64KiB canonical roundtrip",
                 try max(ad.count,kd.count,gd.count)<=probeMetadataLimit &&
                 WidgetCodec.decoder().decode(V2Authority.self,from:ad)==fullest &&
                 WidgetCodec.decoder().decode(V2Ack.self,from:kd)==widestAck &&
                 WidgetCodec.decoder().decode(V2MigrationGrant.self,from:gd)==grant)
        print("METRIC synthetic max-head metadata only authority=\(ad.count) ack=\(kd.count) grant=\(gd.count) members=\(probeMembers)")
    }
}
