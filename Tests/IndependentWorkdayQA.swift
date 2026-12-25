import Foundation

@main struct IndependentQA {
 static let shanghai = TimeZone(identifier:"Asia/Shanghai")!
 static let calendar:Calendar = {
   var c=Calendar(identifier:.gregorian);c.timeZone=shanghai;return c
 }()
 static let rest:[Int:[String]] = [
  2026:["01-01","01-02","01-03","02-15","02-16","02-17","02-18","02-19","02-20","02-21","02-22","02-23","04-04","04-05","04-06","05-01","05-02","05-03","05-04","05-05","06-19","06-20","06-21","09-25","09-26","09-27","10-01","10-02","10-03","10-04","10-05","10-06","10-07"],
  2027:["01-01","01-02","01-03","02-05","02-06","02-07","02-08","02-09","02-10","02-11","02-12","02-13","04-03","04-04","04-05","05-01","05-02","05-03","05-04","05-05","06-09","09-15","10-01","10-02","10-03","10-04","10-05","10-06","10-07"]]
 static let makeUp:[Int:[String]]=[2026:["01-04","02-14","02-28","05-09","09-20","10-10"],2027:["01-31","02-14","05-08","09-26","10-09"]]
 static var count=0
 static func verify(_ ok:Bool,_ label:String){guard ok else{fatalError(label)};count+=1}
 static func civil(_ y:Int,_ m:Int,_ d:Int)->Date {
   calendar.date(from:.init(timeZone:shanghai,year:y,month:m,day:d,hour:0,minute:0))!
 }
 static func round2(_ n:Decimal)->Decimal{ var x=n, out=Decimal();NSDecimalRound(&out,&x,2,.plain);return out }
 static func standard(_ date:Date,weekdays:Set<Int>,manual:[String:Bool]=[:])->DayReason{
  let p=calendar.dateComponents([.year,.month,.day,.weekday],from:date),y=p.year!,m=p.month!,d=p.day!,day=String(format:"%02d-%02d",m,d),key=String(format:"%04d-%@",y,day)
  if y != 2026 && y != 2027 {return .unknownYear}
  if let force=manual[key] {return force ? .manualWork:.manualRest}
  if makeUp[y]!.contains(day){return .officialMakeup}
  if rest[y]!.contains(day){return .officialRest}
  return weekdays.contains((p.weekday!+5)%7+1) ? .regularWork:.weeklyRest
 }
 static func main()throws {
  let weekday:Set<Int>=[1,2,3,4,5]
  // Entirely artificial fixtures, not an employee's actual configuration.
  let winter=try ShiftSeason(month:11,day:15,segments:[Shift(375,600), Shift(660,955)])
  let summer=try ShiftSeason(month:4,day:3,segments:[Shift(425,555), Shift(590,700), Shift(785,1040)])
  let monthPay=Decimal(string:"3871.62")!
  let pay=try MonthlyPay(cny:"3871.62")
  let cases=[[String:Bool](),["2026-02-16":true,"2026-02-14":false,"2026-12-15":false,"2027-04-05":true,"2027-11-15":false]]
  let days:[[Int]]=[[21,16,22,21,19,21,23,21,22,18,21,23],[21,15,23,21,19,21,22,22,22,17,22,23]]
  var totalWork=[Int:Int]()
  for overrides in cases {
    let parsed = try overrides.map { key,value -> CalendarOverride in
      let v = key.split(separator:"-").map{Int($0)!}
      return try CalendarOverride(CivilDay(v[0],v[1],v[2]),working:value)
    }
    let policy=try WorkPolicy(weekdays:weekday,seasons:[summer,winter])
    let engine=try WorkCalendarEngine(policy:policy,overrides:parsed)
    let profile=LocalWorkProfile(weekdays:weekday.sorted(),seasons:[
      .init(month:11,day:15,segments:[.init(start:375,end:600),.init(start:660,end:955)]),
      .init(month:4,day:3,segments:[.init(start:425,end:555),.init(start:590,end:700),.init(start:785,end:1040)])],
      overrides:overrides.map{ .init(date:$0.key,working:$0.value) })
    for year in 2026...2027 {
      totalWork[year]=0
      for m in 1...12{
        let first=civil(year,m,1), valid=calendar.range(of:.day,in:.month,for:first)!
        let expectedWork=valid.filter{ standard(civil(year,m,$0),weekdays:weekday,manual:overrides).isWorking == true}
        if overrides.isEmpty {verify(expectedWork.count==days[year-2026][m-1],"monthly oracle")}
        totalWork[year,default:0]+=expectedWork.count
        let daily=monthPay/Decimal(expectedWork.count)
        var cache=try WorkReadout.make(profile:profile, monthlyPay:"3871.62",needsPay:true,at:first)!
        try cache.validate(needsPay:true)
        for d in valid {
          let day=civil(year,m,d), shiftSummer = m*100+d >= 403 && m*100+d < 1115
          if cache.reading(at:day)==nil {cache=try WorkReadout.make(profile:profile,monthlyPay:"3871.62",needsPay:true,at:day)!;try cache.validate(needsPay:true)}
          let expectedKind=standard(day,weekdays:weekday,manual:overrides)
          let slots:[(Int,Int)] = expectedKind.isWorking==true ? (shiftSummer ? [(425,555),(590,700),(785,1040)]:[(375,600),(660,955)]) : []
          let total=slots.reduce(0){$0+($1.1-$1.0)*60}
          var probes:[Int] = [0,1,43199,43200,86399]
          for (start,end) in slots {let a=60*start,b=60*end;probes.append(contentsOf:[a-1,a,a+1,b-1,b,b+1]) }
          probes.sort()
          for t in probes {
            let now=day.addingTimeInterval(Double(t))
            let got=try engine.evaluate(at:now,pay:pay,includeNextStart:false)
            let view=cache.reading(at:now)!
            let expectedElapsed=slots.reduce(0){$0 + max(0,min($1.1*60,t)-$1.0*60)}
            let expectedToday=total>0 && expectedElapsed==total ? daily: total>0 ? daily*Decimal(expectedElapsed)/Decimal(total):0
            let phase:WorkPhase
            if slots.isEmpty {phase = .dayOff}
            else if t<slots[0].0*60{phase = .beforeWork}
            else if t>=slots.last!.1*60{phase = .afterWork}
            else if slots.contains(where:{$0.0*60<=t && t<$0.1*60}){phase = .working}
            else{phase = .onBreak}
            verify(got.reason==expectedKind && got.phase==phase && view.phase==phase,"reason/phase \(year)-\(m)-\(d)/\(t)")
            verify(got.scheduledSeconds==total && got.elapsedSeconds==expectedElapsed && view.since==expectedElapsed && view.total==total,"elapsed")
            verify(got.workdaysInMonth==expectedWork.count && view.amount==round2(expectedToday) && round2(got.earnings!.today)==round2(expectedToday),"salary")
            verify(view.nextBoundary==got.nextChange && view.stops==got.endOfShift,"bridge boundaries")
            verify((got.nextChange ?? Date.distantPast)>now,"future boundary")
            verify(cache.nextRefresh(after:now,needsPay:true)!<=got.nextChange!,"bounded refresh")
          }
        }
      }
      if overrides.isEmpty{verify(totalWork[year]==248,"year count")}
    }
  }
  for year in [2025,2028,2030]{
   let date=civil(year,1,1), profile=LocalWorkProfile(weekdays:[1],seasons:[.init(month:1,day:1,segments:[.init(start:375,end:600)])])
   let snap=try profile.engine().evaluate(at:date,pay:pay)
   let read=try WorkReadout.make(profile:profile,monthlyPay:"3871.62",needsPay:true,at:date)!
   verify(snap.workdaysInMonth==nil && snap.earnings==nil && snap.phase == .unknown && read.days.isEmpty && read.reading(at:date)==nil,"unknown")
  }
  print("INDEPENDENT ORACLE", count,"checks pass; TZ",TimeZone.current.identifier)
 }
}
