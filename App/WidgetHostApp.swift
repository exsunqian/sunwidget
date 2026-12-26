import SwiftUI
@main
struct WidgetHostApp:App {
    @StateObject private var store=HostStore()
    @Environment(\.scenePhase) private var phase
    var body:some Scene {
        WindowGroup {
            HostUI(store:store)
                .onChange(of:phase){_,p in if p == .active {store.refresh()}}
                .task(id:phase){
                    guard phase == .active else{store.clearDesktopPlacements();return}
                    await store.refreshDesktopPlacements()
                }
                .task(id:phase){
                    guard phase == .active else{return}
                    // No background polling. This task ends when the app is
                    // inactive; WeatherService still controls real request cadence.
                    while !Task.isCancelled{
                        await store.refreshWeatherPreviews()
                        do{try await Task.sleep(nanoseconds:900_000_000_000)}catch{break}
                    }
                }
        }
    }
}
