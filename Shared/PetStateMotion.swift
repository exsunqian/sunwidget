import Foundation

// Replace the prior NativePetAction declaration in WidgetModels.swift with
// this expanded action enum as a separate source file. The installed tested
// original pose glyphs are preserved exactly; only additional poses are added.
enum NativePetAction:String,CaseIterable {
    case pig,pigNap,pigSleep,penguinStep,penguinRest,penguinSleep,otter,otterSun,otterCloud,otterSnow,otterWind,otterNight,otterUnknown
    case rabbitHop,rabbitSalary,penguinSalary,otterSalary,snakeSalary,monkeySalary,penguinRain,otterAnticipate,horseSalary,dogWalk,dogSalary,roosterSalary,ratSalary
    case dragonSalary,goatSalary,snakeAttention,oxSalary,rabbitAnticipate,rabbitGame
    var species:NativePetSpecies {
        switch self{
        case .rabbitGame:return .rabbit
        case .rabbitAnticipate:return .rabbit
        case .oxSalary:return .ox
        case .snakeAttention:return .snake
        case .dragonSalary:return .dragon
        case .goatSalary:return .goat
        case .rabbitHop:return .rabbit
        case .rabbitSalary:return .rabbit
        case .penguinSalary:return .penguin
        case .otterSalary:return .otter
        case .snakeSalary:return .snake
        case .monkeySalary:return .monkey
        case .penguinRain:return .penguin
        case .otterAnticipate:return .otter
        case .horseSalary:return .horse
        case .dogWalk:return .dog
        case .dogSalary:return .dog
        case .roosterSalary:return .rooster
        case .ratSalary:return .rat
        case .pig,.pigNap,.pigSleep:return .pig
        case .penguinStep,.penguinRest,.penguinSleep:return .penguin
        case .otter,.otterSun,.otterCloud,.otterSnow,.otterWind,.otterNight,.otterUnknown:return .otter
        }
    }
    private var assetSuffix:String {
        switch self{
        case .rabbitGame:return "RabbitGame"
        case .rabbitAnticipate:return "RabbitAnticipate"
        case .oxSalary:return "OxSalary"
        case .snakeAttention:return "SnakeAttention"
        case .dragonSalary:return "DragonSalary"
        case .goatSalary:return "GoatSalary"
        case .rabbitHop:return "RabbitHop"
        case .rabbitSalary:return "RabbitSalary"
        case .penguinSalary:return "PenguinSalary"
        case .otterSalary:return "OtterSalary"
        case .snakeSalary:return "SnakeSalary"
        case .monkeySalary:return "MonkeySalary"
        case .penguinRain:return "PenguinRain"
        case .otterAnticipate:return "OtterAnticipate"
        case .horseSalary:return "HorseSalary"
        case .dogWalk:return "DogWalk"
        case .dogSalary:return "DogSalary"
        case .roosterSalary:return "RoosterSalary"
        case .ratSalary:return "RatSalary"
        case .pig:return "Pig"
        case .pigNap:return "PigNap"
        case .pigSleep:return "PigSleep"
        case .penguinStep:return "Penguin"
        case .penguinRest:return "PenguinRest"
        case .penguinSleep:return "PenguinSleep"
        case .otter:return "Otter"
        case .otterSun:return "OtterSun"
        case .otterCloud:return "OtterCloud"
        case .otterSnow:return "OtterSnow"
        case .otterWind:return "OtterWind"
        case .otterNight:return "OtterNight"
        case .otterUnknown:return "OtterUnknown"
        }
    }
    var font:String{"PetPose"+assetSuffix+"-Regular"}
    var still:String{"PetStill"+assetSuffix}
    var hasMotionGlyph:Bool{self != .otterUnknown}
    var drawsRain:Bool{self == .otter || self == .penguinRain}
    var fullBounds:NativePoseBounds {
        switch self{
        case .rabbitGame:return .init(left:21,top:5,right:139,bottom:147)
        case .rabbitAnticipate:return .init(left:19,top:3,right:147,bottom:147)
        case .oxSalary:return .init(left:13,top:4,right:159,bottom:147)
        case .snakeAttention:return .init(left:10,top:12,right:147,bottom:147)
        case .dragonSalary:return .init(left:12,top:12,right:148,bottom:140)
        case .goatSalary:return .init(left:19,top:6,right:149,bottom:147)
        case .rabbitHop:return .init(left:20,top:3,right:142,bottom:149)
        case .rabbitSalary:return .init(left:21,top:2,right:143,bottom:147)
        case .penguinSalary:return .init(left:27,top:6,right:146,bottom:146)
        case .otterSalary:return .init(left:13,top:4,right:150,bottom:147)
        case .snakeSalary:return .init(left:7,top:8,right:154,bottom:155)
        case .monkeySalary:return .init(left:6,top:8,right:153,bottom:155)
        case .penguinRain:return .init(left:16,top:5,right:142,bottom:147)
        case .otterAnticipate:return .init(left:28,top:36,right:157,bottom:146)
        case .horseSalary:return .init(left:7,top:3,right:153,bottom:150)
        case .dogWalk:return .init(left:6,top:8,right:156,bottom:149)
        case .dogSalary:return .init(left:8,top:9,right:158,bottom:148)
        case .roosterSalary:return .init(left:8,top:9,right:154,bottom:150)
        case .ratSalary:return .init(left:6,top:3,right:157,bottom:149)
        case .pig:return .init(left:30,top:19,right:130,bottom:158)
        case .pigNap:return .init(left:2,top:23,right:158,bottom:158)
        case .pigSleep:return .init(left:3,top:27,right:158,bottom:158)
        case .penguinStep:return .init(left:34,top:12,right:132,bottom:148)
        case .penguinRest:return .init(left:3,top:36,right:158,bottom:158)
        case .penguinSleep:return .init(left:2,top:26,right:157,bottom:158)
        case .otter:return .init(left:17,top:11,right:143,bottom:156)
        case .otterSun:return .init(left:4,top:8,right:153,bottom:158)
        case .otterCloud:return .init(left:3,top:11,right:152,bottom:157)
        case .otterSnow:return .init(left:5,top:3,right:151,bottom:158)
        case .otterWind:return .init(left:3,top:29,right:151,bottom:158)
        case .otterNight:return .init(left:6,top:29,right:157,bottom:158)
        case .otterUnknown:return .init(left:3,top:11,right:149,bottom:157)
        }
    }
    var bodyBounds:NativePoseBounds {
        switch self{
        case .rabbitGame:return .init(left:24,top:13,right:138,bottom:147)
        case .rabbitAnticipate:return .init(left:21,top:9,right:138,bottom:147)
        case .oxSalary:return .init(left:13,top:4,right:149,bottom:147)
        case .snakeAttention:return .init(left:14,top:12,right:135,bottom:146)
        case .dragonSalary:return .init(left:16,top:12,right:141,bottom:139)
        case .goatSalary:return .init(left:20,top:7,right:139,bottom:147)
        case .rabbitHop:return .init(left:20,top:8,right:138,bottom:148)
        case .rabbitSalary:return .init(left:31,top:25,right:136,bottom:147)
        case .penguinSalary:return .init(left:30,top:13,right:130,bottom:146)
        case .otterSalary:return .init(left:15,top:14,right:144,bottom:146)
        case .snakeSalary:return .init(left:7,top:9,right:153,bottom:155)
        case .monkeySalary:return .init(left:12,top:8,right:153,bottom:155)
        case .penguinRain:return .init(left:25,top:6,right:139,bottom:147)
        case .otterAnticipate:return .init(left:30,top:40,right:136,bottom:146)
        case .horseSalary:return .init(left:16,top:4,right:153,bottom:150)
        case .dogWalk:return .init(left:10,top:11,right:154,bottom:149)
        case .dogSalary:return .init(left:14,top:12,right:153,bottom:148)
        case .roosterSalary:return .init(left:14,top:9,right:145,bottom:150)
        case .ratSalary:return .init(left:15,top:4,right:155,bottom:149)
        case .pig:return .init(left:33,top:41,right:127,bottom:155)
        case .pigNap:return .init(left:37,top:58,right:145,bottom:130)
        case .pigSleep:return .init(left:5,top:58,right:117,bottom:151)
        case .penguinStep:return .init(left:37,top:15,right:129,bottom:146)
        case .penguinRest:return .init(left:44,top:37,right:130,bottom:133)
        case .penguinSleep:return .init(left:11,top:57,right:109,bottom:135)
        case .otter:return .init(left:20,top:13,right:141,bottom:154)
        case .otterSun:return .init(left:7,top:11,right:150,bottom:157)
        case .otterCloud,.otterUnknown:return .init(left:6,top:13,right:145,bottom:156)
        case .otterSnow:return .init(left:8,top:14,right:147,bottom:157)
        case .otterWind:return .init(left:7,top:55,right:106,bottom:157)
        case .otterNight:return .init(left:8,top:84,right:155,bottom:157)
        }
    }
    static func weatherScene(_ scene:WeatherScene)->Self {
        switch scene {
        case .sun:return .otterSun;case .cloud:return .otterCloud;case .rain:return .otter
        case .snow:return .otterSnow;case .wind:return .otterWind;case .night:return .otterNight
        case .unknown:return .otterUnknown
        }
    }
}

extension WeatherRainLevel {
    var nativeMotionFont:String? {
        switch self {case .none:return nil;case .light:return "PetRainLight-Regular";case .medium:return "PetRainFast-Regular";case .heavy:return "PetRainHeavy-Regular"}
    }
}

extension NativePetSpecies {
    /// Match the approved legacy SWT night's 23:30–08:30 boundaries, not
    /// phone time zone or an undocumented AI guess. A real work segment or
    /// overtime takes precedence over a clock-based rest/sleep preference.
    static func sleepingHours(at date:Date)->Bool {
        let c=CivilDay.calendar.dateComponents([.hour,.minute],from:date)
        let m=(c.hour ?? 0)*60+(c.minute ?? 0)
        return m>=23*60+30 || m<8*60+30
    }
    /// The Rabbit anticipation is a context-specific final-shift-end motion.
    /// It is never inferred from editable labels or a generic "working" state.
    static let rabbitAnticipationLead:TimeInterval = 30*60
    func stateAction(kind:ModuleKind,phase:WorkPhase?,at date:Date,scheduledEnd:Date?=nil)->NativePetAction? {
        let sleeping=Self.sleepingHours(at:date)
        // No schedule is not a Sunday or a payday. Only an approved neutral
        // whole-body gesture can accompany the unchanged missing-data message.
        guard let phase,phase != .unknown else{
            return self == .rabbit && (kind == .earnedToday || kind == .offDutyCountdown) && !sleeping ? .rabbitHop:nil
        }
        switch (self,kind,phase){
        case (.pig,.earnedToday,.working):return .pig
        case (.rabbit,.earnedToday,.working):return .rabbitSalary
        case (.penguin,.earnedToday,.working):return .penguinSalary
        case (.otter,.earnedToday,.working):return .otterSalary
        case (.snake,.earnedToday,.working):return .snakeSalary
        case (.monkey,.earnedToday,.working):return .monkeySalary
        case (.horse,.earnedToday,.working):return .horseSalary
        case (.dog,.earnedToday,.working):return .dogSalary
        case (.rooster,.earnedToday,.working):return .roosterSalary
        case (.rat,.earnedToday,.working):return .ratSalary
        case (.ox,.earnedToday,.working):return .oxSalary
        case (.dragon,.earnedToday,.working):return .dragonSalary
        case (.goat,.earnedToday,.working):return .goatSalary
        case (.rabbit,.offDutyCountdown,.working):
            guard let scheduledEnd else{return nil}
            let remaining=scheduledEnd.timeIntervalSince(date)
            return remaining>0 && remaining<=Self.rabbitAnticipationLead ? .rabbitAnticipate:nil
        // Leisure is allowed only after the actual last shift, or on an
        // explicitly scheduled day off, in the established waking window.
        // Midday breaks and pre-work are not a home-gaming claim.
        case (.rabbit,.offDutyCountdown,.afterWork),(.rabbit,.offDutyCountdown,.dayOff),
             (.rabbit,.earnedToday,.afterWork),(.rabbit,.earnedToday,.dayOff):
            return sleeping ? nil:.rabbitGame
        case (.otter,.offDutyCountdown,.working):return .otterAnticipate
        case (.pig,.earnedToday,.onBreak),(.pig,.earnedToday,.beforeWork),
             (.pig,.earnedToday,.afterWork),(.pig,.earnedToday,.dayOff):return sleeping ? .pigSleep:.pigNap
        case (.penguin,.offDutyCountdown,.working):return .penguinStep
        case (.penguin,.offDutyCountdown,.onBreak):return sleeping ? .penguinSleep:.penguinRest
        case (.penguin,.offDutyCountdown,.beforeWork),(.penguin,.offDutyCountdown,.afterWork),(.penguin,.offDutyCountdown,.dayOff):return sleeping ? .penguinSleep:.penguinRest
        default:return nil
        }
    }
    /// Known approved poster only; text represents selected example state, never
    /// an assumption about a live work calendar. Real weather is sourced only
    /// from the chosen city's readout. Unknown weather remains a static actor.
    func stateAction(title:String,metric:String,subtitle:String,at date:Date,weather:WeatherReadout?)->NativePetAction? {
        let status=title+" "+metric+" "+subtitle
        switch self {
        case .pig:
            if ["睡觉","睡眠","晚安"].contains(where:status.contains){return .pigSleep}
            if ["已下班","下班啦","今日已下班","午休","休息","还没上班","未上班","周末"].contains(where:status.contains){return Self.sleepingHours(at:date) ? .pigSleep:.pigNap}
            if ["工作","上班","累计","工资","预估","估算"].contains(where:status.contains){return .pig}
            return nil
        case .penguin:
            if ["睡觉","睡眠","已睡","晚安"].contains(where:status.contains){return .penguinSleep}
            if ["已下班","下班啦","放松","游戏","休息","周末","午休"].contains(where:status.contains){return Self.sleepingHours(at:date) ? .penguinSleep:.penguinRest}
            if ["距下班","距离下班","工作中","上班中","快下班"].contains(where:status.contains){return .penguinStep}
            return nil
        case .otter:
            return .weatherScene(weather?.scene(at:date) ?? .unknown)
        default:return nil
        }
    }
    var neutralStillAction:NativePetAction? {
        switch self{case .pig:return .pigNap;case .penguin:return .penguinRest;case .otter:return .otterUnknown;default:return nil}
    }
}

extension NativePetSpecies {
    func explicitScenePreview(kind:ModuleKind,at date:Date,phase:WorkPhase?=nil)->NativePetAction? {
        // Preserve the existing single labelled scene-preview selection.
        // Rabbit shows the game only in a trusted awake leisure context;
        // otherwise the existing explicit anticipation demonstration remains.
        if self == .rabbit && kind == .offDutyCountdown{
            return stateAction(kind:kind,phase:phase,at:date) == .rabbitGame ? .rabbitGame:.rabbitAnticipate
        }
        return stateAction(kind:kind,phase:.working,at:date) ?? explicitGenericPreview
    }
    func explicitLegacyScenePreview(original:NativePetSpecies,at date:Date)->NativePetAction? {
        if original == .otter { return self == .penguin ? .penguinRain:explicitGenericPreview }
        return explicitScenePreview(kind:original == .pig ? .earnedToday:.offDutyCountdown,at:date)
    }
    /// User-selected generic attention demonstration only; never a real work/weather state.
    var explicitAttentionPreview:NativePetAction? { self == .snake ? .snakeAttention:nil }
    var explicitGenericPreview:NativePetAction? { self == .rabbit ? .rabbitHop:self == .dog ? .dogWalk:nil }
    func replacementAction(original:NativePetSpecies,title:String,metric:String,subtitle:String,at date:Date,weather:WeatherReadout?)->NativePetAction? {
        if original == .otter { return self == .penguin && weather?.scene(at:date) == .rain ? .penguinRain:nil }
        // Legacy poster text is user-editable and has no trusted WorkReadout.
        // New automatic work animations are only driven by composition work state.
        return nil
    }
}

// Include the independent illustrated sleep boundary along with actual work
// intervals. This schedules a small finite native timeline; the OS chooses
// delivery and there are no private refresh loops.
enum NativePetStateTimeline {
    /// Deterministic candidates for the Rabbit off-duty timeline only.
    /// Actual shift boundaries remain responsible for late short shifts whose
    /// 30-minute threshold falls within a break. The current provider's
    /// horizon, cap and ordinary refresh budget must remain authoritative.
    static func rabbitAnticipationBoundaries(_ readout:WorkReadout,after date:Date,horizon:Date?=nil)->[Date] {
        let calendar=CivilDay.calendar,hardEnd=date.addingTimeInterval(36*3600)
        let limit=min(horizon ?? hardEnd,hardEnd),day=calendar.startOfDay(for:date)
        guard limit>date else{return []}
        var result:[Date]=[]
        for offset in 0...2 {
            guard let midnight=calendar.date(byAdding:.day,value:offset,to:day),
                  let end=readout.reading(at:midnight)?.stops else{continue}
            let candidate=end.addingTimeInterval(-NativePetSpecies.rabbitAnticipationLead)
            guard candidate>date,candidate<=limit,
                  let reading=readout.reading(at:candidate),reading.phase == .working,reading.stops==end else{continue}
            result.append(candidate)
        }
        return Array(Set(result)).sorted()
    }
    static func restBoundaries(after date:Date)->[Date] {
        let c=CivilDay.calendar,horizon=date.addingTimeInterval(36*3600),d=c.startOfDay(for:date)
        var candidates:[Date]=[]
        let seconds:[Double]=[30600,84600]
        for day in 0...2 {
            guard let start=c.date(byAdding:.day,value:day,to:d) else{continue}
            for interval in seconds {
                let next=start.addingTimeInterval(interval)
                if next>date,next<=horizon{candidates.append(next)}
            }
        }
        return candidates.sorted()
    }
    struct Schedule:Equatable {
        let boundaries:[Date]
        /// Reload from the last delivered boundary, before any omitted one.
        /// WidgetKit schedules the request; exact-time reload is not promised.
        let refreshAfter:Date?
        /// A capped schedule already owns that last valid entry. If the cap
        /// leads the normal earnings refresh, retain the entry while asking
        /// WidgetKit to reload. A real earnings expiry takes precedence at
        /// equality: preserve the original strict before-refresh policy.
        func salaryWindow(refresh:Date)->(boundaries:[Date],refreshAfter:Date){
            if let cap=refreshAfter,cap<refresh{
                return (boundaries.filter{$0<=cap},cap)
            }
            return (boundaries.filter{$0<refresh},refresh)
        }
    }
    static func schedule(_ readout:WorkReadout,after date:Date,rabbitCountdown:Bool=false)->Schedule{
        let work=NativePetTimeline.upcoming(readout,after:date)
        let sleep=restBoundaries(after:date).filter{readout.reading(at:$0) != nil}
        let anticipation=rabbitCountdown ? rabbitAnticipationBoundaries(readout,after:date):[]
        let candidates=Array(Set(work+sleep+anticipation)).sorted()
        let first=Array(candidates.prefix(12))
        return .init(boundaries:first,refreshAfter:candidates.count>first.count ? first.last:nil)
    }
    static func upcoming(_ readout:WorkReadout,after date:Date)->[Date]{
        schedule(readout,after:date).boundaries
    }
}
