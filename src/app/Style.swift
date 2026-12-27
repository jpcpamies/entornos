// The look of the family (Skills, Proyectos, TeleProm): light, quiet and rounded. Same colours, sizes and
// shapes as their style sheets, and light also when the Mac is in dark mode, as they are.
import SwiftUI

enum Style {
    static let text = hex(0x0D0D0D), muted = hex(0x6E6E73), faint = hex(0xA1A1A6), icon = hex(0x5F5F66)
    static let side = hex(0xF9F9F9), sideLine = hex(0xF0F0F0), sideHover = hex(0xEFEFEF), active = hex(0xE9E9E9)
    static let hover = hex(0xF3F3F3), chip = hex(0xF1F1F1), chipHover = hex(0xE7E7E7), banner = hex(0xF6F6F7)
    static let line = hex(0xECECEC), outline = hex(0xDEDEDE)
    static let ink = hex(0x0D0D0D), inkHover = hex(0x2A2A2A)
    static let accent = hex(0x6D5CF6), accentSoft = hex(0xEFECFF), accentLine = hex(0xC9C2FF), link = hex(0x4A3BD6)
    static let good = hex(0x25A565), warning = hex(0xE0A100)

    static func hex(_ v: Int) -> Color { Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
}

extension View {
    /// With keyboard navigation on, macOS marks one control with a blue frame as soon as a window opens. Nothing
    /// here is meant to be marked: Return opens the environment and the rest is for the pointer.
    @ViewBuilder func unmarked() -> some View {
        if #available(macOS 14, *) { focusable(false).focusEffectDisabled() } else { focusable(false) }
    }
}

/// A rounded button: black for the main action, outlined for the others.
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
                .foregroundStyle(primary ? Color.white : configuration.role == .destructive ? Style.hex(0xD93025) : Style.text)
                .padding(.horizontal, small ? 13 : 18).frame(height: small ? 30 : 36)
                .background(Capsule().fill(primary ? (hover ? Style.inkHover : Style.ink) : hover ? Style.hover : .white))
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
        .foregroundStyle(on ? Color.white : Style.hex(0x222222))
        .padding(.horizontal, 15).frame(height: 34)
        .background(Capsule().fill(on ? Style.ink : hover ? Style.chipHover : Style.chip))
        .contentShape(Capsule()).onHover { hover = $0 }
    }
}
