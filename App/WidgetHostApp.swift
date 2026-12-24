import SwiftUI
@main
struct WidgetHostApp:App {
    @StateObject private var store=HostStore()
    @Environment(\.scenePhase) private var phase
    var body:some Scene {
        WindowGroup {
            HostUI(store:store)
                .onChange(of:phase){_,p in if p == .active {store.refresh()}}
        }
    }
}
