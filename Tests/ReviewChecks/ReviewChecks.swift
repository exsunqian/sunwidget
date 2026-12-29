import Foundation

@main struct ReviewChecks {
    static func main() async throws {
        try await pending()
        try weather()
        try largeBackup()
    }

    static func pending() async throws {
        var s = HostState.initial()
        s.singleComponentModel = true
        s.globalValues["common.accent"] = .hexColor("#112233")
        let archive = try ProjectArchive.capture(s, only:nil, privacy:.privateLocal)
        let b = UUID()
        try HostCommand.importPackage(WidgetCompiler.example(),instanceID:b).apply(to:&s)
        try HostCommand.setGlobal("common.accent",.hexColor("#CC0000"),expectedDefinition:nil).apply(to:&s)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let disk = HostDiskStore(root:root)
        try disk.save(s)
        let engine = HostRepositoryEngine(store:{disk})
        let first = try await engine.stageAndRequestAsync(instanceID:b)
        let source = try ProjectArchive.read(archive.data(),localPrivate:true)
        let preview = try source.preview(disk.load())
        _ = try await engine.performEdit(preview)
        let retry = try await engine.stageAndRequestAsync(instanceID:b)
        var restored = try disk.load()
        let fresh = try restored.prepareBridge(b)
        print("pending: reused",first.data == retry.data && first.request.publicationID == retry.request.publicationID,"returned",try WidgetCodec.decodePlan(retry.data).accent,"fresh",try WidgetCodec.decodePlan(fresh.data).accent)
    }

    static func weather() throws {
        var s = HostState.initial()
        s.singleComponentModel = true
        let id = s.instances[0].id
        try HostCommand.setWeatherStation(id,.hangzhou).apply(to:&s)
        let p = s.packages[0]
        let change = try WorkshopAssembly.appending(.example(kind:.offDutyCountdown),to:p)
        var updated = try WorkshopSaveAuthority(package:p,instanceID:id).applying(change,to:s)
        let profile = LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:[.init(start:540,end:1080)])])
        try HostCommand.setInstanceWorkSettings(id,profile:profile,monthlyPay:nil).apply(to:&updated)
        let now = try CivilDay(2026,12,29).midnight.addingTimeInterval(8*3600+59*60)
        try updated.validateRenderableChanges(from:s,now:now)
        let plan = try WidgetCodec.decodePlan(updated.prepareBridge(id,now:now).data)
        guard let c = plan.composition, let next = CompositionClock.nextRefresh(c,after:now) else { print("no boundary");return }
        print("weather: station",plan.weatherStation != nil,"work deadline",next.timeIntervalSince(now),"s, weather interval",WeatherReadout.refreshInterval,"s")
    }

    static func largeBackup() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try AtomicFiles.directory(root)
        defer {try? FileManager.default.removeItem(at:root)}
        var s = HostState()
        s.singleComponentModel = true
        let shifts = (0..<8).map{ LocalWorkSegment(start:480+$0*60,end:540+$0*60) }
        let first = try CivilDay(2026,1,1).midnight
        var days:[LocalWorkException]=[]
        for i in 0..<730 {
            let day = try CivilDay(at:first.addingTimeInterval(Double(i*86400)))
            days.append(.init(date:day.description,working:true,regularSegments:shifts))
        }
        let profile = LocalWorkProfile(weekdays:[1,2,3,4,5],seasons:[.init(month:1,day:1,segments:shifts)],overrides:days)
        s.instanceWorkProfiles=[:]
        for i in 0..<36 {
            var p = WidgetCompiler.example()
            p.name="Test-\(i)"
            p.template.kind = .composition
            p.template.composition = .init(modules:[.init(kind:.offDutyCountdown)])
            let id=UUID()
            s.packages.append(p)
            s.instances.append(.init(id:id,packageID:p.id,name:p.name,overrides:[:],customDefinitions:[],revision:0))
            s.instanceWorkProfiles?[id]=profile
        }
        let raw=try WidgetCodec.encoder().encode(s)
        try raw.write(to:root.appendingPathComponent("host-state.json"))
        let disk=HostDiskStore(root:root)
        let loaded=try disk.loadWithStatus()
        let archive=try ProjectArchive.capture(loaded.state,only:nil,privacy:.privateLocal)
        let bytes=try archive.data()
        let vault=BackupVault(root:root.appendingPathComponent("vault"))
        let id=try vault.save(bytes)
        let payload=try WidgetCodec.encoder().encode(archive)
        print("backup: recovery mode",loaded.requiresReduction,"saved",bytes.count,"bytes, nodes",try WidgetCodec.inspectJSON(payload,maxNodes:HostDiskStore.recoveryNodeLimit))
        do { _=try ProjectArchive.read(vault.read(id),localPrivate:true);print("backup read OK") }
        catch { print("backup read failed",error.localizedDescription) }
    }
}
