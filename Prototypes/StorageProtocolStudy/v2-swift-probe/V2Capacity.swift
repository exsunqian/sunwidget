import Foundation
import Darwin
extension V2Checks {
    static func capacity(_ base:URL,fixture:URL)throws{
        let exact=fixture.appendingPathComponent("exact-wire-boundary")
        let plans=try (0..<3).map{try VF.fromFile(exact.appendingPathComponent("plan-\($0).json"))}
        let fourth=try VF.fromFile(fixture.appendingPathComponent("plan-3.json"))
        let p=try sandbox(base,"capacity"),h=ProbeHost(paths:p)
        try h.bootstrap(rows:Dictionary(uniqueKeysWithValues:(plans+[fourth]).map{(pidKey($0.row.id),$0.row)}))
        try h.vault.sendLegacy(VF.legacy(plans[0]));try h.vault.sendLegacy(VF.legacy(plans[1]))
        let third=try h.send(plans[2].row.id,data:plans[2].data)
        try pass("actual two v1 + one v2 legal exact4MiB plans fill raw12MiB",try h.vault.queueBytes()==probeQueueLimit)
        let original=try fileSHA(h.vault.planURL(plans[2].row.id),limit:probeEnvelopeLimit)
        try reject("fourth legitimate actual plan exceeds combined queue"){_=try h.send(fourth.row.id,data:fourth.data)}
        try pass("full combined queue retains original actual envelopes",try h.vault.queueBytes()==probeQueueLimit &&
                 fileSHA(h.vault.planURL(plans[2].row.id),limit:probeEnvelopeLimit)==original)
        var oneOver=plans[0].data;oneOver.append(32)
        try reject("actual product decoder 4MiB+1 rejected"){_=try WidgetCodec.decodePlan(oneOver)}
        let raw8=Data(repeating:32,count:8*1_048_576)
        let raw8Env=LocalBridgeEnvelope(instanceID:plans[0].row.id,revision:1,sha256:WidgetCodec.sha256(raw8),data:raw8,publicationID:plans[0].head.pub)
        try reject("8MiB raw experimental payload not allowed by actual product"){try raw8Env.validate()}
        let encoded=try WidgetCodec.encoder().encode(raw8Env)
        try pass("raw8MiB JSON/base64 envelope exceeds encoded8MiB cap",encoded.count>probeEnvelopeLimit)
        try reject("actual bounded writer refuses oversized encoded envelope"){try PDisk.write(encoded,p.root.appendingPathComponent("too-big-envelope"),limit:probeEnvelopeLimit)}
        try pass("exact 4MiB actual v2 envelope below encoded8MiB",try PDisk.size(h.vault.planURL(third.id))<probeEnvelopeLimit)
        let gate=p.root.appendingPathComponent("encoded-boundary");try PDisk.write(raw8,gate,limit:probeEnvelopeLimit)
        var over8=raw8;over8.append(1)
        try reject("encoded byte file 8MiB+1 refuses before write"){try PDisk.write(over8,gate,limit:probeEnvelopeLimit)}
        try pass("actual exact8MiB file-boundary bytes unchanged",try PDisk.read(gate,limit:probeEnvelopeLimit,exact:probeEnvelopeLimit)==raw8)
        let unknown=h.vault.v1.appendingPathComponent("unknown-item.json");try PDisk.write(Data("{} unknown".utf8),unknown,limit:128)
        try reject("unknown mock account fails closed rather than frees space"){_=try h.send(fourth.row.id,data:fourth.data)}
        try pass("unknown item actually preserved",try PDisk.exists(unknown))
        try PDisk.strictRemove(unknown)
        // Controlled synthetic reclamation is separate from any production
        // legacy deletion ACK. It only proves aggregate quota arithmetic.
        try PDisk.strictRemove(h.vault.planURL(plans[0].row.id,legacy:true))
        _=try h.send(fourth.row.id,data:fourth.data)
        try pass("real reclaimed synthetic legacy slot opens capacity",try h.vault.queueBytes()<=probeQueueLimit)
        let remaining=try PDisk.listed(h.vault.v1)+PDisk.listed(h.vault.v2)
        print("METRIC exact combined peak raw=\(probeQueueLimit) encoded remaining=\(try remaining.reduce(0){try $0+PDisk.size($1)})")
        let near=try (0..<4).map{try VF.fromFile(fixture.appendingPathComponent("plan-\($0).json"))}
        let n=try sandbox(base,"near-capacity"),nh=ProbeHost(paths:n)
        try nh.bootstrap(rows:Dictionary(uniqueKeysWithValues:near.map{(pidKey($0.row.id),$0.row)}))
        try nh.vault.sendLegacy(VF.legacy(near[0]));_=try nh.send(near[1].row.id,data:near[1].data);_=try nh.send(near[2].row.id,data:near[2].data)
        let nearRaw=try nh.vault.queueBytes()
        let fixtureNearRaw=near.prefix(3).reduce(0){$0+$1.data.count}
        try pass("three canonical actual near-cap RenderPlans queued",nearRaw==fixtureNearRaw && nearRaw>11*1_048_576 && nearRaw<=probeQueueLimit && nearRaw+near[3].data.count>probeQueueLimit)
        try reject("next canonical actual legitimate plan exceeds aggregate12MiB"){_=try nh.send(near[3].row.id,data:near[3].data)}
        print("METRIC near canonical aggregate raw=\(nearRaw) fourth total=\(nearRaw+near[3].data.count)")
        // Distinct actual valid exact-wire plans remapped to separately
        // authorized package/instance/pub IDs. No duplicate account trick.
        let cap=try sandbox(base,"cache-budget"),ch=ProbeHost(paths:cap),ce=ProbeExtension(paths:cap)
        let remap=try (0..<7).map{_ in try VF.remap(plans[0].data)}
        try ch.bootstrap(rows:Dictionary(uniqueKeysWithValues:remap.map{(pidKey($0.row.id),$0.row)}))
        for f in remap.prefix(6){let en=try ch.send(f.row.id,data:f.data);try require(ce.receive(en),"cache cap fixture receive")}
        let physical=try PDisk.listed(cap.cache).reduce(0){try $0+PDisk.size($1)}
        try pass("six actual legal exact4MiB plans fill physical and logical24MiB",try physical==probeCacheLimit && ce.read().rows.count==6)
        let next=try ch.send(remap[6].row.id,data:remap[6].data),indexSHA=try fileSHA(cap.index,limit:524_288)
        try reject("7th legitimate RenderPlan denied cache capacity before immutable write"){_=try ce.receive(next)}
        try pass("physical cache files/index unchanged after budget refusal",try fileSHA(cap.index,limit:524_288)==indexSHA && PDisk.listed(cap.cache).count==6)
        let regular=p.root.appendingPathComponent("regular"),link=p.root.appendingPathComponent("link"),fifo=p.root.appendingPathComponent("fifo")
        try PDisk.write(Data("sentinel".utf8),regular,limit:128)
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:regular)
        try require(fifo.path.withCString{Darwin.mkfifo($0,0o600)}==0,"fixture FIFO")
        try reject("actual product same-fd reader rejects symlink"){_=try PDisk.read(link,limit:128)}
        try reject("actual product same-fd reader rejects FIFO without block"){_=try PDisk.read(fifo,limit:128)}
        try pass("regular file exact length/contents and sentinel intact",try PDisk.read(regular,limit:128,exact:8)==Data("sentinel".utf8))
        try aliasCapacity(base,plans:plans)
    }
    // Use a genuine ancestor symlink plus doubled slash. This reproduces
    // the macOS temporary-root alias issue without assuming /var spelling.
    static func aliasCapacity(_ base:URL,plans:[FixturePlan])throws{
        let physical=base.appendingPathComponent("physical-parent"),alias=base.appendingPathComponent("alias-parent")
        try PDisk.dir(physical)
        try FileManager.default.createSymbolicLink(at:alias,withDestinationURL:physical)
        let aliasRoot=URL(fileURLWithPath:alias.path+"//lane-tests",isDirectory:true)
        let p=try sandbox(aliasRoot,"queue"),h=ProbeHost(paths:p)
        try h.bootstrap(rows:Dictionary(uniqueKeysWithValues:plans.map{(pidKey($0.row.id),$0.row)}))
        let a=plans[0],b=plans[1],id=a.row.id,k=pidKey(id)
        try h.vault.sendLegacy(VF.legacy(a));try h.vault.sendLegacy(VF.legacy(b));_=try h.send(id,data:a.data)
        let standardPaths=ProbePaths(root:physical.appendingPathComponent("lane-tests/queue")),standard=ProbeHost(paths:standardPaths)
        try pass("actual alias/double-slash two lanes same UUID both count toward12MiB; normalized root agrees",
                 try h.vault.queueBytes()==probeQueueLimit && standard.vault.queueBytes()==probeQueueLimit &&
                 PDisk.listed(h.vault.v1).count==2 && PDisk.listed(h.vault.v2).count==1)
        // Do not use host.send to replace: its legitimate stale cleanup
        // could remove the old item first and thereby evade quota replacement.
        let newA=try VF.plan(a.row,revision:a.head.revision+1,pad:probePlanLimit)
        let oldLegacy=try PDisk.read(h.vault.planURL(id,legacy:true),limit:probeEnvelopeLimit)
        let oldCurrent=try PDisk.read(h.vault.planURL(id),limit:probeEnvelopeLimit)
        try h.vault.sendLegacy(VF.legacy(newA));
        try pass("actual full-budget same-lane v1 replacement changes exact data, preserves v2 sibling",
                 try h.vault.queueBytes()==probeQueueLimit &&
                 PDisk.read(h.vault.planURL(id,legacy:true),limit:probeEnvelopeLimit) != oldLegacy &&
                 PDisk.read(h.vault.planURL(id),limit:probeEnvelopeLimit)==oldCurrent &&
                 PDisk.load(LocalBridgeEnvelope.self,standard.vault.planURL(id,legacy:true),limit:probeEnvelopeLimit).data==newA.data)
        let outcome=try h.change{$0[k]=newA.row}
        try require(outcome.localSaved && outcome.sharedPublished,"new authorized head")
        let authority=try h.read().desired
        let newEnvelope=V2Envelope(authority:authority,row:newA.row,head:newA.head,data:newA.data)
        let replacedLegacy=try PDisk.read(h.vault.planURL(id,legacy:true),limit:probeEnvelopeLimit)
        try h.vault.send(newEnvelope,authority:authority)
        try pass("actual full-budget same-lane v2 replacement changes exact data, preserves v1 sibling",
                 try h.vault.queueBytes()==probeQueueLimit &&
                 PDisk.read(h.vault.planURL(id),limit:probeEnvelopeLimit) != oldCurrent &&
                 PDisk.read(h.vault.planURL(id,legacy:true),limit:probeEnvelopeLimit)==replacedLegacy &&
                 standard.vault.envelope(id)==newEnvelope)
        try reject("v1-only UUID cannot borrow other lane quota to insert new v2 item"){
            let next=V2Envelope(authority:authority,row:b.row,head:b.head,data:b.data)
            try h.vault.send(next,authority:authority)
        }
        try pass("other lane add refusal preserves actual existing account bytes and no new account",
                 try h.vault.queueBytes()==probeQueueLimit && !PDisk.exists(h.vault.planURL(b.row.id)) &&
                 PDisk.read(h.vault.planURL(id,legacy:true),limit:probeEnvelopeLimit)==replacedLegacy &&
                 h.vault.envelope(id)==newEnvelope)
        // A second combined full queue has v2-only UUID0; a v1 item with
        // that same UUID cannot exclude its v2 sibling either.
        try PDisk.strictRemove(h.vault.planURL(id,legacy:true))
        try h.vault.sendLegacy(VF.legacy(plans[2]))
        try reject("v2-only UUID cannot borrow other lane quota to insert new v1 item"){
            try h.vault.sendLegacy(VF.legacy(newA))
        }
        try pass("v1 cross-lane add refusal leaves v2 actual current and exact12MiB intact",
                 try standard.vault.queueBytes()==probeQueueLimit && !PDisk.exists(h.vault.planURL(id,legacy:true)) &&
                 h.vault.envelope(id)==newEnvelope)
        // Same real regular directory in two spellings: allow safe atomic
        // publication; never allow the same destination leaf or other dir.
        let realAtomicDir=physical.appendingPathComponent("atomic"),aliasedAtomicDir=URL(fileURLWithPath:alias.path+"//atomic",isDirectory:true)
        try PDisk.dir(realAtomicDir)
        let result=realAtomicDir.appendingPathComponent("result"),temp=aliasedAtomicDir.appendingPathComponent(".known-stage")
        let content=Data("alias-safe".utf8)
        try PDisk.write(content,result,limit:128,temp:temp)
        try pass("atomic same-real-parent aliased staging succeeds and removes actual temp",try PDisk.read(result,limit:128)==content && !PDisk.exists(temp))
        try reject("same leaf presented through alias cannot be its own temporary destination"){
            try PDisk.write(Data("wrong".utf8),result,limit:128,temp:aliasedAtomicDir.appendingPathComponent("result"))
        }
        try reject("distinct actual directory cannot be a staging destination"){
            try PDisk.write(Data("wrong".utf8),result,limit:128,temp:physical.appendingPathComponent("other-stage"))
        }
        try pass("both rejected atomics preserve exact original bytes and no other temporary file",
                 try PDisk.read(result,limit:128)==content && !PDisk.exists(physical.appendingPathComponent("other-stage")))
    }
}
