import Foundation

// Synthetic fixture only. No test value is a production setting or an individual's salary.
@main struct WorkdayBridgeChecks {
    static var good=0
    static func expect(_ label:String,_ condition:Bool){if !condition{fatalError(label)};good+=1}
    static func reject(_ label:String,_ f:()throws->Void){do{try f();fatalError(label)}catch{good+=1}}
    static func main()throws {
        let boundary=try CivilDay(2026,12,21).midnight
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],
            seasons:[.init(month:1,day:1,segments:[.init(start:540,end:690),.init(start:750,end:990)])])
        let engine=try profile.engine(),pay=try MonthlyPay(cny:"3712.34")
        let full=try WorkReadout.make(profile:profile,monthlyPay:"3712.34",needsPay:true,at:boundary)!
        let timeOnly=try WorkReadout.make(profile:profile,monthlyPay:"invalid_not_loaded",needsPay:false,at:boundary)!
        let none=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:true,at:boundary)!
        try full.validate(needsPay:true);try timeOnly.validate(needsPay:false);try none.validate(needsPay:true)
        expect("14 known adjacent days",full.days.count==14 && full.days[0].date=="2026-12-21" && full.days.last?.date=="2027-01-03")
        let encoded=try JSONEncoder().encode(full),asText=String(decoding:encoded,as:UTF8.self)
        for k in ["3712.34","weekdays","overrides","privateMonthlyPay","userID","seasons"] {expect("no raw fields "+k,!asText.contains(k))}
        expect("only countdown has no amount",!String(decoding:try JSONEncoder().encode(timeOnly),as:UTF8.self).contains("dailyEstimate"))
        expect("non opt-in no amount",none.days.allSatisfy{$0.dailyEstimate==nil} && none.salaryEnabled==false)
        expect("nil profile",try WorkReadout.make(profile:nil,monthlyPay:nil,needsPay:true,at:boundary)==nil)
        let round=try JSONDecoder().decode(WorkReadout.self,from:encoded);expect("roundtrip",round==full)
        for i in 0..<14{
            for sec in [0,32_399,32_400,36_482,41_399,41_400,45_000,52_320,59_399,59_400,86_399]{
                let now=boundary.addingTimeInterval(Double(i*86400+sec))
                let ref=try engine.evaluate(at:now,pay:pay)
                guard let view=round.reading(at:now) else{fatalError("missing day")}
                expect("phase actual day and break",view.phase==ref.phase)
                expect("worked only within configured hours",view.since==ref.elapsedSeconds && view.total==ref.scheduledSeconds)
                expect("displayed amount from real domain",view.amount==ref.earnings.map{Earnings.roundedCNY($0.today)})
                expect("real shift endpoint",view.stops==ref.endOfShift)
                expect("refresh from real civil calendar",view.nextBoundary==ref.nextChange)
                let due=full.nextRefresh(after:now,needsPay:true)!
                expect("bounded refresh",due>now && due<=ref.nextChange!)
                expect("nonpay needs no 15m metering",timeOnly.nextRefresh(after:now,needsPay:false)==ref.nextChange)
            }
        }
        expect("no assuming beyond cached horizon",round.reading(at:boundary.addingTimeInterval(14*86400))==nil)
        let last=try CivilDay(2027,12,31).midnight,unknown=try CivilDay(2028,1,1).midnight
        let fin=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:false,at:last)!
        expect("do not leak into unknown year",fin.days.count==1 && fin.reading(at:unknown)==nil)
        let noYear=try WorkReadout.make(profile:profile,monthlyPay:"0",needsPay:true,at:unknown)!
        try noYear.validate(needsPay:true);expect("unknown distinct from package expired",noYear.days.isEmpty && WorkReadout.unavailable(at:unknown).contains("年度") && WorkReadout.unavailable(at:boundary).contains("同步"))
        let off=LocalWorkProfile(weekdays:profile.weekdays,seasons:profile.seasons,overrides:try (1...31).map{.init(date:try CivilDay(2026,12,$0).description,working:false)})
        let nom=try WorkReadout.make(profile:off,monthlyPay:"3712.34",needsPay:true,at:boundary)!
        try nom.validate(needsPay:true);expect("month with zero working days not zero money",nom.reading(at:boundary)?.amount==nil && nom.reading(at:boundary)?.phase == .dayOff)
        let zero=try WorkReadout.make(profile:profile,monthlyPay:"0",needsPay:true,at:boundary)!
        expect("explicit CNY zero is different from absent",zero.reading(at:boundary)?.amount==0 && none.reading(at:boundary)?.amount==nil)
        reject("shared schedule input rejects duplicate weekdays"){_=try LocalWorkProfile(weekdays:[1,1],seasons:profile.seasons).engine()}
        reject("calendar date has strict digit precision"){_=try LocalWorkProfile(weekdays:[1],seasons:profile.seasons,overrides:[.init(date:"2026-2-30",working:true)]).engine()}
        reject("work rows cannot attach to non-earnings payload"){try round.validate(needsPay:false)}
        reject("attacker cannot attach derived amount by editing salaryEnabled"){
            try WorkReadout(start:full.start,days:full.days,salaryEnabled:false).validate(needsPay:true)
        }
        reject("cache absolute raw amount and non-consecutive days refused"){
            let r=WorkCacheDay(date:"2026-12-23",shifts:[],dailyEstimate:"0")
            try WorkReadout(start:full.start,days:[r],salaryEnabled:true).validate(needsPay:true)
        }
        reject("date cache size bound"){
            try WorkReadout(start:full.start,days:full.days+full.days,salaryEnabled:true).validate(needsPay:true)
        }
        reject("raw negative and exponent currency rejected"){
            let r=WorkCacheDay(date:full.start,shifts:full.days[0].shifts,dailyEstimate:"-3e10")
            try WorkReadout(start:full.start,days:[r],salaryEnabled:true).validate(needsPay:true)
        }
        print("Workday bridge: \(good) checks passed.")
    }
}
