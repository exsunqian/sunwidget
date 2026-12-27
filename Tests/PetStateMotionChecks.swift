import Foundation

@main struct PetStateMotionChecks {
    static var count=0
    static func expect(_ message:String,_ ok:Bool){guard ok else{fatalError(message)};count += 1}
    static func main()throws {
        let day=try CivilDay(2026,12,26).midnight
        func at(_ minute:Int)->Date{day.addingTimeInterval(Double(minute*60))}
        for minute in [0,300,509,510,720,1020,1409,1410,1439]{
            let night=minute<510 || minute>=1410
            expect("true night cutoff \(minute)",NativePetSpecies.sleepingHours(at:at(minute))==night)
            expect("pig real work overrides bedtime",NativePetSpecies.pig.stateAction(kind:.earnedToday,phase:.working,at:at(minute)) == .pig)
            expect("penguin actual work overrides bedtime",NativePetSpecies.penguin.stateAction(kind:.offDutyCountdown,phase:.working,at:at(minute)) == .penguinStep)
            for phase in [WorkPhase.onBreak,.beforeWork,.afterWork,.dayOff]{
                expect("pig rest or sleep uses actual nonwork status",NativePetSpecies.pig.stateAction(kind:.earnedToday,phase:phase,at:at(minute))==(night ? .pigSleep:.pigNap))
                expect("penguin game or sleep",NativePetSpecies.penguin.stateAction(kind:.offDutyCountdown,phase:phase,at:at(minute))==(night ? .penguinSleep:.penguinRest))
            }
        }
        expect("unknown work not animated",NativePetSpecies.pig.stateAction(kind:.earnedToday,phase:.unknown,at:at(600))==nil && NativePetSpecies.penguin.stateAction(kind:.offDutyCountdown,phase:nil,at:at(600))==nil)
        expect("explicit legacy sleep remains sleep",NativePetSpecies.pig.stateAction(title:"睡觉",metric:"",subtitle:"",at:at(900),weather:nil) == .pigSleep && NativePetSpecies.penguin.stateAction(title:"晚安",metric:"",subtitle:"",at:at(900),weather:nil) == .penguinSleep)
        expect("legacy afterwork not mistakenly walking",NativePetSpecies.penguin.stateAction(title:"放松时间",metric:"下班啦",subtitle:"游戏和休息",at:at(1100),weather:nil) == .penguinRest)
        expect("legacy evening turns into night sleep",NativePetSpecies.penguin.stateAction(title:"放松时间",metric:"下班啦",subtitle:"游戏和休息",at:at(1410),weather:nil) == .penguinSleep)
        expect("legacy unknown weather never invents rain",NativePetSpecies.otter.stateAction(title:"天气",metric:"示例",subtitle:"小雨",at:at(1100),weather:nil) == .otterUnknown && !NativePetAction.otterUnknown.hasMotionGlyph)
        let salaryActors:[(NativePetSpecies,NativePetAction)] = [(.rabbit,.rabbitSalary),(.penguin,.penguinSalary),(.otter,.otterSalary),(.snake,.snakeSalary),(.monkey,.monkeySalary),(.rat,.ratSalary),(.horse,.horseSalary),(.dog,.dogSalary),(.rooster,.roosterSalary),(.dragon,.dragonSalary),(.goat,.goatSalary)]
        for (actor,action) in salaryActors {
            expect("salary actor exact approved clip "+actor.rawValue,actor.stateAction(kind:.earnedToday,phase:.working,at:at(600)) == action && action.species == actor)
            for phase in [WorkPhase.beforeWork,.afterWork,.onBreak,.dayOff,.unknown] {
                expect("no false salary celebration "+actor.rawValue+" "+phase.rawValue,actor.stateAction(kind:.earnedToday,phase:phase,at:at(600)) == nil)
            }
        }
        expect("only matched off-duty animation during scheduled working",NativePetSpecies.otter.stateAction(kind:.offDutyCountdown,phase:.working,at:at(600)) == .otterAnticipate && NativePetSpecies.otter.stateAction(kind:.offDutyCountdown,phase:.afterWork,at:at(1100)) == nil)
        expect("unsupported animal stays static",NativePetSpecies.ox.stateAction(kind:.earnedToday,phase:.working,at:at(600)) == nil)
        expect("generic motions only explicit preview",NativePetSpecies.rabbit.explicitGenericPreview == .rabbitHop && NativePetSpecies.dog.explicitGenericPreview == .dogWalk && NativePetSpecies.rabbit.stateAction(kind:.offDutyCountdown,phase:.working,at:at(600)) == nil)
        expect("rain absent for unknown weather replacement",NativePetSpecies.penguin.replacementAction(original:.otter,title:"天气",metric:"未知",subtitle:"下雨示例",at:at(600),weather:nil) == nil)
        expect("new rain route uses proven three intensity masks",NativePetAction.penguinRain.drawsRain && !NativePetAction.penguinSalary.drawsRain)
        expect("editable legacy text cannot trigger pay animation",NativePetSpecies.rabbit.replacementAction(original:.pig,title:"工作中",metric:"100",subtitle:"上班中",at:at(600),weather:nil) == nil)
        expect("explicit legacy salary preview is distinct from real state",NativePetSpecies.rabbit.explicitLegacyScenePreview(original:.pig,at:at(600)) == .rabbitSalary)
        expect("explicit legacy rain preview without live rain is demonstrative",NativePetSpecies.penguin.explicitLegacyScenePreview(original:.otter,at:at(600)) == .penguinRain)
        expect("Snake G02 is explicit attention, not locomotion/payout",NativePetSpecies.snake.explicitAttentionPreview == .snakeAttention && NativePetSpecies.snake.stateAction(kind:.earnedToday,phase:.working,at:at(600)) == .snakeSalary && NativePetSpecies.snake.stateAction(kind:.offDutyCountdown,phase:.working,at:at(600)) == nil)
        expect("typed generic preview never falls back to different payout",DesktopPetMotion.attentionPreview.selectedAction(species:.snake,scene:.snakeSalary,automatic:.snakeSalary) == .snakeAttention && DesktopPetMotion.attentionPreview.selectedAction(species:.dragon,scene:.dragonSalary,automatic:.dragonSalary) == nil)
        expect("unrecognized/nonplush art cannot animate attention preview",DesktopPetMotion.attentionPreview.selectedAction(species:nil,scene:.snakeSalary,automatic:.snakeSalary) == nil)
        expect("automatic stays tied to actual state",DesktopPetMotion.automatic.selectedAction(species:.snake,scene:.snakeAttention,automatic:nil) == nil)
        let order:[NativePetAction]=[.otterSun,.otterCloud,.otter,.otterSnow,.otterWind,.otterNight,.otterUnknown]
        expect("all six distinct weather actions and neutral fallback",WeatherScene.allCases.map(NativePetAction.weatherScene)==order)
        expect("three verified rain masks distinct",WeatherRainLevel.light.nativeMotionFont=="PetRainLight-Regular" && WeatherRainLevel.medium.nativeMotionFont=="PetRainFast-Regular" && WeatherRainLevel.heavy.nativeMotionFont=="PetRainHeavy-Regular" && WeatherRainLevel.none.nativeMotionFont==nil)
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:720),.init(start:780,end:1020)])])
        let readout=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:false,at:day)!
        let plan=NativePetStateTimeline.upcoming(readout,after:at(300))
        expect("preplanned sleep transitions",plan.contains(at(510)) && plan.contains(at(1410)) && plan.count<=12 && plan==plan.sorted())
        expect("sleep crossing midnight no unbounded entries",NativePetStateTimeline.restBoundaries(after:at(1410)).first==at(1440+510))
        // Previously the eight work-boundary prefix silently skipped the
        // fifth segment and let later sleep entries overtake real work.
        let dense=(0..<8).map{LocalWorkSegment(start:540+$0*50,end:570+$0*50)}
        let denseReadout=WorkReadout(start:"2026-12-26",days:[
            .init(date:"2026-12-26",shifts:dense,dailyEstimate:nil),
            .init(date:"2026-12-27",shifts:dense,dailyEstimate:nil),
            .init(date:"2026-12-28",shifts:dense,dailyEstimate:nil)],salaryEnabled:false)
        try denseReadout.validate(needsPay:false)
        let work=NativePetTimeline.upcoming(denseReadout,after:at(500))
        expect("past original eight-boundary cap: fifth shift retained",work.contains(at(740)) && work.contains(at(770)) && work.count>16)
        let all=Array(Set(work+NativePetStateTimeline.restBoundaries(after:at(500)))).sorted()
        let schedule=NativePetStateTimeline.schedule(denseReadout,after:at(500))
        expect("sort before cap (no future sleep leap over work)",schedule.boundaries==Array(all.prefix(12)) && schedule.boundaries.contains(at(740)))
        expect("explicit reload at last delivered, before omitted work",schedule.refreshAfter==schedule.boundaries.last && schedule.refreshAfter!<all[12])
        let continuation=NativePetStateTimeline.schedule(denseReadout,after:schedule.refreshAfter!)
        expect("continuation sees immediate omitted boundary",continuation.boundaries.first==all[12])
        let cap=schedule.refreshAfter!
        let capFirst=schedule.salaryWindow(refresh:cap.addingTimeInterval(60))
        expect("cap-leading financial window keeps its last precomputed entry",capFirst.refreshAfter==cap && capFirst.boundaries==schedule.boundaries && capFirst.boundaries.last==cap)
        let equal=schedule.salaryWindow(refresh:cap)
        expect("earnings expiry tied with cap preserves strict prior entries",equal.refreshAfter==cap && equal.boundaries==Array(schedule.boundaries.dropLast()))
        let earlier=schedule.boundaries[3]
        let early=schedule.salaryWindow(refresh:earlier)
        expect("earnings refresh first excludes the expiring boundary",early.refreshAfter==earlier && early.boundaries==Array(schedule.boundaries.prefix(3)))
        let uncapped=NativePetStateTimeline.Schedule(boundaries:[earlier,cap],refreshAfter:nil)
        let normal=uncapped.salaryWindow(refresh:cap)
        expect("uncapped financial window retains original strict policy",normal.refreshAfter==cap && normal.boundaries==[earlier])
        for allowed in [false,true]{for available in [false,true]{for reduced in [false,true]{for low in [false,true]{for preview in [false,true]{
            let got=VisualMotionPermission.permits(allowed:allowed,available:available,reduced:reduced,lowPower:low,appPreview:preview)
            expect("shared pet/rain preview permission",got == (allowed && available && !reduced && (!low || preview)))
        }}}}}

        for action in NativePetAction.allCases {
            for (w,h,header) in [(153.0,153.0,43.0),(169,169,51),(344,169,0),(344,356,67)] {
                let rw=header==0 ? w*0.54:w,rh=h-header
                let fit=NativePetStagePlacement.fit(action,canvasW:w,canvasH:h,regionW:rw,regionH:rh,bottomInset:8)!
                expect("safe alpha envelope \(action) \(w)",fit.visible.left>=3 && fit.visible.right<=rw-3 && fit.visible.top>=2.99 && abs(fit.visible.bottom-(rh-8))<0.001)
            }
        }
        print("PET STATE: \(count) PASS")
    }
}
