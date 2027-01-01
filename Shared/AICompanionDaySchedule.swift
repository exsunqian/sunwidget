import Foundation
import CryptoKit

// Pure scheduling policy. Uses existing WorkReadout effective segments, not a new holiday/pay engine.
// Playback driver must persist per-component event keys only after actual clip start.
struct AICompanionDayPolicy {
    struct Shift: Equatable { let start:Int; let end:Int }
    struct Settings {
        var bedtime=1410, restWake=510, preworkLead=30, slot=30, recent=2
        var countdown=30, prepare=15, startGrace=5, offworkGrace=2, sleepGrace=60
    }
    struct Weighted: Equatable { let action:String; let weight:Int }
    struct Choice: Equatable {
        let phase:String; let action:String?; let mode:String; let key:String?
        var nextAction:String?=nil
    }
    struct Span: Equatable { let start:Int; let end:Int; let choice:Choice }
    enum Domain { case life,salary,countdown }
    enum Invalid: Error { case input }
    static let all=Set((1...20).map{String(format:"%02d",$0)})
    static let work=weights([("03",45),("04",27),("05",8),("06",11),("07",9)])
    static let leisure=weights([("13",31),("14",25),("16",29),("17",15)])
    static func weights(_ a:[(String,Int)])->[Weighted] {a.map{Weighted(action:$0.0,weight:$0.1)}}
    let day:String,previousDay:String,seed:String,shifts:[Shift]?,available:Set<String>,settings:Settings,wake:Int

    init(day:String,previousDay:String,shifts:[Shift]?,seed:String,available:Set<String> = AICompanionDayPolicy.all,
         settings:Settings=Settings()) throws {
        guard (0...1439).contains(settings.restWake),settings.restWake<settings.bedtime,settings.bedtime<1440,
              (0...180).contains(settings.preworkLead),(1...60).contains(settings.slot),(0...8).contains(settings.recent),
              (1...60).contains(settings.countdown),(1...60).contains(settings.prepare),
              (1...30).contains(settings.startGrace),(1...30).contains(settings.offworkGrace),(4...120).contains(settings.sleepGrace)
        else {throw Invalid.input}
        if let ss=shifts {
            guard ss.count<=8,ss.allSatisfy({0 <= $0.start && $0.start < $0.end && $0.end <= 1440}),
                  zip(ss,ss.dropFirst()).allSatisfy({$0.0.end <= $0.1.start}) else {throw Invalid.input}
        }
        self.day=day;self.previousDay=previousDay;self.shifts=shifts;self.seed=seed
        self.available=available.intersection(Self.all);self.settings=settings
        self.wake=min(settings.restWake,max(0,(shifts?.first?.start ?? (settings.restWake+settings.preworkLead))-settings.preworkLead))
    }

    // Existing WorkReadout cache validated by caller. Absence = unknown, [] = real day off.
    static func from(readout:WorkReadout?,now:Date,componentID:UUID,role:String,
                     available:Set<String>,settings:Settings=Settings()) throws -> (AICompanionDayPolicy,Int) {
        let today=try CivilDay(at:now)
        guard let previousDate=CivilDay.calendar.date(byAdding:.day,value:-1,to:today.midnight) else{throw Invalid.input}
        let previous=try CivilDay(at:previousDate)
        let row=readout?.days.first(where:{$0.date==today.description})
        let shifts=row?.shifts.map{Shift(start:$0.start,end:$0.end)}
        let s=max(0,min(86399,Int(floor(now.timeIntervalSince(today.midnight)))))
        let p=try Self(day:today.description,previousDay:previous.description,shifts:shifts,
                       seed:componentID.uuidString.lowercased()+"|"+role,available:available,settings:settings)
        return (p,s)
    }

    private func single(_ id:String, fallback:String)->[Weighted] {
        Self.weights([(available.contains(id) ? id:fallback,100)])
    }
    private func phase(_ m:Int)->(String,[Weighted]) {
        guard let ss=shifts else{return ("unknown",[])}
        if let first=ss.first,let last=ss.last {
            if ss.contains(where:{$0.start<=m && m<$0.end}) {
                if m>=max(last.start,last.end-settings.countdown) {
                    return ("countdown",available.contains("11") ? Self.weights([("11",100)]):Self.work)
                }
                return ("work",Self.work)
            }
            if first.start<=m && m<last.end {
                let prior=ss.filter{$0.end<=m}.map(\.end).max()!
                let following=ss.filter{$0.start>m}.map(\.start).min()!
                let lunch=max(prior,660)
                if lunch<min(following,870) && lunch<=m && m<min(following,870) {
                    if m<min(following,lunch+30) {return ("lunch",single("08",fallback:"16"))}
                    if following-lunch>=45 {return ("nap",single("09",fallback:"16"))}
                    return ("break",Self.weights([("16",55),("06",45)]))
                }
                return ("awaitingWork",Self.weights([("06",35),("07",30),("04",35)]))
            }
            if max(0,first.start-settings.preworkLead)<=m && m<first.start {
                return ("prework",single("02",fallback:"16"))
            }
        }
        if m<wake || m>=settings.bedtime {return ("sleep",Self.weights([("20",100)]))}
        if let first=ss.first,m<first.start{return ("beforeWorkFree",Self.weights([("16",60),("06",40)]))}
        if ss.isEmpty && 690<=m && m<735{return ("lunch",single("08",fallback:"16"))}
        if ss.isEmpty && 735<=m && m<810{return ("nap",single("09",fallback:"16"))}
        if ss.isEmpty && m<wake+45{return ("morning",single("02",fallback:"16"))}
        let dinner=max(1050,ss.last?.end ?? 0)
        let dinnerEnd=min(settings.bedtime-60,max(1170,dinner+30))
        if dinner<=m && m<dinnerEnd{return ("dinner",Self.weights([("15",65),("13",15),("14",10),("16",10)]))}
        if settings.bedtime-60<=m && m<settings.bedtime{return ("winddown",Self.weights([("16",60),("14",40)]))}
        return (ss.isEmpty ? "dayoff":"afterwork",Self.leisure)
    }
    private func draw(_ key:String,_ total:Int)->Int {
        let digest=SHA256.hash(data:Data((seed+"|"+key).utf8))
        return Int(digest.prefix(8).reduce(UInt64(0)) { ($0<<8)|UInt64($1) } % UInt64(total))
    }
    func spans()->[Span] {
        var out=[Span](),recent=[String](),start=0,workSeen=Set<String>(),leisureSeen=Set<String>()
        var dinnerSeen=false,workSlots=0,phoneSlots=0
        while start<1440 {
            let (p,pool)=phase(start)
            var end=min(1440,(start/settings.slot+1)*settings.slot)
            if start+1<end {
                for i in start+1..<end {
                    let (np,nw)=phase(i)
                    if np != p || nw != pool {end=i;break}
                }
            }
            var good=pool.filter{available.contains($0.action)}
            if (p=="work" || (p=="countdown" && !available.contains("11"))) &&
                available.isDisjoint(with:["03","04"]) {good=good.filter{$0.action != "05"}}
            var c=good.filter{!recent.contains($0.action)}
            if c.isEmpty {c=good}
            if c.contains(where:{$0.action=="05"}) {
                var non=c.filter{$0.action != "05"}
                if non.isEmpty {non=good.filter{$0.action != "05"}}
                let cap=non.reduce(0){$0+$1.weight}/3
                c=non+(cap>0 ? Self.weights([("05",min(8,cap))]):[])
            }
            if p=="work" {
                if workSlots<3 || (phoneSlots+1)*4>workSlots+1 {c=c.filter{$0.action != "05"}}
                let fresh=c.filter{!workSeen.contains($0.action) && $0.action != "05"}
                if !fresh.isEmpty {c=fresh}
                else if !workSeen.contains("05") && workSlots>=4 && (phoneSlots+1)*4<=workSlots+1 &&
                    good.contains(where:{$0.action=="05"}) {c=Self.weights([("05",1)])}
                else {
                    let unvisited=c.filter{!workSeen.contains($0.action)}
                    if !unvisited.isEmpty {c=unvisited}
                }
            }
            if p=="afterwork" || p=="dayoff" {
                let fresh=c.filter{!leisureSeen.contains($0.action)}
                if !fresh.isEmpty {c=fresh}
            }
            if p=="dinner" && !dinnerSeen && available.contains("15") {c=Self.weights([("15",1)])}
            var choice=Choice(phase:p,action:nil,mode:"unavailable",key:nil)
            if !c.isEmpty {
                if p=="sleep" {
                    choice=Choice(phase:p,action:"20",mode:"continuous",key:(start<wake ? previousDay:day)+":sleep")
                } else {
                    let key=day+":slot:"+String(format:"%04d",start)+":"+p
                    var n=draw(key,c.reduce(0){$0+$1.weight})
                    var id=c[0].action
                    for w in c {if n<w.weight {id=w.action;break};n-=w.weight}
                    choice=Choice(phase:p,action:id,mode:"ambient",key:key)
                    if p=="work" {workSeen.insert(id);workSlots+=1;if id=="05"{phoneSlots+=1}}
                    if ["afterwork","dayoff","dinner"].contains(p) && ["13","14","16","17"].contains(id) {leisureSeen.insert(id)}
                    if p=="dinner" && id=="15" {dinnerSeen=true}
                    if settings.recent>0 {recent=Array((recent+[id]).suffix(settings.recent))}
                }
            }
            if let last=out.last,last.choice==choice {out[out.count-1]=Span(start:last.start,end:end*60,choice:choice)}
            else {out.append(Span(start:start*60,end:end*60,choice:choice))}
            start=end
        }
        return out
    }
    func choose(second:Int,spans:[Span],domain:Domain = .life,consumed:Set<String> = [],
                salaryEvent:String?=nil,actualAccrual:Bool=false,observedSleepBoundary:Bool=false)->Choice {
        guard let span=spans.first(where:{$0.start<=second && second<$0.end}) else{
            return Choice(phase:"unknown",action:nil,mode:"unavailable",key:nil)
        }
        let base=span.choice
        switch domain {
        case .salary:
            if let event=salaryEvent,!event.isEmpty,actualAccrual,available.contains("10"),
                shifts?.contains(where:{$0.start*60<=second && second<$0.end*60})==true {
                let key=day+":salary:"+event
                if !consumed.contains(key){return Choice(phase:"salary",action:"10",mode:"once",key:key)}
            }
            return Choice(phase:"salary",action:nil,mode:"unavailable",key:nil)
        case .countdown:
            return base.phase=="countdown" && available.contains("11") ? base:Choice(phase:"countdown",action:nil,mode:"unavailable",key:nil)
        case .life:break
        }
        guard let ss=shifts else{return base}
        if let first=ss.first,let last=ss.last {
            let a=first.start*60,b=last.end*60
            let startKey=day+":start:"+String(a),offKey=day+":offwork:"+String(b)
            if available.contains("01") && !consumed.contains(startKey) && base.phase != "countdown" &&
                base.phase != "sleep" && max(0,a-settings.prepare*60)<=second && second<a+settings.startGrace*60 {
                return Choice(phase:"prework",action:"01",mode:"once",key:startKey)
            }
            if base.phase != "sleep" && available.contains("12") && !consumed.contains(offKey) &&
                b<=second && second<min(86400,b+settings.offworkGrace*60) {
                return Choice(phase:"afterwork",action:"12",mode:"once",key:offKey)
            }
        }
        let yawn=day+":yawn"
        if base.phase=="winddown" && available.contains("18") && !consumed.contains(yawn) &&
            (settings.bedtime-5)*60<=second && second<settings.bedtime*60 {
            return Choice(phase:"winddown",action:"18",mode:"once",key:yawn)
        }
        if base.action=="20" && available.contains("19") && observedSleepBoundary &&
            span.start>0 && second-span.start<settings.sleepGrace,let baseKey=base.key {
            let key=baseKey+":entry"
            if !consumed.contains(key){return Choice(phase:"sleep",action:"19",mode:"once",key:key,nextAction:"20")}
        }
        return base
    }
    func nextBoundary(second:Int,spans:[Span])->Int? {
        guard let span=spans.first(where:{$0.start<=second && second<$0.end}) else{return nil}
        var boundaries=[span.end,(settings.bedtime-5)*60]
        if let first=shifts?.first,let last=shifts?.last {
            let a=first.start*60,b=last.end*60
            boundaries += [max(0,a-settings.prepare*60),a,a+settings.startGrace*60,b,min(86400,b+settings.offworkGrace*60)]
        }
        return boundaries.filter{$0>second && $0<=86400}.min()
    }
}
