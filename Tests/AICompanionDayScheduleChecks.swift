import Foundation

@main struct AICompanionDayScheduleChecks {
    static func main() throws {
        typealias P=AICompanionDayPolicy
        func span(_ a:Int,_ b:Int)->P.Shift{.init(start:a,end:b)}
        let winter=[span(510,690),span(810,1020)]
        let summer=[span(510,690),span(840,1050)]
        for (day,previous,shifts) in [("2027-01-04","2027-01-03",winter),("2027-06-08","2027-06-07",summer)] {
            for seed in 0..<100 {
                let p=try P(day:day,previousDay:previous,shifts:shifts,seed:String(seed))
                let spans=p.spans()
                precondition(spans.first?.start==0 && spans.last?.end==86400)
                precondition(zip(spans,spans.dropFirst()).allSatisfy{$0.0.end==$0.1.start})
                precondition(spans==p.spans())
                var consumed=Set<String>(),seen=Set<String>()
                for m in 0..<1440 {
                    let sec=m*60
                    let c=p.choose(second:sec,spans:spans,consumed:consumed,observedSleepBoundary:m==1410)
                    if let id=c.action {seen.insert(id)}
                    if c.mode=="once",let key=c.key {precondition(!consumed.contains(key));consumed.insert(key)}
                    if m==600 {
                        let pay=p.choose(second:sec,spans:spans,domain:.salary,salaryEvent:"fixture-accrual",actualAccrual:true)
                        precondition(pay.action=="10");seen.insert("10")
                    }
                    precondition((p.nextBoundary(second:sec,spans:spans) ?? 0)>sec)
                }
                precondition(seen==P.all,"Coverage failed: \(day) seed \(seed)")
            }
        }
        let p=try P(day:"2027-01-04",previousDay:"2027-01-03",shifts:winter,seed:"fixture")
        let s=p.spans()
        precondition(p.choose(second:120*60,spans:s,observedSleepBoundary:true).action=="20")
        let e=p.choose(second:1410*60,spans:s,observedSleepBoundary:true)
        precondition(e.action=="19" && e.nextAction=="20")
        precondition(p.choose(second:1410*60,spans:s,consumed:[e.key!],observedSleepBoundary:true).action=="20")
        precondition(p.choose(second:990*60,spans:s,domain:.countdown).action=="11")
        precondition(p.choose(second:990*60,spans:s,domain:.salary,salaryEvent:"fixture",actualAccrual:true).action=="10")
        // A genuine rest day (weekend or official holiday) has no work, wage,
        // countdown, or off-work celebration even when the user has a salary.
        for (day,previous) in [("2027-01-01","2026-12-31"),("2027-01-02","2027-01-01")] {
            for seed in 0..<50 {
                let rest=try P(day:day,previousDay:previous,shifts:[],seed:String(seed))
                let spans=rest.spans()
                precondition(spans.first?.start==0 && spans.last?.end==86400)
                precondition(zip(spans,spans.dropFirst()).allSatisfy{$0.0.end==$0.1.start})
                var seen=Set<String>(),consumed=Set<String>()
                for minute in 0..<1440 {
                    let sec=minute*60
                    let c=rest.choose(second:sec,spans:spans,consumed:consumed,observedSleepBoundary:minute==1410)
                    precondition(c.action != nil)
                    if let id=c.action{seen.insert(id)}
                    if c.mode=="once",let key=c.key{consumed.insert(key)}
                    precondition(!["01","03","04","05","06","07","10","11","12"].contains(c.action!))
                    precondition(rest.choose(second:sec,spans:spans,domain:.countdown).action==nil)
                    precondition(rest.choose(second:sec,spans:spans,domain:.salary,salaryEvent:"test",actualAccrual:true).action==nil)
                    if minute<510 || minute>1410 {precondition(c.action=="20")}
                }
                precondition(seen==Set(["02","08","09","13","14","15","16","17","18","19","20"]))
            }
        }
        // Weekend makeup work is represented by actual effective shifts, not
        // weekday assumptions. Late shift keeps work active past bedtime.
        let makeup=try P(day:"2027-01-02",previousDay:"2027-01-01",shifts:winter,seed:"makeup")
        precondition(makeup.choose(second:540*60,spans:makeup.spans()).phase=="work")
        let late=try P(day:"2027-01-04",previousDay:"2027-01-03",shifts:[span(510,690),span(810,1430)],seed:"late")
        let ls=late.spans()
        precondition(late.choose(second:1410*60,spans:ls).phase=="countdown")
        precondition(late.choose(second:1430*60,spans:ls,observedSleepBoundary:true).action=="19")
        let unknown=try P(day:"2028-01-01",previousDay:"2027-12-31",shifts:nil,seed:"fixture")
        precondition(unknown.spans().allSatisfy{$0.choice.action==nil})
        print("AICompanionDayPolicy 300 full-day coverage simulations plus makeup/late-shift checks passed")
    }
}
