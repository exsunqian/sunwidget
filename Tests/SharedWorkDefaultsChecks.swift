import Foundation

@main struct SharedWorkDefaultsChecks {
    static var checks=0
    static func ok(_ label:String,_ result:@autoclosure ()throws->Bool)throws{
        guard try result() else{fatalError("FAIL "+label)};checks+=1;print("PASS "+label)
    }
    static func main()throws{
        let resources=URL(fileURLWithPath:"App/Resources",isDirectory:true)
        let featured=try BuiltinCatalog.editableDefaults(resourceDirectory:resources)
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("SharedWorkDefaultsQA-"+UUID().uuidString,isDirectory:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let profile=LocalWorkProfile.sharedWinterSummer,engine=try profile.engine()
        let winter=[try Shift(510,690),try Shift(810,1020)],summer=[try Shift(510,690),try Shift(840,1050)]
        try ok("Mon-Fri two seasons, no explicit overrides/overtime",profile.weekdays==[1,2,3,4,5] && profile.seasons.count==2 && profile.overrides.isEmpty)
        for (year,month,day,expected) in [(2027,1,4,winter),(2027,4,30,winter),(2027,5,8,summer),(2027,6,8,summer),(2027,9,30,summer),(2027,10,9,winter),(2027,1,31,winter)] {
            let d=try CivilDay(year,month,day),actual=engine.schedule(on:d)
            // May 8, October 9 and January 31 are official weekend make-up days.
            try ok("ordinary or official make-up \(d.description)",actual.regular==expected && actual.overtime.isEmpty)
        }
        for (y,m,d) in [(2027,1,1),(2027,5,1),(2027,10,1),(2027,1,10)] {
            let day=try CivilDay(y,m,d),actual=engine.schedule(on:day)
            try ok("holiday / ordinary Sunday \(day.description)",actual.regular.isEmpty && actual.overtime.isEmpty)
        }
        let workDay=try CivilDay(2027,1,4).midnight
        let readout=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:true,at:workDay)!
        try ok("actual 08:30 start and suspended lunch",readout.reading(at:workDay.addingTimeInterval(510*60))?.phase == .working && readout.reading(at:workDay.addingTimeInterval(12*3600))?.phase == .onBreak && readout.reading(at:workDay.addingTimeInterval(810*60))?.phase == .working)
        try ok("17:00 final stop / no salary estimate",readout.reading(at:workDay.addingTimeInterval(1020*60))?.phase == .afterWork && !readout.salaryEnabled && readout.days.allSatisfy{$0.dailyEstimate==nil && $0.paySegments==nil})
        let summerDay=try CivilDay(2027,6,8).midnight
        let summerReadout=try WorkReadout.make(profile:profile,monthlyPay:nil,needsPay:false,at:summerDay)!
        try ok("summer 14:00 restart and 17:30 stop",summerReadout.reading(at:summerDay.addingTimeInterval(810*60))?.phase == .onBreak && summerReadout.reading(at:summerDay.addingTimeInterval(840*60))?.phase == .working && summerReadout.reading(at:summerDay.addingTimeInterval(1050*60))?.phase == .afterWork)
        let disk=HostDiskStore(root:root.appendingPathComponent("clean"),featuredDefaults:featured,initializeSharedWorkDefault:true)
        let clean=try disk.load()
        try ok("product first-run seeds common profile exactly once",clean.sharedWorkProfile==profile && clean.sharedWorkDefaultInitialized==true && clean.instanceWorkProfiles==nil && clean.privateMonthlyPay==nil)
        try ok("stored marker survives launch",try disk.load()==clean)
        let salary=BuiltinCatalog.featuredInstanceID(.pig),countdown=BuiltinCatalog.featuredInstanceID(.penguin),weather=BuiltinCatalog.featuredInstanceID(.otter)
        var old=clean;old.sharedWorkProfile=nil;old.sharedWorkDefaultInitialized=nil;old.bridgeOutbox=[]
        let privateOverride=LocalWorkProfile(weekdays:[2,4],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:720)])])
        old.instanceWorkProfiles=[salary:privateOverride];old.privateMonthlyPay=[salary:"1234.56"]
        _=try old.stageAndRequest(instanceID:countdown,now:workDay)
        let legacyDisk=HostDiskStore(root:root.appendingPathComponent("legacy"),featuredDefaults:featured,initializeSharedWorkDefault:true)
        try legacyDisk.save(old)
        var migrated=try legacyDisk.load()
        try ok("legacy nil safely gets default, old overrides and pay unchanged",migrated.sharedWorkProfile==profile && migrated.sharedWorkDefaultInitialized==true && migrated.instanceWorkProfiles==old.instanceWorkProfiles && migrated.privateMonthlyPay==old.privateMonthlyPay)
        try ok("only inherited work component queued; stale manual relay invalidated",migrated.bridgeOutbox==[countdown] && migrated.pending==nil && migrated.instance(weather)==old.instance(weather))
        try ok("legacy default migration idempotent",try legacyDisk.load()==migrated)
        let published=try WidgetCodec.decodePlan(migrated.prepareBridge(countdown,now:workDay).data)
        try ok("actual publication carries default hours, no salary",published.composition?.workReadout?.days.first?.shifts==profile.seasons[1].segments && published.composition?.workReadout?.salaryEnabled==false)
        let own=try WidgetCodec.decodePlan(migrated.prepareBridge(salary,now:workDay).data)
        try ok("private schedule still wins over shared",own.composition?.workReadout?.days.first?.shifts==[] && own.composition?.workReadout?.salaryEnabled==true)
        var custom=old;custom.sharedWorkProfile=privateOverride;custom.bridgeOutbox=[];custom.pending=nil
        _=try custom.stageAndRequest(instanceID:countdown,now:workDay)
        let customDisk=HostDiskStore(root:root.appendingPathComponent("custom"),featuredDefaults:featured,initializeSharedWorkDefault:true)
        try customDisk.save(custom)
        let preserved=try customDisk.load()
        try ok("existing custom shared profile preserved, no extra republish",preserved.sharedWorkProfile==privateOverride && preserved.sharedWorkDefaultInitialized==true && preserved.bridgeOutbox==[] && preserved.pending==custom.pending)
        let beforeClear=migrated
        try HostCommand.setSharedWorkProfile(nil).apply(to:&migrated)
        try migrated.validateRenderableChanges(from:beforeClear,now:workDay);migrated.markBridgeChanges(from:beforeClear)
        try legacyDisk.save(migrated)
        var cleared=try legacyDisk.load()
        try ok("explicit clear persisted; launch does not re-seed",cleared.sharedWorkProfile==nil && cleared.sharedWorkDefaultInitialized==true && cleared.instanceWorkProfiles==old.instanceWorkProfiles && cleared.privateMonthlyPay==old.privateMonthlyPay)
        let clearedPlan=try WidgetCodec.decodePlan(cleared.prepareBridge(countdown,now:workDay).data)
        try ok("cleared inherited schedule no longer publishes work data",clearedPlan.composition?.workReadout==nil)
        try HostCommand.setSharedWorkProfile(profile).apply(to:&cleared)
        var new=featured[1].package;new.id=UUID();new.name="Synthetic shared work component"
        let id=UUID();try HostCommand.importPackage(new,instanceID:id).apply(to:&cleared)
        let newPlan=try WidgetCodec.decodePlan(cleared.prepareBridge(id,now:workDay).data)
        try ok("new work component inherits after explicit re-enable, no private pay",cleared.instanceWorkProfiles?[id]==nil && cleared.privateMonthlyPay?[id]==nil && newPlan.composition?.workReadout?.days.first?.shifts==profile.seasons[1].segments)
        var noProfile=clean;noProfile.sharedWorkProfile=nil;noProfile.sharedWorkDefaultInitialized=nil
        let legacyPrivate=try ProjectArchive.capture(noProfile,only:nil,privacy:.privateLocal)
        let restored=try legacyPrivate.preview(clean).apply(to:clean)
        try ok("complete private backup nil is explicit restored clear",restored.sharedWorkProfile==nil && restored.sharedWorkDefaultInitialized==true)
        let restoredDisk=HostDiskStore(root:root.appendingPathComponent("restored"),featuredDefaults:featured,initializeSharedWorkDefault:true)
        try restoredDisk.save(restored)
        try ok("full private restore survives cold load without seed",try restoredDisk.load().sharedWorkProfile==nil)
        let design=try ProjectArchive.capture(noProfile,only:nil,privacy:.designs)
        let designBytes=String(decoding:try design.data(),as:UTF8.self)
        try ok("ordinary template never serializes profile or seed marker",!designBytes.contains("sharedWorkProfile") && !designBytes.contains("sharedWorkDefaultInitialized") && design.shared==nil)
        let designRestored=try design.preview(clean).apply(to:clean)
        try ok("ordinary restore leaves global schedule intact",designRestored.sharedWorkProfile==profile && designRestored.sharedWorkDefaultInitialized==true)
        let component=try ProjectArchive.capture(noProfile,only:featured[0].package.id,privacy:.privateLocal)
        let componentRestored=try component.preview(clean).apply(to:clean)
        try ok("single private component restore leaves global untouched",componentRestored.sharedWorkProfile==profile && componentRestored.sharedWorkDefaultInitialized==true)
        print("Shared work defaults: \(checks) checks passed")
    }
}
