#if DEBUG && SUNWIDGET_GLASS_B
import Foundation
import ObjectiveC
import SwiftUI
import WidgetKit

// A/B/C are native background *requests*, not evidence about the pixels the
// system compositor chooses to supply. No wallpaper, network, or persisted data.
enum IndependentGlassSurface: String, CaseIterable {
    case control = "B0", glass = "B1", material = "B2"

    var name: String {
        switch self {
        case .control: return "B0 · 空背景对照"
        case .glass: return "B1 · 单组件玻璃实验"
        case .material: return "B2 · 原生模糊对照"
        }
    }
}

private enum GlassDescriptorObservation {
    // Do not load a framework, allocate a descriptor, invoke a method, replace a
    // callback, or change the widget configuration. In-process presence only.
    static let stamp: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        guard v.majorVersion == 27, v.minorVersion == 3 else { return "D:–" }
        guard let cls = NSClassFromString("CHSMutableWidgetDescriptor") else { return "D:?" }
        let names = ["setPreferredBackgroundStyle:", "setTransparent:", "setBackgroundRemovable:"]
        return "D:" + names.map {
            class_getInstanceMethod(cls, NSSelectorFromString($0)) == nil ? "0" : "1"
        }.joined()
    }()
}

private struct IndependentGlassEntry: TimelineEntry {
    let date: Date
}

private struct IndependentGlassTimeline: TimelineProvider {
    func placeholder(in context: Context) -> IndependentGlassEntry { .init(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (IndependentGlassEntry) -> Void) {
        completion(.init(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<IndependentGlassEntry>) -> Void) {
        completion(Timeline(entries: [IndependentGlassEntry(date: .now)], policy: .never))
    }
}

private struct IndependentGlassBackground: View {
    let surface: IndependentGlassSurface
    @ViewBuilder var body: some View {
        switch surface {
        case .control:
            Color.clear
        case .glass:
            // Use real SwiftUI glass, not a painted imitation. WidgetKit may
            // flatten it, or supply no wallpaper backdrop in this context.
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassEffect(.regular, in: ContainerRelativeShape())
        case .material:
            ContainerRelativeShape().fill(.ultraThinMaterial)
        }
    }
}

// WidgetKit may create each Widget through its protocol-required init().
protocol IndependentGlassVariant {
    static var surface: IndependentGlassSurface { get }
}
enum GlassControlVariant: IndependentGlassVariant { static let surface = IndependentGlassSurface.control }
enum GlassEffectVariant: IndependentGlassVariant { static let surface = IndependentGlassSurface.glass }
enum GlassMaterialVariant: IndependentGlassVariant { static let surface = IndependentGlassSurface.material }

struct IndependentGlassProbeWidget<Variant: IndependentGlassVariant>: Widget {
    init() {}
    private var surface: IndependentGlassSurface { Variant.surface }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "sunwidget.debug.independentGlass." + surface.rawValue,
                            provider: IndependentGlassTimeline()) { entry in
            GlassProbeForeground(anchor: entry.date, routeLabel: surface.rawValue + " · " + GlassDescriptorObservation.stamp)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .containerBackground(for: .widget) { IndependentGlassBackground(surface: surface) }
        }
        .configurationDisplayName(Text(verbatim: surface.name))
        .description("固定前景，仅比较原生容器背景。在普通桌面上用高对比壁纸观察。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
        // Fix this policy across B0/B1/B2. Home Screen only; not an accessory widget.
        .containerBackgroundRemovable(false)
    }
}
#endif
