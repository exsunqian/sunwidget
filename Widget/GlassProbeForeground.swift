#if DEBUG
import SwiftUI
import WidgetKit
import UIKit
import CoreText

// Shared control image for glass experiments; alpha outside the character must
// remain zero. It is a diagnostic swatch, not replacement production artwork.
private enum GlassProbeInk {
    static let image: UIImage? = {
        guard let bytes = Data(base64Encoded: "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") else { return nil }
        return UIImage(data: bytes)
    }()
    static let hasPulseFont: Bool = {
        guard let url = Bundle.main.url(forResource: "RainBlink-Regular", withExtension: "ttf") else { return false }
        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        let name = "RainBlink-Regular" as CFString
        return CTFontCopyPostScriptName(CTFontCreateWithName(name, 17, nil)) as String == "RainBlink-Regular"
    }()
}

// The same public timer-glyph masking idea as the rain renderer. Only a small
// glint moves; the rest is legible even if the system freezes dynamic content.
private struct GlassProbeGlint: View {
    let anchor: Date
    var body: some View {
        Image(systemName: "sparkle").resizable().scaledToFit()
            .foregroundStyle(.primary).frame(width: 14, height: 14)
            .mask {
                Text(anchor, style: .timer).font(.custom("RainBlink-Regular", fixedSize: 17))
                    .foregroundStyle(.white).frame(width: 153, height: 17, alignment: .trailing)
                    .multilineTextAlignment(.trailing).offset(x: -68)
                    .frame(width: 17, height: 17).clipped()
            }.accessibilityHidden(true)
    }
}

struct GlassProbeForeground: View {
    let anchor: Date
    let routeLabel: String
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var showsContainer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isDim

    private var modeName: String {
        if mode == .fullColor { return "fullColor" }
        if mode == .accented { return "accented" } // Both Clear and Tinted.
        if mode == .vibrant { return "vibrant" }
        return "other"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: routeLabel)
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.75)
            HStack(spacing: 5) {
                if let icon = GlassProbeInk.image {
                    Image(uiImage: icon).resizable().widgetAccentedRenderingMode(.fullColor)
                        .scaledToFit().frame(width: 61, height: 48)
                        .accessibilityLabel("粉色小猪和金色硬币，前景校准图")
                        .overlay(alignment: .topTrailing) {
                            if !reduceMotion && !isDim && GlassProbeInk.hasPulseFont {
                                GlassProbeGlint(anchor: anchor)
                            }
                        }
                } else { Text("缺少校准图").font(.caption2) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "¥126.50")
                        .font(.system(.headline, design: .rounded, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.65)
                    HStack(spacing: 3) {
                        Circle().fill(Color.mint).frame(width: 6, height: 6).widgetAccentable()
                        Image(systemName: "timer").accessibilityHidden(true)
                        Text(timerInterval: anchor...anchor.addingTimeInterval(900),
                             countsDown: true, showsHours: false).monospacedDigit()
                    }.font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Text(verbatim: "\(modeName) · BG \(showsContainer ? "on" : "off")")
                .font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        // No foreground canvas, material, border, or fake screenshot background.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
#endif
