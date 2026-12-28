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
    static let rabbitAnticipationLead:TimeInterval = LivingPetSceneState.anticipationLead
    func stateAction(kind:ModuleKind,phase:WorkPhase?,at date:Date,scheduledEnd:Date?=nil)->NativePetAction? {
        guard let state=LivingPetSceneState.work(kind:kind,phase:phase,at:date,scheduledEnd:scheduledEnd) else{return nil}
        return LivingPetBehaviorResolver.legacyAction(species:self,state:state)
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
            return LivingPetBehaviorResolver.legacyAction(species:self,state:.weather(weather,at:date))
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
        if original == .otter { return self == .penguin ? LivingPetBehaviorResolver.legacyAction(species:self,state:.weather(weather,at:date)):nil }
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
        approachBoundaries(readout,after:date,horizon:horizon,lead:LivingPetSceneState.anticipationLead)
    }
    static func approachBoundaries(_ readout:WorkReadout,after date:Date,horizon:Date?=nil,lead:TimeInterval)->[Date] {
        let calendar=CivilDay.calendar,hardEnd=date.addingTimeInterval(36*3600)
        let limit=min(horizon ?? hardEnd,hardEnd),day=calendar.startOfDay(for:date)
        guard limit>date else{return []}
        var result:[Date]=[]
        for offset in 0...2 {
            guard let midnight=calendar.date(byAdding:.day,value:offset,to:day),
                  let end=readout.reading(at:midnight)?.stops else{continue}
            let candidate=end.addingTimeInterval(-lead)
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

    // Additional v2 story transitions are derived from actual rows, not
    // elapsed screen time. Work starts/stops themselves remain in the native
    // work boundary list. Expiry boundaries prevent replaying a transition.
    static func episodeTransitionBoundaries(_ readout:WorkReadout,after date:Date)->[Date]{
        let calendar=CivilDay.calendar,horizon=date.addingTimeInterval(36*3600),day=calendar.startOfDay(for:date)
        var result:[Date]=[]
        for offset in 0...2 {
            guard let midnight=calendar.date(byAdding:.day,value:offset,to:day),
                  let today=try? CivilDay(at:midnight),
                  let row=readout.days.first(where:{$0.date==today.description}) else{continue}
            if let first=row.shifts.first {
                let firstStart=midnight.addingTimeInterval(Double(first.start*60))
                let prepare=firstStart.addingTimeInterval(-LivingPetSceneState.prepareLead)
                if let reading=readout.reading(at:prepare),reading.phase == .beforeWork,reading.nextBoundary==firstStart{
                    result.append(prepare)
                }
            }
            if let end=readout.reading(at:midnight)?.stops,
               let atStop=readout.reading(at:end),atStop.phase == .afterWork,atStop.stops==end{
                result.append(end.addingTimeInterval(LivingPetSceneState.celebrationWindow))
                if NativePetSpecies.sleepingHours(at:end){
                    result.append(end.addingTimeInterval(LivingPetSceneState.sleepTransitionWindow))
                }
            }
            result.append(midnight.addingTimeInterval(84600+LivingPetSceneState.sleepTransitionWindow))
        }
        return Array(Set(result.filter{$0>date && $0<=horizon && readout.reading(at:$0) != nil})).sorted()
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
        schedule(readout,after:date,capabilities:.init(tracksRest:true,tracksAnticipation:rabbitCountdown,
                 tracksV2PackingAndCelebration:false,tracksStories:false))
    }
    static func schedule(_ readout:WorkReadout,after date:Date,capabilities:LivingPetTimelineCapabilities,
                         optionalStoryBoundaries:[Date]=[])->Schedule{
        let work=NativePetTimeline.upcoming(readout,after:date)
        let sleep=capabilities.tracksRest ? restBoundaries(after:date).filter{readout.reading(at:$0) != nil}:[]
        let anticipation=capabilities.tracksAnticipation ? approachBoundaries(readout,after:date,lead:LivingPetSceneState.anticipationLead):[]
        let packing=capabilities.tracksAnticipation && capabilities.tracksV2PackingAndCelebration
            ? approachBoundaries(readout,after:date,lead:LivingPetSceneState.packingLead):[]
        let transitions=capabilities.tracksV2PackingAndCelebration ? episodeTransitionBoundaries(readout,after:date):[]
        let important=Array(Set(work+sleep+anticipation)).sorted()
        let hard=Array(important.prefix(12))
        let refresh=important.count>hard.count ? hard.last:nil
        // Extra preparation/packing/finish windows must not replace a real
        // shift. Their player must be independently verified before enable.
        let transitionsReady=Array(Set(packing+transitions)).sorted().filter{!hard.contains($0)}
            .prefix(max(0,12-hard.count))
        let first=(hard+Array(transitionsReady)).sorted()
        // Optional story changes are never allowed to evict a business state
        // boundary. Limit extras to two inside the next hour. A salary or
        // weather refresh may shorten this window further at the provider.
        guard capabilities.tracksStories,first.count<12 else{return .init(boundaries:first,refreshAfter:refresh)}
        let nextHour=date.addingTimeInterval(3600)
        let extras=Array(Set(optionalStoryBoundaries)).sorted().filter{
            $0>date && $0<=nextHour && !first.contains($0) && readout.reading(at:$0) != nil
        }.prefix(min(2,12-first.count))
        return .init(boundaries:(first+Array(extras)).sorted(),refreshAfter:refresh)
    }
    static func upcoming(_ readout:WorkReadout,after date:Date)->[Date]{
        schedule(readout,after:date).boundaries
    }
}

// MARK: - Living pets: scene state and versioned role/clip identity

// Component identity and settings are deliberately outside this layer. The
// route operates on typed readings; no title matching, persistence, network
// requests, or changes to the user's selected widget kind.
enum LivingPetScene:String,CaseIterable {
    case salary, countdown, weather
}

// A new sheep is NOT the legacy Goat asset. V1 saved raw values continue to
// decode through NativePetSpecies; never normalize "goat" to "sheep".
enum LivingPetRole:String,CaseIterable {
    case pig, penguin, rabbit, sheep
    var label:String {switch self{
    case .pig:return "小猪";case .penguin:return "企鹅";case .rabbit:return "小兔";case .sheep:return "绵羊"
    }}

    init?(legacy:NativePetSpecies) {
        switch legacy{
        case .pig:self = .pig
        case .penguin:self = .penguin
        case .rabbit:self = .rabbit
        default:return nil
        }
    }
}

enum LivingPetCue:String,CaseIterable {
    case earning, notEarning, salaryUnavailable
    case regularWork, towardFinalStop, beforeWork, breakTime, homeLeisure, asleep, missingSchedule
    case sun, cloud, rain, snow, wind, night, unknownWeather

    init(weather:WeatherScene) {
        switch weather{
        case .sun:self = .sun
        case .cloud:self = .cloud
        case .rain:self = .rain
        case .snow:self = .snow
        case .wind:self = .wind
        case .night:self = .night
        case .unknown:self = .unknownWeather
        }
    }
}

enum LivingPetWeatherQuality:String {
    case currentObservation, forecast, staleObservation, unavailable
}

enum LivingPetRainStrength:String {
    // A present, unquantified shower still needs continuous rain. This is
    // distinct from no rain and must not be sent to V1's .none mask.
    case noRain, unquantified, light, medium, heavy
}
enum LivingPetPayStatus:String {
    case positive, zero, unavailable
}

// LegacyPhase and legacyWeather retain the exact V1 presentation behavior
// while new manifests use the stricter cues. This type isn't serialized.
struct LivingPetSceneState:Equatable {
    let scene:LivingPetScene,cue:LivingPetCue
    var legacyPhase:WorkPhase? = nil
    var awake=true
    var legacyWeather:WeatherScene = .unknown
    var weatherQuality:LivingPetWeatherQuality = .unavailable
    var rainStrength:LivingPetRainStrength = .noRain
    var finalFiveMinutes=false
    var justFinished=false
    var preparingSoon=false
    var sleepTransition=false
    var hazardousPrecipitation=false

    static let anticipationLead:TimeInterval=30*60
    static let packingLead:TimeInterval=5*60
    static let celebrationWindow:TimeInterval=2*60
    static let prepareLead:TimeInterval=30*60
    static let sleepTransitionWindow:TimeInterval=5*60
    static func work(kind:ModuleKind,phase:WorkPhase?,at date:Date,scheduledEnd:Date?=nil,nextBoundary:Date?=nil,payStatus:LivingPetPayStatus = .unavailable)->Self? {
        let scene:LivingPetScene
        switch kind{
        case .earnedToday:scene = .salary
        case .offDutyCountdown:scene = .countdown
        default:return nil
        }
        let awake = !NativePetSpecies.sleepingHours(at:date)
        let cue:LivingPetCue
        switch phase {
        case nil,.some(.unknown):cue = .missingSchedule
        case .some(.working):
            if scene == .salary {
                // A valid configuration can yield exactly zero at the start
                // of a shift; "unknown" is not the same as zero earned.
                switch payStatus{
                case .positive:cue = .earning
                case .zero:cue = .notEarning
                case .unavailable:cue = .salaryUnavailable
                }
            }else{
                let remaining=scheduledEnd?.timeIntervalSince(date)
                cue = remaining.map{$0>0 && $0<=anticipationLead} == true ? .towardFinalStop:.regularWork
            }
        case .some(.onBreak):
            cue = scene == .salary ? .notEarning:.breakTime
        case .some(.beforeWork):
            cue = scene == .salary ? .notEarning:.beforeWork
        case .some(.afterWork),.some(.dayOff):
            cue = awake ? .homeLeisure:.asleep
        }
        let remaining=scheduledEnd?.timeIntervalSince(date)
        let finalFive = phase == .working && remaining.map{$0>0 && $0<=packingLead} == true
        let finished = phase == .afterWork && awake && remaining.map{$0<=0 && $0 > -celebrationWindow} == true
        let before=nextBoundary?.timeIntervalSince(date)
        let preparing=phase == .beforeWork && before.map{$0>0 && $0<=prepareLead} == true
        let fields=CivilDay.calendar.dateComponents([.hour,.minute,.second],from:date)
        let secondOfDay=(fields.hour ?? 0)*3600+(fields.minute ?? 0)*60+(fields.second ?? 0)
        let bedtime=secondOfDay>=84600 && secondOfDay<84600+Int(sleepTransitionWindow)
        let lateStop=phase == .afterWork && !awake && remaining.map{$0<=0 && $0 > -sleepTransitionWindow} == true
        let sleepingTransition = !awake && (bedtime || lateStop) && phase != .working && phase != .onBreak
        return .init(scene:scene,cue:cue,legacyPhase:phase,awake:awake,finalFiveMinutes:finalFive,justFinished:finished,
                     preparingSoon:preparing,sleepTransition:sleepingTransition)
    }

    // Read the actual paying segment (not accumulated amount). At 08:30
    // the earned amount is zero even though the current wage rate is positive;
    // after regular work a zero-rate overtime segment may show old earnings.
    private static func payStatus(_ readout:WorkReadout?,reading:WorkReadout.Reading?,at date:Date)->LivingPetPayStatus {
        guard let readout,readout.salaryEnabled,let reading,reading.amount != nil,
              let row=readout.days.first(where:{$0.date==reading.day.description}),
              row.estimateUnavailable != true else{return .unavailable}
        guard reading.phase == .working else{return .zero}
        let elapsed=date.timeIntervalSince(reading.day.midnight)
        if let segments=row.paySegments {
            guard let active=segments.first(where:{Double($0.start*60)<=elapsed && elapsed<Double($0.end*60)}),
                  let value=WorkReadout.number(active.amount) else{return .unavailable}
            return value>0 ? .positive:.zero
        }
        // Older snapshots have only the daily estimate and shifts.
        guard let value=row.dailyEstimate.flatMap(WorkReadout.number) else{return .unavailable}
        return value>0 ? .positive:.zero
    }
    static func earningNow(_ readout:WorkReadout?,at date:Date)->Bool {
        payStatus(readout,reading:readout?.reading(at:date),at:date) == .positive
    }

    static func work(kind:ModuleKind,readout:WorkReadout?,at date:Date)->Self? {
        let reading=readout?.reading(at:date)
        let pay:LivingPetPayStatus = kind == .earnedToday ? payStatus(readout,reading:reading,at:date):.unavailable
        return work(kind:kind,phase:reading?.phase,at:date,scheduledEnd:reading?.stops,nextBoundary:reading?.nextBoundary,payStatus:pay)
    }

    static func weather(_ value:WeatherReadout?,at date:Date)->Self {
        guard let value,value.valid(at:date) else{return .init(scene:.weather,cue:.unknownWeather)}
        let legacy=value.scene(at:date)
        let condition=value.condition(at:date)
        let quality:LivingPetWeatherQuality
        switch condition.source{
        case .observation:quality = value.isStale(at:date) ? .staleObservation:.currentObservation
        case .forecast:quality = .forecast
        case .unavailable:quality = .unavailable
        }
        // Do not turn an older observed rain label into a present-tense
        // animation. Forecasts remain explicitly forecast in the readout.
        let usable=(quality == .currentObservation || quality == .forecast)
        // A thunder-only label is not proof of rain; unquantified shower
        // labels are not a promise of small or medium rain intensity.
        let namedRain=condition.text?.contains("雨") == true
        let scene=usable && (legacy != .rain || namedRain) ? legacy:WeatherScene.unknown
        let cue=LivingPetCue(weather:scene)
        let text=condition.text ?? ""
        let intensity:LivingPetRainStrength
        if cue != .rain{intensity = .noRain}
        else if text.contains("暴雨") || text.contains("大雨") || text.contains("强降雨"){intensity = .heavy}
        else if text.contains("中雨"){intensity = .medium}
        else if ["小雨","毛毛雨","零星雨","微雨","细雨"].contains(where:text.contains){intensity = .light}
        else{intensity = .unquantified}
        let frozen=["冰雹","冰粒","冻雨","雨夹雪"].contains(where:text.contains)
        return .init(scene:.weather,cue:cue,legacyWeather:legacy,weatherQuality:quality,rainStrength:intensity,
                     hazardousPrecipitation:usable && frozen)
    }
}

// The new library has an explicit, immutable clip identity for every semantic
// slot, including artwork not yet drawn. A slot is not an approved asset.
struct LivingPetClipKey:Hashable {
    let role:LivingPetRole,scene:LivingPetScene,cue:LivingPetCue
    var path:String{"LivingPets/v2/\(role.rawValue)/\(scene.rawValue)/\(cue.rawValue)"}
}

enum LivingPetAssetStatus:String {
    case awaitingPoseApproval
}
enum LivingPetStillFallback:Equatable {
    // Legacy approved pose art can be a static reference only when the
    // character identity is still correct. New pig/sheep require new art.
    case sameSpecies(NativePetSpecies)
    case neutralPlaceholder
}

struct LivingPetManifestEntry:Equatable {
    let key:LivingPetClipKey
    let status:LivingPetAssetStatus
    let stillFallback:LivingPetStillFallback
    // These references can be compared at artwork review, not automatically
    // installed as v2. In particular no old pig or goat clip is a candidate.
    let legacyReference:NativePetAction?
}

enum LivingPetManifest {
    static let salaryCore:[LivingPetCue]=[.earning,.notEarning]
    static let countdownCore:[LivingPetCue]=[.towardFinalStop,.homeLeisure]
    static let weatherCore:[LivingPetCue]=[.sun,.cloud,.rain,.snow,.wind,.night]

    static var coreCoverage:[LivingPetClipKey]{
        LivingPetRole.allCases.flatMap{role in
            salaryCore.map{LivingPetClipKey(role:role,scene:.salary,cue:$0)}
                + countdownCore.map{LivingPetClipKey(role:role,scene:.countdown,cue:$0)}
                + weatherCore.map{LivingPetClipKey(role:role,scene:.weather,cue:$0)}
        }
    }
    static func entry(role:LivingPetRole,state:LivingPetSceneState)->LivingPetManifestEntry {
        let reference:NativePetAction?
        switch (role,state.scene,state.cue){
        case (.rabbit,.salary,.earning):reference = .rabbitSalary
        case (.rabbit,.countdown,.towardFinalStop):reference = .rabbitAnticipate
        case (.rabbit,.countdown,.homeLeisure):reference = .rabbitGame
        case (.penguin,.salary,.earning):reference = .penguinSalary
        case (.penguin,.countdown,.homeLeisure):reference = .penguinRest
        case (.penguin,.weather,.rain):reference = .penguinRain
        default:reference = nil
        }
        return .init(key:.init(role:role,scene:state.scene,cue:state.cue),
                     status:.awaitingPoseApproval,
                     stillFallback:role == .rabbit ? .sameSpecies(.rabbit):(role == .penguin ? .sameSpecies(.penguin):.neutralPlaceholder),
                     legacyReference:reference)
    }
}

// Active v1 rendering uses the same typed scene state, but retains original
// asset identities until approved v2 poses and migration are available.
enum LivingPetBehaviorResolver {
    static func legacyAction(species:NativePetSpecies,state:LivingPetSceneState)->NativePetAction?{
        if state.scene == .weather {
            if species == .otter{return .weatherScene(state.legacyWeather)}
            if species == .penguin && state.legacyWeather == .rain{return .penguinRain}
            return nil
        }
        guard let phase=state.legacyPhase,phase != .unknown else{
            return species == .rabbit && state.awake ? .rabbitHop:nil
        }
        if state.scene == .salary && phase == .working {
            switch species{
            case .pig:return .pig
            case .rabbit:return .rabbitSalary
            case .penguin:return .penguinSalary
            case .otter:return .otterSalary
            case .snake:return .snakeSalary
            case .monkey:return .monkeySalary
            case .horse:return .horseSalary
            case .dog:return .dogSalary
            case .rooster:return .roosterSalary
            case .rat:return .ratSalary
            case .ox:return .oxSalary
            case .dragon:return .dragonSalary
            case .goat:return .goatSalary
            default:return nil
            }
        }
        if species == .rabbit {
            if state.scene == .countdown && phase == .working{
                return state.cue == .towardFinalStop ? .rabbitAnticipate:nil
            }
            if phase == .dayOff || phase == .afterWork{return state.awake ? .rabbitGame:nil}
        }
        if state.scene == .salary && species == .pig && phase != .working{
            return state.awake ? .pigNap:.pigSleep
        }
        if state.scene == .countdown {
            if species == .otter && phase == .working{return .otterAnticipate}
            if species == .penguin{return phase == .working ? .penguinStep:(state.awake ? .penguinRest:.penguinSleep)}
        }
        return nil
    }

    // New opt-in renderer should use this decision. No slot may resolve to
    // motion, a different species or a hole-backed pig merely because an old
    // resource exists. Before art approval the safe result is a neutral
    // placeholder (with same-scene data intact). Legacy rendering unaffected.
    static func proposedV2(role:LivingPetRole,state:LivingPetSceneState)->LivingPetManifestEntry{
        LivingPetManifest.entry(role:role,state:state)
    }
}


// MARK: - Episode scheduler and material-independent availability

// Story IDs describe the fictional character, not the owner's activity.
// Their role-specific asset is separate from the actual scene/cue and from
// the data on the widget. Thus "homeGame" may be reused in salary/countdown.
enum LivingPetEpisodeID:String,CaseIterable {
    case idleLook
    case prepareDesk,prepareStretch
    case workKeyboard,workDocuments,workDrink,workSneakPhone,workStretch
    case collectCoin
    case breakMeal,breakNap
    case anticipateClock,anticipateRestless,anticipatePack
    case shiftCelebrate
    case homeGame,homeRead,homeTV,homeExercise,homeMeal
    case sleepYawn,sleepCovers,sleepDeep
    case sunBask,sunExplore
    case cloudLook,cloudRest
    case rainShelter,rainListen
    case snowInspect,snowFootprints
    case windBrace,windSeekLee
    case nightMoon,nightRest
}

// A key's scene domain is part of its identity and validates the intended
// props/world of the artwork. Only an equivalent real WorkPhase can share
// a sharedWorkState episode between salary and countdown. Weather always
// requires its own complete role-specific pose sequence, never generic Hop.
enum LivingPetEpisodeContext:String {
    case neutralFallback, sharedWorkState, salary, countdown, weather
}
extension LivingPetEpisodeID {
    var requiredContext:LivingPetEpisodeContext{
        switch self{
        case .idleLook:return .neutralFallback
        case .collectCoin:return .salary
        case .anticipateClock,.anticipateRestless,.anticipatePack:return .countdown
        case .sunBask,.sunExplore,.cloudLook,.cloudRest,.rainShelter,.rainListen,.snowInspect,.snowFootprints,
             .windBrace,.windSeekLee,.nightMoon,.nightRest:return .weather
        default:return .sharedWorkState
        }
    }
}
struct LivingPetEpisodeAssetKey:Hashable {
    let role:LivingPetRole,artVersion:String,episode:LivingPetEpisodeID,context:LivingPetEpisodeContext
    init(role:LivingPetRole,artVersion:String,episode:LivingPetEpisodeID,context:LivingPetEpisodeContext?=nil){
        self.role=role;self.artVersion=artVersion;self.episode=episode;self.context=context ?? episode.requiredContext
    }
    var sceneMatched:Bool{context == episode.requiredContext}
    var path:String{"LivingPets/\(artVersion)/\(role.rawValue)/\(context.rawValue)/episodes/\(episode.rawValue)"}
}

// Approval and native/foreground rendering support must be checked by the
// caller using the exact asset version. Reviewed App poses and actual
// device-qualified widget motion have separate availability boundaries.
struct LivingPetEpisodeAvailability {
    let approvedStill:Set<LivingPetEpisodeAssetKey>
    let motionReady:Set<LivingPetEpisodeAssetKey>
    let oneShotOnly:Set<LivingPetEpisodeAssetKey>
    init(approvedStill:Set<LivingPetEpisodeAssetKey>,motionReady:Set<LivingPetEpisodeAssetKey>,
         oneShotOnly:Set<LivingPetEpisodeAssetKey>=[]){
        self.approvedStill=approvedStill;self.motionReady=motionReady;self.oneShotOnly=oneShotOnly
    }
    static let pending=Self(approvedStill:[],motionReady:[])
    func oneShotKeys(role:LivingPetRole,version:String)->Set<LivingPetEpisodeID>{
        Set(oneShotOnly.intersection(approvedStill).filter{$0.role==role && $0.artVersion==version && $0.sceneMatched}.map{$0.episode})
    }
    func stillKeys(role:LivingPetRole,version:String)->Set<LivingPetEpisodeID> {
        Set(approvedStill.filter{$0.role==role && $0.artVersion==version && $0.sceneMatched}.map{$0.episode})
    }
    func motionKeys(role:LivingPetRole,version:String)->Set<LivingPetEpisodeID>{
        // Every animated episode has a matching complete static pose, so
        // a material/low-power/font failure does not change the character.
        Set(motionReady.intersection(approvedStill).filter{$0.role==role && $0.artVersion==version && $0.sceneMatched}.map{$0.episode})
    }
}

enum LivingPetEpisodePlayback:String {
    case motion, oneShotThenStill, still, fallback
    var isAnimated:Bool{self == .motion || self == .oneShotThenStill}
}
struct LivingPetEpisodeSelection:Equatable {
    let asset:LivingPetEpisodeAssetKey?
    let playback:LivingPetEpisodePlayback
    let fallback:LivingPetStillFallback
    let eligibleMotionCount:Int
    var rotationEnabled:Bool {playback.isAnimated && eligibleMotionCount>1}
}

enum LivingPetEpisodeCatalog {
    static let work:[LivingPetEpisodeID]=[.workKeyboard,.workDocuments,.workDrink,.workSneakPhone,.workStretch]
    static let leisure:[LivingPetEpisodeID]=[.homeGame,.homeRead,.homeTV,.homeExercise,.homeMeal]
    static func pool(state:LivingPetSceneState)->[LivingPetEpisodeID]{
        if state.scene == .weather {
            guard state.weatherQuality == .currentObservation || state.weatherQuality == .forecast else{return [.idleLook]}
            // Mixed/frozen precipitation is not an invitation to play in
            // snow. Use neutral sheltered behavior until specific art exists.
            if state.hazardousPrecipitation{return [.idleLook]}
            switch state.cue{
            case .sun:return [.sunBask,.sunExplore]
            case .cloud:return [.cloudLook,.cloudRest]
            case .rain:return [.rainShelter,.rainListen]
            case .snow:return [.snowInspect,.snowFootprints]
            case .wind:return [.windBrace,.windSeekLee]
            case .night:return [.nightMoon,.nightRest]
            default:return [.idleLook]
            }
        }
        // No schedule is not a claim that the pet owner is working/resting.
        guard let phase=state.legacyPhase,phase != .unknown else{return [.idleLook]}
        switch phase {
        case .beforeWork:
            if state.preparingSoon{return [.prepareDesk,.prepareStretch]}
            if !state.awake{return state.sleepTransition ? [.sleepYawn,.sleepCovers,.sleepDeep]:[.sleepDeep]}
            return [.idleLook]
        case .onBreak:return [.breakMeal,.breakNap]
        case .working:
            if state.scene == .salary {
                // Working is known even when the wage is missing or zero;
                // never include the coin episode in those situations.
                return state.cue == .earning ? [.collectCoin]+work:work
            }
            if state.cue == .towardFinalStop {
                // Packing is plausible only in the final five actual minutes.
                return [.anticipateClock,.anticipateRestless]+(state.finalFiveMinutes ? [.anticipatePack]:[])
            }
            return work
        case .afterWork,.dayOff:
            guard state.awake else{return state.sleepTransition ? [.sleepYawn,.sleepCovers,.sleepDeep]:[.sleepDeep]}
            return state.justFinished && phase == .afterWork ? [.shiftCelebrate]+leisure:leisure
        case .unknown:return [.idleLook]
        }
    }
}

enum LivingPetEpisodeClock {
    // Story changes are low-frequency candidate timeline boundaries, not
    // native animation frames or exact alarms. Missed buckets are skipped.
    static let period:TimeInterval=30*60
    private static func seed(componentID:UUID,scene:LivingPetScene)->UInt64 {
        let digest=WidgetCodec.sha256(Data(("living-pets-episode-v2|"+componentID.uuidString.lowercased()+"|"+scene.rawValue).utf8))
        return UInt64(String(digest.prefix(16)),radix:16) ?? 0
    }
    static func bucket(componentID:UUID,scene:LivingPetScene,at date:Date)->Int64{
        let offset=TimeInterval(seed(componentID:componentID,scene:scene)%UInt64(period))
        return Int64(floor((date.timeIntervalSince1970+offset)/period))
    }
    static func nextBoundary(componentID:UUID,scene:LivingPetScene,after date:Date)->Date{
        let offset=TimeInterval(seed(componentID:componentID,scene:scene)%UInt64(period))
        return Date(timeIntervalSince1970:Double(bucket(componentID:componentID,scene:scene,at:date)+1)*period-offset)
    }
    static func choose(_ ids:[LivingPetEpisodeID],componentID:UUID,state:LivingPetSceneState,at date:Date)->LivingPetEpisodeID? {
        var sorted=Array(Set(ids)).sorted{$0.rawValue<$1.rawValue}
        // Never let a phone story be the lone published working animation.
        if sorted == [.workSneakPhone]{sorted=[]}
        guard !sorted.isEmpty else{return nil}
        // In the real stop window the celebration is preferred if present.
        // We don't persist a "played" flag or replay a missed celebration.
        if state.justFinished && sorted.contains(.shiftCelebrate){return .shiftCelebrate}
        var slots=sorted
        let other=sorted.filter{$0 != .collectCoin}
        if state.scene == .salary && state.cue == .earning && sorted.contains(.collectCoin) && !other.isEmpty{
            // At least every second eligible slot is the symbolic coin story;
            // it never controls the actual earned amount or refresh rate.
            var working=other
            if working == [.workSneakPhone] {working=[]}
            slots=working.isEmpty ? [.collectCoin]:working.flatMap{[.collectCoin,$0]}
        }else if sorted.contains(.workSneakPhone){
            // Initial partial packs can contain few work clips. Weight the
            // others so the harmless fictional phone story is <=25%.
            let focus=sorted.filter{$0 != .workSneakPhone}
            if !focus.isEmpty && focus.count<3 {
                slots=[.workSneakPhone]+(0..<3).map{focus[$0%focus.count]}
            }
        }
        let n=Int64(slots.count)
        let modifier=WidgetCodec.sha256(Data(("cue|"+state.cue.rawValue+"|"+componentID.uuidString.lowercased()).utf8))
        let start=Int64((UInt64(String(modifier.prefix(16)),radix:16) ?? 0)%UInt64(n))
        let raw=(bucket(componentID:componentID,scene:state.scene,at:date)%n+start)%n
        return slots[Int((raw+n)%n)]
    }
}

extension LivingPetBehaviorResolver {
    // Reads an approved catalog only; never fabricates assets. The same
    // selection is used for App preview and widget; motion permission then
    // controls whether that episode plays or shows its approved still.
    static func episode(role:LivingPetRole,state:LivingPetSceneState,componentID:UUID,at date:Date,
                        artVersion:String="v2",availability:LivingPetEpisodeAvailability = .pending,
                        requested:DesktopPetMotion = .automatic,visualAllowed:Bool=true,
                        reduceMotion:Bool=false,lowPower:Bool=false,appPreview:Bool=false,
                        verifiedTransientPlayback:Bool=false)->LivingPetEpisodeSelection {
        let scenePool=requested == .attentionPreview ? [LivingPetEpisodeID.idleLook]:LivingPetEpisodeCatalog.pool(state:state)
        var pool=scenePool
        // A dynamic widget entry may remain on screen far beyond its target
        // due to system scheduling. Do not enable a short start/finish story
        // on the desktop until the actual player can finish it without
        // replaying. App foreground playback has its own real clock.
        let fixedOneShot:Set<LivingPetEpisodeID>=[.collectCoin,.shiftCelebrate,.anticipatePack,.sleepYawn,.sleepCovers]
        let transient=fixedOneShot.union(availability.oneShotKeys(role:role,version:artVersion))
        if !appPreview && !verifiedTransientPlayback {
            pool=pool.filter{!transient.contains($0)}
        }
        let stills=availability.stillKeys(role:role,version:artVersion)
        let motion=availability.motionKeys(role:role,version:artVersion)
        func useful(_ ids:[LivingPetEpisodeID])->[LivingPetEpisodeID]{
            // A coin and phone alone do not constitute a useful diversified
            // work pack. Don't count a phone clip that cannot enter rotation.
            let ordinary=ids.filter{$0 != .collectCoin && $0 != .workSneakPhone}
            return ordinary.isEmpty ? ids.filter{$0 != .workSneakPhone}:ids
        }
        let ready=useful(pool.filter{motion.contains($0)})
        var eligible=ready.isEmpty ? useful(pool.filter{stills.contains($0)}):ready
        // A matching approved still can represent a reviewed one-shot
        // shelter/arrival or coin pose before native timing is proven.
        // Do not preserve a transient departure/bedtime gesture as a
        // long-lived desktop pose just because its short window was missed.
        if eligible.isEmpty {
            eligible=useful(scenePool.filter{stills.contains($0) && (!fixedOneShot.contains($0) || $0 == .collectCoin)})
        }
        let fallback=LivingPetManifest.entry(role:role,state:state).stillFallback
        guard let selected=LivingPetEpisodeClock.choose(eligible,componentID:componentID,state:state,at:date) else{
            return .init(asset:nil,playback:.fallback,fallback:fallback,eligibleMotionCount:0)
        }
        let neutralWeatherFallback=state.scene == .weather && selected.requiredContext != .weather
        let play=VisualMotionPermission.permits(allowed:visualAllowed,available:motion.contains(selected) && pool.contains(selected) && requested != .still && !neutralWeatherFallback,
                                               reduced:reduceMotion,lowPower:lowPower,appPreview:appPreview)
        let playback:LivingPetEpisodePlayback = play ? (transient.contains(selected) ? .oneShotThenStill:.motion):.still
        return .init(asset:.init(role:role,artVersion:artVersion,episode:selected),playback:playback,
                     fallback:fallback,eligibleMotionCount:ready.count)
    }
}

// The work timeline is planned according to the scene and actual supported
// behavior, not a short list of animal names in the WidgetKit provider.
struct LivingPetTimelineCapabilities:Equatable {
    let tracksRest:Bool
    let tracksAnticipation:Bool
    let tracksV2PackingAndCelebration:Bool
    let tracksStories:Bool

    static func legacy(species:NativePetSpecies,kind:ModuleKind)->Self? {
        guard kind == .earnedToday || kind == .offDutyCountdown else{return nil}
        let scene:LivingPetScene=kind == .earnedToday ? .salary:.countdown
        let normal=LivingPetSceneState(scene:scene,cue:scene == .salary ? .earning:.regularWork,legacyPhase:.working)
        let approach=LivingPetSceneState(scene:scene,cue:.towardFinalStop,legacyPhase:.working)
        let afterWork=LivingPetSceneState(scene:scene,cue:.homeLeisure,legacyPhase:.afterWork)
        let active=LivingPetBehaviorResolver.legacyAction(species:species,state:normal)
        let approaching=LivingPetBehaviorResolver.legacyAction(species:species,state:approach)
        let rest=LivingPetBehaviorResolver.legacyAction(species:species,state:afterWork)
        let night=LivingPetBehaviorResolver.legacyAction(species:species,state:.init(scene:scene,cue:.asleep,legacyPhase:.afterWork,awake:false))
        guard active != nil || approaching != nil || rest != nil || night != nil else{return nil}
        // Keep wake/sleep boundaries only where a real legacy pose changes.
        // Unsupported rest motion must not consume the finite entry budget.
        // Only distinct anticipation behavior needs the 30-minute event.
        return .init(tracksRest:rest != night,tracksAnticipation:scene == .countdown && approaching != nil && approaching != active,
                     tracksV2PackingAndCelebration:false,tracksStories:false)
    }
    static func living(scene:LivingPetScene,enabled:Bool,selection:LivingPetEpisodeSelection?=nil,
                       verifiedTransientPlayback:Bool=false)->Self?{
        // No work schedule planning for weather. V2 is not enabled until
        // an approved package is actually selected in the future renderer.
        guard enabled,scene != .weather else{return nil}
        return .init(tracksRest:true,tracksAnticipation:scene == .countdown,tracksV2PackingAndCelebration:verifiedTransientPlayback && selection?.playback.isAnimated == true,
                     tracksStories:selection?.rotationEnabled == true)
    }
}


// MARK: - Explicit v2 selection and checked bundled static assets

// These four approved references are complete transparent stills, not
// complete episode furniture scenes, animated clips or a native font pack.
struct LivingPetStaticAsset:Equatable {
    let role:LivingPetRole
    let version:String,name:String,subdirectory:String,sha256:String
    let width:Int,height:Int,left:Int,top:Int,right:Int,bottom:Int
    var relativePath:String{subdirectory+"/"+name+".png"}
}
enum LivingPetStaticCatalog {
    static let version="v2"
    static let assets:[LivingPetStaticAsset]=[
        .init(role:.pig,version:version,name:"Pig",subdirectory:"LivingPets/V2",
              sha256:"47fe31dfd0d4f49cdda69df4af0abfe963e4b021fd4b036e7881511ae0db9d73",
              width:384,height:384,left:21,top:55,right:369,bottom:348),
        .init(role:.penguin,version:version,name:"Penguin",subdirectory:"AnimalAssets/Plush",
              sha256:"01e331fcf3fb7ad429cc7d654ffe82aa84321720fd09b597eea4a50415558b41",
              width:384,height:384,left:70,top:19,right:313,bottom:347),
        .init(role:.rabbit,version:version,name:"Rabbit",subdirectory:"AnimalAssets/Plush",
              sha256:"d90a255366344e5f5a595806b5607c246008bf7224ab4fc3d8db35834c43fd41",
              width:384,height:384,left:49,top:9,right:334,bottom:349),
        .init(role:.sheep,version:version,name:"Sheep",subdirectory:"LivingPets/V2",
              sha256:"62c88d579b672c03838db6d4475d250ea496f50b75182e0001fde467d6501646",
              width:460,height:410,left:45,top:31,right:414,bottom:382)
    ]
    static func asset(role:LivingPetRole,version:String=LivingPetStaticCatalog.version)->LivingPetStaticAsset?{
        assets.first{$0.role==role && $0.version==version}
    }
    static func verifies(_ bytes:Data,for asset:LivingPetStaticAsset)->Bool{
        // Descriptor must actually be the trusted catalog row; callers
        // cannot manufacture their own approved role using arbitrary bytes.
        guard let registered=Self.asset(role:asset.role,version:asset.version),asset==registered,
              bytes.starts(with:[137,80,78,71,13,10,26,10]),bytes.count<=HostLimits.imageBytes,
              WidgetCodec.sha256(bytes)==asset.sha256,
              let pixels=try? SchemaValidator.image(bytes),pixels==asset.width*asset.height else{return false}
        return true
    }
    static func data(role:LivingPetRole,version:String=LivingPetStaticCatalog.version,bundle:Bundle = .main,resourceDirectory:URL?=nil)->Data?{
        guard let asset=Self.asset(role:role,version:version) else{return nil}
        let url=resourceDirectory?.appendingPathComponent(asset.relativePath)
            ?? bundle.url(forResource:asset.name,withExtension:"png",subdirectory:asset.subdirectory)
        guard let url,let bytes=try? AtomicFiles.read(url,maxBytes:HostLimits.imageBytes),
              verifies(bytes,for:asset) else{return nil}
        return bytes
    }
}

enum LivingPetSceneEligibility {
    // New roles are explicit within the three known, compatible templates
    // and their matching copies; never replace arbitrary custom imagery or
    // an intentionally pixel/anime style with a plush v2 role.
    static func scene(for plan:RenderPlan)->LivingPetScene? {
        if plan.kind == .composition,let c=plan.composition,c.layout == .petScene,c.modules.count==2,
           NativeCompanionCatalog.identify(c.modules[1].image)?.finish == .plush {
            if c.modules[0].kind == .earnedToday{return .salary}
            if c.modules[0].kind == .offDutyCountdown{return .countdown}
        }
        if plan.kind == .metric,NativePetSpecies.legacyPoster(plan.poster) == .otter{return .weather}
        return nil
    }
}

struct LivingPetPresentation:Equatable {
    let role:LivingPetRole,scene:LivingPetScene,state:LivingPetSceneState
    let episode:LivingPetEpisodeSelection
    let componentID:UUID,renderedAt:Date
    var storyBucket:Int64{LivingPetEpisodeClock.bucket(componentID:componentID,scene:scene,at:renderedAt)}
    // Renderer uses this identity for the verified complete static image;
    // missing image means a neutral placeholder, not the old character.
    static func resolve(plan:RenderPlan,selection:ComponentAnimalPreference,at date:Date,weather:WeatherReadout?=nil,
                        motion:DesktopPetMotion = .automatic,visualAllowed:Bool=true,
                        reduceMotion:Bool=false,lowPower:Bool=false,appPreview:Bool=false,
                        availability:LivingPetEpisodeAvailability = .pending)->Self?{
        let choice=ComponentAnimalPreference.effective(selection:selection,stored:plan.appearance?.animal)
        guard let role=choice.livingRole,let scene=LivingPetSceneEligibility.scene(for:plan) else{return nil}
        let state:LivingPetSceneState
        switch scene{
        case .salary,.countdown:
            guard let work=LivingPetSceneState.work(kind:scene == .salary ? .earnedToday:.offDutyCountdown,
                                                    readout:plan.composition?.workReadout,at:date) else{return nil}
            state=work
        case .weather:
            // Unconfigured weather or a racing response for the previous
            // city never implies a condition for the selected location.
            let matching=plan.weatherStation.flatMap{station in
                weather.flatMap{$0.station.code == station.code ? $0:nil}
            }
            state=LivingPetSceneState.weather(matching,at:date)
        }
        // Base approved static images are separate from episode approval.
        // App and Widget supply independently validated player availability.
        // Native one-shots remain disabled until a real device proves them.
        let episode=LivingPetBehaviorResolver.episode(role:role,state:state,componentID:plan.instanceID,at:date,
                        availability:availability,requested:motion,visualAllowed:visualAllowed && !lowPower,reduceMotion:reduceMotion,
                        lowPower:lowPower,appPreview:appPreview)
        return .init(role:role,scene:scene,state:state,episode:episode,componentID:plan.instanceID,renderedAt:date)
    }
}


// MARK: - Reviewed episode assets and bounded two-player manifest

enum LivingPetEpisodeSurface:String,CaseIterable {
    case ordinary,foreground
    static func forMaterial(_ material:DesktopMaterial)->Self {
        material == .ordinary ? .ordinary:.foreground
    }
}
enum LivingPetClipMode:String,Codable {
    case loop,oneShotThenStill
}
enum LivingPetEpisodeBackend {
    case app,widget
}
struct LivingPetEpisodeAnchor:Codable,Equatable {
    let id:String,x:Int,y:Int
}
struct LivingPetEpisodeFrameRecord:Codable,Equatable {
    let poseID:String
    // Optional original body pose for exact reviewed rain or salary-prop display slots.
    let sourcePoseID:String?
    let durationMS:Int
    let ordinarySHA:String,foregroundSHA:String
    func sha(_ surface:LivingPetEpisodeSurface)->String{
        surface == .ordinary ? ordinarySHA:foregroundSHA
    }
}
struct LivingPetEpisodeFontRecord:Codable,Equatable {
    let postScriptName:String,sha256:String
    // Each key is a separately reviewed actual-device material route.
    // The ID is an opaque public review record, not a device/user identifier.
    let deviceProof:[String:String]
}
struct LivingPetEpisodeNativeRecord:Codable,Equatable {
    let format:String
    let ordinary:LivingPetEpisodeFontRecord,foreground:LivingPetEpisodeFontRecord
    func font(_ surface:LivingPetEpisodeSurface)->LivingPetEpisodeFontRecord{
        surface == .ordinary ? ordinary:foreground
    }
}
// Local facial motion is not an independently redrawn full-body pose.
struct LivingPetEyeBlinkRecord:Codable,Equatable {
    let sourceStaticSHA:String
    let bodyPoseCount:Int,eyeShapeCount:Int
    let progressPermille:[Int]
    let eyeROIs:[[Int]]
}
struct LivingPetEpisodeRecord:Codable,Equatable {
    let role:String,artVersion:String,context:String,episode:String
    let mode:LivingPetClipMode
    let approvalID:String,poseReviewID:String,spaceReviewID:String
    let canvas:Int
    let left:Int,top:Int,right:Int,bottom:Int
    let anchors:[LivingPetEpisodeAnchor]
    let frames:[LivingPetEpisodeFrameRecord]
    // Original independent body count; exact reviewed rain or external-coin slots
    // can reuse a held body. Never count changing props as new body poses.
    let sourcePoseCount:Int?
    let eyeBlink:LivingPetEyeBlinkRecord?
    let stillIndex:Int
    let native:LivingPetEpisodeNativeRecord?

    var key:LivingPetEpisodeAssetKey? {
        guard artVersion==LivingPetStaticCatalog.version,
              let role=LivingPetRole(rawValue:self.role),
              let context=LivingPetEpisodeContext(rawValue:self.context),
              let episode=LivingPetEpisodeID(rawValue:self.episode) else{return nil}
        let result=LivingPetEpisodeAssetKey(role:role,artVersion:artVersion,episode:episode,context:context)
        return result.sceneMatched ? result:nil
    }
    var durationMS:Int {frames.reduce(0){$0+$1.durationMS}}
    var authoredPoseCount:Int {eyeBlink?.bodyPoseCount ?? sourcePoseCount ?? frames.count}
    var authoredEyeShapeCount:Int {eyeBlink?.eyeShapeCount ?? 0}
    var relativeDirectory:String?{
        // Never accept an arbitrary URL or path from manifest data.
        key.map{"\($0.artVersion)/\($0.role.rawValue)/\($0.context.rawValue)/\($0.episode.rawValue)"}
    }
    func expectedFontName(_ surface:LivingPetEpisodeSurface)->String?{
        key.map{"LivingPoseV2"+$0.role.rawValue.capitalized+$0.episode.rawValue.capitalized+surface.rawValue.capitalized+"-Regular"}
    }
    func frameFile(_ index:Int,surface:LivingPetEpisodeSurface)->String?{
        guard frames.indices.contains(index) else{return nil}
        return "frames/"+String(format:"%03d",index)+"-"+surface.rawValue+".png"
    }
    func fontFile(_ surface:LivingPetEpisodeSurface)->String{surface.rawValue+".ttf"}
    static func safeID(_ value:String)->Bool{
        (1...96).contains(value.utf8.count) && value.utf8.allSatisfy{(48...57).contains($0)||(65...90).contains($0)||(97...122).contains($0)||$0==45||$0==95}
    }
    static func digest(_ value:String)->Bool{
        value.utf8.count==64 && value.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)}
    }
    static let maxFrameBytes=512*1024
    static let maxFontBytes=4*1024*1024
    static let maxClipBytes=24*1024*1024
    func metadataValid()->Bool{
        guard let key,[approvalID,poseReviewID,spaceReviewID].allSatisfy(Self.safeID),
              (160...512).contains(canvas),left>=2,top>=2,right<=canvas-2,bottom<=canvas-2,right>left,bottom>top,
              (1...12).contains(anchors.count),Set(anchors.map{$0.id}).count==anchors.count,
              anchors.allSatisfy({Self.safeID($0.id) && $0.x>=left && $0.x<=right && $0.y>=top && $0.y<=bottom}),
              anchors.contains(where:{$0.id=="support"}),
              (6...60).contains(frames.count),frames.indices.contains(stillIndex) else{return false}
        let single:Set<LivingPetEpisodeID>=[.collectCoin,.shiftCelebrate,.anticipatePack,.sleepYawn,.sleepCovers]
        // Some stories (e.g. walking to shelter) are naturally one-shot
        // too; do not force them into an artificial rewind. These five
        // intrinsically transient episodes must never be registered as loops.
        guard !single.contains(key.episode) || mode == .oneShotThenStill else{return false}
        for (index,frame) in frames.enumerated(){
            let maxHold=eyeBlink != nil && index==0 ? 2700:1500
            guard frame.poseID==String(format:"pose%03d",index),(20...maxHold).contains(frame.durationMS),
                  Self.digest(frame.ordinarySHA),Self.digest(frame.foregroundSHA),
                  frame.ordinarySHA != frame.foregroundSHA else{return false}
        }
        let ordinary=Set(frames.map{$0.ordinarySHA}),foreground=Set(frames.map{$0.foregroundSHA})
        // Holds are durations, not duplicated PNGs posing as distinct frames.
        guard ordinary.count==frames.count,foreground.count==frames.count,
              ordinary.isDisjoint(with:foreground),(300...15000).contains(durationMS) else{return false}
        if key.episode == .idleLook {guard eyeBlink != nil else{return false}}
        if let eyeBlink{
            // Fixed body, local eye forms only. Exact role-specific reviewed
            // source SHA, visible-eye count/ROIs, progress and duration.
            let expected:(sha:String,progress:[Int],rois:[[Int]],durations:[Int])
            switch key.role{
            case .sheep:expected=("62c88d579b672c03838db6d4475d250ea496f50b75182e0001fde467d6501646",[0,60,180,380,580,780,1000,690,430,140],[[236,158,294,208],[308,151,344,195]],[1500,1200,30,30,30,30,60,30,40,50])
            case .pig:expected=("47fe31dfd0d4f49cdda69df4af0abfe963e4b021fd4b036e7881511ae0db9d73",[0,60,180,380,580,780,1000,690,430,140],[[248,177,297,228],[320,159,358,201]],[2440,70,40,40,40,40,70,40,70,150])
            case .rabbit:expected=("d90a255366344e5f5a595806b5607c246008bf7224ab4fc3d8db35834c43fd41",[0,60,180,380,580,780,1000,690,430,140],[[240,177,284,220],[307,168,342,207]],[1500,1200,30,30,30,30,60,30,40,50])
            case .penguin:expected=("01e331fcf3fb7ad429cc7d654ffe82aa84321720fd09b597eea4a50415558b41",[0,70,180,380,580,800,1000,670,420,160],[[260,151,305,202]],[2700,30,30,30,30,30,60,30,30,30])
            }
            guard key.episode == .idleLook,key.context == .neutralFallback,
                  sourcePoseCount == nil,native == nil,mode == .loop,canvas == 448,stillIndex == 0,
                  eyeBlink.sourceStaticSHA==expected.sha,
                  eyeBlink.bodyPoseCount==1,eyeBlink.eyeShapeCount==10,frames.count==10,
                  eyeBlink.progressPermille==expected.progress,eyeBlink.eyeROIs==expected.rois,
                  frames.map({$0.durationMS})==expected.durations else{return false}
        }
        if key.episode == .collectCoin && (key.role == .rabbit || key.role == .penguin) {
            // Recovered current salary records must declare their original body count.
            guard sourcePoseCount != nil else{return false}
        }
        if let sourcePoseCount {
            let expected:[Int]
            switch key.context {
            case .weather:
                switch (key.role,key.episode,sourcePoseCount) {
                case (.sheep,.rainListen,12): expected=[0,0,1,1,2,3,3,4,4,5,6,6,7,7,8,9,9,10,10,11]
                case (.rabbit,.rainListen,16): expected=[0,0,1,2,3,4,5,6,7,8,8,9,10,11,11,12,13,14,15,15]
                case (.penguin,.rainShelter,9): expected=[0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,8]
                default:return false
                }
                guard mode == .loop,native == nil,frames.count==20,durationMS==2000,
                      frames.allSatisfy({$0.durationMS==100}) else{return false}
            case .salary:
                let durations:[Int]
                guard key.episode == .collectCoin,mode == .oneShotThenStill,native == nil,eyeBlink == nil,
                      canvas==448,frames.count==12,stillIndex==11,durationMS==2000 else{return false}
                switch (key.role,sourcePoseCount) {
                case (.rabbit,11): expected=[0,1,2,3,4,5,6,7,8,9,10,10];durations=[240,100,100,100,110,110,130,110,110,100,240,550]
                case (.penguin,10): expected=[0,1,2,3,4,5,6,7,8,8,9,9];durations=[200,110,90,100,110,100,130,110,110,90,250,600]
                default:return false
                }
                guard frames.map({$0.durationMS})==durations else{return false}
            default:return false
            }
            let valid=Dictionary(uniqueKeysWithValues:(0..<sourcePoseCount).map{(String(format:"pose%03d",$0),$0)})
            let sequence=frames.compactMap{f in f.sourcePoseID.flatMap{valid[$0]}}
            guard sequence==expected,sequence.count==frames.count,sequence.first==0,sequence.last==sourcePoseCount-1,
                  zip(sequence,sequence.dropFirst()).allSatisfy({pair in pair.1-pair.0>=0 && pair.1-pair.0<=1}),
                  Set(sequence).count==sourcePoseCount else{return false}
        }else{
            guard frames.allSatisfy({$0.sourcePoseID==nil}) else{return false}
        }
        if let native{
            // Phase 4 deliberately accepts the existing proven native
            // 2-second/20-slot color glyph format only. Its bitmaps must
            // match these exact 160px PNGs (checked by the resource script).
            // Higher-resolution App art is supported with native=nil.
            guard mode == .loop,canvas==160,durationMS==2000,native.format=="stopwatchDecisecondV1",
                  frames.allSatisfy({$0.durationMS%100==0}) else{return false}
            for surface in LivingPetEpisodeSurface.allCases{
                let descriptor=native.font(surface)
                let materialKeys:Set<String>=surface == .ordinary ? ["ordinary"]:["clear","refractive"]
                guard descriptor.postScriptName==expectedFontName(surface),Self.digest(descriptor.sha256),
                      Set(descriptor.deviceProof.keys).isSubset(of:materialKeys),
                      descriptor.deviceProof.values.allSatisfy(Self.safeID) else{return false}
            }
            guard !native.ordinary.deviceProof.isEmpty || !native.foreground.deviceProof.isEmpty else{return false}
        }
        return true
    }
    func permitsNative(_ material:DesktopMaterial)->Bool{
        guard mode == .loop,sourcePoseCount == nil,let native else{return false}
        let materialKey:String
        switch material{
        case .ordinary:materialKey="ordinary"
        case .clear:materialKey="clear"
        case .refractive:materialKey="refractive"
        }
        return native.font(.forMaterial(material)).deviceProof[materialKey] != nil
    }
}

struct LivingPetEpisodeManifestDocument:Codable {
    let schema:Int
    let episodes:[LivingPetEpisodeRecord]
}

struct LivingPetLoadedEpisode {
    let record:LivingPetEpisodeRecord
    let directory:URL
    let key:LivingPetEpisodeAssetKey
    let verifiedAllFrames:Bool
    private func safeFile(_ relative:String)->URL?{
        let base=directory.resolvingSymlinksInPath().standardizedFileURL
        let path=base.appendingPathComponent(relative).resolvingSymlinksInPath().standardizedFileURL
        guard path.path.hasPrefix(base.path+"/") else{return nil}
        return path
    }
    func png(index:Int,surface:LivingPetEpisodeSurface)->Data?{
        guard verifiedAllFrames || index==record.stillIndex,
              let filename=record.frameFile(index,surface:surface),let url=safeFile(filename),
              let bytes=try? AtomicFiles.read(url,maxBytes:LivingPetEpisodeRecord.maxFrameBytes),
              WidgetCodec.sha256(bytes)==record.frames[index].sha(surface),
              Self.isRGBA(bytes,side:record.canvas) else{return nil}
        return bytes
    }
    static func isRGBA(_ data:Data,side:Int)->Bool{
        guard data.count>=33,data.starts(with:[137,80,78,71,13,10,26,10]) else{return false}
        let a=Array(data.prefix(33))
        func u32(_ index:Int)->Int{
            a[index...(index+3)].reduce(0){$0*256+Int($1)}
        }
        guard Array(a[12...15])==Array("IHDR".utf8),u32(8)==13,u32(16)==side,u32(20)==side,
              a[24]==8,a[25]==6,a[26]==0,a[27]==0,a[28]==0,
              let pixels=try? SchemaValidator.image(data),pixels==side*side else{return false}
        return true
    }
    func fontURL(_ surface:LivingPetEpisodeSurface)->URL?{
        guard let native=record.native,let url=safeFile(record.fontFile(surface)),
              let bytes=try? AtomicFiles.read(url,maxBytes:LivingPetEpisodeRecord.maxFontBytes),
              bytes.starts(with:[0,1,0,0]),WidgetCodec.sha256(bytes)==native.font(surface).sha256
        else{return nil}
        return url
    }
    static func load(_ record:LivingPetEpisodeRecord,root:URL,verifyFor backend:LivingPetEpisodeBackend = .app)->Self?{
        guard record.metadataValid(),let key=record.key,let relative=record.relativeDirectory else{return nil}
        let base=root.resolvingSymlinksInPath().standardizedFileURL
        let directory=base.appendingPathComponent(relative).resolvingSymlinksInPath().standardizedFileURL
        guard directory.path.hasPrefix(base.path+"/") else{return nil}
        let all:Bool
        switch backend {
        case .app: all=true
        case .widget: all=record.native != nil
        }
        let clip=Self(record:record,directory:directory,key:key,verifiedAllFrames:all)
        var total=0
        for i in (all ? Array(record.frames.indices) : [record.stillIndex]){
            for surface in LivingPetEpisodeSurface.allCases{
                guard let data=clip.png(index:i,surface:surface) else{return nil}
                total += data.count
                guard total<=LivingPetEpisodeRecord.maxClipBytes else{return nil}
            }
        }
        if record.native != nil {
            for surface in LivingPetEpisodeSurface.allCases{guard clip.fontURL(surface) != nil else{return nil}}
        }
        return clip
    }
}

struct LivingPetEpisodeAssetCatalog {
    private let clips:[LivingPetEpisodeAssetKey:LivingPetLoadedEpisode]
    let rejected:Int
    var count:Int{clips.count}
    static let empty=Self(clips:[:],rejected:0)
    // 140 records x 60 frames with bounded IDs/proofs fit under 4 MiB.
    static let maxCatalogBytes=4*1024*1024

    // The App and extension use only the shipped read-only bundle. Tests
    // explicitly load an isolated temporary directory, never into shipped.
    private static let cacheLock=NSLock()
    private static var roleCache:[String:Self]=[:]
    static func shippedFor(_ role:LivingPetRole,backend:LivingPetEpisodeBackend)->Self{
        let backendID:String
        switch backend{case .app:backendID="app";case .widget:backendID="widget"}
        let k=backendID+"|"+role.rawValue
        cacheLock.lock();defer{cacheLock.unlock()}
        if let c=roleCache[k]{return c}
        guard let root=Bundle.main.resourceURL?.appendingPathComponent("LivingPets/Episodes",isDirectory:true) else{return .empty}
        let c=load(root:root,onlyRole:role,verifyFor:backend)
        roleCache[k]=c
        return c
    }
    static func load(root:URL,allowFixture:Bool=false,onlyRole:LivingPetRole?=nil,
                     verifyFor backend:LivingPetEpisodeBackend = .app)->Self{
        guard let data=try? AtomicFiles.read(root.appendingPathComponent("catalog.json"),maxBytes:maxCatalogBytes),
              let document=try? JSONDecoder().decode(LivingPetEpisodeManifestDocument.self,from:data),
              document.schema==1,document.episodes.count<=140 else{return .init(clips:[:],rejected:1)}
        // Scan small metadata globally before selecting a role so that
        // lazy role loading cannot bypass cross-role key or hash conflicts.
        let metadata=document.episodes.filter{record in
            guard record.metadataValid() else{return false}
            let proofs=record.native.map{Array($0.ordinary.deviceProof.values)+Array($0.foreground.deviceProof.values)} ?? []
            return allowFixture || !([record.approvalID,record.poseReviewID,record.spaceReviewID]+proofs).contains(where:{$0.lowercased().hasPrefix("fixture-")})
        }
        var keyCounts:[LivingPetEpisodeAssetKey:Int]=[:],hashCounts:[String:Int]=[:]
        for record in metadata{
            guard let key=record.key else{continue}
            keyCounts[key,default:0]+=1
            for hash in record.frames.map({$0.foregroundSHA})+record.frames.map({$0.ordinarySHA}){
                hashCounts[hash,default:0]+=1
            }
        }
        var accepted:[LivingPetEpisodeAssetKey:LivingPetLoadedEpisode]=[:]
        for record in metadata{
            guard let key=record.key,onlyRole==nil || key.role==onlyRole else{continue}
            let hashes=record.frames.map{$0.foregroundSHA}+record.frames.map{$0.ordinarySHA}
            // Different main episodes/scene domains cannot silently share
            // exact frame bytes. Equivalent work scenes share ONE key.
            if keyCounts[key]==1 && hashes.allSatisfy({hashCounts[$0]==1}),
               let clip=LivingPetLoadedEpisode.load(record,root:root,verifyFor:backend){
                accepted[key]=clip
            }
        }
        let selected=document.episodes.filter{onlyRole==nil || $0.role==onlyRole?.rawValue}.count
        return .init(clips:accepted,rejected:selected-accepted.count)
    }
    func clip(for key:LivingPetEpisodeAssetKey)->LivingPetLoadedEpisode?{clips[key]}
    func availability(backend:LivingPetEpisodeBackend,material:DesktopMaterial,nativeAllowed:Bool=true)->LivingPetEpisodeAvailability{
        let stills=Set(clips.keys)
        let motion=Set(clips.values.filter{clip in
            switch backend{
            case .app:return clip.verifiedAllFrames
            case .widget:return clip.verifiedAllFrames && nativeAllowed && clip.record.permitsNative(material)
            }
        }.map{$0.key})
        let singles=Set(clips.values.filter{$0.record.mode == .oneShotThenStill}.map{$0.key})
        return .init(approvedStill:stills,motionReady:motion,oneShotOnly:singles)
    }
}

enum LivingPetEpisodeFrameClock {
    static func frameIndex(record:LivingPetEpisodeRecord,elapsed:TimeInterval,motionAllowed:Bool=true)->Int{
        if !motionAllowed{return record.frames.indices.contains(record.stillIndex) ? record.stillIndex:0}
        guard !record.frames.isEmpty,record.durationMS>0,elapsed.isFinite,elapsed>=0 else{return 0}
        let t=elapsed*1000,total=Double(record.durationMS)
        if record.mode == .oneShotThenStill && t>=total{return record.frames.count-1}
        let within=t.truncatingRemainder(dividingBy:total)
        var end=0
        for (index,frame) in record.frames.enumerated(){
            end+=frame.durationMS
            if within<Double(end){return index}
        }
        return record.frames.count-1
    }
    // A stable decisecond phase for the proven 2-second native loop. This
    // does not move the related business time or reschedule WidgetKit.
    static func nativeAnchor(componentID:UUID,key:LivingPetEpisodeAssetKey,at date:Date)->Date{
        let hash=WidgetCodec.sha256(Data(("living-pet-phase|"+componentID.uuidString.lowercased()+"|"+key.path).utf8))
        let phase=(UInt64(String(hash.prefix(16)),radix:16) ?? 0)%20
        return Calendar(identifier:.gregorian).startOfDay(for:date).addingTimeInterval(-60-Double(phase)/10)
    }
}
