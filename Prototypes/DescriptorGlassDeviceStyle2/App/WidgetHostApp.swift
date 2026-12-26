import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing:12) {
                Text("Descriptor Lab").font(.title)
                Text("Independent device experiment: Style 2 vs control")
                Text("Add Control and Experimental from widget gallery.")
            }.padding().onAppear { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}
