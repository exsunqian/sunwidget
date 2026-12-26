import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing:12) {
                Text("Descriptor Lab").font(.title)
                Text("Independent device timer test: Style 2 / 1 / 0")
                Text("Existing Control and Experimental: compare A / B / bar / P. Optional Clear.")
            }.padding().onAppear { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}
