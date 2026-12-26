import Foundation

@main struct WorkCalendarChecks{
    static var passed=0,failed=0
    static func expect(_ message:String,_ expr:@autoclosure ()throws->Bool){
        do{guard try expr() else{failed+=1;print("FAIL \(message)");return};passed+=1}
        catch{failed+=1;print("FAIL \(message): \(error)")}
    }
    static func rejects(_ message:String,_ body:()throws->Void){do{try body();failed+=1;print("FAIL accepted \(message)")}catch{passed+=1}}
    static func time(_ s:String)->Date{ISO8601DateFormatter().date(from:s)!}
    static func main()throws{
        // Synthetic examples, not a real employee's schedule or payroll.
        let standard=try ShiftSeason(month:1,day:1,segments:[Shift(540,720),Shift(780,1080)])
        let config=try WorkPolicy(weekdays:[1,2,3,4,5],seasons:[standard])
        let e=try WorkCalendarEngine(policy:config), pay=try MonthlyPay(cny:"12000")
        func snap(_ stamp:String)throws->WorkSnapshot{try e.evaluate(at:time(stamp),pay:pay)}
        let monthlyCounts=[[21,16,22,21,19,21,23,21,22,18,21,23],[21,15,23,21,19,21,22,22,22,17,22,23]]
        for y in 2026...2027{
            for m in 1...12{
                let first=try CivilDay(y,m,1)
                let c=CivilDay.calendar,interval=c.dateInterval(of:.month,for:first.midnight)!
                let monthEnd=interval.end.addingTimeInterval(-1)
                let last=try e.evaluate(at:monthEnd,pay:pay)
                expect("monthly workdays \(y)-\(m)",last.workdaysInMonth==monthlyCounts[y-2026][m-1])
                expect("end-of-month exact nominal total \(y)-\(m)",last.earnings?.monthToDate==pay.amount)
            }
        }
        for (d,kind) in [(try CivilDay(2026,2,14),DayReason.officialMakeup),(try CivilDay(2027,1,31),.officialMakeup),(try CivilDay(2026,2,16),.officialRest),(try CivilDay(2027,2,8),.officialRest)]{expect("official classification \(d)",e.reason(on:d)==kind)}
        for (stamp,phase,elapsed) in [("2026-04-15T00:59:59Z",WorkPhase.beforeWork,0),("2026-04-15T01:00:00Z",.working,0),("2026-04-15T04:00:00Z",.onBreak,10800),("2026-04-15T04:59:59Z",.onBreak,10800),("2026-04-15T05:00:00Z",.working,10800),("2026-04-15T10:00:00Z",.afterWork,28800)]{
            let x=try snap(stamp)
            expect("segment state/seconds \(stamp)",x.phase==phase && x.elapsedSeconds==elapsed && x.scheduledSeconds==28800 && x.nextChange!>time(stamp))
        }
        let before=try snap("2026-04-15T00:00:00Z"), lunch=try snap("2026-04-15T04:30:00Z"), done=try snap("2026-04-15T10:00:00Z")
        expect("next start and end framed in Shanghai",before.nextWorkingStart==time("2026-04-15T01:00:00Z") && before.endOfShift==time("2026-04-15T10:00:00Z"))
        expect("off-duty countdown includes lunch but earnings do not",lunch.secondsUntilOffDuty==19800 && lunch.earnings.map{Earnings.roundedCNY($0.today)}==Decimal(string:"214.29"))
        expect("daily estimate rounds only for display",done.earnings.map{Earnings.roundedCNY($0.today)}==Decimal(string:"571.43") && done.secondsUntilOffDuty==0)
        expect("next change after completion is midnight",done.nextChange==time("2026-04-15T16:00:00Z"))
        let hol=try snap("2026-04-05T04:30:00Z")
        expect("rest neither accrues today nor erases prior work",hol.phase == .dayOff && hol.earnings?.today==0 && (hol.earnings?.monthToDate ?? 0)>0 && hol.earnings?.perWorkMinute==nil && hol.endOfShift==nil)
        let empty=try e.evaluate(at:time("2026-04-15T02:00:00Z"))
        expect("missing salary is distinct from 0",empty.earnings==nil && empty.phase == .working)
        expect("explicit zero salary is valid",try e.evaluate(at:time("2026-04-15T02:00:00Z"),pay:MonthlyPay(cny:"0.00")).earnings?.today==0)
        let override=CalendarOverride(try CivilDay(2026,4,15),working:false)
        let edited=try WorkCalendarEngine(policy:config,overrides:[override])
        let overridden=try edited.evaluate(at:time("2026-04-15T04:30:00Z"),pay:pay)
        expect("one day leave updates denominator and day",overridden.workdaysInMonth==20 && overridden.reason == .manualRest && overridden.earnings?.today==0)
        let customHoliday=try WorkCalendarEngine(policy:config,overrides:[CalendarOverride(CivilDay(2026,5,1),working:true)])
        expect("explicit working override beats published holiday",try customHoliday.reason(on:CivilDay(2026,5,1)) == .manualWork)
        let unknownOverride=try WorkCalendarEngine(policy:config,overrides:[CalendarOverride(CivilDay(2028,1,3),working:true)])
        let unknown=try unknownOverride.evaluate(at:time("2028-01-03T04:00:00Z"),pay:pay)
        expect("unknown year never guesses even with one marked day",unknown.earnings==nil && unknown.phase == .unknown && unknown.workdaysInMonth==nil && unknown.elapsedSeconds==nil)
        let noWork=try WorkCalendarEngine(policy:config,overrides:(1...30).map{CalendarOverride(try CivilDay(2026,4,$0),working:false)})
        let zeroDays=try noWork.evaluate(at:time("2026-04-30T10:00:00Z"),pay:pay)
        expect("zero denominator yields no invented rate",zeroDays.workdaysInMonth==0 && zeroDays.earnings==nil && zeroDays.nextWorkingStart != nil)
        let after=try snap("2027-12-31T15:59:59Z")
        expect("no next opening is invented beyond covered year",after.nextWorkingStart==nil && after.date.description=="2027-12-31")
        let cross=try snap("2026-12-31T16:01:00Z")
        expect("work-region civil year is independent of device timezone",cross.date.description=="2027-01-01" && cross.reason == .officialRest)
        let short=try ShiftSeason(month:6,day:15,segments:[Shift(600,840)]), longer=try ShiftSeason(month:11,day:4,segments:[Shift(420,960)])
        let seasonal=try WorkCalendarEngine(policy:WorkPolicy(weekdays:[1,2,3,4,5],seasons:[longer,short]))
        for (ts,seconds) in [("2026-06-12T07:00:00Z",32400),("2026-06-15T07:00:00Z",14400),("2026-11-04T07:00:00Z",32400),("2027-01-04T07:00:00Z",32400)]{
            expect("recurring season switch incl wrapped year \(ts)",try seasonal.evaluate(at:time(ts)).scheduledSeconds==seconds)
        }
        for raw in ["","-1","+2","12..3","2.","2.345","1e4","Nan","１２"," 23","10000000000","1,234"]{rejects("invalid decimal \(raw)"){_=try MonthlyPay(cny:raw)}}
        expect("one decimal and integer cents preserve value",try MonthlyPay(cny:"12.3").amount==Decimal(string:"12.30"))
        rejects("duplicate overrides"){_=try WorkCalendarEngine(policy:config,overrides:[override,override])}
        rejects("invalid civil date"){_=try CivilDay(2027,2,29)}
        rejects("empty shift"){_=try Shift(480,480)};rejects("overnight interval"){_=try Shift(1300,80)}
        rejects("overlap"){_=try ShiftSeason(month:1,day:1,segments:[Shift(480,600),Shift(590,800)])}
        rejects("invalid recurring date"){_=try ShiftSeason(month:2,day:29,segments:[Shift(480,600)])}
        rejects("identical markers"){_=try WorkPolicy(weekdays:[2],seasons:[standard,standard])}
        rejects("no weekdays"){_=try WorkPolicy(weekdays:[],seasons:[standard])}
        expect("24:00 allowed only as end",try Shift(1400,1440).end==1440)
        // Partial leave retains only an explicitly selected subset of normal shifts.
        let halfDate=try CivilDay(2026,4,15),weekend=try CivilDay(2026,4,18)
        let partial=CalendarOverride(halfDate,working:true,regularSegments:[try Shift(780,1080)],overtimeSegments:[try Shift(1140,1200)],overtimeMultiplier:1.5)
        let extra=CalendarOverride(weekend,working:false,overtimeSegments:[try Shift(600,720)],overtimeMultiplier:2)
        let revised=try WorkCalendarEngine(policy:config,overrides:[partial,extra]),base=pay.amount/(20+Decimal(5)/8)
        func updated(_ t:String)throws->WorkSnapshot {try revised.evaluate(at:time(t),pay:pay)}
        let a=try updated("2026-04-15T04:30:00Z"),b=try updated("2026-04-15T10:00:00Z"),c=try updated("2026-04-15T11:30:00Z"),d=try updated("2026-04-18T04:00:00Z")
        expect("partial leave weight and before afternoon start",a.workdayWeight==20+Decimal(5)/8 && a.phase == .beforeWork && a.earnings?.today==0)
        expect("partial day pay is weighted, before overtime",b.earnings.map{Earnings.roundedCNY($0.regularToday)}==Earnings.roundedCNY(base*5/8) && b.earnings?.overtimeToday==0 && b.phase == .onBreak)
        expect("actual half hour overtime counted separately",c.earnings.map{Earnings.roundedCNY($0.overtimeToday)}==Earnings.roundedCNY(base*Decimal(30)/480*Decimal(string:"1.5")!) && c.phase == .working)
        expect("weekend overtime not part of salary denominator",d.workdayWeight==a.workdayWeight && d.earnings?.regularToday==0 && d.earnings.map{Earnings.roundedCNY($0.overtimeToday)}==Earnings.roundedCNY(base*120/480*2))
        let end=try updated("2026-04-30T15:59:59Z")
        expect("sum nominal month plus explicit overtime only",end.earnings.map{Earnings.roundedCNY($0.monthToDate)}==Earnings.roundedCNY(pay.amount+base*(Decimal(60)/480*Decimal(string:"1.5")!+Decimal(120)/480*2)))
        let may=try updated("2026-04-30T16:00:03Z")
        expect("month reset excludes prior month overtime",may.earnings?.monthToDate==0)
        rejects("partial regular segments cannot cross lunch"){_=try WorkCalendarEngine(policy:config,overrides:[CalendarOverride(halfDate,working:true,regularSegments:[Shift(690,810)])])}
        rejects("overtime cannot double-count regular hours"){_=try WorkCalendarEngine(policy:config,overrides:[CalendarOverride(halfDate,working:true,overtimeSegments:[Shift(600,660)])])}
        rejects("negative overtime factor"){_=try WorkCalendarEngine(policy:config,overrides:[CalendarOverride(weekend,working:false,overtimeSegments:[Shift(600,720)],overtimeMultiplier:-1)])}
        let allOff=(1...30).map{n in CalendarOverride(try! CivilDay(2026,4,n),working:false,overtimeSegments:n==18 ? [try! Shift(600,720)]:[])}
        let noBase=try WorkCalendarEngine(policy:config,overrides:allOff).evaluate(at:time("2026-04-18T03:00:00Z"),pay:pay)
        expect("overtime-only month has work clock but no invented estimated rate",noBase.phase == .working && noBase.earnings==nil && noBase.workdayWeight==0)
        print("WORKDAY DOMAIN: \(passed) PASS / \(failed) FAIL");if failed>0{exit(1)}
    }
}
