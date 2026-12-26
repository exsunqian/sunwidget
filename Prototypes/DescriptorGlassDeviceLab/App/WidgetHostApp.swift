import SwiftUI
@main struct DescriptorLabApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing:12) {
                Text("Descriptor Lab").font(.title)
                Text("Independent device experiment: observation only")
                Text("Add Control and Experimental from widget gallery.")
            }.padding()
        }
    }
}
