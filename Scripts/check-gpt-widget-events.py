"""Host-side synthetic regression for actual Widget event planner.

macOS: python3 Scripts/check-gpt-widget-events.py
Uses a disposable temporary executable and the exact pure Swift helper text
from Widget/HostWidget.swift; real WorkCalendar, WorkReadout and AI day policy.
No application build, installation, context secrets or actual work/pay data.
"""
from pathlib import Path
import subprocess
import tempfile


def main():
    root = Path(__file__).resolve().parents[1]
    source = (root / "Widget/HostWidget.swift").read_text(encoding="utf-8")
    helper = source[source.index("private enum GPTWidgetEventSchedule"):source.index("struct HostTimelineProvider:AppIntentTimelineProvider")]
    # The isolated helper only needs the NativeRenderer environment value and
    # the existing SHA syntax gate, not UI types or any real assets.
    prefix = r"""
import Foundation
struct GPTDayNativeEvent:Equatable,Sendable {let id:String,key:String,anchor:Date,expires:Date}
enum WidgetCodec {static func validSHA(_ v:String)->Bool{v.utf8.count==64 && v.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)}}}
"""
    tests = r"""
private var passed=0
private func check(_ value:@autoclosure()->Bool,_ label:String){precondition(value(),label);passed += 1;print("PASS",label)}
let day=try! CivilDay(2027,1,4), start=day.midnight
func at(_ min:Int,_ sec:Int=0)->Date{start.addingTimeInterval(Double(min*60+sec))}
let uuid=UUID(), sha=String(repeating:"a",count:64)
// Strictly invented work day and allocation values to exercise estimate arithmetic.
let shifts=[LocalWorkSegment(start:510,end:690), LocalWorkSegment(start:810,end:1020)]
let payments=[WorkPaySegment(start:510,end:690,amount:"180",isOvertime:false),WorkPaySegment(start:810,end:1020,amount:"210",isOvertime:false)]
let readout=WorkReadout(start:day.description,days:[WorkCacheDay(date:day.description,shifts:shifts,dailyEstimate:"390",monthBefore:"0",paySegments:payments)],salaryEnabled:true)
try! readout.validate(needsPay:true)
let (p,_)=try! AICompanionDayPolicy.from(readout:readout,now:start,componentID:uuid,role:"gptDragon",available:AICompanionDayPolicy.all)
func cues(_ policy:AICompanionDayPolicy,after:Date)->[GPTDayNativeEvent]{GPTWidgetEventSchedule.planned(policy:policy,spans:policy.spans(),start:start,after:after,horizon:at(1440))}
let all=cues(p,after:start), e=Dictionary(uniqueKeysWithValues:all.map{($0.id,$0)})
check(Set(e.keys)==Set(["01","12","18","19"]),"ordinary working day four lifecycle cues")
check(e["01"]!.anchor==at(495) && e["12"]!.anchor==at(1020),"01 first-start minus15 and 12 final end")
check(e["18"]!.anchor==at(1405) && e["19"]!.anchor==at(1410),"usual bedtime and yawn")
check(abs(e["19"]!.expires.timeIntervalSince(e["19"]!.anchor)-3.4)<0.001,"sleep expiration native duration")
check(cues(p,after:at(495)).allSatisfy{$0.id != "01"},"no prior/equal start replay")
check(cues(p,after:at(1410)).isEmpty,"cold bedtime starts steady20")
let rest=try! AICompanionDayPolicy(day:day.description,previousDay:"2027-01-03",shifts:[],seed:"qa")
check(Set(cues(rest,after:start).map(\.id))==Set(["18","19"]),"real rest day no work cues")
let unknown=try! AICompanionDayPolicy(day:day.description,previousDay:"2027-01-03",shifts:nil,seed:"qa")
check(cues(unknown,after:start).isEmpty,"unknown schedule no cue")
let late=try! AICompanionDayPolicy(day:day.description,previousDay:"2027-01-03",shifts:[.init(start:510,end:1430)],seed:"qa")
let lateEvents=cues(late,after:start)
check(lateEvents.first(where:{$0.id=="19"})?.anchor==at(1430),"real late overtime ends 23:50 then 19 true transition")
check(!lateEvents.contains(where:{$0.id=="18"}) && !cues(late,after:at(1430)).contains(where:{$0.id=="19"}),"no yawn while working/no late sleep cold replay")
let early=try! AICompanionDayPolicy(day:day.description,previousDay:"2027-01-03",shifts:[.init(start:5,end:120)],seed:"qa")
check(cues(early,after:start.addingTimeInterval(-1)).first(where:{$0.id=="01"})?.anchor==start,"early first shift prework clamps at midnight when policy accepts")
check(!cues(early,after:start).contains(where:{$0.id=="01"}),"midnight cue never replayed cold")
let noSleep=try! AICompanionDayPolicy(day:day.description,previousDay:"2027-01-03",shifts:[],seed:"qa",available:AICompanionDayPolicy.all.subtracting(["20"]))
check(!cues(noSleep,after:start).contains(where:{$0.id=="19"}),"19 requires 20")
check(p.choose(second:1020*60,spans:p.spans()).action=="12" && p.choose(second:1022*60,spans:p.spans()).action != "12","12 grace expires at actual end+2min")
private func pay(_ now:Date,_ previous:GPTWidgetEventSchedule.SalaryObservation?,_ r:WorkReadout=readout,_ pub:UUID=uuid,_ rev:Int=1,_ hash:String=sha)->(GPTWidgetEventSchedule.SalaryObservation?,GPTDayNativeEvent?){
    GPTWidgetEventSchedule.salary(readout:r,now:now,publication:pub,revision:rev,receiptSHA:hash,previous:previous)
}
private let a=pay(at(520),nil), b=pay(at(535),a.0)
check(a.0 != nil && a.1==nil,"cold positive balance no salary cue")
check(b.1?.id=="10" && b.1?.anchor==at(535),"observed actual estimated increment same segment")
check(b.1?.key=="2027-01-04:salary:510-690:35","salary key real date/segment/bucket")
private let dupe=pay(at(535,4),b.0)
check(dupe.1==nil,"observation bucket dedupe")
private let next=pay(at(550),dupe.0)
check(next.1?.id=="10","next actual positive bucket")
check(pay(at(521),a.0,readout,UUID()).1==nil,"new publication resets baseline")
check(pay(at(521),a.0,readout,uuid,2).1==nil,"changed revision no coin")
check(pay(at(521),a.0,readout,uuid,1,String(repeating:"b",count:64)).1==nil,"changed receipt no coin")
check(pay(at(550),a.0).1==nil,"unobserved gap no coin")
check(pay(at(735),a.0).0==nil && pay(at(735),a.0).1==nil,"unpaid break no coin")
check(pay(at(820),a.0).1==nil,"crossing payment segment no coin")
check(pay(at(519),a.0).0==a.0 && pay(at(519),a.0).1==nil,"clock rollback preserves baseline")
check(pay(at(520),a.0).1==nil,"equal time and estimate no coin")
let disabled=WorkReadout(start:day.description,days:[WorkCacheDay(date:day.description,shifts:shifts,dailyEstimate:nil)],salaryEnabled:false)
check(pay(at(521),a.0,disabled).0==nil,"disabled salary clears observation")
let zero=WorkReadout(start:day.description,days:[WorkCacheDay(date:day.description,shifts:shifts,dailyEstimate:"210",monthBefore:"0",paySegments:[WorkPaySegment(start:510,end:690,amount:"0",isOvertime:false),payments[1]])],salaryEnabled:true)
check(pay(at(521),a.0,zero).0==nil,"zero allocation no coin")
let old=WorkReadout(start:day.description,days:[WorkCacheDay(date:day.description,shifts:shifts,dailyEstimate:"390")],salaryEnabled:true)
check(pay(at(521),a.0,old).0==nil,"legacy missing true pay segment no cue")
let firstReservation=GPTWidgetEventSchedule.reserveSalary(b.1!,component:uuid,now:at(535),previouslyEmitted:[:])!
check(firstReservation.count==1,"separate emitted ledger reserves actual key")
private let newBaseline=pay(at(536),nil,readout,UUID(),2)
private let switched=pay(at(538),newBaseline.0,readout,newBaseline.0!.publication,2)
check(switched.1 != nil && GPTWidgetEventSchedule.reserveSalary(switched.1!,component:uuid,now:at(538),previouslyEmitted:firstReservation)==nil,"role/revision/observation reset cannot repeat same component bucket")
check(GPTWidgetEventSchedule.reserveSalary(next.1!,component:uuid,now:at(550),previouslyEmitted:firstReservation)?.count==2,"separate emitted dedupe permits next actual bucket")
check(GPTWidgetEventSchedule.reserveSalary(b.1!,component:UUID(),now:at(535),previouslyEmitted:firstReservation)?.count==2,"another component independent")
let full=Dictionary(uniqueKeysWithValues:(0..<4096).map{(String($0),at(535))})
check(GPTWidgetEventSchedule.reserveSalary(b.1!,component:uuid,now:at(535),previouslyEmitted:full)==nil,"bounded ledger full skips instead of evicting fresh keys")
print("ALL",passed,"WIDGET REAL BOUNDARY AND DEDUPE CHECKS PASSED")
"""
    with tempfile.TemporaryDirectory(prefix="sunwidget-gpt-events-") as temp:
        temp = Path(temp)
        main = temp / "main.swift"
        main.write_text(prefix + helper + tests, encoding="utf-8")
        subprocess.run(["xcrun", "swiftc", "-swift-version", "5",
                        str(root / "Prototypes/WorkdayDomain/WorkCalendar.swift"),
                        str(root / "Shared/WorkdayBridge.swift"),
                        str(root / "Shared/AICompanionDaySchedule.swift"),
                        str(main), "-o", str(temp / "event-tests")], check=True)
        subprocess.run([str(temp / "event-tests")], check=True)


if __name__ == "__main__":
    main()
