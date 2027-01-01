import SwiftUI
import WidgetKit
import OSLog
import UIKit

struct HostEntry:TimelineEntry{
    let date:Date
    let id:UUID?
    let componentID:UUID?
    let state:PublishedDisplay?
    let builtin:RenderPlan?
    let message:String?
    let canSync:Bool
    init(date:Date=Date(),id:UUID?=nil,componentID:UUID?=nil,state:PublishedDisplay?=nil,builtin:RenderPlan?=nil,message:String?=nil,canSync:Bool=false) {
        self.date=date;self.id=id;self.componentID=componentID;self.state=state;self.builtin=builtin;self.message=message;self.canSync=canSync
    }
    var selectionReason:WidgetSelectionIdentity.Reason = .missing
    var deliveryReason:DeliveryReason = .notAttempted
    enum DeliveryReason:String {case notAttempted,builtin,deleted,identityMismatch,noEnvelope,acknowledged,receiveFailed,cacheFailed}
    func recoveryReason(isPreview:Bool)->WidgetRecoveryWindow.Reason?{
        WidgetRecoveryWindow.reason(selection:selectionReason,hasPlan:plan != nil,hasID:id != nil,canSync:canSync,isPreview:isPreview,
            deliveryFailed:deliveryReason == .receiveFailed || deliveryReason == .cacheFailed)
    }
    var ordinaryColor:String? = nil
    var petMotion:DesktopPetMotion = .automatic
    var animal:ComponentAnimalPreference = .inherit
    var character:AICompanionCharacter?=nil
    var weather:WeatherReadout?=nil
    var materialPreference:ComponentMaterialPreference = .ordinary
    // Dated one-shot art belongs to this specific entry only. at(_:) never
    // copies it to a later business/ambient entry. Snapshot/cold start = nil.
    var nativeEvent:GPTDayNativeEvent?=nil
    var plan:RenderPlan? {state?.plan ?? builtin}
    func at(_ newDate:Date)->Self{
        var copy=Self(date:newDate,id:id,componentID:componentID,state:state,builtin:builtin,message:message,canSync:canSync)
        copy.ordinaryColor=ordinaryColor;copy.petMotion=petMotion;copy.animal=animal;copy.character=character;copy.weather=weather;copy.materialPreference=materialPreference;copy.selectionReason=selectionReason;copy.deliveryReason=deliveryReason;return copy
    }
}
// Widget-only dated event decisions. These functions do not create a salary
// update, infer a payment, request reloads or read user preferences.
private enum GPTWidgetEventSchedule {
    static let seconds:[String:TimeInterval]=["01":4,"10":5,"12":4,"18":5,"19":3.4]
    static func event(_ id:String,key:String,anchor:Date)->GPTDayNativeEvent?{
        guard let duration=seconds[id],!key.isEmpty else{return nil}
        return GPTDayNativeEvent(id:id,key:key,anchor:anchor,expires:anchor.addingTimeInterval(duration))
    }
    static func planned(policy:AICompanionDayPolicy,spans:[AICompanionDayPolicy.Span],
                        start:Date,after now:Date,horizon:Date)->[GPTDayNativeEvent] {
        guard let shifts=policy.shifts else{return []}
        var cues:[(String,Int)]=[("18",(policy.settings.bedtime-5)*60)]
        // Actual overtime may postpone sleep: schedule the first known
        // non-sleep -> sleep boundary on/after bedtime, not pretend rest.
        if let sleep=spans.first(where:{span in
            span.start>=policy.settings.bedtime*60 && span.start>0 &&
            span.choice.phase=="sleep" && span.choice.action=="20" &&
            spans.first(where:{$0.start<=span.start-1 && span.start-1<$0.end})?.choice.phase != "sleep"
        }) {cues.append(("19",sleep.start))}
        if let first=shifts.first,let last=shifts.last {
            cues += [("01",max(0,first.start*60-policy.settings.prepare*60)),("12",last.end*60)]
        }
        return cues.compactMap{id,second in
            guard (0..<86400).contains(second),policy.available.contains(id) else{return nil}
            let anchor=start.addingTimeInterval(Double(second))
            guard anchor>now,anchor<=horizon else{return nil} // Never cold-start/catch up a past cue.
            var observedSleep=false
            if id=="19" {
                guard second>0,policy.available.contains("20"),
                      let before=spans.first(where:{$0.start<=second-1 && second-1<$0.end}),
                      let after=spans.first(where:{$0.start<=second && second<$0.end}),
                      before.choice.phase != "sleep",after.choice.phase=="sleep",
                      after.choice.action=="20",after.start==second else{return nil}
                observedSleep=true
            }
            let choice=policy.choose(second:second,spans:spans,domain:.life,observedSleepBoundary:observedSleep)
            guard choice.action==id,choice.mode=="once",let key=choice.key else{return nil}
            return event(id,key:key,anchor:anchor)
        }
    }

    // Separate bounded day/segment/bucket de-duplication survives a cleared
    // observation or a new plan revision. Never evict a fresh emitted event
    // merely to make room: if the bounded ledger is full, this cue is skipped.
    static func reserveSalary(_ cue:GPTDayNativeEvent,component:UUID,now:Date,
                              previouslyEmitted:[String:Date])->[String:Date]? {
        guard cue.id=="10",cue.anchor==now,now<cue.expires else{return nil}
        var recent=previouslyEmitted.filter{now.timeIntervalSince($0.value)<=48*3600}
        let key=component.uuidString.lowercased()+"|"+cue.key
        guard recent[key]==nil,recent.count<4096 else{return nil}
        recent[key]=now
        return recent
    }
    // Only a timestamp and verified publication identity are retained. No
    // amount, rate, salary profile, or allocation details are persisted.
    struct SalaryObservation:Codable,Equatable {
        let day:String,start:Int,end:Int,publication:UUID,revision:Int,receiptSHA:String
        let observed:Date
        var lastEventBucket:Int?
    }
    static func salary(readout:WorkReadout?,now:Date,publication:UUID,revision:Int,
                       receiptSHA:String,previous:SalaryObservation?)->(SalaryObservation?,GPTDayNativeEvent?) {
        guard let readout,readout.salaryEnabled,WidgetCodec.validSHA(receiptSHA),
              let reading=readout.reading(at:now),reading.phase == .working,let amount=reading.amount,
              let row=readout.days.first(where:{$0.date==reading.day.description}),row.estimateUnavailable != true,
              let allocated=row.paySegments,let pay=allocated.first(where:{
                  let elapsed=now.timeIntervalSince(reading.day.midnight)
                  return Double($0.start*60)<=elapsed && elapsed<Double($0.end*60)
              }),let allocation=WorkReadout.number(pay.amount),allocation>0,
              row.shifts.contains(where:{$0.start==pay.start && $0.end==pay.end}) else{return (nil,nil)}
        let same=previous.map{$0.day==row.date && $0.start==pay.start && $0.end==pay.end &&
            $0.publication==publication && $0.revision==revision && $0.receiptSHA==receiptSHA} ?? false
        // A backwards/stale invocation must not erase a newer baseline or
        // the already-emitted bucket. Account for crossing a segment/revision
        // only at a genuinely later observation.
        if let previous,now<=previous.observed{return (previous,nil)}
        var next=SalaryObservation(day:row.date,start:pay.start,end:pay.end,publication:publication,
            revision:revision,receiptSHA:receiptSHA,observed:now,lastEventBucket:same ? previous?.lastEventBucket:nil)
        guard let previous,same,
              (1.0...1200.0).contains(now.timeIntervalSince(previous.observed)),
              let priorReading=readout.reading(at:previous.observed),priorReading.phase == .working,
              priorReading.day.description==row.date,
              previous.observed.timeIntervalSince(reading.day.midnight)>=Double(pay.start*60),
              previous.observed.timeIntervalSince(reading.day.midnight)<Double(pay.end*60),
              let priorAmount=priorReading.amount,amount>priorAmount else{return (next,nil)}
        let bucket=Int(now.timeIntervalSince(reading.day.midnight))/900
        guard next.lastEventBucket != bucket else{return (next,nil)}
        let key=row.date+":salary:"+String(pay.start)+"-"+String(pay.end)+":"+String(bucket)
        next.lastEventBucket=bucket
        return (next,event("10",key:key,anchor:now))
    }
}
struct HostTimelineProvider:AppIntentTimelineProvider {
    let material:DesktopMaterial
    init(material:DesktopMaterial = .ordinary){self.material=material}
    private static let log=Logger(subsystem:ProcessIdentity.hostBundleID,category:"WidgetSelection")
    private static let budgetLock=NSLock()
    func placeholder(in context:Context)->HostEntry{
        Self.log.notice("provider placeholder")
        return .init(message:"正在生成组件预览")
    }
    private func identity(_ config:HostWidgetConfiguration)->WidgetSelectionIdentity{
        WidgetSelectionIdentity.resolve(selected:config.selectedComponent?.id,parent:config.component?.id,
                                        instance:config.instance?.id,fallback:config.fallbackID)
    }
    private func entry(_ config:HostWidgetConfiguration,isPreview:Bool)->HostEntry{
        // Any real provider invocation can consume bounded verified deletion
        // work, even when the removed widget no longer has a configuration.
        if !isPreview{try? WidgetRepository.consumePendingDeletions()}
        let chosen=identity(config)
        var result=selectedEntry(chosen,consume:!isPreview)
        result.selectionReason=chosen.reason
        let app=result.plan?.appearance
        result.ordinaryColor=app != nil ? app?.background:config.resolvedDesktopColor
        result.petMotion=config.petMotion ?? app?.motion.motion ?? .automatic
        result.animal=config.animal.flatMap{$0 == .inherit ? nil:$0} ?? app?.animal ?? .inherit
        result.character=config.character ?? (app?.hasExplicitAICharacter == true ? app?.character:nil)
        result.materialPreference=PersonalGlassPolicy.ordinaryPreference(explicit:config.materialChoice?.preference,component:app?.material,personalThreeKinds:PersonalGlassDeployment.isThreeKindBuild)
        return result
    }
    private func selectedEntry(_ chosen:WidgetSelectionIdentity,consume:Bool)->HostEntry{
        let componentID=chosen.packageID
        if chosen.reason == .invalidLegacyParent{return .init(message:"组件身份无效，请重选")}
        guard let id=chosen.instanceID else {
            return .init(componentID:componentID,message:chosen.reason == .malformed ? "配置身份无效，请长按重新选择组件":"长按编辑，选择组件")
        }
        func outcome(_ result:HostEntry,_ delivery:HostEntry.DeliveryReason)->HostEntry{
            var e=result;e.deliveryReason=delivery;return e
        }
        // Old Rain keeps its already-placed compatibility rendering. The
        // three former static animal examples now use the exact same durable
        // UUIDs as their editable installed records via the ordinary bridge.
        if BuiltinCatalog.isReservedInstance(id) && !BuiltinCatalog.isFeaturedInstance(id) {
            do {
                guard let example=try BuiltinCatalog.example(id),componentID==nil || componentID==example.package.id else{
                    return outcome(.init(id:id,componentID:componentID,message:"该示例不属于所选组件，请重选"),.identityMismatch)
                }
                return outcome(.init(id:id,componentID:example.package.id,builtin:try example.render()),.builtin)
            } catch {
                return .init(id:id,componentID:componentID,message:"本机内置示例不可用")
            }
        }
        if let componentID,(BuiltinCatalog.isReservedPackage(componentID) || BuiltinCatalog.isReservedInstance(id)),
           !BuiltinCatalog.isEditablePair(packageID:componentID,instanceID:id) {
            return outcome(.init(id:id,componentID:componentID,message:"所选组件身份不匹配，请重选组件"),.identityMismatch)
        }
        let delivery:HostEntry.DeliveryReason
        if consume{
            do{delivery=try WidgetRepository.receiveLocalBridge(id) ? .acknowledged:.noEnvelope}
            catch{delivery = .receiveFailed}
        }else{delivery = .notAttempted}
        do{
            if WidgetRepository.isDeleted(id){return outcome(.init(id:id,componentID:componentID,message:"组件已删除，请长按重新选择"),.deleted)}
            let cached=try WidgetRepository.display(id)
            if let cached,let componentID,componentID != cached.plan.packageID,cached.plan.legacyPackageID != componentID{
                return outcome(.init(id:id,componentID:componentID,message:"旧桌面配置与所选组件不匹配，请重新选择"),.identityMismatch)
            }
            // Preserve the last verified cache even when receiving a new plan fails.
            let waiting=cached==nil && delivery == .receiveFailed ? "本地快照接收失败，等待重试" : nil
            return outcome(.init(id:id,componentID:componentID ?? cached?.plan.packageID,state:cached,
                           message:waiting ?? WidgetRepository.error(id) ?? (cached==nil && BuiltinCatalog.isFeaturedInstance(id) ? "请打开 SunWidget 完成内置组件首次自动更新":nil),canSync:true),delivery)
        }catch{
            return outcome(.init(id:id,componentID:componentID,message:"读取桌面缓存失败，等待重试",canSync:true),.cacheFailed)
        }
    }
    // Provider logs contain no component IDs, titles, user values, or raw
    // errors. Recovery budgets are shared by kind/family/reason (not by user
    // data); never issue another global reload from the extension.
    private func report(_ phase:String,_ entry:HostEntry){
        Self.log.notice("provider \(phase,privacy:.public) selection=\(entry.selectionReason.rawValue,privacy:.public) delivery=\(entry.deliveryReason.rawValue,privacy:.public) plan=\(entry.plan != nil,privacy:.public)")
    }
    private func recoveryDate(_ entry:HostEntry,family:WidgetFamily,isPreview:Bool)->Date?{
        guard let reason=entry.recoveryReason(isPreview:isPreview) else{return nil}
        let size:String
        switch family{case .systemSmall:size="small";case .systemMedium:size="medium";case .systemLarge:size="large";default:size="other"}
        let key="WidgetSelectionRecovery.v1.\(material.rawValue).\(size).\(reason.rawValue)"
        Self.budgetLock.lock();defer{Self.budgetLock.unlock()}
        let d=UserDefaults.standard
        let stored=d.object(forKey:key)
        let old=(stored as? Data).flatMap{try? JSONDecoder().decode(WidgetRecoveryWindow.self,from:$0)}
        let window=WidgetRecoveryWindow.advance(previous:old,now:entry.date,persistedUnreadable:stored != nil && old == nil)
        if let bytes=try? JSONEncoder().encode(window),window != old{d.set(bytes,forKey:key)}
        Self.log.notice("provider recovery reason=\(reason.rawValue,privacy:.public) scheduled=\(window.due != nil,privacy:.public)")
        return window.due
    }
    func snapshot(for configuration:HostWidgetConfiguration,in context:Context) async->HostEntry{
        var e=entry(configuration,isPreview:context.isPreview)
        report(context.isPreview ? "preview":"snapshot",e)
        if let station=e.plan?.activeWeatherStation,!context.isPreview{e.weather=await WeatherService.shared.cached(station:station)}
        return e
    }
    // Private extension-local, bounded presentation observations; not a
    // transaction ledger. A real observed baseline can survive an extension
    // process restart, but an unobserved first invocation cannot emit 10.
    private static let salaryObservationsKey="GPTWidgetEstimateObservation.v1"
    private static let salaryEmittedKey="GPTWidgetEstimateEmittedBuckets.v1"
    private static let salaryLock=NSLock()
    private func salaryEvent(current:HostEntry,readout:WorkReadout?,eligible:Bool)->GPTDayNativeEvent? {
        guard let component=current.plan?.instanceID ?? current.id else{return nil}
        let key=component.uuidString.lowercased()+"|"+String(material.rawValue)
        Self.salaryLock.lock();defer{Self.salaryLock.unlock()}
        let defaults=UserDefaults.standard
        typealias Observation=GPTWidgetEventSchedule.SalaryObservation
        let existing=defaults.data(forKey:Self.salaryObservationsKey)
        var rows=(existing.flatMap{$0.count<=64*1024 ? try? JSONDecoder().decode([String:Observation].self,from:$0):nil}) ?? [:]
        // Remove long-expired baselines and cap the number of component rows.
        // Future-clock values cannot manufacture an accrual event.
        rows=rows.filter{abs(current.date.timeIntervalSince($0.value.observed))<=20*60}
        let result:(Observation?,GPTDayNativeEvent?)
        if eligible,let plan=current.plan,let state=current.state,!state.isFallback,
           state.plan.publicationID==plan.publicationID,
           state.receipt.publicationID==plan.publicationID,state.receipt.revision==plan.revision {
            result=GPTWidgetEventSchedule.salary(readout:readout,now:current.date,publication:plan.publicationID,
                revision:plan.revision,receiptSHA:state.receipt.sha256,previous:rows[key])
        }else {result=(nil,nil)}
        rows[key]=result.0
        if rows.count>64 {
            for stale in rows.sorted(by:{$0.value.observed<$1.value.observed}).prefix(rows.count-64) {
                rows.removeValue(forKey:stale.key)
            }
        }
        if let data=try? JSONEncoder().encode(rows),data.count<=64*1024 {
            if data != existing {defaults.set(data,forKey:Self.salaryObservationsKey)}
        }else {return nil} // A cue without its stable local observation record is unsafe.
        guard let event=result.1 else{return nil}
        // Do not erase this ledger when a motion setting, role, segment or
        // publication changes; the same component and real event key must
        // never replay in the same day/segment/15-minute bucket.
        let saved=defaults.data(forKey:Self.salaryEmittedKey)
        let emitted:[String:Date]
        if let saved {
            guard saved.count<=1_048_576,
                  let decoded=try? JSONDecoder().decode([String:Date].self,from:saved),
                  decoded.count<=4096 else{return nil}
            emitted=decoded
        }else{emitted=[:]}
        guard let reserved=GPTWidgetEventSchedule.reserveSalary(event,component:component,now:current.date,
                    previouslyEmitted:emitted),
              let encoded=try? JSONEncoder().encode(reserved),encoded.count<=1_048_576 else{return nil}
        defaults.set(encoded,forKey:Self.salaryEmittedKey)
        guard defaults.data(forKey:Self.salaryEmittedKey)==encoded else{return nil}
        Self.log.notice("GPT salary estimate cue: verified observed increase")
        return event
    }
    // WidgetKit gets only bounded dated entries at genuine scene and business
    // boundaries. Native font animation handles frames; no 24/10 Hz reloads.
    private func gptDayTimeline(current:HostEntry,composition c:ResolvedComposition,
                                readout:WorkReadout?,kind:ModuleKind,available:Set<String>,
                                includeAmbient:Bool,includeEvents:Bool,observeSalary:Bool)->Timeline<HostEntry>?{
        guard let plan=current.plan,!available.isEmpty else{return nil}
        let now=current.date,horizon=now.addingTimeInterval(36*3600)
        let calendar=CivilDay.calendar,midnight=calendar.startOfDay(for:now)
        // Preserve real shift boundaries before art cues/phase rotations. An
        // event coincident with a business boundary shares its dated entry.
        var business=Set(readout.map{NativePetTimeline.upcoming($0,after:now)} ?? []),phase=Set<Date>(),ambient=Set<Date>()
        var events=[Date:GPTDayNativeEvent]()
        let role=current.character ?? plan.appearance?.character ?? .gptDragon
        let sceneAssets=kind == .earnedToday ? available.subtracting(["11"]):available
        guard role == .gptDragon,!sceneAssets.isEmpty else{return nil}
        let realReadout:Bool
        if let readout,(try? readout.validate(needsPay:kind == .earnedToday)) != nil,
           current.state?.isFallback==false {realReadout=true}else{realReadout=false}
        var observed=current
        if kind == .earnedToday && observeSalary {
            observed.nativeEvent=salaryEvent(current:current,readout:readout,
                eligible:includeEvents && realReadout && sceneAssets.contains("10"))
        }
        for offset in 0...2 {
            guard let start=calendar.date(byAdding:.day,value:offset,to:midnight),start<=horizon else{continue}
            if start>now{business.insert(start)}
            let sample=max(now,start)
            guard readout?.reading(at:sample) != nil,
                  let (policy,second)=try? AICompanionDayPolicy.from(readout:readout,now:sample,
                      componentID:plan.instanceID,role:role.rawValue,available:sceneAssets) else{continue}
            let spans=policy.spans()
            if includeEvents && realReadout {
                for event in GPTWidgetEventSchedule.planned(policy:policy,spans:spans,start:start,after:now,horizon:horizon) {
                    // Native events are anchored to real known dates, not the
                    // provider invocation time or a future estimated salary.
                    events[event.anchor]=event
                }
                // A finite offwork font may hold its last celebration pose.
                // At the real two-minute grace end return to ordinary leisure
                // even when base phase/action on both sides is identical.
                // Include it for a post-shift refresh too; never extend a cue
                // or replace the actual salary reload/shift boundary.
                if let last=policy.shifts?.last,policy.available.contains("12") {
                    let end=last.end*60,back=end+policy.settings.offworkGrace*60
                    if end<86400,back<86400,
                       policy.choose(second:end,spans:spans,domain:.life).action=="12" {
                        let at=start.addingTimeInterval(Double(back))
                        if at>now,at<=horizon {phase.insert(at)}
                    }
                }
            }
            var cursor=second
            for _ in 0..<1500 {
                guard let b=policy.nextBoundary(second:cursor,spans:spans),b>cursor,b<=86400 else{break}
                let at=start.addingTimeInterval(Double(b))
                if at>horizon{break}
                if b==86400 {
                    if at>now{business.insert(at)}
                    break
                }
                if at>now,
                   let before=spans.first(where:{$0.start<=b-1 && b-1<$0.end})?.choice,
                   let after=spans.first(where:{$0.start<=b && b<$0.end})?.choice {
                    if before.phase != after.phase {phase.insert(at)}
                    else if includeAmbient && before.action != after.action {ambient.insert(at)}
                }
                cursor=b
            }
        }
        if business.isEmpty && phase.isEmpty && ambient.isEmpty && events.isEmpty{return nil}
        let salaryRefresh=kind == .earnedToday ? CompositionClock.nextRefresh(c,after:now):nil
        // A cue exactly on a salary refresh is a fallback dated entry from
        // the verified readout; it never postpones the actual reload deadline.
        func eligible(_ date:Date)->Bool {
            date>now && date<=horizon && (salaryRefresh.map{date<$0 || (date==$0 && events[date] != nil)} ?? true)
        }
        let actual=business.filter(eligible).sorted()
        let cue=Set(events.keys).subtracting(business).filter(eligible).sorted()
        let changes=phase.subtracting(business).subtracting(events.keys).filter(eligible).sorted()
        let lower=ambient.subtracting(business).subtracting(phase).subtracting(events.keys).filter(eligible).sorted()
        let cap=11 // current entry + at most eleven future entries
        let keepActual=Array(actual.prefix(cap))
        let keepCue=Array(cue.prefix(max(0,cap-keepActual.count)))
        let keepChanges=Array(changes.prefix(max(0,cap-keepActual.count-keepCue.count)))
        let keepLower=Array(lower.prefix(max(0,cap-keepActual.count-keepCue.count-keepChanges.count)))
        let chosen=Array(Set(keepActual+keepCue+keepChanges+keepLower)).sorted()
        let omitted=Set(actual+cue+changes+lower).subtracting(chosen).min()
        var reload=salaryRefresh
        if let omitted,reload == nil || omitted<reload!{reload=omitted}
        if reload == nil {reload=chosen.last ?? calendar.date(byAdding:.day,value:1,to:midnight)}
        guard let deadline=reload,deadline>now else{return nil}
        let entries=chosen.map{date -> HostEntry in
            var entry=current.at(date)
            // No one-shot event is copied into a later entry.
            entry.nativeEvent=events[date]
            return entry
        }
        if entries.contains(where:{$0.nativeEvent != nil}) {
            Self.log.notice("GPT native one-shot cues scheduled with fixed dates")
        }
        return Timeline(entries:[observed]+entries,policy:.after(deadline))
    }

    func timeline(for configuration:HostWidgetConfiguration,in context:Context) async->Timeline<HostEntry>{
        // No polling, no private API, no unauthorized host container access.
        var current=entry(configuration,isPreview:context.isPreview)
        report("timeline",current)
        if let next=recoveryDate(current,family:context.family,isPreview:context.isPreview){
            if !context.isPreview {_ = salaryEvent(current:current,readout:nil,eligible:false)}
            return Timeline(entries:[current],policy:.after(next))
        }
        if let station=current.plan?.activeWeatherStation {
            if !context.isPreview {_ = salaryEvent(current:current,readout:nil,eligible:false)}
            current.weather=await WeatherService.shared.read(station:station)
            let next=current.weather?.recommendedRefresh(at:current.date) ?? current.date.addingTimeInterval(15*60)
            return Timeline(entries:[current],policy:.after(next))
        }
        if let c=current.plan?.composition,let work=c.modules.first,
           AICompanionSceneEligibility.work(c,explicit:current.character != nil || current.plan?.appearance?.hasExplicitAICharacter == true) {
            let role=current.character ?? current.plan?.appearance?.character ?? .gptDragon
            if role == .gptDragon,current.petMotion == .automatic || current.petMotion == .still {
                let assets=GPTDaySceneAssets.available()
                if !assets.isEmpty {
                    let reduced=await MainActor.run {UIAccessibility.isReduceMotionEnabled}
                    let rotate=current.petMotion == .automatic && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled
                    if let timeline=gptDayTimeline(current:current,composition:c,readout:c.workReadout,kind:work.kind,
                                                   available:assets,includeAmbient:rotate,
                                                   includeEvents:rotate && !context.isPreview,
                                                   observeSalary:!context.isPreview){return timeline}
                }
            }
            if !context.isPreview {_ = salaryEvent(current:current,readout:nil,eligible:false)}
            if let readout=c.workReadout{
                // Preserve the actual shift boundaries and salary refresh policy.
                // Do not request one entry per 2D frame, or schedule pretend work.
                let all=NativePetTimeline.upcoming(readout,after:current.date)
                let boundaries=Array(all.prefix(12))
                let schedule=NativePetStateTimeline.Schedule(boundaries:boundaries,
                    refreshAfter:all.count>boundaries.count ? boundaries.last:nil)
                if work.kind == .earnedToday,let refresh=CompositionClock.nextRefresh(c,after:current.date){
                    let window=schedule.salaryWindow(refresh:refresh)
                    return Timeline(entries:[current]+window.boundaries.map{current.at($0)},policy:.after(window.refreshAfter))
                }
                if !boundaries.isEmpty{
                    let policy:TimelineReloadPolicy=schedule.refreshAfter.map{.after($0)} ?? .atEnd
                    return Timeline(entries:[current]+boundaries.map{current.at($0)},policy:policy)
                }
            }
        }
        if !context.isPreview {_ = salaryEvent(current:current,readout:nil,eligible:false)}
        if let c=current.plan?.composition,let refresh=CompositionClock.nextRefresh(c,after:current.date){
            // A public request, not an entitlement to exact-time reloads.
            return Timeline(entries:[current],policy:.after(refresh))
        }
        return Timeline(entries:[current],policy:.never)
    }
}
struct HostEntryView:View {
    let entry:HostEntry
    let requested:DesktopMaterial
    private var material:DesktopMaterial {DesktopGlassGate.effective(requested)}
    private var awaitingGlass:Bool {requested != .ordinary && material != requested}
    private var color:String? {
        DesktopSurfacePolicy.ordinaryColor(material:material,preference:entry.materialPreference,customColor:entry.ordinaryColor,
            fullColor:renderingMode == .fullColor,dark:colorScheme == .dark)
    }
    @Environment(\.colorScheme) private var colorScheme
    private var displayPlan:RenderPlan? {entry.plan?.withDesktopBackground(color)}
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetContentMargins) private var systemMargins
    private var secondary:Color{
        guard material == .ordinary,let plan=displayPlan,renderingMode == .fullColor else{return .secondary}
        return ThemeColor.foreground(plan.background).opacity(0.80)
    }
    private var usesNativeCanvas:Bool {displayPlan != nil}
    private var canvasFooter:CGFloat {0}
    private func renderer(_ plan:RenderPlan)->some View{
        NativeRenderView(plan:plan,mode:.widget,renderedAt:entry.date)
            .environment(\.desktopMaterial,material)
            .environment(\.desktopCustomSurface,color != nil)
            .environment(\.desktopPetMotion,entry.petMotion)
            .environment(\.desktopAICompanion,entry.character)
            .environment(\.desktopGPTDayNativeEvent,entry.nativeEvent)
            .environment(\.desktopWeather,entry.weather)
            .environment(\.desktopArtworkFooterInset,usesNativeCanvas ? canvasFooter:0)
            .environment(\.desktopNativeCanvas,usesNativeCanvas)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var body:some View{
        Group{
            if awaitingGlass{
                // A system descriptor can arrive after the placeholder/snapshot.
                // Never flash an unrelated opaque ordinary card during this wait:
                // this conservative placeholder claims no glass was verified.
                VStack(alignment:.leading,spacing:6){
                    Image(systemName:"circle.lefthalf.filled").font(.title3).foregroundStyle(.primary)
                    Text("玻璃材质待确认").font(.headline)
                    Text("尚未读到系统材质，可使用普通入口或稍后重新打开小组件。")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }.padding(systemMargins).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
            }else if let plan=displayPlan{
                GeometryReader{g in
                    ZStack{
                        renderer(plan).frame(width:g.size.width,height:g.size.height)
                        // Error/preview status only in accessibility; technical receipts
                        // are handled in App diagnostics. The full visual is never shrunk.
                        if let message=entry.message {
                            Color.clear.accessibilityLabel(message)
                        }
                    }.frame(width:g.size.width,height:g.size.height)
                }
                .widgetURL(entry.id.flatMap{URL(string:ProcessIdentity.hostBundleID+"://component/"+$0.uuidString)})
            }else{
                VStack(alignment:.leading,spacing:6){
                    Image(systemName:"square.grid.2x2.fill").font(.title3).foregroundStyle(.teal)
                    Text(entry.id==nil ? "选择组件":(entry.canSync ? "组件待更新":"请选择组件")).font(.headline)
                    Text(entry.message ?? "请打开 SunWidget 检查自动更新").font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    // Only when no usable bridge/cached plan exists; retain the
                    // proved explicit action instead of showing a broken blank.
                    if let id=entry.id,entry.canSync,!LocalSnapshotBridge.canAttempt{
                        Button(intent:StageAndPublishIntent(instanceID:id,componentID:entry.componentID)){
                            Label("同步一次",systemImage:"arrow.trianglehead.clockwise")
                        }.font(.system(size:12,weight:.medium)).buttonStyle(.borderedProminent)
                    }else{Text("长按 → 编辑小组件").font(.caption2).foregroundStyle(.secondary)}
                }.padding(systemMargins).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                .widgetURL(entry.id.flatMap{URL(string:ProcessIdentity.hostBundleID+"://component/"+$0.uuidString)})
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        .containerBackground(for:.widget){
            if requested != .ordinary || material != .ordinary || displayPlan == nil {Color.clear}
            else if let plan=displayPlan {ThemeColor.color(plan.background)}
            else {Color(uiColor:.secondarySystemBackground)}
        }
    }
}
enum DesktopGlassGate {
    static func effective(_ requested:DesktopMaterial)->DesktopMaterial {
        #if DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL) && !targetEnvironment(simulator)
        guard requested != .ordinary,PersonalGlassDeployment.authorized,ProcessIdentity.isWidget,
              let build=Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String,!build.isEmpty else{return .ordinary}
        return PersonalGlassPolicy.verified(requested,authorized:true,
            abi:UserDefaults.standard.bool(forKey:PersonalGlassDeployment.receiptKey("MaterialABIReady",build:build)),
            readback:UserDefaults.standard.integer(forKey:PersonalGlassDeployment.receiptKey("MaterialVerified",build:build)+"."+String(requested.rawValue)))
        #else
        return .ordinary
        #endif
    }
}

struct HostRenderWidget:Widget{
    var requested:DesktopMaterial = .ordinary
    private var galleryPrefix:String {
        #if DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_ACCEPTANCE)
        if Bundle.main.bundleIdentifier=="com.example.glassdescriptorlab.device20261226.widget" &&
            ProcessIdentity.widgetKind=="com.example.glassdescriptorlab.device20261226.sunwidget07.render" {
            return "0.7 验收"
        }
        if Bundle.main.bundleIdentifier=="com.example.sunwidget.materialcandidate.20261226.widget" &&
            ProcessIdentity.widgetKind=="com.example.sunwidget.materialcandidate.20261226.render" {
            return "验收版"
        }
        #endif
        return "SunWidget"
    }
    private var galleryDescription:String{
        #if DEBUG && (SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL)
        switch requested{
        case .ordinary:return "普通背景；颜色在 App 内设置。玻璃请从对应独立入口添加。"
        case .clear:return "系统原生透明玻璃；选择同一组件库。普通配色仅适用于普通入口。"
        case .refractive:return "系统原生折射玻璃；选择同一组件库。普通配色仅适用于普通入口。"
        }
        #else
        return "选择组件、动物、动画和材质。普通背景颜色在 App 内设置。"
        #endif
    }
    var body:some WidgetConfiguration{
        // Retain exact old kind and identifier for safe in-place migration.
        AppIntentConfiguration(kind:requested.kind(base:ProcessIdentity.widgetKind),intent:HostWidgetConfiguration.self,provider:HostTimelineProvider(material:requested)){entry in HostEntryView(entry:entry,requested:requested)}
            .configurationDisplayName(Text(verbatim:requested == .ordinary && galleryPrefix == "SunWidget" ? "SunWidget":requested.title+" · "+galleryPrefix))
            .description(Text(verbatim:galleryDescription))
            .containerBackgroundRemovable(true)
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
            .contentMarginsDisabled()
    }
}
@main struct HostWidgetBundle:WidgetBundle{
    var body:some Widget{
        HostRenderWidget()
        #if DEBUG
        #if SUNWIDGET_GLASS_CANDIDATE || SUNWIDGET_GLASS_FORMAL
        // WidgetBundleBuilder does not support arbitrary runtime conditionals.
        // The Xcode preflight strictly rejects opt-in builds for a wrong
        // bundle/configuration/SDK; descriptors still require runtime proof.
        HostRenderWidget(requested:.clear)
        HostRenderWidget(requested:.refractive)
        #elseif SUNWIDGET_CONFIG_PROBE
        ConfigFileProbeWidget()
        #endif
        #endif
    }
}
