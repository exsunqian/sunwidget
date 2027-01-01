import Foundation

// Private host-side input. No type below this marker is accepted by .wpack;
// publishing resolves only the bounded rows needed for the chosen modules.
struct LocalWorkSegment: Codable,Equatable,Sendable { var start:Int,end:Int }
struct LocalWorkSeason: Codable,Equatable,Sendable { var month:Int,day:Int,segments:[LocalWorkSegment] }
struct LocalWorkException: Codable,Equatable,Sendable {
    var date:String,working:Bool
    // Older whole-day snapshots omit every optional field.
    var regularSegments:[LocalWorkSegment]?=nil
    var overtimeSegments:[LocalWorkSegment]?=nil
    var overtimeMultiplier:String?=nil
    static func multiplier(_ raw:String?)throws->Decimal {
        guard let raw else{return 1}
        let bytes=Array(raw.utf8)
        guard (1...7).contains(bytes.count),bytes.first != 46,bytes.last != 46,
              bytes.allSatisfy({(48...57).contains($0)||$0==46}),bytes.filter({$0==46}).count<=1,
              let val=Decimal(string:raw,locale:Locale(identifier:"en_US_POSIX")),!val.isNaN,val>=0,val<=10
        else{throw ScheduleInputError.invalidAmount}
        return val
    }
}
struct LocalWorkProfile: Codable,Equatable,Sendable {
    var weekdays:[Int],seasons:[LocalWorkSeason],overrides:[LocalWorkException]=[]
    // The common work schedule is an explicit local parameter. Reuse this
    // exact preset in initial provisioning and in the shared/override editor.
    // It carries no wage, personal exceptions or default overtime.
    static let sharedWinterSummer=Self(weekdays:[1,2,3,4,5],seasons:[
        .init(month:5,day:1,segments:[.init(start:510,end:690),.init(start:840,end:1050)]),
        .init(month:10,day:1,segments:[.init(start:510,end:690),.init(start:810,end:1020)])])
    func engine()throws->WorkCalendarEngine {
        guard weekdays.count<=7,Set(weekdays).count==weekdays.count,(1...12).contains(seasons.count),overrides.count<=732 else{throw ScheduleInputError.invalidSeason}
        let shifts=try seasons.map{s in
            guard (1...8).contains(s.segments.count) else{throw ScheduleInputError.invalidShift}
            return try ShiftSeason(month:s.month,day:s.day,segments:s.segments.map{try Shift($0.start,$0.end)})
        }
        let days=try overrides.map{d -> CalendarOverride in
            guard let day=WorkReadout.parseDay(d.date),(2026...2027).contains(day.year) else{throw ScheduleInputError.invalidDate}
            return .init(day,working:d.working,
                         regularSegments:try d.regularSegments?.map{try Shift($0.start,$0.end)},
                         overtimeSegments:try (d.overtimeSegments ?? []).map{try Shift($0.start,$0.end)},
                         overtimeMultiplier:try LocalWorkException.multiplier(d.overtimeMultiplier))
        }
        return try WorkCalendarEngine(policy:WorkPolicy(weekdays:Set(weekdays),seasons:shifts),overrides:days)
    }
}
// Private app-to-extension cache payload. Days disclose only whether and
// when the selected instance works; no names, leave reasons, ID, raw month
// salary or reusable work profile. No currency on a countdown-only widget.
struct WorkPaySegment:Codable,Equatable {
    let start:Int,end:Int
    let amount:String
    let isOvertime:Bool
}
struct WorkCacheDay: Codable,Equatable {
    let date:String
    let shifts:[LocalWorkSegment] // empty = rest; source of override intentionally absent
    let dailyEstimate:String? // decimal for effective workdays, never monthly input
    var monthBefore:String?=nil // derived previous-days total in this month
    var paySegments:[WorkPaySegment]?=nil // derived segment totals, no raw salary or multiplier
    var estimateUnavailable:Bool?=nil // opt-in but no regular denominator in the month
}
struct WorkReadout:Codable,Equatable {
    static let limit=14
    let start:String
    let days:[WorkCacheDay]
    let salaryEnabled:Bool
    static func parseDay(_ s:String)->CivilDay?{
        let b=Array(s.utf8)
        guard b.count==10,b[4]==45,b[7]==45,b.enumerated().allSatisfy({i,c in i==4 || i==7 || (48...57).contains(c)}) else{return nil}
        let bits=s.split(separator:"-")
        guard bits.count==3,let y=Int(bits[0]),let m=Int(bits[1]),let d=Int(bits[2]) else{return nil}
        return try? CivilDay(y,m,d)
    }
    static let posix=Locale(identifier:"en_US_POSIX")
    static func number(_ s:String)->Decimal? {
        let bytes=Array(s.utf8)
        guard (1...51).contains(bytes.count),bytes.first != 46,bytes.last != 46,
              bytes.allSatisfy({(48...57).contains($0)||$0==46}),bytes.filter({$0==46}).count<=1,
              let x=Decimal(string:s,locale:posix),!x.isNaN,x>=0,x<10_000_000_000 else{return nil}
        return x
    }
    static func make(profile:LocalWorkProfile?,monthlyPay:String?,needsPay:Bool,at now:Date)throws->Self?{
        guard let profile else{return nil}
        let engine=try profile.engine()
        let pay=needsPay ? try monthlyPay.map{try MonthlyPay(cny:$0)}:nil
        let first=try CivilDay(at:now),calendar=CivilDay.calendar
        var rows:[WorkCacheDay]=[]
        for i in 0..<limit {
            guard let t=calendar.date(byAdding:.day,value:i,to:first.midnight) else{break}
            let s=try engine.evaluate(at:t,pay:pay,includeNextStart:false)
            guard s.phase != .unknown else{break}
            let parts=engine.schedule(on:s.date).combined.map{LocalWorkSegment(start:$0.start,end:$0.end)}
            func decimal(_ value:Decimal)->String {var n=value;return NSDecimalString(&n,posix)}
            if let earnings=s.earnings {
                let paySegments=earnings.allocations.map{WorkPaySegment(start:$0.shift.start,end:$0.shift.end,
                    amount:decimal($0.amount),isOvertime:$0.isOvertime)}
                rows.append(.init(date:s.date.description,shifts:parts,dailyEstimate:decimal(earnings.daily),
                                  monthBefore:decimal(earnings.monthBefore),paySegments:paySegments))
            }else{
                rows.append(.init(date:s.date.description,shifts:parts,dailyEstimate:nil,
                                  estimateUnavailable:needsPay && pay != nil ? true:nil))
            }
        }
        return .init(start:first.description,days:rows,salaryEnabled:needsPay && pay != nil)
    }
    func validate(needsPay:Bool)throws{
        guard let first=Self.parseDay(start),days.count<=Self.limit,needsPay || !salaryEnabled else{throw ScheduleInputError.invalidOverride}
        for (index,row) in days.enumerated(){
            guard let today=Self.parseDay(row.date),(2026...2027).contains(today.year),
                  let expected=CivilDay.calendar.date(byAdding:.day,value:index,to:first.midnight),today.midnight==expected,
                  row.shifts.count<=8 else{throw ScheduleInputError.invalidOverride}
            let checked=try row.shifts.map{try Shift($0.start,$0.end)}
            guard zip(checked,checked.dropFirst()).allSatisfy({$0.0.end<=$0.1.start}) else{throw ScheduleInputError.invalidShift}
            if row.estimateUnavailable != nil {
                guard needsPay,salaryEnabled,row.estimateUnavailable==true,row.dailyEstimate==nil,row.monthBefore==nil,row.paySegments==nil else{throw ScheduleInputError.invalidAmount}
            }else if let v=row.dailyEstimate {
                guard needsPay,salaryEnabled,let daily=Self.number(v),!checked.isEmpty || daily==0 else{throw ScheduleInputError.invalidAmount}
                if let allocations=row.paySegments,let prior=row.monthBefore {
                    guard allocations.count==checked.count,Self.number(prior) != nil else{throw ScheduleInputError.invalidAmount}
                    var amount:Decimal=0
                    for (item,segment) in zip(allocations,checked) {
                        guard item.start==segment.start,item.end==segment.end,let n=Self.number(item.amount) else{throw ScheduleInputError.invalidAmount}
                        amount += n
                    }
                    guard abs(amount-daily)<Decimal(string:"0.00000001")! else{throw ScheduleInputError.invalidAmount}
                }else if row.monthBefore != nil || row.paySegments != nil {throw ScheduleInputError.invalidAmount}
            }else if (salaryEnabled && !checked.isEmpty) || row.monthBefore != nil || row.paySegments != nil {throw ScheduleInputError.invalidAmount}
        }
        if days.isEmpty && (2026...2027).contains(first.year){throw ScheduleInputError.invalidDate}
    }
    struct Reading{
        let phase:WorkPhase,day:CivilDay,now:Date,since:Int,total:Int,stops:Date?,nextBoundary:Date?,amount:Decimal?
        let monthAmount:Decimal?,regularAmount:Decimal?,overtimeAmount:Decimal?
        // Amounts are display-only estimates; old snapshots have no monthAmount.
    }
    func reading(at now:Date)->Reading?{
        guard let day=try? CivilDay(at:now),let row=days.first(where:{$0.date==day.description}) else{return nil}
        let midnight=day.midnight
        let elapsed=max(0,min(86400,Int(floor(now.timeIntervalSince(midnight)))))
        let total=row.shifts.reduce(0){$0+($1.end-$1.start)*60}
        let since=row.shifts.reduce(0){$0+max(0,min(elapsed,60*$1.end)-60*$1.start)}
        let phase:WorkPhase
        if let first=row.shifts.first,let last=row.shifts.last{
            if elapsed<first.start*60{phase = .beforeWork}
            else if elapsed>=last.end*60{phase = .afterWork}
            else if row.shifts.contains(where:{$0.start*60<=elapsed && elapsed<$0.end*60}){phase = .working}
            else{phase = .onBreak}
        }else{phase = .dayOff}
        let stops=row.shifts.last.map{midnight.addingTimeInterval(Double($0.end*60))}
        let next=row.shifts.flatMap{[$0.start,$0.end]}.map{midnight.addingTimeInterval(Double($0*60))}.first{$0>now}
            ?? CivilDay.calendar.dateInterval(of:.day,for:now)?.end
        let amount:Decimal?,monthAmount:Decimal?,regularAmount:Decimal?,overtimeAmount:Decimal?
        if salaryEnabled, let allocated=row.paySegments, let prior=row.monthBefore.flatMap(Self.number) {
            var regular:Decimal=0,overtime:Decimal=0
            for a in allocated {
                guard let n=Self.number(a.amount),a.end>a.start else{return nil}
                let span=max(0,min(elapsed,60*a.end)-60*a.start),duration=(a.end-a.start)*60
                let value=span==duration ? n:n*Decimal(span)/Decimal(duration)
                if a.isOvertime{overtime += value}else{regular += value}
            }
            let totalAmount=regular+overtime
            amount=Earnings.roundedCNY(totalAmount)
            monthAmount=Earnings.roundedCNY(prior+totalAmount)
            regularAmount=Earnings.roundedCNY(regular);overtimeAmount=Earnings.roundedCNY(overtime)
        }else{
            if let daily=row.dailyEstimate.flatMap(Self.number),total>0 {amount=Earnings.roundedCNY(daily*Decimal(since)/Decimal(total))}
            else if salaryEnabled && total==0 && row.dailyEstimate=="0"{amount=0}else{amount=nil}
            monthAmount=nil;regularAmount=nil;overtimeAmount=nil
        }
        return .init(phase:phase,day:day,now:now,since:since,total:total,stops:stops,nextBoundary:next,amount:amount,
                     monthAmount:monthAmount,regularAmount:regularAmount,overtimeAmount:overtimeAmount)
    }
    func nextRefresh(after now:Date,needsPay:Bool)->Date?{
        guard let r=reading(at:now) else{return nil}
        // Wall-clock countdown uses WidgetKit's system timer. Financial values
        // are estimates at the entry date, not an asserted live per-second feed.
        if needsPay && r.phase == .working && salaryEnabled{
            return min(r.nextBoundary ?? now.addingTimeInterval(900),now.addingTimeInterval(900))
        }
        return r.nextBoundary
    }
    static func unavailable(at now:Date)->String{
        guard let d=try? CivilDay(at:now),(2026...2027).contains(d.year) else{return "该年度调休未收录"}
        return "班次数据已过期，请同步"
    }
}
