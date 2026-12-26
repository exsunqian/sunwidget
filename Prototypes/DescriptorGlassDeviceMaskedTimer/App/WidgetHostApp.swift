import SwiftUI
import WidgetKit
@main struct DescriptorLabApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing:12) {
                Text("Descriptor Lab").font(.title)
                Text("Independent device masked timer test")
                Text("Compare raw timer vs two text masks; circle remains animation proof.")
            }.padding().onAppear { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}
