// The displays drawn where they are, to scale, with their desktops and the apps of each one.
import SwiftUI

struct MapView: View {
    @ObservedObject var state: AppState

    var body: some View {
        GeometryReader { geo in
            let slots = state.slots, windows = state.layout.layout.windows
            let all = slots.map(\.frame).reduce(CGRect.null) { $0.union($1) }
            let scale = min(geo.size.width / max(all.width, 1), geo.size.height / max(all.height, 1), 0.2)
            let dx = (geo.size.width - all.width * scale) / 2, dy = (geo.size.height - all.height * scale) / 2
            ForEach(slots) { slot in
                let w = slot.w * scale, h = slot.h * scale
                SlotView(state: state, slot: slot, windows: windows.filter { $0.slot == slot.id })
                    .frame(width: max(w - 6, 1), height: max(h - 6, 1))
                    .position(x: dx + (slot.x - all.minX) * scale + w / 2, y: dy + (slot.y - all.minY) * scale + h / 2)
            }
        }
    }
}

private struct SlotView: View {
    @ObservedObject var state: AppState
    let slot: Slot
    let windows: [WindowSpec]
    @State private var removing = false
    @State private var hover = false
    /// Without an environment, the desktops shown are the real ones, and those of a tab not connected can be set.
    private var canChange: Bool { state.environment != nil || state.match == nil }

    var body: some View {
        let columns = max(1, slot.desktops <= 3 ? slot.desktops : (slot.desktops + 1) / 2)
        let rows = (slot.desktops + columns - 1) / columns
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                Text(slot.name).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                if hover, canChange {
                    step("minus", "Un escritorio menos en \(slot.name)", -1).disabled(slot.desktops <= 1)
                    step("plus", "Un escritorio más en \(slot.name)", 1).disabled(slot.desktops >= Desktops.most)
                }
            }
            .frame(height: 14)
            VStack(spacing: 4) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 4) {
                        ForEach(0..<columns, id: \.self) { c in
                            let d = r * columns + c + 1
                            if d <= slot.desktops { DesktopCell(state: state, slot: slot, desktop: d, windows: windows.filter { min($0.desktop, slot.desktops) == d }) }
                            else { Color.clear }
                        }
                    }
                }
            }
        }
        .padding(6)
        .onHover { hover = $0 }
        .background(RoundedRectangle(cornerRadius: 14).fill(slot.isMain ? Style.accentSoft : Style.banner))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(slot.isMain ? Style.accentLine : Style.line))
        .contextMenu {
            if canChange {
                if slot.desktops < Desktops.most { Button("Un escritorio más") { state.changeDesktops(slot, by: 1) } }
                if slot.desktops > 1 { Button("Un escritorio menos") { state.changeDesktops(slot, by: -1) } }
            }
            if state.slots.count > 1 { Button("Quitar esta pantalla…") { removing = true } }
        }
        .alert("¿Quitar «\(slot.name)» de esta configuración?", isPresented: $removing) {
            Button("Quitar", role: .destructive) { state.editSlots { $0.removeAll { $0.id == slot.id } } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Sus apps pasan a las otras pantallas en todos los entornos. No se puede deshacer.") }
    }

    private func step(_ symbol: String, _ label: String, _ n: Int) -> some View {
        Button { state.changeDesktops(slot, by: n) } label: { Image(systemName: symbol + ".circle.fill").font(.system(size: 12)).foregroundStyle(Style.accent).contentShape(Rectangle()) }
            .buttonStyle(.plain).unmarked().help(label).accessibilityLabel(label)
    }
}

private struct DesktopCell: View {
    @ObservedObject var state: AppState
    let slot: Slot
    let desktop: Int
    let windows: [WindowSpec]
    @State private var target = false
    @State private var hover = false
    @State private var adding = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9).fill(target ? Style.accentLine : Style.page)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(target ? Style.accent : slot.isMain ? Style.accentFaint : Style.line))
            Text("\(desktop)").font(.system(size: 9.5)).foregroundStyle(Style.faint).padding(EdgeInsets(top: 4, leading: 6, bottom: 0, trailing: 0))
            GeometryReader { geo in
                let perRow = max(1, Int((geo.size.width + 3) / 29))
                if windows.count == 1 { NamedIcon(state: state, spec: windows[0], size: geo.size).frame(width: geo.size.width, height: geo.size.height) }
                else {
                    VStack(spacing: 3) {
                        ForEach(Array(stride(from: 0, to: windows.count, by: perRow)), id: \.self) { i in
                            HStack(spacing: 3) { ForEach(windows[i..<min(i + perRow, windows.count)]) { AppIcon(state: state, spec: $0) } }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .padding(EdgeInsets(top: 10, leading: 3, bottom: 3, trailing: 3))
            if hover || adding, state.environment != nil {
                Button { adding = true } label: { Image(systemName: "plus.circle.fill").font(.system(size: 13)).foregroundStyle(Style.accent) }
                    .buttonStyle(.plain).unmarked().padding(3).frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityLabel("Añadir app a \(slot.name), escritorio \(desktop)")
                    .popover(isPresented: $adding) {
                        AppPicker { app in
                            adding = false
                            state.editLayout { $0.windows.append(WindowSpec(bundleID: app.id, appName: app.name, slot: slot.id, desktop: desktop)) }
                        }
                    }
            }
        }
        .onHover { hover = $0 }
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first else { return false }
            state.moveWindow(id, to: slot.id, desktop)
            return true
        } isTargeted: { target = $0 }
    }
}

/// An app alone in its desktop has room for its name: beside the icon or under it.
private struct NamedIcon: View {
    @ObservedObject var state: AppState
    let spec: WindowSpec
    let size: CGSize

    var body: some View {
        if size.height >= 54 { VStack(spacing: 3) { AppIcon(state: state, spec: spec); name.multilineTextAlignment(.center) } }
        else if size.width >= 80 { HStack(spacing: 5) { AppIcon(state: state, spec: spec); name } }
        else { AppIcon(state: state, spec: spec) }
    }
    /// Browsers, the Finder, OBS and Claude say what they show; the rest, the app.
    private var name: some View {
        Text((Contents.isBrowser(spec.bundleID) || spec.bundleID == Contents.finder ? spec.title : nil) ?? spec.insideName ?? spec.appName)
            .font(.system(size: 10.5)).foregroundStyle(Style.muted).lineLimit(2)
    }
}

private struct AppIcon: View {
    @ObservedObject var state: AppState
    let spec: WindowSpec
    @State private var editing = false

    var body: some View {
        Image(nsImage: Apps.icon(spec.bundleID)).resizable().frame(width: 26, height: 26)
            .help(detail)
            .accessibilityLabel(detail).accessibilityAddTraits(.isButton)
            .onTapGesture { editing = true }
            .draggable(spec.id)
            .popover(isPresented: $editing) { WindowEditor(spec: spec) { new in
                editing = false
                state.editLayout { l in
                    if let new { if let i = l.windows.firstIndex(where: { $0.id == spec.id }) { l.windows[i] = new } }
                    else { l.windows.removeAll { $0.id == spec.id } }
                }
            } }
    }
    private var detail: String { [spec.appName, spec.insideName ?? spec.title ?? spec.folder ?? spec.urls.first].compactMap { $0 }.joined(separator: " · ") }
}

extension WindowSpec {
    /// The scene, or the name of the conversation, when there is one to go back to.
    var insideName: String? {
        guard let inside else { return nil }
        if bundleID == Inside.obs { return inside }
        let name = title.map { $0.hasSuffix(" — Claude") ? String($0.dropLast(9)) : $0 }
        return name.flatMap { $0.isEmpty || $0 == "Claude" ? nil : $0 } ?? "la grabada"
    }
}

/// Position on the display, and what to open in browsers and the Finder. Passes nil to remove the window.
private struct WindowEditor: View {
    @State var spec: WindowSpec
    let done: (WindowSpec?) -> Void
    @State private var urls: String
    private let profiles: [BrowserProfile]

    init(spec: WindowSpec, done: @escaping (WindowSpec?) -> Void) {
        _spec = State(initialValue: spec); _urls = State(initialValue: spec.urls.joined(separator: "\n")); self.done = done
        profiles = Contents.profiles(spec.bundleID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(spec.appName).font(.system(size: 14, weight: .semibold))
            Picker("Posición", selection: $spec.place.kind) {
                Text("Llena").tag(Place.Kind.fill)
                Text("Izquierda").tag(Place.Kind.left)
                Text("Derecha").tag(Place.Kind.right)
                if spec.place.rect != nil { Text("La guardada").tag(Place.Kind.exact) }
            }
            .pickerStyle(.segmented).unmarked()
            if profiles.count > 1 {
                Picker("Perfil", selection: $spec.profile) {
                    Text("El último usado").tag(String?.none)
                    ForEach(profiles) { Text($0.name).tag(String?.some($0.id)) }
                }.unmarked()
            }
            if Contents.isBrowser(spec.bundleID) {
                Text("Páginas que abre, una por línea").font(.system(size: 13)).foregroundStyle(Style.muted)
                TextEditor(text: $urls).font(.system(size: 12, design: .monospaced)).scrollContentBackground(.hidden).frame(height: 90)
                    .padding(6).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Style.outline))
            }
            if spec.bundleID == Contents.finder {
                HStack {
                    Text(spec.folder ?? "Sin carpeta").font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Elegir carpeta…") {
                        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                        p.level = .modalPanel
                        if p.runModal() == .OK { spec.folder = p.url?.path; spec.title = p.url?.lastPathComponent }
                    }.buttonStyle(Pill(small: true)).unmarked()
                }
            }
            if Inside.knows(spec.bundleID) {
                HStack {
                    Text(spec.insideName.map { (spec.bundleID == Inside.obs ? "Escena: " : "Conversación: ") + $0 }
                         ?? (spec.bundleID == Inside.obs ? "Sin escena grabada" : "Sin conversación grabada"))
                        .font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if spec.inside != nil { Button("No cambiarla al abrir") { spec.inside = nil }.buttonStyle(Pill(small: true)).unmarked() }
                }
            }
            HStack {
                Button("Quitar del entorno", role: .destructive) { done(nil) }.buttonStyle(Pill(small: true)).unmarked()
                Spacer()
                Button("Hecho") {
                    let list = urls.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        .map { $0.contains(":") ? $0 : "https://" + $0 }
                    if list != spec.urls { spec.urls = list; spec.title = nil }
                    done(spec)
                }.keyboardShortcut(.defaultAction).buttonStyle(Pill(primary: true, small: true)).unmarked()
            }
        }
        .foregroundStyle(Style.text).tint(Style.accent)
        .padding(18).frame(width: 400).background(Style.page.scaleEffect(1.5))
    }
}

// MARK: installed apps

struct InstalledApp: Identifiable { let id: String; let name: String }

enum Apps {
    private static var icons: [String: NSImage] = [:]
    static func icon(_ bundle: String) -> NSImage {
        if let i = icons[bundle] { return i }
        let i = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle).map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: nil)!
        icons[bundle] = i
        return i
    }

    static let installed: [InstalledApp] = {
        let fm = FileManager.default, home = fm.homeDirectoryForCurrentUser.path
        var found: [String: InstalledApp] = ["com.apple.finder": InstalledApp(id: "com.apple.finder", name: "Finder")]
        for root in ["/Applications", "/Applications/Utilities", "/Applications/Setapp", "/System/Applications", "/System/Applications/Utilities", home + "/Applications"] {
            for item in (try? fm.contentsOfDirectory(atPath: root)) ?? [] where item.hasSuffix(".app") {
                let path = root + "/" + item
                guard let id = Bundle(path: path)?.bundleIdentifier, id != "com.jordipamies.entornos" else { continue }
                found[id] = found[id] ?? InstalledApp(id: id, name: fm.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""))
            }
        }
        return found.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }()
}

private struct AppPicker: View {
    let pick: (InstalledApp) -> Void
    @State private var query = ""
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Style.icon)
                TextField("Buscar app", text: $query).textFieldStyle(.plain)
            }
            .font(.system(size: 13.5)).padding(.horizontal, 12).frame(height: 34)
            .overlay(RoundedRectangle(cornerRadius: 17, style: .circular).strokeBorder(Style.outline))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Apps.installed.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { app in
                        Button { pick(app) } label: {
                            HStack { Image(nsImage: Apps.icon(app.id)).resizable().frame(width: 20, height: 20); Text(app.name).font(.system(size: 13)); Spacer() }
                                .padding(4).contentShape(Rectangle())
                        }.buttonStyle(.plain).unmarked()
                    }
                }
            }
        }
        .foregroundStyle(Style.text).padding(12).frame(width: 270, height: 330).background(Style.page.scaleEffect(1.5))
    }
}
