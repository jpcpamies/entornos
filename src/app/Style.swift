// The look of the family (Skills, Proyectos, TeleProm): quiet and rounded. By day, the same colours, sizes and
// shapes as their style sheets; at night, the same roles in dark. Every colour changes with the Mac by itself.
import SwiftUI

enum Style {
    static let page = pair(0xFFFFFF, 0x212121)
    static let text = pair(0x0D0D0D, 0xECECEC), muted = pair(0x6E6E73, 0xA9A9B0), faint = pair(0xA1A1A6, 0x8A8A91), icon = pair(0x5F5F66, 0xB4B4BA)
    static let side = pair(0xF9F9F9, 0x181818), sideLine = pair(0xF0F0F0, 0x2A2A2A), sideHover = pair(0xEFEFEF, 0x242424), active = pair(0xE9E9E9, 0x303030)
    static let hover = pair(0xF3F3F3, 0x303030), chip = pair(0xF1F1F1, 0x303030), chipHover = pair(0xE7E7E7, 0x3A3A3A), chipText = pair(0x222222, 0xE3E3E3)
    static let banner = pair(0xF6F6F7, 0x2B2B2C), line = pair(0xECECEC, 0x3A3A3A), outline = pair(0xDEDEDE, 0x474747)
    /// The main action and the chosen tab: black on white and, in dark, white on black.
    static let ink = pair(0x0D0D0D, 0xF2F2F2), inkHover = pair(0x2A2A2A, 0xD6D6D6), onInk = pair(0xFFFFFF, 0x0D0D0D)
    static let accent = pair(0x6D5CF6, 0x9486FF), accentSoft = pair(0xEFECFF, 0x2D2848), accentLine = pair(0xC9C2FF, 0x5D52A6), accentFaint = pair(0xE2DCFF, 0x463E78)
    static let good = pair(0x25A565, 0x35BD78), warning = pair(0xE0A100, 0xF0B52E), danger = pair(0xD93025, 0xFF7369)

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { hex($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
    }
    private static func hex(_ v: Int) -> NSColor { NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
}

extension View {
    /// With keyboard navigation on, macOS marks one control with a blue frame as soon as a window opens. Nothing
    /// here is meant to be marked: Return opens the environment and the rest is for the pointer.
    @ViewBuilder func unmarked() -> some View {
        if #available(macOS 14, *) { focusable(false).focusEffectDisabled() } else { focusable(false) }
    }
}

/// A rounded button: solid for the main action, outlined for the others.
struct Pill: ButtonStyle {
    var primary = false
    var small = false

    func makeBody(configuration: Configuration) -> some View { Look(configuration: configuration, primary: primary, small: small) }

    private struct Look: View {
        let configuration: Configuration, primary: Bool, small: Bool
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: small ? 13 : 14, weight: .medium)).lineLimit(1)
                .foregroundStyle(primary ? Style.onInk : configuration.role == .destructive ? Style.danger : Style.text)
                .padding(.horizontal, small ? 13 : 18).frame(height: small ? 30 : 36)
                .background(Capsule().fill(primary ? (hover ? Style.inkHover : Style.ink) : hover ? Style.hover : Style.page))
                .overlay { if !primary { RoundedRectangle(cornerRadius: small ? 15 : 18, style: .circular).strokeBorder(Style.outline) } }
                .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
                .contentShape(Capsule()).onHover { hover = $0 }
        }
    }
}

/// A line of the sidebar.
struct SideRow: View {
    let symbol: String, label: String
    var on = false
    @State private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(on ? Style.text : Style.icon).frame(width: 18)
            Text(label).font(.system(size: 14, weight: on ? .medium : .regular)).foregroundStyle(Style.text).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 10).fill(on ? Style.active : hover ? Style.sideHover : .clear))
        .contentShape(Rectangle()).onHover { hover = $0 }
    }
}

/// One of several to choose from, as the categories of Skills.
struct Chip: View {
    let label: String, on: Bool, live: Bool
    @State private var hover = false

    var body: some View {
        HStack(spacing: 7) {
            if live { Circle().fill(Style.good).frame(width: 7, height: 7) }
            Text(label).font(.system(size: 13.5)).lineLimit(1)
        }
        .foregroundStyle(on ? Style.onInk : Style.chipText)
        .padding(.horizontal, 15).frame(height: 34)
        .background(Capsule().fill(on ? Style.ink : hover ? Style.chipHover : Style.chip))
        .contentShape(Capsule()).onHover { hover = $0 }
    }
}
