import Foundation
extension V2Checks {
    static func churn(_ base:URL,cycles:Int=2049,noConsumer:Int=600)throws{
        try require(cycles>=2048 && noConsumer>=600 && noConsumer<cycles,"required lifecycle workload")
        let p=try sandbox(base,"lifecycle"),h=ProbeHost(paths:p),e=ProbeExtension(paths:p)
        var rows:[String:V2Row]=[:]
        let keep1=try VF.plan(VF.row(),revision:1),keep2=try VF.plan(VF.row(),revision:1)
        rows[pidKey(keep1.row.id)]=keep1.row;rows[pidKey(keep2.row.id)]=keep2.row
        for _ in 0..<56{let row=VF.row();rows[pidKey(row.id)]=row}
        try h.bootstrap(rows:rows)
        _=try e.receive(h.send(keep1.row.id,data:keep1.data));_=try e.receive(h.send(keep2.row.id,data:keep2.data))
        let cachedA=try e.read().rows[pidKey(keep1.row.id)]!.current.path(p),cachedB=try e.read().rows[pidKey(keep2.row.id)]!.current.path(p)
        let beforeConsumerIndex=try fileSHA(p.index,limit:524_288),start=Date()
        var peakMembers=58,peakAuthority=0,peakPlans=0,peakAck=0,peakCache=0,delayed:V2Envelope?
        for n in 0..<cycles{
            let f=try VF.plan(VF.row(),revision:1),key=pidKey(f.row.id)
            let add=try h.change{$0[key]=f.row}
            try require(add.localSaved && add.sharedPublished,"create authority \(n)")
            let en=try h.send(f.row.id,data:f.data)
            if n==0{delayed=en}
            let members=try h.read().desired.rows.count
            try require(members==59,"maximum live members")
            peakMembers=max(peakMembers,members);peakAuthority=max(peakAuthority,try PDisk.size(h.vault.authorityURL))
            peakPlans=max(peakPlans,try PDisk.listed(h.vault.v2).count)
            if n>=noConsumer{try require(e.receive(en),"actual received lifecycle payload \(n)")}
            let removed=try h.change{$0[key]=nil}
            try require(removed.localSaved && removed.sharedPublished,"delete authority \(n)")
            try h.cleanup()
            if n==noConsumer-1{
                try pass("first600 create/delete cycles executed with no consumer and exact untouched cache index",
                    try fileSHA(p.index,limit:524_288)==beforeConsumerIndex && e.read().rows.count==2)
            }
            if n>=noConsumer{
                try require(e.sweep(),"actual physical lifecycle sweep \(n)")
                var rejected=false;do{_=try e.receive(en)}catch{rejected=true}
                try require(rejected,"late removed current must reject after sweep")
                let local=try e.read(),ack=try h.vault.ack()!
                try require(local.rows.count==2 && local.garbage.isEmpty && local.pending==nil && ack.sweepComplete,"bounded receiver lifecycle")
                peakAck=max(peakAck,ack.current.count);peakCache=max(peakCache,try PDisk.listed(p.cache).count)
            }
            if (n+1)%256==0{print("PROGRESS actual lifecycle \(n+1)/\(cycles) elapsed=\(String(format:"%.1f",Date().timeIntervalSince(start)))s")}
        }
        try pass("actual lifecycle >2048 fresh UUID removals without terminal growth",try h.read().desired.rows.count==58 &&
            h.read().desired.generation==UInt64(1+2*cycles) && peakMembers==59 && peakAuthority<=probeMetadataLimit && peakPlans<=59)
        try pass("actual late earliest offline payload still rejected",{
            do{_=try e.receive(delayed!);return false}catch{return true}
        }())
        try pass("both unrelated valid actual files byte-identical after all cycles",try e.display(keep1.row.id)==keep1.data &&
            e.display(keep2.row.id)==keep2.data && PDisk.read(cachedA,limit:probePlanLimit)==keep1.data && PDisk.read(cachedB,limit:probePlanLimit)==keep2.data)
        try pass("last exact full sweep/ACK has no accumulated cache or garbage",try e.sweep() && e.read().rows.count==2 &&
            e.read().garbage.isEmpty && h.vault.ack()?.stamp==h.read().desired.stamp() && h.vault.ack()?.sweepComplete==true)
        print("METRIC lifecycle cycles=\(cycles) noConsumer=\(noConsumer) peakLive=\(peakMembers) peakAuthorityBytes=\(peakAuthority) peakPlanAccounts=\(peakPlans) peakAckRows=\(peakAck) postSweepCacheFiles=\(peakCache) finalHostBytes=\(try PDisk.size(p.state)) finalAuthorityBytes=\(try PDisk.size(h.vault.authorityURL)) wall=\(String(format:"%.2f",Date().timeIntervalSince(start)))s")
    }
}
