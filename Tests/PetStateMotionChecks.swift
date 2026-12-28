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
        let salaryActors:[(NativePetSpecies,NativePetAction)] = [(.rabbit,.rabbitSalary),(.penguin,.penguinSalary),(.otter,.otterSalary),(.snake,.snakeSalary),(.monkey,.monkeySalary),(.rat,.ratSalary),(.horse,.horseSalary),(.dog,.dogSalary),(.rooster,.roosterSalary),(.dragon,.dragonSalary),(.goat,.goatSalary),(.ox,.oxSalary)]
        for (actor,action) in salaryActors {
            expect("salary actor exact approved clip "+actor.rawValue,actor.stateAction(kind:.earnedToday,phase:.working,at:at(600)) == action && action.species == actor)
            for phase in [WorkPhase.beforeWork,.afterWork,.onBreak,.dayOff,.unknown] {
                let actual=actor.stateAction(kind:.earnedToday,phase:phase,at:at(600))
                let allowed:NativePetAction? = actor == .rabbit && (phase == .dayOff || phase == .afterWork) ? .rabbitGame:actor == .rabbit && phase == .unknown ? .rabbitHop:nil
                expect("no false salary celebration "+actor.rawValue+" "+phase.rawValue,actual == allowed && actual != action)
            }
        }
        expect("only matched off-duty animation during scheduled working",NativePetSpecies.otter.stateAction(kind:.offDutyCountdown,phase:.working,at:at(600)) == .otterAnticipate && NativePetSpecies.otter.stateAction(kind:.offDutyCountdown,phase:.afterWork,at:at(1100)) == nil)
        expect("unsupported animal stays static",NativePetSpecies.tiger.stateAction(kind:.earnedToday,phase:.working,at:at(600)) == nil)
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
        expect("Ox salary preview uses approved S01; automatic state remains truthful",NativePetSpecies.ox.explicitScenePreview(kind:.earnedToday,at:at(600)) == .oxSalary && NativePetSpecies.ox.explicitLegacyScenePreview(original:.pig,at:at(600)) == .oxSalary && NativePetSpecies.ox.stateAction(kind:.offDutyCountdown,phase:.working,at:at(600)) == nil && NativePetSpecies.ox.explicitAttentionPreview == nil)
        expect("Ox does not play payout from untrusted legacy text",NativePetSpecies.ox.replacementAction(original:.pig,title:"工资",metric:"",subtitle:"上班",at:at(600),weather:nil) == nil)
        let order:[NativePetAction]=[.otterSun,.otterCloud,.otter,.otterSnow,.otterWind,.otterNight,.otterUnknown]
        expect("all six distinct weather actions and neutral fallback",WeatherScene.allCases.map(NativePetAction.weatherScene)==order)
        expect("three verified rain masks distinct",WeatherRainLevel.light.nativeMotionFont=="PetRainLight-Regular" && WeatherRainLevel.medium.nativeMotionFont=="PetRainFast-Regular" && WeatherRainLevel.heavy.nativeMotionFont=="PetRainHeavy-Regular" && WeatherRainLevel.none.nativeMotionFont==nil)
        let profile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:720),.init(start:780,end:1020)])])
        // S02 is a true final shift anticipation, never just "working".
        let monday=try CivilDay(2026,12,28).midnight
        func workAt(_ minute:Int,_ second:Int=0)->Date {monday.addingTimeInterval(Double(minute*60+second))}
        let weekday=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:false,at:monday)!
        func rabbit(_ value:WorkReadout,_ date:Date)->NativePetAction? {
            let reading=value.reading(at:date)
            return NativePetSpecies.rabbit.stateAction(kind:.offDutyCountdown,phase:reading?.phase,at:date,scheduledEnd:reading?.stops)
        }
        expect("Rabbit far from final stop stays still",rabbit(weekday,workAt(600)) == nil && rabbit(weekday,workAt(989,59)) == nil)
        expect("Rabbit final 30 minute boundary exact inclusive",rabbit(weekday,workAt(990)) == .rabbitAnticipate && rabbit(weekday,workAt(1019,59)) == .rabbitAnticipate)
        expect("Rabbit shift-end exactly swaps anticipation for leisure",rabbit(weekday,workAt(1020)) == .rabbitGame && rabbit(weekday,workAt(1021)) == .rabbitGame)
        expect("Rabbit before shift or lunch remains still",rabbit(weekday,workAt(480)) == nil && rabbit(weekday,workAt(750)) == nil)
        expect("Rabbit missing final stop cannot invent anticipation",NativePetSpecies.rabbit.stateAction(kind:.offDutyCountdown,phase:.working,at:workAt(1019)) == nil)
        expect("Rabbit unknown, before work and break ignore otherwise valid stop",([WorkPhase.beforeWork,.onBreak].allSatisfy{NativePetSpecies.rabbit.stateAction(kind:.offDutyCountdown,phase:$0,at:workAt(1000),scheduledEnd:workAt(1020)) == nil}))
        expect("Rabbit actual future shift end private readout selects exact scene only",NativePetSpecies.rabbit.stateAction(kind:.earnedToday,phase:.working,at:workAt(1000),scheduledEnd:workAt(1020)) == .rabbitSalary)
        expect("Rabbit explicit countdown preview is distinct from generic hop and pay",NativePetSpecies.rabbit.explicitScenePreview(kind:.offDutyCountdown,at:workAt(480)) == .rabbitAnticipate && NativePetSpecies.rabbit.explicitLegacyScenePreview(original:.penguin,at:workAt(480)) == .rabbitAnticipate && NativePetSpecies.rabbit.explicitGenericPreview == .rabbitHop && NativePetSpecies.rabbit.explicitScenePreview(kind:.earnedToday,at:workAt(480)) == .rabbitSalary)
        expect("Rabbit editable countdown labels never switch live animation",NativePetSpecies.rabbit.replacementAction(original:.penguin,title:"马上下班",metric:"01:00",subtitle:"工作中",at:workAt(1000),weather:nil) == nil)
        let overtimeProfile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:profile.seasons,overrides:[.init(date:"2026-12-28",working:true,overtimeSegments:[.init(start:1020,end:1140)])])
        let overtime=try WorkReadout.make(profile:overtimeProfile,monthlyPay:nil,needsPay:false,at:monday)!
        expect("Final actual end includes approved overtime, not normal shift end",overtime.reading(at:workAt(1019))?.stops==workAt(1140) && rabbit(overtime,workAt(1000)) == nil && rabbit(overtime,workAt(1109,59)) == nil)
        expect("Rabbit anticipates actual overtime final 30 min",rabbit(overtime,workAt(1110)) == .rabbitAnticipate && rabbit(overtime,workAt(1139,59)) == .rabbitAnticipate && rabbit(overtime,workAt(1140)) == .rabbitGame)
        let candidates=NativePetStateTimeline.rabbitAnticipationBoundaries(weekday,after:workAt(989,59))
        expect("Rabbit exact threshold is preplanned from actual readout",candidates.first==workAt(990) && candidates.contains(workAt(1440+990)) && candidates.count<=3)
        expect("Rabbit threshold respects caller's smaller evaluation horizon",NativePetStateTimeline.rabbitAnticipationBoundaries(weekday,after:workAt(960),horizon:workAt(989)).isEmpty)
        expect("Rabbit cross-midnight candidate is next day not stale previous shift",NativePetStateTimeline.rabbitAnticipationBoundaries(weekday,after:workAt(1439)).first==workAt(1440+990))
        expect("Rabbit candidate honors strict future and hard 36h horizon",NativePetStateTimeline.rabbitAnticipationBoundaries(weekday,after:workAt(990),horizon:workAt(4000)).allSatisfy{$0>workAt(990) && $0<=workAt(990).addingTimeInterval(36*3600)})
        expect("Overtime preplanned threshold follows later final shift end",NativePetStateTimeline.rabbitAnticipationBoundaries(overtime,after:workAt(980)).first==workAt(1110))
        let splitProfile=LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:720),.init(start:1005,end:1020)])])
        let split=try WorkReadout.make(profile:splitProfile,monthlyPay:nil,needsPay:false,at:monday)!
        expect("Rabbit 30-minute threshold during break is not an anticipated shift",split.reading(at:workAt(990))?.phase == .onBreak && rabbit(split,workAt(990)) == nil && !NativePetStateTimeline.rabbitAnticipationBoundaries(split,after:workAt(980),horizon:workAt(1020)).contains(workAt(990)))
        expect("Original short final segment start remains available and eligible",NativePetTimeline.upcoming(split,after:workAt(980)).contains(workAt(1005)) && rabbit(split,workAt(1005)) == .rabbitAnticipate)
        expect("Existing pig penguin otter route is untouched by Rabbit scheduledEnd parameter",NativePetSpecies.pig.stateAction(kind:.earnedToday,phase:.working,at:workAt(600),scheduledEnd:workAt(1020)) == .pig && NativePetSpecies.penguin.stateAction(kind:.offDutyCountdown,phase:.working,at:workAt(600),scheduledEnd:workAt(1020)) == .penguinStep && NativePetSpecies.otter.stateAction(kind:.offDutyCountdown,phase:.working,at:workAt(600),scheduledEnd:workAt(1020)) == .otterAnticipate)
        // S03 is an approved waking-hours home-gaming gesture, not a
        // salary, anticipation, break, unknown, or sleep animation.
        expect("Rabbit game identifies its unique native action",NativePetAction.rabbitGame.species == .rabbit && NativePetAction.rabbitGame.font == "PetPoseRabbitGame-Regular" && NativePetAction.rabbitGame.still == "PetStillRabbitGame" && !NativePetAction.rabbitGame.drawsRain)
        for minute in [0,509,510,600,750,1020,1409,1410,1439] {
            for phase in [WorkPhase.afterWork,.dayOff] {
                let awake=minute>=510 && minute<1410
                let value=NativePetSpecies.rabbit.stateAction(kind:.offDutyCountdown,phase:phase,at:workAt(minute))
                expect("Rabbit real waking leisure phase and exact sleep cutoff",value == (awake ? .rabbitGame:nil))
                let preview=NativePetSpecies.rabbit.explicitScenePreview(kind:.offDutyCountdown,at:workAt(minute),phase:phase)
                expect("Rabbit scene preview chooses known leisure only when awake",preview == (awake ? .rabbitGame:.rabbitAnticipate))
                expect("Rabbit work earnings independent of off-duty visual",NativePetSpecies.rabbit.stateAction(kind:.earnedToday,phase:phase,at:workAt(minute)) == (awake ? .rabbitGame:nil))
            }
            for phase:WorkPhase? in [nil,.unknown,.beforeWork,.onBreak,.working] {
                expect("Rabbit game never claims missing, break, prework or work",NativePetSpecies.rabbit.stateAction(kind:.offDutyCountdown,phase:phase,at:workAt(minute)) != .rabbitGame)
                expect("Rabbit preview preserves established S02 on nonleisure",NativePetSpecies.rabbit.explicitScenePreview(kind:.offDutyCountdown,at:workAt(minute),phase:phase) == .rabbitAnticipate)
            }
        }
        expect("Actual workday leisure starts only at end of final shift",weekday.reading(at:workAt(1019,59))?.phase == .working && rabbit(weekday,workAt(1019,59)) == .rabbitAnticipate && weekday.reading(at:workAt(1020))?.phase == .afterWork && rabbit(weekday,workAt(1020)) == .rabbitGame)
        expect("Actual overtime blocks leisure till the real stop",rabbit(overtime,workAt(1020)) != .rabbitGame && rabbit(overtime,workAt(1139,59)) == .rabbitAnticipate && rabbit(overtime,workAt(1140)) == .rabbitGame)
        expect("Actual weekday sleep cutoff returns to the original static animal",rabbit(weekday,workAt(1409,59)) == .rabbitGame && rabbit(weekday,workAt(1410)) == nil)
        let saturday=try CivilDay(2027,1,2).midnight
        let weekend=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:false,at:saturday)!
        let wake=saturday.addingTimeInterval(510*60)
        expect("Actual scheduled day off starts leisure precisely at waking boundary",weekend.reading(at:wake)?.phase == .dayOff && rabbit(weekend,wake.addingTimeInterval(-1)) == nil && rabbit(weekend,wake) == .rabbitGame)
        expect("Unknown day off is never asserted from editable legacy title",NativePetSpecies.rabbit.replacementAction(original:.penguin,title:"下班啦",metric:"",subtitle:"玩掌机",at:workAt(1100),weather:nil) == nil)
        expect("Typed explicit game demonstration does not modify actual work state",DesktopPetMotion.preview.selectedAction(species:.rabbit,scene:.rabbitGame,automatic:nil) == .rabbitGame && DesktopPetMotion.automatic.selectedAction(species:.rabbit,scene:.rabbitGame,automatic:nil) == nil && DesktopPetMotion.still.selectedAction(species:.rabbit,scene:.rabbitGame,automatic:.rabbitGame) == nil)
        expect("Legacy preview retains S02; attention never falls through to game",NativePetSpecies.rabbit.explicitLegacyScenePreview(original:.penguin,at:workAt(1100)) == .rabbitAnticipate && DesktopPetMotion.attentionPreview.selectedAction(species:.rabbit,scene:.rabbitGame,automatic:.rabbitGame) == nil)
        expect("Existing penguin game and pig rest behavior remain unchanged",NativePetSpecies.penguin.stateAction(kind:.offDutyCountdown,phase:.afterWork,at:workAt(1100)) == .penguinRest && NativePetSpecies.pig.stateAction(kind:.earnedToday,phase:.afterWork,at:workAt(1100)) == .pigNap)
        for kind:ModuleKind in [.earnedToday,.offDutyCountdown] {
            for phase:WorkPhase? in [nil,.unknown] {
                for minute in [509,510,600,1409,1410] {
                    let neutral:NativePetAction? = minute>=510 && minute<1410 ? .rabbitHop:nil
                    expect("missing schedule gets only neutral awake gesture",NativePetSpecies.rabbit.stateAction(kind:kind,phase:phase,at:workAt(minute)) == neutral)
                }
            }
        }
        expect("S02 scheduled in real countdown but not salary plan",
            NativePetStateTimeline.schedule(weekday,after:workAt(989,59),rabbitCountdown:true).boundaries.contains(workAt(990)) &&
            !NativePetStateTimeline.schedule(weekday,after:workAt(989,59)).boundaries.contains(workAt(990)))
        expect("unrelated modules and unknown other animals retain static",
            NativePetSpecies.rabbit.stateAction(kind:.text,phase:nil,at:workAt(600)) == nil &&
            NativePetSpecies.ox.stateAction(kind:.earnedToday,phase:nil,at:workAt(600)) == nil)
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

        if CommandLine.arguments.count>1 {
            let root=URL(fileURLWithPath:CommandLine.arguments[1])
            for source in NativePetSpecies.allCases {
                for style in ["Plush","Pixel","Anime"] {
                    let path=root.appendingPathComponent(style).appendingPathComponent(source.rawValue.capitalized+".png")
                    let image=try Data(contentsOf:path)
                    for destination:NativePetSpecies in [.rabbit,.ox] {
                        let art=NativeCompanionCatalog.choice(image:image,requested:destination)
                        expect("exact source style gates new motion for "+source.rawValue+style,
                            art.motionSpecies == (style=="Plush" ? destination:nil))
                        if destination != source {
                            expect("replacement does not change approved style",art.replacement?.finish.rawValue==style)
                        }
                    }
                }
            }
        }
        for action in NativePetAction.allCases {
            for (w,h,header) in [(153.0,153.0,43.0),(169,169,51),(344,169,0),(344,356,67)] {
                let rw=header==0 ? w*0.54:w,rh=h-header
                let fit=NativePetStagePlacement.fit(action,canvasW:w,canvasH:h,regionW:rw,regionH:rh,bottomInset:8)!
                expect("safe alpha envelope \(action) \(w)",fit.visible.left>=3 && fit.visible.right<=rw-3 && fit.visible.top>=2.99 && abs(fit.visible.bottom-(rh-8))<0.001)
            }
        }

        // Living pets v2: exercise the same typed scene inputs used by the
        // renderer. Forty requirements are not forty completed clips.
        expect("new sheep never aliases legacy goat",LivingPetRole(legacy:.goat)==nil && LivingPetRole(legacy:.otter)==nil && LivingPetRole.sheep.rawValue=="sheep")
        let legacyDecoder=JSONDecoder()
        let legacyGoat=try legacyDecoder.decode(ComponentAnimalPreference.self,from:Data("\"goat\"".utf8))
        let legacyOtter=try legacyDecoder.decode(ComponentAnimalPreference.self,from:Data("\"otter\"".utf8))
        expect("old goat/otter component settings still decode",legacyGoat == .goat && legacyOtter == .otter)

        let payDay="2026-12-28"
        let positiveAndZero=WorkReadout(start:payDay,days:[
            .init(date:payDay,shifts:[.init(start:540,end:720),.init(start:780,end:1020),.init(start:1020,end:1140)],
                  dailyEstimate:"200",monthBefore:"0",paySegments:[
                    .init(start:540,end:720,amount:"100",isOvertime:false),
                    .init(start:780,end:1020,amount:"100",isOvertime:false),
                    .init(start:1020,end:1140,amount:"0",isOvertime:true)])],salaryEnabled:true)
        try positiveAndZero.validate(needsPay:true)
        let pureOldPay=WorkReadout(start:payDay,days:[.init(date:payDay,shifts:[.init(start:540,end:720)],
                      dailyEstimate:"100")],salaryEnabled:true)
        try pureOldPay.validate(needsPay:true)
        expect("pay begins at actual shift start even while amount is zero",
               positiveAndZero.reading(at:workAt(540))?.amount==0 && LivingPetSceneState.earningNow(positiveAndZero,at:workAt(540)))
        expect("zero-paid overtime never earns again despite earlier money",
               positiveAndZero.reading(at:workAt(1021))?.phase == .working &&
               positiveAndZero.reading(at:workAt(1021))?.amount==200 &&
               !LivingPetSceneState.earningNow(positiveAndZero,at:workAt(1021)))
        expect("legacy daily estimate known positive still earns",LivingPetSceneState.earningNow(pureOldPay,at:workAt(542)))
        let pureZeroPay=WorkReadout(start:payDay,days:[.init(date:payDay,shifts:[.init(start:540,end:720)],
                      dailyEstimate:"0")],salaryEnabled:true)
        try pureZeroPay.validate(needsPay:true)
        expect("valid zero legacy pay is known paused rather than unavailable",
               LivingPetSceneState.work(kind:.earnedToday,readout:pureZeroPay,at:workAt(542))?.cue == .notEarning)
        expect("unconfigured or off-hours no new earnings",!LivingPetSceneState.earningNow(weekday,at:workAt(600)) &&
               !LivingPetSceneState.earningNow(positiveAndZero,at:workAt(750)) && !LivingPetSceneState.earningNow(nil,at:workAt(600)))
        let sOn=LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:workAt(541))!
        let sOff=LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:workAt(750))!
        let cAnt=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1110))!
        let cHome=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1140))!
        expect("v2 trusted work input sees actual phase and actual final shift",sOn.cue == .earning && sOff.cue == .notEarning &&
               cAnt.cue == .towardFinalStop && cHome.cue == .homeLeisure)
        expect("v2 timer threshold before/after and no false lunch excitement",
               LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1109,59))?.cue == .regularWork &&
               LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1139,59))?.cue == .towardFinalStop &&
               LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(750))?.cue == .breakTime)
        expect("separate zero pay, missing wage, and stale schedule",
               LivingPetSceneState.work(kind:.earnedToday,readout:weekday,at:workAt(600))?.cue == .salaryUnavailable &&
               LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:workAt(1021))?.cue == .notEarning &&
               LivingPetSceneState.work(kind:.earnedToday,readout:nil,at:workAt(600))?.cue == .missingSchedule)
        expect("night sleep cannot replace actual working; before work stays before work",
               LivingPetSceneState.work(kind:.offDutyCountdown,phase:.working,at:workAt(1420),scheduledEnd:workAt(1430))?.cue == .towardFinalStop &&
               LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1420))?.cue == .asleep &&
               LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(300))?.cue == .beforeWork)
        expect("new typed bridge preserves existing native action path",
               LivingPetBehaviorResolver.legacyAction(species:.pig,state:sOn)==NativePetSpecies.pig.stateAction(kind:.earnedToday,phase:.working,at:workAt(541)) &&
               LivingPetBehaviorResolver.legacyAction(species:.rabbit,state:cAnt) == .rabbitAnticipate &&
               LivingPetBehaviorResolver.legacyAction(species:.goat,state:sOn) == .goatSalary)
        func weatherFixture(_ condition:String,at now:Date,age:TimeInterval=0,forecast:String?=nil)->WeatherReadout{
            let observed=now.addingTimeInterval(-age)
            return .init(station:.hangzhou,observedAt:observed,fetchedAt:now,temperatureC:12,
                         observedCondition:condition,windSpeedMS:2,windDirection:nil,humidity:nil,
                         forecastAt:forecast == nil ? nil:now,
                         forecast:forecast.map{[.init(date:WeatherReadout.dayText(now),highC:18,lowC:9,dayCondition:$0,nightCondition:$0)]} ?? [],
                         sunrise:nil,sunset:nil)
        }
        let weatherInputs:[(String,Date,LivingPetCue)]=[("晴",workAt(720),.sun),("多云",workAt(720),.cloud),
             ("小雨",workAt(720),.rain),("小雪",workAt(720),.snow),("大风",workAt(720),.wind),
             ("晴",workAt(1200),.night)]
        let weatherStates=weatherInputs.map{condition,at,cue in
            let state=LivingPetSceneState.weather(weatherFixture(condition,at:at),at:at)
            expect("trusted weather scene \(cue.rawValue)",state.cue==cue && state.weatherQuality == .currentObservation)
            return state
        }
        let core=[sOn,sOff,cAnt,cHome]+weatherStates
        var slots=Set<LivingPetClipKey>()
        for role in LivingPetRole.allCases{
            for state in core {
                let manifest=LivingPetBehaviorResolver.proposedV2(role:role,state:state)
                expect("role/scene/cue unique, currently pending approval",slots.insert(manifest.key).inserted && manifest.status == .awaitingPoseApproval)
                expect("new pig and sheep never masquerade as previous asset",
                       (role != .pig && role != .sheep) || (manifest.legacyReference==nil && manifest.stillFallback == .neutralPlaceholder))
                if role == .rabbit{expect("same species fallback only",manifest.stillFallback == .sameSpecies(.rabbit))}
                if role == .penguin{expect("same species fallback only",manifest.stillFallback == .sameSpecies(.penguin))}
            }
        }
        expect("exactly forty core slots, no missing or duplicate key",slots.count==40 && slots==Set(LivingPetManifest.coreCoverage))
        expect("only existing matching references proposed, not approvals",
               LivingPetBehaviorResolver.proposedV2(role:.rabbit,state:cAnt).legacyReference == .rabbitAnticipate &&
               LivingPetBehaviorResolver.proposedV2(role:.penguin,state:weatherStates[2]).legacyReference == .penguinRain &&
               LivingPetBehaviorResolver.proposedV2(role:.sheep,state:sOn).legacyReference==nil)
        let noon=workAt(720)
        for (condition,level) in [("小雨",LivingPetRainStrength.light),("中雨",.medium),("大雨",.heavy),("雨",.unquantified),("阵雨",.unquantified),("雷阵雨",.unquantified)]{
            let state=LivingPetSceneState.weather(weatherFixture(condition,at:noon),at:noon)
            expect("rain only uses stated severity",state.cue == .rain && state.rainStrength==level)
        }
        let oldObservation=LivingPetSceneState.weather(weatherFixture("大雨",at:noon,age:3*3600),at:noon)
        expect("stale observation means v2 unknown, existing legacy still same",oldObservation.weatherQuality == .staleObservation && oldObservation.cue == .unknownWeather && oldObservation.legacyWeather == .rain)
        let forecast=LivingPetSceneState.weather(weatherFixture("大雨",at:noon,age:3*3600,forecast:"晴"),at:noon)
        expect("forecast source explicitly maintained",forecast.cue == .sun && forecast.weatherQuality == .forecast)
        let absent=LivingPetSceneState.weather(nil,at:noon),expiredWeather=LivingPetSceneState.weather(weatherFixture("小雨",at:noon,age:25*3600),at:noon)
        expect("no station/unavailable/expired neutral",absent.cue == .unknownWeather && expiredWeather.cue == .unknownWeather && expiredWeather.weatherQuality == .unavailable)
        let thunder=LivingPetSceneState.weather(weatherFixture("雷",at:noon),at:noon)
        expect("thunder alone not invented rain",thunder.cue == .unknownWeather && thunder.rainStrength == .noRain)
        let nightRain=LivingPetSceneState.weather(weatherFixture("中雨",at:workAt(1200)),at:workAt(1200))
        expect("night rain never becomes invented clear night",nightRain.cue == .rain && nightRain.rainStrength == .medium)


        // Episode tests use synthetic approved-key sets; no real artwork is
        // fabricated to make the production catalog look complete.
        expect("35 fictional episode descriptions (140 role-specific slots)",
               LivingPetEpisodeID.allCases.count==35 &&
               Set(LivingPetRole.allCases.flatMap{role in LivingPetEpisodeID.allCases.map{
                   LivingPetEpisodeAssetKey(role:role,artVersion:"v2",episode:$0)
               }}).count==140)
        let identifier=UUID(uuidString:"d91ef0e2-3972-40ff-aeb8-8c951a27a149")!
        func key(_ id:LivingPetEpisodeID,_ role:LivingPetRole = .pig,_ version:String = "v2")->LivingPetEpisodeAssetKey{
            .init(role:role,artVersion:version,episode:id)
        }
        func fixtureAvailability(_ ids:[LivingPetEpisodeID],role:LivingPetRole = .pig)->LivingPetEpisodeAvailability{
            let keys=Set(ids.map{key($0,role)})
            return .init(approvedStill:keys,motionReady:keys)
        }
        let clock=workAt(600)
        let earningPool=LivingPetEpisodeCatalog.pool(state:sOn)
        let zeroState=LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:workAt(1021))!
        let noWage=LivingPetSceneState.work(kind:.earnedToday,readout:weekday,at:workAt(600))!
        let missing=LivingPetSceneState.work(kind:.earnedToday,readout:nil,at:clock)!
        let workNow=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:clock)!
        expect("only actual positive working salary includes coin story",
               earningPool.contains(.collectCoin) && !LivingPetEpisodeCatalog.pool(state:zeroState).contains(.collectCoin) &&
               !LivingPetEpisodeCatalog.pool(state:noWage).contains(.collectCoin) &&
               LivingPetEpisodeCatalog.pool(state:workNow)==LivingPetEpisodeCatalog.work &&
               LivingPetEpisodeCatalog.pool(state:missing)==[.idleLook])
        expect("break is not working or earning",LivingPetEpisodeCatalog.pool(state:sOff)==[.breakMeal,.breakNap])
        let preEarly=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(300))!
        let preSoon=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(510))!
        expect("virtual character sleeps before distant nighttime shift and prepares near actual start",
               LivingPetEpisodeCatalog.pool(state:preEarly)==[.sleepDeep] &&
               LivingPetEpisodeCatalog.pool(state:preSoon)==[.prepareDesk,.prepareStretch])
        let lastFive=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1135))!
        expect("pack only eligible in actual final five minutes",
               !LivingPetEpisodeCatalog.pool(state:cAnt).contains(.anticipatePack) &&
               LivingPetEpisodeCatalog.pool(state:lastFive).contains(.anticipatePack) &&
               !LivingPetEpisodeCatalog.pool(state:workNow).contains(.anticipatePack))
        let afterWindow=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1142))!
        expect("short finish window exact; no perpetual celebration",
               cHome.justFinished && LivingPetEpisodeCatalog.pool(state:cHome).contains(.shiftCelebrate) &&
               !afterWindow.justFinished && LivingPetEpisodeCatalog.pool(state:afterWindow)==LivingPetEpisodeCatalog.leisure)
        let bedtime=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1410))!
        let deepNight=LivingPetSceneState.work(kind:.offDutyCountdown,readout:positiveAndZero,at:workAt(1420))!
        let lateWork=LivingPetSceneState.work(kind:.offDutyCountdown,phase:.working,at:workAt(1420),scheduledEnd:workAt(1430))!
        expect("only entry window yawn/covers; deep sleep later; real work takes priority",
               LivingPetEpisodeCatalog.pool(state:bedtime)==[.sleepYawn,.sleepCovers,.sleepDeep] &&
               LivingPetEpisodeCatalog.pool(state:deepNight)==[.sleepDeep] &&
               !LivingPetEpisodeCatalog.pool(state:lateWork).contains(.sleepDeep))
        for state in weatherStates{
            expect("two independent weather episodes for "+state.cue.rawValue,LivingPetEpisodeCatalog.pool(state:state).count==2)
        }
        expect("unknown stale weather uses idle",LivingPetEpisodeCatalog.pool(state:oldObservation)==[.idleLook] &&
               LivingPetEpisodeCatalog.pool(state:absent)==[.idleLook])
        let hail=LivingPetSceneState.weather(weatherFixture("雷阵雨伴冰雹",at:noon),at:noon)
        expect("mixed hail must not invite fluffy snow play",hail.hazardousPrecipitation && LivingPetEpisodeCatalog.pool(state:hail)==[.idleLook])
        for role in LivingPetRole.allCases{
            let pending=LivingPetBehaviorResolver.episode(role:role,state:sOn,componentID:identifier,at:clock)
            expect("explicit pending availability still fails closed",pending.asset==nil && pending.playback == .fallback && !pending.rotationEnabled)
            if role == .pig || role == .sheep{expect("no old hole-pig or goat fallback",pending.fallback == .neutralPlaceholder)}
        }
        let coinOnly=fixtureAvailability([.collectCoin])
        let defaultDesk=LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:clock,availability:coinOnly)
        let explicitShot=LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:clock,availability:coinOnly,appPreview:true)
        expect("new one-shot coin is never looped by unverified native desktop",
               defaultDesk.asset?.episode == .collectCoin && defaultDesk.playback == .still &&
               explicitShot.asset?.episode == .collectCoin && explicitShot.playback == .oneShotThenStill)
        let laterStart=LivingPetSceneState.work(kind:.offDutyCountdown,phase:.beforeWork,at:workAt(600),scheduledEnd:workAt(1020),nextBoundary:workAt(780))!
        expect("distant daytime start does not play preparation perpetually",
               laterStart.awake && !laterStart.preparingSoon && LivingPetEpisodeCatalog.pool(state:laterStart)==[.idleLook])

        let valid=fixtureAvailability([.collectCoin,.workKeyboard,.workDocuments])
        func pick(_ when:Date,_ mode:DesktopPetMotion = .automatic,reduce:Bool=false,low:Bool=false)->LivingPetEpisodeSelection{
            LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:when,availability:valid,
                                               requested:mode,reduceMotion:reduce,lowPower:low,verifiedTransientPlayback:true)
        }
        let startStory=pick(clock)
        expect("same input across rerender is stable",startStory==pick(clock) && startStory.playback.isAnimated && startStory.rotationEnabled)
        let next=LivingPetEpisodeClock.nextBoundary(componentID:identifier,scene:.salary,after:clock)
        expect("strict next story bucket ≤30min",next>clock && next.timeIntervalSince(clock)<=LivingPetEpisodeClock.period &&
               LivingPetEpisodeClock.bucket(componentID:identifier,scene:.salary,at:next)==LivingPetEpisodeClock.bucket(componentID:identifier,scene:.salary,at:clock)+1)
        for index in 0..<6{
            let here=pick(clock.addingTimeInterval(Double(index)*LivingPetEpisodeClock.period))
            let later=pick(clock.addingTimeInterval(Double(index+1)*LivingPetEpisodeClock.period))
            expect("positive pay coin story alternates with normal work",here.asset?.episode != later.asset?.episode &&
                   ((here.asset?.episode == .collectCoin) != (later.asset?.episode == .collectCoin)))
        }
        for view in [pick(clock,.still),pick(clock,reduce:true),pick(clock,low:true)]{
            expect("motion permission preserves exact poster and disables rotation",view.playback == .still && view.asset==startStory.asset && !view.rotationEnabled)
        }
        let otherRole=LivingPetBehaviorResolver.episode(role:.sheep,state:sOn,componentID:identifier,at:clock,availability:valid)
        expect("approved one role never substitutes another",otherRole.asset==nil && otherRole.playback == .fallback)
        let wrongVersion=LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:clock,artVersion:"unknown",availability:valid)
        expect("wrong art version never substituted",wrongVersion.asset==nil)
        let withoutStill=LivingPetEpisodeAvailability(approvedStill:[],motionReady:[key(.collectCoin)])
        expect("missing correct static fallback rejects motion asset",
               LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:clock,availability:withoutStill).asset==nil)
        expect("zero/unknown pay cannot select coin even if the file exists",
               LivingPetBehaviorResolver.episode(role:.pig,state:zeroState,componentID:identifier,at:clock,availability:fixtureAvailability([.collectCoin]),verifiedTransientPlayback:true).asset==nil &&
               LivingPetBehaviorResolver.episode(role:.pig,state:noWage,componentID:identifier,at:clock,availability:fixtureAvailability([.collectCoin]),verifiedTransientPlayback:true).asset==nil)
        let pair=fixtureAvailability([.workKeyboard,.workSneakPhone])
        var phoneCount=0
        for index in 0..<4{
            let choice=LivingPetBehaviorResolver.episode(role:.pig,state:workNow,componentID:identifier,
                    at:clock.addingTimeInterval(Double(index)*LivingPetEpisodeClock.period),availability:pair)
            if choice.asset?.episode == .workSneakPhone{phoneCount+=1}
        }
        expect("partial pack phone story at most quarter and never standalone",phoneCount==1 &&
               LivingPetBehaviorResolver.episode(role:.pig,state:workNow,componentID:identifier,at:clock,
                   availability:fixtureAvailability([.workSneakPhone])).asset==nil)
        let sparseWork=LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:clock,
                       availability:fixtureAvailability([.collectCoin,.workSneakPhone]),verifiedTransientPlayback:true)
        expect("coin and phone-only pack counts just one effective rotating choice",
               sparseWork.asset?.episode == .collectCoin && sparseWork.eligibleMotionCount==1 && !sparseWork.rotationEnabled)
        let finishPack=fixtureAvailability([.shiftCelebrate,.homeGame])
        expect("desktop does not replay unverified transient; App can demonstrate exact valid window",
               LivingPetBehaviorResolver.episode(role:.pig,state:cHome,componentID:identifier,at:workAt(1140),
                   availability:finishPack).asset?.episode == .homeGame &&
               LivingPetBehaviorResolver.episode(role:.pig,state:cHome,componentID:identifier,at:workAt(1140),
                   availability:finishPack,appPreview:true).playback == .oneShotThenStill &&
               LivingPetBehaviorResolver.episode(role:.pig,state:afterWindow,componentID:identifier,at:workAt(1142),
                   availability:finishPack,verifiedTransientPlayback:true).asset?.episode == .homeGame)
        let packingPack=fixtureAvailability([.anticipatePack])
        expect("packing cannot loop on unverified desktop and cannot appear too early",
               LivingPetBehaviorResolver.episode(role:.pig,state:lastFive,componentID:identifier,at:workAt(1135),availability:packingPack).asset==nil &&
               LivingPetBehaviorResolver.episode(role:.pig,state:lastFive,componentID:identifier,at:workAt(1135),availability:packingPack,verifiedTransientPlayback:true).asset?.episode == .anticipatePack &&
               LivingPetBehaviorResolver.episode(role:.pig,state:cAnt,componentID:identifier,at:workAt(1110),availability:packingPack,verifiedTransientPlayback:true).asset==nil)


        let wrongContext=LivingPetEpisodeAssetKey(role:.pig,artVersion:"v2",episode:.rainShelter,context:.sharedWorkState)
        let mislabeled=LivingPetEpisodeAvailability(approvedStill:[wrongContext],motionReady:[wrongContext])
        expect("rain cannot load ordinary work artwork relabeled with the wrong scene domain",
               LivingPetBehaviorResolver.episode(role:.pig,state:weatherStates[2],componentID:identifier,at:clock,availability:mislabeled).asset==nil)
        let weatherMissing=fixtureAvailability([.idleLook,.workKeyboard])
        expect("no distinct matching rain pose means neutral still, not generic motion",
               LivingPetBehaviorResolver.episode(role:.pig,state:weatherStates[2],componentID:identifier,at:clock,availability:weatherMissing).asset==nil &&
               LivingPetBehaviorResolver.episode(role:.pig,state:hail,componentID:identifier,at:clock,availability:weatherMissing).playback == .still)
        let rainPack=fixtureAvailability([.rainShelter,.rainListen,.collectCoin,.workKeyboard])
        let rainStory=LivingPetBehaviorResolver.episode(role:.pig,state:weatherStates[2],componentID:identifier,at:clock,availability:rainPack)
        expect("weather selects only independently scene-keyed weather pose",
               rainStory.asset?.context == .weather && rainStory.playback == .motion &&
               rainStory.asset?.episode.requiredContext == .weather)
        let beforeEarlyShift=LivingPetSceneState.work(kind:.offDutyCountdown,phase:.beforeWork,at:workAt(390),scheduledEnd:workAt(720),nextBoundary:workAt(420))!
        expect("actual early shift preparation overrides fictional overnight rest preference",
               !beforeEarlyShift.awake && beforeEarlyShift.preparingSoon &&
               LivingPetEpisodeCatalog.pool(state:beforeEarlyShift)==[.prepareDesk,.prepareStretch])

        // Provider capability generalization remains based on previously
        // approved v1 behavior. No new V2 asset or widget kind is activated.
        for (actor,_) in salaryActors{
            expect("every supported legacy salary role can plan actual work changes",
                   LivingPetTimelineCapabilities.legacy(species:actor,kind:.earnedToday) != nil)
        }
        expect("existing original pig capable, unrelated scene still unsupported",
               LivingPetTimelineCapabilities.legacy(species:.pig,kind:.earnedToday) != nil &&
               LivingPetTimelineCapabilities.legacy(species:.tiger,kind:.earnedToday)==nil &&
               LivingPetTimelineCapabilities.legacy(species:.pig,kind:.offDutyCountdown)==nil)
        expect("legacy sleep boundaries only for real different poses",
               LivingPetTimelineCapabilities.legacy(species:.pig,kind:.earnedToday)?.tracksRest == true &&
               LivingPetTimelineCapabilities.legacy(species:.goat,kind:.earnedToday)?.tracksRest == false &&
               LivingPetTimelineCapabilities.legacy(species:.penguin,kind:.offDutyCountdown)?.tracksRest == true)
        for role in [NativePetSpecies.rabbit,.penguin,.otter]{
            let cap=LivingPetTimelineCapabilities.legacy(species:role,kind:.offDutyCountdown)!
            expect("actual legacy scene chooses exact native behavior",cap.tracksAnticipation == (role == .rabbit) && !cap.tracksStories)
        }
        expect("disabled V2/Weather never scheduled as work",
               LivingPetTimelineCapabilities.living(scene:.salary,enabled:false)==nil &&
               LivingPetTimelineCapabilities.living(scene:.weather,enabled:true,selection:startStory)==nil)
        let livingCap=LivingPetTimelineCapabilities.living(scene:.countdown,enabled:true,selection:startStory,verifiedTransientPlayback:true)!
        let transition=NativePetStateTimeline.episodeTransitionBoundaries(positiveAndZero,after:workAt(480))
        expect("exact prework, after-stop expiry and bedtime exit windows",
               transition.contains(workAt(510)) && transition.contains(workAt(1142)) && transition.contains(workAt(1415)))
        let scheduled=NativePetStateTimeline.schedule(positiveAndZero,after:workAt(1080),capabilities:livingCap,
                                                      optionalStoryBoundaries:[workAt(1095),workAt(1100),workAt(1105)])
        expect("planned final30/final5/stop/exit, story extras capped and real boundaries preserved",
               scheduled.boundaries.contains(workAt(1110)) && scheduled.boundaries.contains(workAt(1135)) &&
               scheduled.boundaries.contains(workAt(1140)) && scheduled.boundaries.contains(workAt(1142)) &&
               scheduled.boundaries.count<=12 && [workAt(1095),workAt(1100),workAt(1105)].filter{scheduled.boundaries.contains($0)}.count<=2)
        let denseCap=NativePetStateTimeline.schedule(denseReadout,after:at(500),capabilities:livingCap,optionalStoryBoundaries:[at(501),at(502)])
        let denseHard=NativePetStateTimeline.schedule(denseReadout,after:at(500),
                     capabilities:.init(tracksRest:true,tracksAnticipation:true,tracksV2PackingAndCelebration:false,tracksStories:false))
        expect("dense real business schedule never evicted by decorative stories",denseCap.boundaries==denseHard.boundaries && denseCap.refreshAfter==denseHard.refreshAfter)
        expect("still selection never requests a story rotation",
               LivingPetTimelineCapabilities.living(scene:.salary,enabled:true,selection:pick(clock,.still))?.tracksStories == false &&
               LivingPetTimelineCapabilities.living(scene:.salary,enabled:true,selection:pick(clock,.still),verifiedTransientPlayback:true)?.tracksV2PackingAndCelebration == false)



        // Stage three: explicit versioned choice, real approved static art,
        // never a fixture masquerading as an approved motion asset.
        let versionOptions:[(ComponentAnimalPreference,LivingPetRole)]=[
            (.livingPigV2,.pig),(.livingPenguinV2,.penguin),(.livingRabbitV2,.rabbit),(.livingSheepV2,.sheep)]
        expect("exactly four opt-in v2 choices with no legacy NativePetSpecies",
               ComponentAnimalPreference.livingV2==versionOptions.map{$0.0} &&
               Set(versionOptions.map{$0.1}).count==4 &&
               versionOptions.allSatisfy{$0.0.livingRole==$0.1 && $0.0.species==nil})
        let encoder=JSONEncoder(),decoder=JSONDecoder()
        for original in [ComponentAnimalPreference.inherit,.pig,.penguin,.rabbit,.goat,.otter]{
            let raw=try encoder.encode(original)
            let restored=try decoder.decode(ComponentAnimalPreference.self,from:raw)
            expect("existing raw identity exactly preserved: "+original.rawValue,restored==original && restored.livingRole==nil)
            let string=try decoder.decode(String.self,from:raw)
            expect("existing raw string unchanged",string==original.rawValue)
        }
        for (option,role) in versionOptions{
            let restored=try decoder.decode(ComponentAnimalPreference.self,from:encoder.encode(option))
            expect("new choice round-trip "+role.rawValue,restored==option && restored.livingRole==role)
            expect("explicit v2 overrides saved legacy, explicit legacy overrides saved v2",
                   ComponentAnimalPreference.effective(selection:option,stored:.goat)==option &&
                   ComponentAnimalPreference.effective(selection:.otter,stored:option) == .otter &&
                   ComponentAnimalPreference.effective(selection:.inherit,stored:option)==option)
        }
        expect("four distinct approved static assets, no old goat/otter/pig reused",
               LivingPetStaticCatalog.assets.count==4 &&
               Set(LivingPetStaticCatalog.assets.map{$0.sha256}).count==4 &&
               LivingPetStaticCatalog.asset(role:.pig)?.subdirectory == "LivingPets/V2" &&
               LivingPetStaticCatalog.asset(role:.sheep)?.subdirectory == "LivingPets/V2")
        expect("wrong version never substitutes earlier static art",
               LivingPetStaticCatalog.asset(role:.pig,version:"v1")==nil &&
               LivingPetStaticCatalog.asset(role:.sheep,version:"unknown")==nil)
        if CommandLine.arguments.count>1{
            let assetsRoot=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
            let resources=assetsRoot.deletingLastPathComponent()
            for role in LivingPetRole.allCases{
                let asset=LivingPetStaticCatalog.asset(role:role)!
                let bytes=try Data(contentsOf:resources.appendingPathComponent(asset.relativePath))
                let checked=LivingPetStaticCatalog.data(role:role,resourceDirectory:resources)
                expect("actual file hash and geometry match registered role "+role.rawValue,
                       checked==bytes && LivingPetStaticCatalog.verifies(bytes,for:asset) &&
                       asset.left>=0 && asset.top>=0 && asset.right<=asset.width && asset.bottom<=asset.height)
                expect("broken/truncated alpha image cannot load",!LivingPetStaticCatalog.verifies(Data(bytes.prefix(24)),for:asset))
                for another in LivingPetRole.allCases where another != role{
                    expect("never accept another role's PNG",!LivingPetStaticCatalog.verifies(bytes,for:LivingPetStaticCatalog.asset(role:another)!))
                }
            }
            let weatherDate=workAt(600)
            let realWeather=weatherFixture("小雨",at:weatherDate)
            for featured in FeaturedComponent.allCases{
                let source=try BuiltinCatalog.editableDefault(featured,resourceDirectory:resources)
                let scene:LivingPetScene=featured == .pig ? .salary:(featured == .penguin ? .countdown:.weather)
                let base=try WidgetCompiler.compile(package:source.package,instance:source.instance,globals:[:],component:[:],
                          revision:1,publicationID:UUID(),createdAt:clock,workProfile:profile,monthlyPay:"10000",workDate:clock)
                expect("untouched built-in keeps original identity and old presentation",
                       base.instanceID==source.instance.id && base.packageID==source.package.id &&
                       LivingPetSceneEligibility.scene(for:base)==scene &&
                       LivingPetPresentation.resolve(plan:base,selection:.inherit,at:clock)==nil)
                for (option,role) in versionOptions{
                    var chosen=base
                    chosen.appearance = .init(background:"#FFF2DD",material:.system,animal:option,motion:.automatic)
                    if scene == .weather{chosen.weatherStation = .hangzhou}
                    let roundtrip=try WidgetCodec.decodePlan(WidgetCodec.encodePlan(chosen))
                    expect("real encoded plan retains UUID, parameter data, city, material and version choice",
                           roundtrip==chosen && roundtrip.instanceID==base.instanceID &&
                           roundtrip.composition==base.composition && roundtrip.poster==base.poster &&
                           roundtrip.appearance?.animal==option)
                    let app=LivingPetPresentation.resolve(plan:roundtrip,selection:.inherit,at:clock,weather:realWeather,appPreview:true)
                    let widget=LivingPetPresentation.resolve(plan:roundtrip,selection:.inherit,at:clock,weather:realWeather)
                    expect("actual App and Widget share correct explicit role/state with pending availability",
                           app?.role==role && app?.scene==scene && app==widget &&
                           app?.episode.asset==nil && app?.episode.playback == .fallback)
                    switch scene{
                    case .salary:expect("salary still uses actual configured paying work",app?.state.cue == .earning)
                    case .countdown:expect("countdown still uses original actual schedule",app?.state.cue == .regularWork)
                    case .weather:
                        expect("weather still uses selected city's real source",app?.state.cue == .rain && app?.state.weatherQuality == .currentObservation)
                        var changedCity=roundtrip
                        changedCity.weatherStation = .init(code:"Other1",province:"测试省",city:"测试城市")
                        expect("does not use another city's racing rain response",
                               LivingPetPresentation.resolve(plan:changedCity,selection:.inherit,at:clock,weather:realWeather)?.state.cue == .unknownWeather)
                    }
                    let reduced=LivingPetPresentation.resolve(plan:roundtrip,selection:.inherit,at:clock,weather:realWeather,motion:.still,reduceMotion:true,lowPower:true)
                    expect("motion off/low power/reduce motion preserve role identity, no fake motion",
                           reduced?.role==role && reduced?.episode.asset==nil)
                    expect("old choice explicit override never accidentally falls back to v2",
                           LivingPetPresentation.resolve(plan:roundtrip,selection:.otter,at:clock,weather:realWeather)==nil)
                    let other:ComponentAnimalPreference=option == .livingSheepV2 ? .livingPigV2:.livingSheepV2
                    expect("desktop explicit role can override without modifying saved selection",
                           LivingPetPresentation.resolve(plan:roundtrip,selection:other,at:clock,weather:realWeather)?.role==other.livingRole &&
                           roundtrip.appearance?.animal==option)
                    var state=HostState();state.packages=[source.package];state.instances=[source.instance]
                    state.selected=source.instance.id;state.appearances=[source.instance.id:chosen.appearance!]
                    let restored=try decoder.decode(HostState.self,from:encoder.encode(state))
                    expect("state identity and versioned choice survive persistence decode",
                           restored.selected==state.selected && restored.instances==state.instances &&
                           restored.packages==state.packages && restored.appearances==state.appearances)
                    var reverted=roundtrip;reverted.appearance?.animal = .inherit
                    expect("switching back to inherit leaves original data/role untouched",
                           LivingPetPresentation.resolve(plan:reverted,selection:.inherit,at:clock,weather:realWeather)==nil &&
                           reverted.instanceID==base.instanceID && reverted.poster==base.poster && reverted.composition==base.composition)
                }
                if featured == .otter{
                    expect("unconfigured weather does not turn sample or foreign weather into real weather",
                           LivingPetPresentation.resolve(plan:base,selection:.livingSheepV2,at:clock,weather:realWeather)?.state.cue == .unknownWeather)
                }
                var copy=source.package;copy.id=UUID()
                let copyRow=InstanceRecord(id:UUID(),packageID:copy.id,name:copy.name,overrides:[:],customDefinitions:[],revision:0)
                let copyPlan=try WidgetCompiler.compile(package:copy,instance:copyRow,globals:[:],component:[:],
                             revision:1,publicationID:UUID(),createdAt:clock)
                expect("independent matching copy supports v2 without original IDs",
                       LivingPetPresentation.resolve(plan:copyPlan,selection:.livingRabbitV2,at:clock)?.role == .rabbit &&
                       copyPlan.instanceID==copyRow.id && copyPlan.instanceID != base.instanceID && copyPlan.packageID != base.packageID)
                if featured == .pig{
                    var pixel=copy
                    pixel.template.composition?.modules[1].image=try Data(contentsOf:assetsRoot.appendingPathComponent("Pixel/Pig.png"))
                    let pixelPlan=try WidgetCompiler.compile(package:pixel,instance:copyRow,globals:[:],component:[:],
                                  revision:1,publicationID:UUID(),createdAt:clock)
                    expect("pixel style is not silently overwritten by new plush role",
                            LivingPetSceneEligibility.scene(for:pixelPlan)==nil &&
                            LivingPetPresentation.resolve(plan:pixelPlan,selection:.livingSheepV2,at:clock)==nil)
                    var custom=copy
                    custom.template.composition?.modules[1].image=LivingPetStaticCatalog.data(role:.pig,resourceDirectory:resources)
                    let customPlan=try WidgetCompiler.compile(package:custom,instance:copyRow,globals:[:],component:[:],
                                   revision:1,publicationID:UUID(),createdAt:clock)
                    expect("unrecognized user art is preserved even if a v2 role is requested",
                           LivingPetSceneEligibility.scene(for:customPlan)==nil &&
                           LivingPetPresentation.resolve(plan:customPlan,selection:.livingSheepV2,at:clock)==nil)
                }
            }
        }


        // Phase 4 compares real runtime loading/scene decisions with an
        // explicitly isolated synthetic PNG/color-font fixture. These
        // rectangles are not animal art or actual device proof.
        if CommandLine.arguments.count>1{
            let resources=URL(fileURLWithPath:CommandLine.arguments[1]).deletingLastPathComponent()
            let shipped=LivingPetEpisodeAssetCatalog.load(root:resources.appendingPathComponent("LivingPets/Episodes"))
            let pigOffice=LivingPetEpisodeAssetKey(role:.pig,artVersion:"v2",episode:.workKeyboard)
            let penguinGaming=LivingPetEpisodeAssetKey(role:.penguin,artVersion:"v2",episode:.homeGame)
            let rabbitReading=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.workDocuments)
            let sheepRain=LivingPetEpisodeAssetKey(role:.sheep,artVersion:"v2",episode:.rainListen)
            let pigCoin=LivingPetEpisodeAssetKey(role:.pig,artVersion:"v2",episode:.collectCoin)
            let rabbitRain=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.rainListen)
            let rabbitSleep=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.sleepDeep)
            let rabbitAnticipate=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.anticipateRestless)
            let penguinRain=LivingPetEpisodeAssetKey(role:.penguin,artVersion:"v2",episode:.rainShelter)
            let sheepBlink=LivingPetEpisodeAssetKey(role:.sheep,artVersion:"v2",episode:.idleLook)
            let pigBlink=LivingPetEpisodeAssetKey(role:.pig,artVersion:"v2",episode:.idleLook)
            let rabbitBlink=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.idleLook)
            let penguinBlink=LivingPetEpisodeAssetKey(role:.penguin,artVersion:"v2",episode:.idleLook)
            let rabbitCoin=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.collectCoin)
            let penguinCoin=LivingPetEpisodeAssetKey(role:.penguin,artVersion:"v2",episode:.collectCoin)
            let penguinAnticipate=LivingPetEpisodeAssetKey(role:.penguin,artVersion:"v2",episode:.anticipateClock)
            let productionKeys:Set<LivingPetEpisodeAssetKey>=[pigOffice,penguinGaming,rabbitReading,sheepRain,pigCoin,rabbitRain,rabbitSleep,rabbitAnticipate,penguinRain,sheepBlink,pigBlink,rabbitBlink,penguinBlink,rabbitCoin,penguinCoin,penguinAnticipate]
            let produced=shipped.availability(backend:.app,material:.ordinary)
            expect("production contains precisely sixteen reviewed scene episodes",
                   shipped.count==16 && shipped.rejected==0 &&
                   produced.motionReady==productionKeys && produced.approvedStill==productionKeys &&
                   produced.oneShotOnly==Set([pigCoin,rabbitCoin,penguinCoin]))
            if CommandLine.arguments.count > 3 {
                let widgetRoot=URL(fileURLWithPath:CommandLine.arguments[3],isDirectory:true)
                let compact=LivingPetEpisodeAssetCatalog.load(root:widgetRoot,verifyFor:.widget)
                expect("projected widget retains all approved still identity",
                       compact.count==shipped.count && compact.rejected==0 &&
                       compact.availability(backend:.widget,material:.ordinary).approvedStill==productionKeys)
                for key in productionKeys {
                    guard let a=shipped.clip(for:key),let w=compact.clip(for:key) else{fatalError("missing projected episode")}
                    let n=w.record.stillIndex
                    expect("projection preserves exact complete metadata",a.record==w.record)
                    for surface in LivingPetEpisodeSurface.allCases {
                        expect("projection still bytes equal app",a.png(index:n,surface:surface) != nil && a.png(index:n,surface:surface)==w.png(index:n,surface:surface))
                        if w.record.native == nil {
                            let i=w.record.frames.indices.first{$0 != n}!
                            expect("non-native projection cannot expose motion frames",
                                   !w.verifiedAllFrames && w.png(index:i,surface:surface)==nil &&
                                   !FileManager.default.fileExists(atPath:w.directory.appendingPathComponent(w.record.frameFile(i,surface:surface)!).path))
                            expect("only still verification cannot claim App playback",
                                   !compact.availability(backend:.app,material:.ordinary).motionReady.contains(key))
                        } else {
                            expect("native projection retains true frame and font proofs",w.verifiedAllFrames &&
                                   w.fontURL(surface) != nil && w.record.frames.indices.allSatisfy{w.png(index:$0,surface:surface)==a.png(index:$0,surface:surface)})
                        }
                    }
                }
                let widgetResources=widgetRoot.deletingLastPathComponent().deletingLastPathComponent()
                expect("new true-pig and sheep stills present in extension projection",
                       LivingPetStaticCatalog.data(role:.pig,resourceDirectory:widgetResources) != nil &&
                       LivingPetStaticCatalog.data(role:.sheep,resourceDirectory:widgetResources) != nil)
            }
            let materials:[DesktopMaterial]=[.ordinary,.clear,.refractive]
            for material in materials{
                let desktop=shipped.availability(backend:.widget,material:material)
                expect("production App art does not register unproven native loops",
                       desktop.motionReady.isEmpty && desktop.approvedStill==productionKeys)
            }
            let sheepSlots=shipped.clip(for:sheepRain)?.record
            let sourceMap=[0,0,1,1,2,3,3,4,4,5,6,6,7,7,8,9,9,10,10,11].map{String(format:"pose%03d",$0)}
            expect("rain scene has 20 display slots but exactly 12 source animal poses",
                   sheepSlots?.frames.count==20 && sheepSlots?.authoredPoseCount==12 &&
                   sheepSlots?.frames.compactMap{$0.sourcePoseID}==sourceMap &&
                   sheepSlots?.durationMS==2000 && sheepSlots?.native==nil)
            let rabbitSlots=shipped.clip(for:rabbitRain)!.record
            let rabbitSourceMap=[0,0,1,2,3,4,5,6,7,8,8,9,10,11,11,12,13,14,15,15].map{String(format:"pose%03d",$0)}
            expect("rabbit rain has independent 16 animal poses, 20 continuous weather slots",
                   rabbitSlots.authoredPoseCount==16 && rabbitSlots.frames.count==20 && rabbitSlots.durationMS==2000 &&
                   rabbitSlots.frames.compactMap{$0.sourcePoseID}==rabbitSourceMap && rabbitSlots.native==nil &&
                   LivingPetEpisodeFrameClock.frameIndex(record:rabbitSlots,elapsed:1.999)==19 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:rabbitSlots,elapsed:2.0)==0)
            let leafRain=shipped.clip(for:penguinRain)!.record
            let leafMap=[0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,8].map{String(format:"pose%03d",$0)}
            expect("penguin rain 9 source poses mapped to 20 independently authored rain slots",
                   leafRain.authoredPoseCount==9 && leafRain.frames.count==20 && leafRain.durationMS==2000 &&
                   leafRain.frames.compactMap{$0.sourcePoseID}==leafMap && leafRain.native==nil)
            let sleep=shipped.clip(for:rabbitSleep)!.record
            expect("rabbit sleep uses nine reviewed closed-eye poses and an independent three-second timing loop",
                   sleep.authoredPoseCount==9 && sleep.frames.count==9 && sleep.durationMS==3000 &&
                   sleep.mode == .loop && sleep.native==nil &&
                   LivingPetEpisodeFrameClock.frameIndex(record:sleep,elapsed:2.999)==8 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:sleep,elapsed:3.0)==0)
            expect("sleep is eligible for real deep-night rest but not working or weather night",
                   LivingPetBehaviorResolver.episode(role:.rabbit,state:deepNight,componentID:identifier,at:clock,availability:produced,appPreview:true).asset==rabbitSleep &&
                   LivingPetBehaviorResolver.episode(role:.rabbit,state:workNow,componentID:identifier,at:clock,availability:produced,appPreview:true).asset != rabbitSleep &&
                   LivingPetBehaviorResolver.episode(role:.rabbit,state:weatherStates[5],componentID:identifier,at:clock,availability:produced,appPreview:true).asset != rabbitSleep)
            for (role,micro,visibleEyes) in [(LivingPetRole.pig,pigBlink,2),(.rabbit,rabbitBlink,2),(.penguin,penguinBlink,1),(.sheep,sheepBlink,2)]{
                let row=shipped.clip(for:micro)!.record
                expect("local eyelid variants preserve one body and exact number of visible eyes",
                       row.authoredPoseCount==1 && row.authoredEyeShapeCount==10 && row.eyeBlink?.eyeROIs.count==visibleEyes &&
                       row.durationMS==3000 && row.native==nil && row.mode == .loop)
                let idle=LivingPetBehaviorResolver.episode(role:role,state:missing,componentID:identifier,at:clock,availability:produced,appPreview:true)
                expect("each role's idle App uses only its own eye motion",idle.asset==micro && idle.playback == .motion)
                let weatherIdle=LivingPetBehaviorResolver.episode(role:role,state:absent,componentID:identifier,at:clock,availability:produced,appPreview:true)
                expect("unknown weather does not claim a specific moving weather scene",weatherIdle.asset==micro && weatherIdle.playback == .still)
                expect("idle cannot replace supplied real working scene",
                       LivingPetBehaviorResolver.episode(role:role,state:workNow,componentID:identifier,at:clock,availability:produced,appPreview:true).asset != micro)
            }
            // Mutating metadata cannot fabricate extra visible eyes or
            // expand the ordinary episode duration cap.
            func rejectsMutation(_ source:LivingPetEpisodeRecord,_ mutate:(inout [String:Any])->Void)->Bool{
                guard let raw=try? JSONEncoder().encode(source),
                      let object=try? JSONSerialization.jsonObject(with:raw),
                      var row=object as? [String:Any] else{return false}
                mutate(&row)
                guard let encoded=try? JSONSerialization.data(withJSONObject:row),
                      let changed=try? JSONDecoder().decode(LivingPetEpisodeRecord.self,from:encoded) else{return true}
                return !changed.metadataValid()
            }
            let oneVisible=shipped.clip(for:penguinBlink)!.record
            expect("penguin second-eye forgery and missing eye proof rejected",
                   rejectsMutation(oneVisible){r in
                       var proof=r["eyeBlink"] as! [String:Any];proof["eyeROIs"]=[[260,151,305,202],[200,151,245,202]];r["eyeBlink"]=proof
                   } && rejectsMutation(oneVisible){r in _ = r.removeValue(forKey:"eyeBlink")})
            expect("incompatible approved source SHA is rejected",
                   rejectsMutation(oneVisible){r in
                       var proof=r["eyeBlink"] as! [String:Any];proof["sourceStaticSHA"]=String(repeating:"0",count:64);r["eyeBlink"]=proof
                   })
            expect("ordinary long holds and non-first eye holds stay bounded",
                   rejectsMutation(shipped.clip(for:pigOffice)!.record){r in
                       var f=r["frames"] as! [[String:Any]];f[0]["durationMS"]=1501;r["frames"]=f
                   } && rejectsMutation(oneVisible){r in
                       var f=r["frames"] as! [[String:Any]];f[1]["durationMS"]=1501;r["frames"]=f
                   })
            let blink=shipped.clip(for:sheepBlink)!.record
            expect("eye micro-motion counts one fixed body, ten independently drawn eyelid shapes",
                   blink.authoredPoseCount==1 && blink.authoredEyeShapeCount==10 && blink.frames.count==10 &&
                   blink.durationMS==3000 && blink.mode == .loop && blink.native==nil &&
                   LivingPetEpisodeFrameClock.frameIndex(record:blink,elapsed:3.0)==0)
            expect("sheep neutral unknown weather stays static rather than pretending weather-specific motion",
                   LivingPetBehaviorResolver.episode(role:.sheep,state:absent,componentID:identifier,at:clock,availability:produced,appPreview:true).asset==sheepBlink &&
                   LivingPetBehaviorResolver.episode(role:.sheep,state:absent,componentID:identifier,at:clock,availability:produced,appPreview:true).playback == .still)
            expect("sheep idle App can blink when schedule is unknown, never assert a work story",
                   LivingPetBehaviorResolver.episode(role:.sheep,state:missing,componentID:identifier,at:clock,availability:produced,appPreview:true).asset==sheepBlink &&
                   LivingPetBehaviorResolver.episode(role:.sheep,state:missing,componentID:identifier,at:clock,availability:produced,appPreview:true).playback == .motion)
            let anticipation=shipped.clip(for:rabbitAnticipate)!.record
            expect("rabbit near final stop uses an independent nine-pose loop",anticipation.frames.count==9 &&
                   anticipation.authoredPoseCount==9 && anticipation.durationMS==2000 && anticipation.mode == .loop && anticipation.native==nil)
            for unrelated in [sOn,sOff,workNow,cHome,deepNight,weatherStates[2]]{
                expect("unrelated context cannot choose anticipating near-final-stop clip",
                       LivingPetBehaviorResolver.episode(role:.rabbit,state:unrelated,componentID:identifier,at:clock,availability:produced,appPreview:true).asset != rabbitAnticipate)
            }
            let penguinClock=shipped.clip(for:penguinAnticipate)!.record
            expect("penguin clock anticipation has nine independent poses and two-second loop",
                   penguinClock.frames.count==9 && penguinClock.authoredPoseCount==9 && penguinClock.durationMS==2000 &&
                   penguinClock.mode == .loop && penguinClock.native==nil &&
                   LivingPetEpisodeFrameClock.frameIndex(record:penguinClock,elapsed:1.999)==8 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:penguinClock,elapsed:2.0)==0)
            for unrelated in [sOn,sOff,workNow,cHome,deepNight,weatherStates[2],missing]{
                expect("penguin look at clock is confined to real countdown near final shift end",
                       LivingPetBehaviorResolver.episode(role:.penguin,state:unrelated,componentID:identifier,at:clock,availability:produced,appPreview:true).asset != penguinAnticipate)
            }
            expect("genuine independent pose counts for other roles",
                   shipped.clip(for:pigOffice)?.record.authoredPoseCount==12 &&
                   shipped.clip(for:penguinGaming)?.record.authoredPoseCount==12 &&
                   shipped.clip(for:rabbitReading)?.record.authoredPoseCount==20)
            for (role,sceneState,key) in [(LivingPetRole.pig,workNow,pigOffice),(.rabbit,workNow,rabbitReading),
                                        (.penguin,cHome,penguinGaming),(.sheep,weatherStates[2],sheepRain),(.rabbit,weatherStates[2],rabbitRain),(.rabbit,deepNight,rabbitSleep),(.rabbit,cAnt,rabbitAnticipate),(.penguin,weatherStates[2],penguinRain),(.penguin,cAnt,penguinAnticipate)]{
                let appChoice=LivingPetBehaviorResolver.episode(role:role,state:sceneState,componentID:identifier,
                    at:clock,availability:produced,appPreview:true)
                let quietChoice=LivingPetBehaviorResolver.episode(role:role,state:sceneState,componentID:identifier,
                    at:clock,availability:shipped.availability(backend:.widget,material:.ordinary))
                expect("reviewed scenario resolves to App motion and desktop still",
                       appChoice.asset==key && appChoice.playback == .motion &&
                       quietChoice.asset==key && quietChoice.playback == .still)
            }
            let coin=shipped.clip(for:pigCoin)!.record
            expect("living pig uses nine independently reviewed poses with a retained last frame",
                   coin.mode == .oneShotThenStill && coin.authoredPoseCount==9 && coin.frames.count==9 &&
                   coin.durationMS==2600 && coin.stillIndex==8 && coin.native==nil &&
                   LivingPetEpisodeFrameClock.frameIndex(record:coin,elapsed:0.399)==0 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:coin,elapsed:0.4)==1 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:coin,elapsed:1.601)==8 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:coin,elapsed:2.6)==8 &&
                   LivingPetEpisodeFrameClock.frameIndex(record:coin,elapsed:300)==8)
            let reviewedSalary:[(LivingPetRole,LivingPetEpisodeAssetKey,LivingPetEpisodeAssetKey?,Int,[Int],[Int])]=[
                (.rabbit,rabbitCoin,rabbitReading,11,[0,1,2,3,4,5,6,7,8,9,10,10],[240,100,100,100,110,110,130,110,110,100,240,550]),
                (.penguin,penguinCoin,nil,10,[0,1,2,3,4,5,6,7,8,8,9,9],[200,110,90,100,110,100,130,110,110,90,250,600])]
            for (role,key,other,bodies,map,holds) in reviewedSalary {
                let record=shipped.clip(for:key)!.record
                let terminalStart=Double(2000-holds.last!)/1000.0
                expect("recovered salary counts original bodies, not external coin slots",
                       record.authoredPoseCount==bodies && record.frames.count==12 &&
                       record.frames.compactMap{$0.sourcePoseID}==map.map{String(format:"pose%03d",$0)} &&
                       record.frames.map{$0.durationMS}==holds && record.mode == .oneShotThenStill &&
                       record.stillIndex==11 && record.durationMS==2000 && record.native==nil &&
                       LivingPetEpisodeFrameClock.frameIndex(record:record,elapsed:terminalStart-0.001)==10 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:record,elapsed:terminalStart+0.001)==11 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:record,elapsed:2.0)==11 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:record,elapsed:300)==11)
                expect("quiet salary never publishes a moving frame even before its initial clock tick",
                       [0,0.001,0.684,1.422,2,5.742,60].allSatisfy{
                           LivingPetEpisodeFrameClock.frameIndex(record:record,elapsed:$0,motionAllowed:false)==11
                       } && LivingPetEpisodeFrameClock.frameIndex(record:record,elapsed:0)==0)
                expect("salary no source count, wrong still, wrong timing and extra body rejected",
                       rejectsMutation(record){r in
                           _=r.removeValue(forKey:"sourcePoseCount")
                           var f=r["frames"] as! [[String:Any]];for i in f.indices{_=f[i].removeValue(forKey:"sourcePoseID")};r["frames"]=f
                       } && rejectsMutation(record){r in r["stillIndex"]=0} &&
                       rejectsMutation(record){r in
                           var f=r["frames"] as! [[String:Any]];f[0]["durationMS"]=101;r["frames"]=f
                       } && rejectsMutation(record){r in r["sourcePoseCount"]=12})
                let choices=(0..<4).map{i in
                    let t=workAt(600+i*30)
                    let state=LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:t)!
                    return LivingPetBehaviorResolver.episode(role:role,state:state,componentID:identifier,
                               at:t,availability:produced,appPreview:true)
                }
                expect("actual positive earning can select own coin exactly once per scene",
                       Set(choices.compactMap{$0.asset})==Set([key]+(other.map{[$0]} ?? [])) &&
                       choices.allSatisfy{$0.playback == ($0.asset==key ? .oneShotThenStill:.motion)})
                for i in 0..<4 where choices[i].asset==key {
                    let t=workAt(600+i*30)
                    let state=LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:t)!
                    let quiet=[
                        LivingPetBehaviorResolver.episode(role:role,state:state,componentID:identifier,at:t,availability:produced,requested:.still,appPreview:true),
                        LivingPetBehaviorResolver.episode(role:role,state:state,componentID:identifier,at:t,availability:produced,visualAllowed:false,appPreview:true),
                        LivingPetBehaviorResolver.episode(role:role,state:state,componentID:identifier,at:t,availability:produced,reduceMotion:true,appPreview:true)
                    ]
                    expect("quiet App policy keeps the same reviewed scene and only its still frame",
                           quiet.allSatisfy{$0.asset==key && $0.playback == .still && !$0.rotationEnabled})
                }
                for state in [zeroState,noWage,sOff,missing,workNow,cAnt,cHome,deepNight,weatherStates[2]] {
                    expect("recovered salary clip never substitutes unrelated states",
                           LivingPetBehaviorResolver.episode(role:role,state:state,componentID:identifier,at:clock,
                               availability:produced,appPreview:true).asset != key)
                }
                let desk=LivingPetBehaviorResolver.episode(role:role,state:sOn,componentID:identifier,at:clock,
                           availability:shipped.availability(backend:.widget,material:.ordinary))
                expect("unproven recovered salary never starts desktop motion",desk.asset==(other ?? key) && desk.playback == .still)
            }
            let earningChoices=(0..<2).map{i in
                let t=workAt(600+i*30)
                let state=LivingPetSceneState.work(kind:.earnedToday,readout:positiveAndZero,at:t)!
                return LivingPetBehaviorResolver.episode(role:.pig,state:state,componentID:identifier,at:t,availability:produced,appPreview:true)
            }
            expect("real positive salary alternates coin one-shot and office",
                   Set(earningChoices.compactMap{$0.asset})==Set([pigCoin,pigOffice]) &&
                   earningChoices.allSatisfy{$0.playback == ($0.asset==pigCoin ? .oneShotThenStill:.motion)})
            let deskPig=LivingPetBehaviorResolver.episode(role:.pig,state:sOn,componentID:identifier,at:clock,
                           availability:shipped.availability(backend:.widget,material:.ordinary))
            expect("Widget uses matching office still rather than unverified transient",deskPig.asset==pigOffice && deskPig.playback == .still)
            for state in [zeroState,noWage,sOff]{
                expect("zero, unknown or non-earning states never select coin",
                       LivingPetBehaviorResolver.episode(role:.pig,state:state,componentID:identifier,at:clock,availability:produced,appPreview:true).asset != pigCoin)
            }
            if CommandLine.arguments.count>2 {
                let fixture=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
                let rainSlots=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("rain-slots"),allowFixture:true)
                let rainSlotKey=LivingPetEpisodeAssetKey(role:.sheep,artVersion:"v2",episode:.rainListen)
                expect("separate synthetic rain timing fixture accepted without native proof",
                       rainSlots.count==1 && rainSlots.clip(for:rainSlotKey)?.record.authoredPoseCount==12 &&
                       rainSlots.clip(for:rainSlotKey)?.record.frames.count==20 &&
                       rainSlots.availability(backend:.widget,material:.ordinary).motionReady.isEmpty)
                let rabbitRainFixture=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("rabbit-rain-slots"),allowFixture:true)
                expect("rabbit weather fixture confirms approved 16-pose map",rabbitRainFixture.count==1 &&
                       rabbitRainFixture.clip(for:rabbitRain)?.record.authoredPoseCount==16 &&
                       rabbitRainFixture.availability(backend:.widget,material:.ordinary).motionReady.isEmpty)
                let penguinRainFixture=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("penguin-rain-slots"),allowFixture:true)
                expect("penguin exact rain provenance",penguinRainFixture.count==1 && penguinRainFixture.clip(for:penguinRain)?.record.authoredPoseCount==9 &&
                       penguinRainFixture.availability(backend:.widget,material:.ordinary).motionReady.isEmpty)
                for bad in ["rabbit-rain-wrong-hold","rain-source-missing","rain-source-jump","rain-source-backward","rain-source-count",
                            "rain-source-native","rain-source-timing","rain-source-role","rain-source-orphan"]{
                    expect("bad environmental source provenance is rejected: "+bad,
                           LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent(bad),allowFixture:true).count==0)
                }
                let validSalary=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("salary-source-slots"),allowFixture:true)
                expect("exact approved salary body/prop fixture shape without native motion",
                       validSalary.count==2 && validSalary.clip(for:rabbitCoin)?.record.authoredPoseCount==11 &&
                       validSalary.clip(for:penguinCoin)?.record.authoredPoseCount==10 &&
                       validSalary.availability(backend:.widget,material:.ordinary).motionReady.isEmpty)
                for bad in ["salary-source-wrong-hold","salary-source-wrong-still","salary-source-wrong-timing","salary-source-loop","salary-source-omitted"] {
                    let checked=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent(bad),allowFixture:true)
                    expect("reject incorrect salary provenance but preserve unrelated valid record: "+bad,
                           checked.count==1 && checked.clip(for:rabbitCoin)==nil && checked.clip(for:penguinCoin) != nil)
                }
                let validURL=fixture.appendingPathComponent("valid")
                let validCatalog=LivingPetEpisodeAssetCatalog.load(root:validURL,allowFixture:true)
                expect("real loader accepts isolated synthetic manifest only in explicit test mode",
                       validCatalog.count==3 && validCatalog.rejected==0 &&
                       LivingPetEpisodeAssetCatalog.load(root:validURL).count==0)
                let rainKey=LivingPetEpisodeAssetKey(role:.rabbit,artVersion:"v2",episode:.rainShelter)
                let coinKey=LivingPetEpisodeAssetKey(role:.pig,artVersion:"v2",episode:.collectCoin)
                let workKey=LivingPetEpisodeAssetKey(role:.penguin,artVersion:"v2",episode:.workKeyboard)
                let staticRole=LivingPetEpisodeAssetCatalog.load(root:validURL,allowFixture:true,onlyRole:.rabbit,verifyFor:.widget)
                expect("Widget loads only selected role still pairs, never App motion",
                       staticRole.count==1 && staticRole.rejected==0 &&
                       staticRole.availability(backend:.widget,material:.ordinary).approvedStill==Set([rainKey]) &&
                       staticRole.availability(backend:.widget,material:.ordinary).motionReady.isEmpty &&
                       staticRole.availability(backend:.app,material:.ordinary).motionReady.isEmpty &&
                       staticRole.clip(for:rainKey)?.png(index:5,surface:.ordinary)==nil)
                let motionTamper=fixture.appendingPathComponent("tampered-motion-only")
                expect("Only unloaded motion bytes can be absent or corrupt on static backend",
                       LivingPetEpisodeAssetCatalog.load(root:motionTamper,allowFixture:true,onlyRole:.rabbit).count==0 &&
                       LivingPetEpisodeAssetCatalog.load(root:motionTamper,allowFixture:true,onlyRole:.rabbit,verifyFor:.widget).count==1 &&
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("tampered"),allowFixture:true,onlyRole:.rabbit,verifyFor:.widget).count==0)
                expect("Role filter still rejects duplicate global key",
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("conflict"),allowFixture:true,onlyRole:.rabbit,verifyFor:.widget).count==0)
                let rainClip=validCatalog.clip(for:rainKey)!,coinClip=validCatalog.clip(for:coinKey)!
                let workClip=validCatalog.clip(for:workKey)!
                expect("loaded actual PNG pairs and distinct pose duration manifest",
                       rainClip.record.frames.count==6 && rainClip.record.durationMS==1000 &&
                       coinClip.record.mode == .oneShotThenStill && workClip.record.canvas==192 &&
                       rainClip.png(index:0,surface:.ordinary) != nil && rainClip.png(index:0,surface:.foreground) != nil &&
                       rainClip.png(index:0,surface:.ordinary) != rainClip.png(index:0,surface:.foreground) &&
                       rainClip.png(index:6,surface:.ordinary)==nil)
                expect("actual frame boundaries hold source poses for authored time",
                       LivingPetEpisodeFrameClock.frameIndex(record:rainClip.record,elapsed:0)==0 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:rainClip.record,elapsed:0.099)==0 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:rainClip.record,elapsed:0.1)==1 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:rainClip.record,elapsed:0.299)==1 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:rainClip.record,elapsed:0.3)==2 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:rainClip.record,elapsed:1)==0)
                expect("one-shot stops rather than replaying at end",
                       LivingPetEpisodeFrameClock.frameIndex(record:coinClip.record,elapsed:0.1)==1 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:coinClip.record,elapsed:1)==5 &&
                       LivingPetEpisodeFrameClock.frameIndex(record:coinClip.record,elapsed:300)==5)
                expect("wrong package data rejects affected record only, others still independently usable",
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("tampered"),allowFixture:true).count==2 &&
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("conflict"),allowFixture:true).count==2 &&
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("wrong-context"),allowFixture:true).count==2 &&
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("bad-native"),allowFixture:true).count==2)
                let appReady=validCatalog.availability(backend:.app,material:.ordinary)
                let widgetStills=validCatalog.availability(backend:.widget,material:.ordinary)
                expect("App PNG poses do not imply Widget native playback",
                       appReady.motionReady==Set([rainKey,coinKey,workKey]) &&
                       widgetStills.motionReady.isEmpty && widgetStills.approvedStill==appReady.approvedStill)
                let syntheticNative=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("native-valid"),allowFixture:true)
                expect("isolated color-font bytes and explicit material flags load, no other backend substitution",
                       syntheticNative.count==3 &&
                       syntheticNative.clip(for:rainKey)?.fontURL(.ordinary) != nil &&
                       syntheticNative.clip(for:rainKey)?.fontURL(.foreground) != nil &&
                       syntheticNative.availability(backend:.widget,material:.ordinary).motionReady==Set([rainKey]) &&
                       syntheticNative.availability(backend:.widget,material:.clear).motionReady==Set([rainKey]) &&
                       syntheticNative.availability(backend:.widget,material:.refractive).motionReady.isEmpty &&
                       syntheticNative.availability(backend:.widget,material:.ordinary,nativeAllowed:false).motionReady.isEmpty)
                expect("native fixture cannot be admitted as shipped proof",
                       LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("native-valid")).count==0)
                let optionalSingle=LivingPetEpisodeAssetCatalog.load(root:fixture.appendingPathComponent("optional-single"),allowFixture:true)
                expect("optional shelter/arrival can be reviewed as natural one-shot, never forced to loop",
                       optionalSingle.count==3 &&
                       optionalSingle.clip(for:rainKey)?.record.mode == .oneShotThenStill &&
                       optionalSingle.availability(backend:.app,material:.ordinary).oneShotOnly.contains(rainKey) &&
                       optionalSingle.availability(backend:.widget,material:.ordinary).motionReady.isEmpty)
                let actualWeather=weatherFixture("小雨",at:clock)
                let weatherSource=try BuiltinCatalog.editableDefault(.otter,resourceDirectory:resources)
                var realPlan=try WidgetCompiler.compile(package:weatherSource.package,instance:weatherSource.instance,
                          globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:clock)
                realPlan.weatherStation = .hangzhou
                realPlan.appearance = .init(animal:.livingRabbitV2)
                let app=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                             appPreview:true,availability:appReady)
                let unsupportedNative=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                             availability:widgetStills)
                let allowedNative=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                             availability:syntheticNative.availability(backend:.widget,material:.ordinary))
                let deniedRefract=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                             availability:syntheticNative.availability(backend:.widget,material:.refractive))
                expect("real weather entry app plays correct role/story; Widget only native-qualified material",
                       app?.episode.asset==rainKey && app?.episode.playback == .motion &&
                       unsupportedNative?.episode.asset==rainKey && unsupportedNative?.episode.playback == .still &&
                       allowedNative?.episode.asset==rainKey && allowedNative?.episode.playback == .motion &&
                       deniedRefract?.episode.asset==rainKey && deniedRefract?.episode.playback == .still)
                let appShelter=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                              appPreview:true,availability:optionalSingle.availability(backend:.app,material:.ordinary))
                let deskShelter=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                              availability:optionalSingle.availability(backend:.widget,material:.ordinary))
                expect("actual optional one-shot entry uses App stop mode and exact desktop still",
                       appShelter?.episode.asset==rainKey && appShelter?.episode.playback == .oneShotThenStill &&
                       deskShelter?.episode.asset==rainKey && deskShelter?.episode.playback == .still)
                for preview in [false,true] {
                    let quiet=LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:actualWeather,
                              motion:.still,lowPower:true,appPreview:preview,availability:appReady)
                    expect("same approved still when motion disabled for either entry",quiet?.episode.asset==rainKey && quiet?.episode.playback == .still)
                }
                expect("weather data loss cannot wear a specific rain scene",
                       LivingPetPresentation.resolve(plan:realPlan,selection:.inherit,at:clock,weather:nil,
                             appPreview:true,availability:appReady)?.episode.asset==nil)
                let salarySource=try BuiltinCatalog.editableDefault(.pig,resourceDirectory:resources)
                var salaryPlan=try WidgetCompiler.compile(package:salarySource.package,instance:salarySource.instance,
                              globals:[:],component:[:],revision:1,publicationID:UUID(),createdAt:clock,
                              workProfile:profile,monthlyPay:"10000",workDate:clock)
                salaryPlan.appearance = .init(animal:.livingPigV2)
                let appCoin=LivingPetPresentation.resolve(plan:salaryPlan,selection:.inherit,at:clock,
                             appPreview:true,availability:appReady)
                let deskCoin=LivingPetPresentation.resolve(plan:salaryPlan,selection:.inherit,at:clock,
                             availability:syntheticNative.availability(backend:.widget,material:.ordinary))
                expect("real positive salary App one-shot and Widget matching static only",
                       appCoin?.episode.asset==coinKey && appCoin?.episode.playback == .oneShotThenStill &&
                       deskCoin?.episode.asset==coinKey && deskCoin?.episode.playback == .still)
                let lowPowerCoin=LivingPetPresentation.resolve(plan:salaryPlan,selection:.inherit,at:clock,
                             lowPower:true,appPreview:true,availability:appReady)
                let reducedCoin=LivingPetPresentation.resolve(plan:salaryPlan,selection:.inherit,at:clock,
                             reduceMotion:true,appPreview:true,availability:appReady)
                expect("actual salary presentation preserves the same approved still in Low Power or Reduce Motion",
                       [lowPowerCoin,reducedCoin].allSatisfy{$0?.episode.asset==coinKey && $0?.episode.playback == .still})
                let samePhase=LivingPetEpisodeFrameClock.nativeAnchor(componentID:identifier,key:rainKey,at:clock)
                let otherPhases=(0..<8).map{i in
                    LivingPetEpisodeFrameClock.nativeAnchor(componentID:UUID(uuidString:String(format:"00000000-0000-4000-8000-%012d",i))!,key:rainKey,at:clock)
                }
                expect("native clock phase stable for same identity and spread across independent widgets",
                       samePhase==LivingPetEpisodeFrameClock.nativeAnchor(componentID:identifier,key:rainKey,at:clock.addingTimeInterval(10)) &&
                       Set(otherPhases).count>1)
                expect("no shipped fixture row or old asset enters real registry",
                       shipped.count==16 && shipped.rejected==0)
            }
        }

        print("PET STATE: \(count) PASS")
    }
}
