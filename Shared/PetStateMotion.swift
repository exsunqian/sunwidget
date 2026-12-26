import Foundation

// Replace the prior NativePetAction declaration in WidgetModels.swift with
// this expanded action enum as a separate source file. The installed tested
// original pose glyphs are preserved exactly; only additional poses are added.
enum NativePetAction:String,CaseIterable {
    case pig,pigNap,pigSleep,penguinStep,penguinRest,penguinSleep,otter,otterSun,otterCloud,otterSnow,otterWind,otterNight,otterUnknown
    var species:NativePetSpecies {
        switch self{
        case .pig,.pigNap,.pigSleep:return .pig
        case .penguinStep,.penguinRest,.penguinSleep:return .penguin
        case .otter,.otterSun,.otterCloud,.otterSnow,.otterWind,.otterNight,.otterUnknown:return .otter
        }
    }
    private var assetSuffix:String {
        switch self{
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
    var drawsRain:Bool{self == .otter}
    var fullBounds:NativePoseBounds {
        switch self{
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
    func stateAction(kind:ModuleKind,phase:WorkPhase?,at date:Date)->NativePetAction? {
        guard let phase,phase != .unknown else{return nil}
        let sleeping=Self.sleepingHours(at:date)
        switch (self,kind,phase){
        case (.pig,.earnedToday,.working):return .pig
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
        }
    }
    var neutralStillAction:NativePetAction {
        switch self{case .pig:return .pigNap;case .penguin:return .penguinRest;case .otter:return .otterUnknown}
    }
}

// Include the independent illustrated sleep boundary along with actual work
// intervals. This schedules a small finite native timeline; the OS chooses
// delivery and there are no private refresh loops.
enum NativePetStateTimeline {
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
    static func upcoming(_ readout:WorkReadout,after date:Date)->[Date] {
        let candidates=NativePetTimeline.upcoming(readout,after:date)+restBoundaries(after:date).filter{readout.reading(at:$0) != nil}
        return Array(Set(candidates)).sorted().prefix(12).map{$0}
    }
}
