import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing:12) {
                Text("Descriptor Lab").font(.title)
                Text("Independent device animation test: Style 2 / 1 / 0")
                Text("Compare rain phase card and alternating transparent circle on all three materials.")
            }.padding().onAppear { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}
