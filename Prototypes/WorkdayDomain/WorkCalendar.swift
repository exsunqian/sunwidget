import Foundation

/// Offline CN work-calendar prototype. No permissions, clock reads, networking,
/// persistence, or automatic access to a salary. Supply an instant explicitly.
public enum ScheduleInputError: Error { case invalidDate, invalidSeason, invalidShift, invalidWeekdays, invalidOverride, invalidAmount }

public struct CivilDay:Hashable,Comparable,CustomStringConvertible,Sendable {
    public let year:Int, month:Int, day:Int
    static let calendar:Calendar = {
        var c=Calendar(identifier:.gregorian); c.timeZone=TimeZone(identifier:"Asia/Shanghai")!;return c
    }()
    public init(_ year:Int,_ month:Int,_ day:Int)throws{
        guard (1900...2200).contains(year),(1...12).contains(month),(1...31).contains(day) else{throw ScheduleInputError.invalidDate}
        let c=Self.calendar
        guard let x=c.date(from:DateComponents(year:year,month:month,day:day,hour:12)),c.component(.year,from:x)==year,c.component(.month,from:x)==month,c.component(.day,from:x)==day else{throw ScheduleInputError.invalidDate}
        self.year=year;self.month=month;self.day=day
    }
    init(at date:Date)throws{let d=Self.calendar.dateComponents([.year,.month,.day],from:date);try self.init(d.year ?? 0,d.month ?? 0,d.day ?? 0)}
    private var key:Int{year*10_000+month*100+day}
    public var description:String{String(format:"%04d-%02d-%02d",year,month,day)}
    public static func <(a:Self,b:Self)->Bool{a.key<b.key}
    var midnight:Date{Self.calendar.date(from:DateComponents(year:year,month:month,day:day))!}
    var isoWeekday:Int{(Self.calendar.component(.weekday,from:midnight)+5)%7+1}
    var monthDay:Int{month*100+day}
}
public struct Shift:Equatable,Sendable{
    public let start:Int, end:Int // [start, end), minutes since local midnight
    public init(_ start:Int,_ end:Int)throws{
        guard start>=0,end<=1440,start<end else{throw ScheduleInputError.invalidShift}
        self.start=start;self.end=end
    }
}
public struct ShiftSeason:Equatable,Sendable{
    public let month:Int,day:Int,segments:[Shift]
    var marker:Int{month*100+day}
    /// This season applies from its first day inclusive until the next marker.
    public init(month:Int,day:Int,segments:[Shift])throws{
        // A recurring marker must exist in every year (no recurring Feb 29).
        guard (try? CivilDay(2025,month,day)) != nil else{throw ScheduleInputError.invalidSeason}
        guard (1...8).contains(segments.count),zip(segments,segments.dropFirst()).allSatisfy({$0.0.end<=$0.1.start}) else{throw ScheduleInputError.invalidShift}
        self.month=month;self.day=day;self.segments=segments
    }
}
public struct WorkPolicy:Sendable{
    /// ISO-8601 weekdays (Monday=1). CN holiday and makeup rules take priority.
    public let weekdays:Set<Int>,seasons:[ShiftSeason]
    public init(weekdays:Set<Int>,seasons:[ShiftSeason])throws{
        guard !weekdays.isEmpty,weekdays.isSubset(of:Set(1...7)) else{throw ScheduleInputError.invalidWeekdays}
        guard (1...12).contains(seasons.count),Set(seasons.map(\.marker)).count==seasons.count else{throw ScheduleInputError.invalidSeason}
        self.weekdays=weekdays;self.seasons=seasons.sorted{$0.marker<$1.marker}
    }
    func segments(on day:CivilDay)->[Shift]{(seasons.last(where:{$0.marker<=day.monthDay}) ?? seasons[seasons.count-1]).segments}
}
public struct CalendarOverride:Sendable {
    public let day:CivilDay,working:Bool
    /// nil preserves the old whole-day behavior; a subset of the normal
    /// schedule represents retained paid working time after partial leave.
    public let regularSegments:[Shift]?,overtimeSegments:[Shift]
    public let overtimeMultiplier:Decimal
    public init(_ day:CivilDay,working:Bool,regularSegments:[Shift]?=nil,
                overtimeSegments:[Shift]=[],overtimeMultiplier:Decimal=1){
        self.day=day;self.working=working;self.regularSegments=regularSegments
        self.overtimeSegments=overtimeSegments;self.overtimeMultiplier=overtimeMultiplier
    }
}
public enum DayReason:String,Sendable{
    case manualWork,manualRest,officialMakeup,officialRest,regularWork,weeklyRest,unknownYear
    public var isWorking:Bool?{switch self{case .unknownYear:return nil;case .manualWork,.officialMakeup,.regularWork:return true;default:return false}}
}
public enum WorkPhase:String,Sendable{case beforeWork,working,onBreak,afterWork,dayOff,unknown}
public struct MonthlyPay:Sendable{
    // Int cents keeps decimal input exact; do not accept exponent notation,
    // locale ambiguities, more than two fractions, signs or non-finite values.
    let cents:Int64
    public init(cny text:String)throws{
        let parts=text.split(separator:".",omittingEmptySubsequences:false)
        guard (1...2).contains(parts.count),(1...10).contains(parts[0].utf8.count),
              parts.allSatisfy({!$0.isEmpty && $0.utf8.allSatisfy{(48...57).contains($0)}}),
              parts.count==1 || parts[1].utf8.count<=2,let yuan=Int64(parts[0])
        else{throw ScheduleInputError.invalidAmount}
        let fraction=parts.count==1 ? "00":String(parts[1])+(parts[1].count==1 ? "0":"")
        guard let fen=Int64(fraction) else{throw ScheduleInputError.invalidAmount}
        cents=yuan*100+fen
    }
    var amount:Decimal{Decimal(cents)/100}
}
public struct WorkPayAllocation:Sendable {
    public let shift:Shift,amount:Decimal,isOvertime:Bool
}
public struct Earnings:Sendable{
    public let daily:Decimal,perWorkMinute:Decimal?,today:Decimal,monthToDate:Decimal
    public let regularToday:Decimal,overtimeToday:Decimal,monthBefore:Decimal
    public let allocations:[WorkPayAllocation]
    public static func roundedCNY(_ n:Decimal)->Decimal {var original=n,result=Decimal();NSDecimalRound(&result,&original,2,.plain);return result}
}
public struct WorkSnapshot:Sendable{
    public let date:CivilDay,reason:DayReason,phase:WorkPhase
    /// nil=unknown; known day off=0. Effective seconds exclude gaps and breaks.
    public let elapsedSeconds:Int?,scheduledSeconds:Int?,workdaysInMonth:Int?
    /// Number of effective regular days, partial leave weighted by retained shift time.
    public let workdayWeight:Decimal?
    public let earnings:Earnings?
    /// Actual wall-clock deadline for a working day's shift, not effective work seconds.
    public let endOfShift:Date?,secondsUntilOffDuty:Int?,nextChange:Date?,nextWorkingStart:Date?
}
private struct OfficialYear:Sendable{
    let holiday:[ClosedRange<Int>],makeup:Set<Int>
}
public struct WorkCalendarEngine:Sendable{
    let policy:WorkPolicy,overrides:[CivilDay:CalendarOverride]
    public init(policy:WorkPolicy,overrides:[CalendarOverride]=[])throws{
        guard overrides.count<=732,Set(overrides.map(\.day)).count==overrides.count else{throw ScheduleInputError.invalidOverride}
        for o in overrides {
            let normal=policy.segments(on:o.day)
            let regular=o.working ? o.regularSegments ?? normal:[]
            if let partial=o.regularSegments {
                guard o.working,!partial.isEmpty,partial.allSatisfy({p in normal.contains{p.start >= $0.start && p.end <= $0.end}}) else{throw ScheduleInputError.invalidShift}
            }
            guard !o.overtimeMultiplier.isNaN,o.overtimeMultiplier>=0,o.overtimeMultiplier<=10,
                  o.overtimeSegments.count<=8,regular.count+o.overtimeSegments.count<=8,
                  zip(regular,regular.dropFirst()).allSatisfy({$0.0.end<=$0.1.start}),
                  zip(o.overtimeSegments,o.overtimeSegments.dropFirst()).allSatisfy({$0.0.end<=$0.1.start}) else{throw ScheduleInputError.invalidShift}
            // Do not double count, and do not reclassify normal or leave hours
            // as overtime; weekend/holiday optional overtime is separate.
            let all=(regular+o.overtimeSegments).sorted{$0.start<$1.start}
            guard zip(all,all.dropFirst()).allSatisfy({$0.0.end<=$0.1.start}) else{throw ScheduleInputError.invalidShift}
            if o.working {
                guard !o.overtimeSegments.contains(where:{x in normal.contains{x.start<$0.end && x.end>$0.start}}) else{throw ScheduleInputError.invalidShift}
            }
        }
        self.policy=policy;self.overrides=Dictionary(uniqueKeysWithValues:overrides.map{($0.day,$0)})
    }
    // Official announcements / provenance: docs/SCHEDULE-MODULE-DESIGN.md.
    private static let years:[Int:OfficialYear]=[
        2026:.init(holiday:[101...103,215...223,404...406,501...505,619...621,925...927,1001...1007],makeup:[104,214,228,509,920,1010]),
        2027:.init(holiday:[101...103,205...213,403...405,501...505,609...609,915...915,1001...1007],makeup:[131,214,508,926,1009])]
    public func reason(on day:CivilDay)->DayReason{
        guard let y=Self.years[day.year] else{return .unknownYear}
        if let o=overrides[day]{return o.working || !o.overtimeSegments.isEmpty ? .manualWork:.manualRest}
        if y.makeup.contains(day.monthDay){return .officialMakeup}
        if y.holiday.contains(where:{$0.contains(day.monthDay)}){return .officialRest}
        return policy.weekdays.contains(day.isoWeekday) ? .regularWork:.weeklyRest
    }
    struct DaySchedule {
        let regular:[Shift],overtime:[Shift],nominal:Int,multiplier:Decimal
        var combined:[Shift]{(regular+overtime).sorted{$0.start<$1.start}}
        var weight:Decimal{Decimal(Self.minutes(regular))/Decimal(nominal)}
        var overtimeWeight:Decimal{Decimal(Self.minutes(overtime))/Decimal(nominal)*multiplier}
        static func minutes(_ ss:[Shift])->Int{ss.reduce(0){$0+$1.end-$1.start}}
    }
    func schedule(on day:CivilDay)->DaySchedule {
        let normal=policy.segments(on:day),nominal=DaySchedule.minutes(normal)
        guard reason(on:day).isWorking==true else{return .init(regular:[],overtime:[],nominal:nominal,multiplier:1)}
        if let o=overrides[day] {
            return .init(regular:o.working ? o.regularSegments ?? normal:[],overtime:o.overtimeSegments,nominal:nominal,multiplier:o.overtimeMultiplier)
        }
        return .init(regular:normal,overtime:[],nominal:nominal,multiplier:1)
    }
    private func monthCounts(_ d:CivilDay)throws->(count:Int,prior:Int,weight:Decimal,priorWeight:Decimal,priorOT:Decimal){
        guard let range=CivilDay.calendar.range(of:.day,in:.month,for:d.midnight) else{throw ScheduleInputError.invalidDate}
        var count=0,prior=0,weight:Decimal=0,priorWeight:Decimal=0,priorOT:Decimal=0
        for n in range {
            let s=schedule(on:try CivilDay(d.year,d.month,n))
            if !s.regular.isEmpty{count+=1;if n<d.day{prior+=1}}
            weight += s.weight
            if n<d.day {priorWeight += s.weight;priorOT += s.overtimeWeight}
        }
        return (count,prior,weight,priorWeight,priorOT)
    }
    private func upcomingStart(after now:Date,day:CivilDay)throws->Date?{
        let c=CivilDay.calendar
        var t=day.midnight
        // At most 2 published calendar years; do not extrapolate into unknown time.
        for _ in 0...732{
            let d=try CivilDay(at:t),kind=reason(on:d)
            if kind == .unknownYear{return nil}
            if kind.isWorking==true{
                for segment in schedule(on:d).combined{
                    let start=t.addingTimeInterval(Double(segment.start*60))
                    if start>now{return start}
                }
            }
            guard let tomorrow=c.date(byAdding:.day,value:1,to:t) else{break};t=tomorrow
        }
        return nil
    }
    public func evaluate(at now:Date,pay:MonthlyPay?=nil,includeNextStart:Bool=true)throws->WorkSnapshot{
        let day=try CivilDay(at:now),kind=reason(on:day)
        guard let work=kind.isWorking else{
            return .init(date:day,reason:.unknownYear,phase:.unknown,elapsedSeconds:nil,scheduledSeconds:nil,workdaysInMonth:nil,workdayWeight:nil,earnings:nil,endOfShift:nil,secondsUntilOffDuty:nil,nextChange:nil,nextWorkingStart:nil)
        }
        let counts=try monthCounts(day)
        let plan=schedule(on:day),segments=plan.combined
        let dayStart=day.midnight
        let second=max(0,min(86400,Int(floor(now.timeIntervalSince(dayStart)))))
        let scheduled=segments.reduce(0){$0+($1.end-$1.start)*60}
        let earned=segments.reduce(0){total,s in total+max(0,min(second,s.end*60)-s.start*60)}
        let phase:WorkPhase
        if !work || segments.isEmpty{phase = .dayOff}
        else if second < segments[0].start*60{phase = .beforeWork}
        else if segments.contains(where:{$0.start*60<=second && second<$0.end*60}){phase = .working}
        else if second>=segments[segments.count-1].end*60{phase = .afterWork}
        else{phase = .onBreak}
        let end=segments.last.map{dayStart.addingTimeInterval(Double($0.end*60))}
        let untilOff=end.map{max(0,Int(ceil($0.timeIntervalSince(now))))}
        let midnight=CivilDay.calendar.dateInterval(of:.day,for:now)?.end
        let boundary=segments.flatMap{[$0.start,$0.end]}.map{dayStart.addingTimeInterval(Double($0*60))}.first(where:{$0>now}) ?? midnight
        var earnings:Earnings?
        if let pay,counts.weight>0 {
            let amount=pay.amount,baseDaily=amount/counts.weight,perMinute=baseDaily/Decimal(plan.nominal)
            let allocations=(plan.regular.map{WorkPayAllocation(shift:$0,amount:perMinute*Decimal($0.end-$0.start),isOvertime:false)}
                + plan.overtime.map{WorkPayAllocation(shift:$0,amount:perMinute*Decimal($0.end-$0.start)*plan.multiplier,isOvertime:true)}).sorted{$0.shift.start<$1.shift.start}
            var regular:Decimal=0,overtime:Decimal=0,daily:Decimal=0
            for a in allocations {
                let span=max(0,min(second,a.shift.end*60)-a.shift.start*60),total=(a.shift.end-a.shift.start)*60
                let earned=span == total ? a.amount:a.amount*Decimal(span)/Decimal(total)
                daily += a.amount
                if a.isOvertime{overtime += earned}else{regular += earned}
            }
            let priorRegular=counts.prior==counts.count ? amount:counts.priorWeight*baseDaily
            let priorOT=counts.priorOT*baseDaily
            let before=priorRegular+priorOT
            let regularDone=plan.regular.allSatisfy{$0.end*60<=second}
            // Exact nominal total when all normal work has elapsed; estimated
            // overtime remains an explicit addition, independent of denominator.
            let monthRegular=(counts.prior+(!plan.regular.isEmpty && regularDone ? 1:0)>=counts.count) ? amount:priorRegular+regular
            let month=monthRegular+priorOT+overtime
            earnings = .init(daily:daily,perWorkMinute:segments.isEmpty ? nil:perMinute,today:regular+overtime,monthToDate:month,
                             regularToday:regular,overtimeToday:overtime,monthBefore:before,allocations:allocations)
        }
        return .init(date:day,reason:kind,phase:phase,elapsedSeconds:earned,scheduledSeconds:scheduled,workdaysInMonth:counts.count,workdayWeight:counts.weight,earnings:earnings,endOfShift:end,secondsUntilOffDuty:untilOff,nextChange:boundary,nextWorkingStart:includeNextStart ? try upcomingStart(after:now,day:day):nil)
    }
}
