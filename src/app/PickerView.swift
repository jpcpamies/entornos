// The window that opens from the Dock: connected displays and the list of environments.
import SwiftUI

private let accent = Color(red: 0.43, green: 0.36, blue: 0.96)

struct PickerView: View {
    @ObservedObject var model: ScreenModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Entornos").font(.system(size: 19, weight: .semibold))
                    Text(summary).font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            ScreenMap(screens: model.screens).frame(height: 170)
            VStack(spacing: 6) {
                Image(systemName: "macwindow.on.rectangle").font(.system(size: 22)).foregroundStyle(accent)
                Text("Aún no hay entornos").font(.system(size: 13, weight: .medium))
                Text("Aquí saldrán los que guardes, con su nombre.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 18)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.04)))
        }
        .padding(EdgeInsets(top: 8, leading: 22, bottom: 22, trailing: 22))
        .frame(width: 460)
    }

    private var summary: String {
        let n = model.screens.count
        let desktops = model.screens.compactMap(\.desktops).reduce(0, +)
        let left = n == 1 ? "1 pantalla" : "\(n) pantallas"
        return desktops == 0 ? left : left + (desktops == 1 ? " · 1 escritorio" : " · \(desktops) escritorios")
    }
}

/// The displays drawn where they really are, to scale.
struct ScreenMap: View {
    let screens: [Screen]

    var body: some View {
        GeometryReader { geo in
            let all = screens.map(\.frame).reduce(CGRect.null) { $0.union($1) }
            let scale = min(geo.size.width / max(all.width, 1), geo.size.height / max(all.height, 1))
            let dx = (geo.size.width - all.width * scale) / 2, dy = (geo.size.height - all.height * scale) / 2
            ForEach(screens) { screen in
                let w = screen.frame.width * scale, h = screen.frame.height * scale
                tile(screen).frame(width: max(w - 4, 1), height: max(h - 4, 1))
                    .position(x: dx + (screen.frame.minX - all.minX) * scale + w / 2,
                              y: dy + (all.maxY - screen.frame.maxY) * scale + h / 2)
            }
        }
    }

    private func tile(_ screen: Screen) -> some View {
        VStack(spacing: 2) {
            Text(screen.name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            if let n = screen.desktops {
                Text(n == 1 ? "1 escritorio" : "\(n) escritorios").font(.system(size: 10)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(screen.isMain ? Color.white : Color.primary)
        .background(RoundedRectangle(cornerRadius: 8).fill(screen.isMain ? accent : accent.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(0.35)))
    }
}
