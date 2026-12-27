import Foundation
import Darwin
extension V2Checks {
    static func privacy(_ base:URL)throws{
        let p=try sandbox(base,"privacy"),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        let f=try VF.plan(VF.row(),revision:1,privacy:7),id=f.row.id,k=pidKey(id)
        try h.bootstrap(rows:[k:f.row])
        let old=try h.send(id,data:f.data)
        try pass("actual work+salary+weather private plan class verified",try e.receive(old) && privacyMask(WidgetCodec.decodePlan(f.data))==7)
        let oldPath=try e.read().rows[k]!.current.path(p),before=try fileSHA(p.state)
        try reject("same-inc permission shrink invalid even if head nil"){_=try h.change{r in r[k]?.allowedPrivacy=5;r[k]?.head=nil}}
        try pass("invalid privacy reduction leaves durable bytes",try fileSHA(p.state)==before)
        let planFile=h.vault.planURL(id),planBefore=try fileSHA(planFile,limit:probeEnvelopeLimit)
        let sharedBefore=try PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit)
        let pending=try h.revokePrivacy(id,retaining:5,access:.init(read:true,write:false))
        try pass("local privacy intent committed while failed share honestly pending",pending.localSaved && !pending.sharedPublished)
        try reject("local-only privacy revocation blocks host actively re-sending old head"){_=try h.send(id,data:f.data)}
        try reject("local-only privacy revocation blocks host stale shared cleanup"){try h.cleanup()}
        try pass("pending share leaves old actual plan+shared authority unmodified with no fake clear",
          try fileSHA(planFile,limit:probeEnvelopeLimit)==planBefore && PDisk.read(h.vault.authorityURL,limit:probeMetadataLimit)==sharedBefore)
        try pass("old current remains before actual authorized share, no fake clearance",try PDisk.exists(oldPath) && e.display(id)==f.data)
        try h.resume()
        try pass("salary opt-out retaining work+location rotates inc & hides old",try h.read().desired.rows[k]?.inc != f.row.inc &&
            h.read().desired.rows[k]?.allowedPrivacy==5 && e.display(id)==nil)
        try reject("old salary plan cannot return with other privacy retained"){_=try e.receive(old)}
        try pass("actual sensitive current physical clearance & exact sweep ACK",try e.sweep() && !PDisk.exists(oldPath) && h.vault.ack()?.sweepComplete==true)
        let retained=try VF.plan(h.read().desired.rows[k]!,revision:1,privacy:5)
        _=try h.change{$0[k]=retained.row};let ret=try h.send(id,data:retained.data);_=try e.receive(ret)
        let retainedPath=try e.read().rows[k]!.current.path(p)
        _=try h.revokePrivacy(id,retaining:1)
        try pass("location opt-out retaining work rotates inc & blocks prior",try h.read().desired.rows[k]?.inc != retained.row.inc && e.display(id)==nil)
        try pass("removed location old actual payload physically swept",try e.sweep() && !PDisk.exists(retainedPath))
        let work=try VF.plan(h.read().desired.rows[k]!,revision:1,privacy:1)
        _=try h.change{$0[k]=work.row};let last=try h.send(id,data:work.data)
        try pass("allowed actual work-only plan functions with no sensitive prior",try e.receive(last) && e.display(id)==work.data && e.read().rows[k]?.previous==nil)
        let ambiguous=try h.change(access:.init(read:true,write:true,writeThenError:true)){$0[k]?.head=nil}
        let actual=try h.vault.authority()?.stamp(),local=try h.read().desired.stamp()
        try pass("atomic share then ambiguous error resolved by exact reread",ambiguous.localSaved && ambiguous.sharedPublished && actual==local)
    }
    static func seeded(_ base:URL,_ name:String,accepted:Bool)throws->(ProbePaths,FixturePlan,V2Envelope){
        let p=try sandbox(base,name),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        let f=try VF.plan(VF.row(),revision:1)
        try h.bootstrap(rows:[pidKey(f.row.id):f.row])
        let en=try h.send(f.row.id,data:f.data)
        if accepted{try require(e.receive(en),"initial accepted fixture")}
        return(p,f,en)
    }
    static func crashes(_ base:URL)throws{
        // Kill the actual child process, reopen its same files with the
        // original or updated authority. No catch-only mock crash.
        for stage in ["hostAfterSave","hostAfterAuthority"]{
            let (p,f,_)=try seeded(base,stage,accepted:true),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
            let ref=try e.read().rows[pidKey(f.row.id)]!.current
            try runCrash(["host-delete",p.root.path,f.row.id.uuidString,stage])
            try pass("child died at "+stage+" with durable local deletion",try h.read().desired.rows[pidKey(f.row.id)]==nil)
            let v=try e.display(f.row.id)
            if stage=="hostAfterSave"{try pass("host-local-only pending preserves old authorized view",v==f.data)}
            else{try pass("actual shared publication bars old view before host marker",v==nil)}
            try h.resume()
            try pass("restart exact authority and real sweep clears old payload",try e.sweep() && e.display(f.row.id)==nil && !PDisk.exists(ref.path(p)) &&
                h.vault.ack()?.stamp==h.read().desired.stamp())
        }
        for stage in ["receiveAfterPending","receiveMidTemp","receiveAfterFile","receiveAfterIndex"]{
            let (p,f,_)=try seeded(base,stage,accepted:false),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
            try runCrash(["receive",p.root.path,f.row.id.uuidString,stage])
            try pass("child died at "+stage+" without fake receipt",try h.vault.ack()==nil)
            if stage=="receiveMidTemp"{
                let pending=try e.read().pending!
                let actual=try PDisk.size(pending.tempPath(p))
                try pass("mid-temp real partial file recorded by durable exact pending ref",actual>0 && actual<f.data.count)
            }
            try pass("crashed receive restarts using exact issued head",try e.receiveAccount(f.row.id) && e.display(f.row.id)==f.data)
            let fileCount=try PDisk.listed(p.cache).filter{$0.lastPathComponent.hasPrefix("plan-") || $0.lastPathComponent.hasPrefix(".staged-")}.count
            try pass("restart removes known staging temp/orphan, one actual current",fileCount==1 && (try e.read()).pending==nil)
        }
        for stage in ["authorityAfterIndexBeforeAnchor","sweepAfterAuthority","sweepAfterIndex","sweepAfterFiles"]{
            let (p,f,_)=try seeded(base,stage,accepted:true),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
            let ref=try e.read().rows[pidKey(f.row.id)]!.current
            _=try h.change{$0[pidKey(f.row.id)]=nil}
            let stamp=try h.read().desired.stamp()
            try runCrash(["sweep",p.root.path,stage])
            try pass("sweep crash "+stage+" no new full clearance ACK",try h.vault.ack()?.stamp != stamp)
            try pass("verified newer authority after crash bars revoked display",try e.display(f.row.id)==nil)
            try pass("idempotent strict sweep after restart actually removes and ACKs",try e.sweep() && !PDisk.exists(ref.path(p)) &&
                h.vault.ack()?.stamp==stamp && h.vault.ack()?.sweepComplete==true)
        }
        let (p,f,en)=try seeded(base,"blocked-clean",accepted:true),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        let ref=try e.read().rows[pidKey(f.row.id)]!.current
        let sentinel=p.root.appendingPathComponent("unrelated-sensitive-sentinel");try PDisk.write(Data("preserve".utf8),sentinel,limit:128)
        try PDisk.strictRemove(ref.path(p));try FileManager.default.createSymbolicLink(at:ref.path(p),withDestinationURL:sentinel)
        _=try h.change{$0[pidKey(f.row.id)]=nil}
        let stamp=try h.read().desired.stamp()
        try reject("nonregular blocker during strict physical sweep no ACK"){_=try e.sweep()}
        try pass("blocked object and unrelated underlying sentinel preserved",try PDisk.exists(ref.path(p)) && PDisk.read(sentinel,limit:128)==Data("preserve".utf8) &&
            h.vault.ack()?.stamp != stamp)
        try FileManager.default.removeItem(at:ref.path(p)) // remove synthetic link only
        try pass("strict cleanup retry physically absent and current ACK",try e.sweep() && !PDisk.exists(ref.path(p)) && h.vault.ack()?.stamp==stamp)
        try reject("late removed old whole plan remains blocked"){_=try e.receive(en)}
        // True cross-process host/extension independence: hold extension
        // lock after immutable payload write, delete in host process, resume.
        let (race,r,_)=try seeded(base,"actual-race",accepted:false),rh=ProbeHost(paths:race),re=ProbeExtension(paths:race)
        let proc=try child(["receive-gate",race.root.path,r.row.id.uuidString])
        try waitReady(race.root.appendingPathComponent("child-ready"))
        _=try rh.change{$0[pidKey(r.row.id)]=nil}
        try PDisk.write(Data("resume".utf8),race.root.appendingPathComponent("child-release"),limit:128)
        proc.waitUntilExit()
        try pass("concurrent receiver final-read refused revoked plan, no ACK",proc.terminationStatus==0 && (try rh.vault.ack())==nil)
        try pass("late immutable write never becomes effective display then strictly swept",try re.display(r.row.id)==nil && re.sweep() &&
            PDisk.listed(race.cache).filter{$0.lastPathComponent.hasPrefix("plan-")}.isEmpty)
    }
    static func locks(_ base:URL)throws{
        let p=try sandbox(base,"locks"),counter=p.root.appendingPathComponent("counter")
        try PDisk.write(Data("0".utf8),counter,limit:256)
        let a=try child(["hold-lock",p.root.path,"host"])
        try waitReady(p.root.appendingPathComponent("lock-ready"))
        var old=stat();try require(p.hlock.path.withCString{Darwin.lstat($0,&old)}==0,"lock inode")
        try pass("actual second process flock cannot enter held host lock",try PLock.unavailable(p.hlock))
        let extIndependent=try PLock.with(p.elock){true}
        try pass("different host/extension stable locks not a shared cross-sandbox lock",extIndependent)
        a.terminate();a.waitUntilExit()
        var after=stat();try require(p.hlock.path.withCString{Darwin.lstat($0,&after)}==0,"lock inode after kill")
        try pass("abnormal process exit releases actual flock without replacement inode",old.st_ino==after.st_ino && (try !PLock.unavailable(p.hlock)))
        let b=try child(["increment",p.root.path,"40"]),c=try child(["increment",p.root.path,"40"])
        b.waitUntilExit();c.waitUntilExit()
        try pass("two actual concurrent processes serialize eighty real atomic counter writes",b.terminationStatus==0 && c.terminationStatus==0 &&
            (try String(decoding:PDisk.read(counter,limit:256),as:UTF8.self))=="80")
        DispatchQueue.concurrentPerform(iterations:24){_ in
            try! PLock.with(p.hlock){
                let n=Int(String(decoding:try PDisk.read(counter,limit:256),as:UTF8.self))!
                try PDisk.write(Data(String(n+1).utf8),counter,limit:256)
            }
        }
        try pass("actual same-process concurrent opens serialize distinct flock FDs",try String(decoding:PDisk.read(counter,limit:256),as:UTF8.self)=="104")
    }
    static func main()throws{
        let args=Array(CommandLine.arguments.dropFirst())
        do{
            if args.first=="child"{try childMode(Array(args.dropFirst()));return}
            guard args.count>=2 else{throw ProbeError.rejected("usage base mode [capacity-fixture]")}
            let base=URL(fileURLWithPath:args[0],isDirectory:true);try PDisk.dir(base)
            switch args[1]{
            case "basic":try basic(base);try privacy(base);try locks(base)
            case "crash":try crashes(base)
            case "migration":try migration(base);try migrationCrashes(base)
            case "capacity":
                guard args.count>=3 else{throw ProbeError.rejected("capacity requires synthetic fixture path")}
                try capacity(base,fixture:URL(fileURLWithPath:args[2],isDirectory:true))
            case "lifecycle":try churn(base)
            default:throw ProbeError.rejected("unknown suite")
            }
            print("PASS TOTAL \(count) mode=\(args[1])")
        }catch{FileHandle.standardError.write(Data(("FAIL "+error.localizedDescription+"\n").utf8));exit(1)}
    }
}
