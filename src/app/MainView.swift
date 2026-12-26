// The window that opens from the Dock: environments on the left, monitors and their apps on the right.
import SwiftUI

let accent = Color(red: 0.43, green: 0.36, blue: 0.96)

struct MainView: View {
    @ObservedObject var state: AppState
    var onOpen: () -> Void
    var onUpdates: () -> Void = {}
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    @State private var asking: Question?
    @State private var text = ""

    enum Question: Identifiable {
        case newCaptured, newEmpty, renameEnvironment(String), renameSetup(String), deleteEnvironment(String), deleteSetup(String)
        var id: String { String(describing: self) }
        var isDelete: Bool { if case .deleteEnvironment = self { return true }; if case .deleteSetup = self { return true }; return false }
    }

    var body: some View {
        Group { if let line = state.running { progress(line) } else { main } }
            .background(Glass().ignoresSafeArea())
            .alert(title, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { q in
                if q.isDelete { Button("Borrar", role: .destructive) { answer(q) } }
                else { TextField("Nombre", text: $text); Button("Guardar") { answer(q) } }
                Button("Cancelar", role: .cancel) {}
            } message: { q in if q.isDelete { Text("No se puede deshacer. Tus apps y ventanas no se tocan.") } }
    }

    private func progress(_ line: String) -> some View {
        VStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(line).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Text("No toques el ratón ni el teclado. Esc para parar.").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(22).frame(width: 440)
    }

    private var main: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 210)
            Divider()
            VStack(alignment: .leading, spacing: 14) {
                tabs
                MapView(state: state).frame(height: 330)
                if let n = state.notice { noticeView(n) }
                footer
            }
            .padding(EdgeInsets(top: 8, leading: 22, bottom: 20, trailing: 22))
            .frame(width: 800)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: environments

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
                Text("Entornos").font(.system(size: 16, weight: .semibold))
            }
            .padding(.bottom, 10)
            // Many environments scroll instead of making the window taller than the display.
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.library.environments) { e in
                        let on = e.id == state.environmentID
                        Button { state.environmentID = e.id } label: {
                            Text(e.name).font(.system(size: 13, weight: on ? .semibold : .regular)).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 8).fill(on ? accent.opacity(0.18) : .clear)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Cambiar nombre…") { ask(.renameEnvironment(e.id), e.name) }
                            Button("Duplicar") { state.duplicateEnvironment(e.id) }
                            Button("Borrar…") { ask(.deleteEnvironment(e.id)) }
                        }
                    }
                }
            }
            .frame(height: min(CGFloat(state.library.environments.count) * 34, 272))
            if state.library.environments.isEmpty {
                Text("Aún no hay ninguno. Deja tus apps como las quieres y pulsa «Nuevo entorno».").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            Menu {
                Button("Así, como lo tengo ahora…") { ask(.newCaptured) }
                Button("Vacío, y añado yo las apps…") { ask(.newEmpty) }
            } label: { Label("Nuevo entorno", systemImage: "plus") }
            .menuStyle(.borderlessButton).fixedSize().disabled(state.reading)
            HStack(spacing: 4) {
                Text("\(version) ·").foregroundStyle(.secondary)
                Button("Buscar actualizaciones", action: onUpdates).buttonStyle(.plain).foregroundStyle(accent).focusable(false)
            }
            .font(.system(size: 11)).lineLimit(1).fixedSize().padding(.top, 8)
        }
        .padding(EdgeInsets(top: 8, leading: 14, bottom: 20, trailing: 14))
    }

    // MARK: monitors

    private var tabs: some View {
        HStack(spacing: 6) {
            ForEach(state.setups) { s in
                let on = s.id == state.setupID, live = state.active?.setup.id == s.id
                Button { state.setupID = s.id } label: {
                    HStack(spacing: 6) {
                        if live { Circle().fill(Color.green).frame(width: 7, height: 7) }
                        Text(s.name).font(.system(size: 13, weight: on ? .semibold : .regular)).lineLimit(1)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 6)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(Capsule().fill(on ? accent : Color.primary.opacity(0.07))).contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(live ? "Son los monitores conectados ahora" : "")
                .contextMenu {
                    Button("Cambiar nombre…") { ask(.renameSetup(s.id), s.name) }
                    Button("Duplicar") { state.duplicateSetup(s.id) }
                    if state.isSaved(s), state.library.setups.count > 1 { Button("Borrar…") { ask(.deleteSetup(s.id)) } }
                }
            }
            Button { state.duplicateSetup(state.setupID) } label: { Image(systemName: "plus").padding(6).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Nueva configuración a partir de esta")
            Spacer()
            Text(caption).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var caption: String {
        guard state.isActive else { return "No conectada ahora" }
        let missing = state.active?.missing.map(\.name) ?? []
        return missing.isEmpty ? "Conectada ahora" : "Conectada, sin \(missing.joined(separator: ", "))"
    }

    private func noticeView(_ n: AppState.Notice) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: n.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(n.isProblem ? Color.orange : Color.green)
            Text(n.text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if n.canUndo { Button("Deshacer") { state.undoSave() }.controlSize(.small) }
            if n.needsAccess {
                Button("Abrir Ajustes") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }.controlSize(.small)
            }
        }
        .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if state.environment != nil {
                if state.layout.suggested {
                    Text("Reparto propuesto: arrastra lo que quieras cambiar.").font(.system(size: 12)).foregroundStyle(.secondary)
                    Button("Dar por bueno") { state.editLayout { _ in } }.controlSize(.small)
                } else {
                    Text(state.isActive ? "Déjalo todo como lo quieres y pulsa «Así». O arrastra apps entre escritorios."
                                        : "Arrastra apps entre escritorios. Clic en una para ajustarla; + para añadir.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                if state.reading { ProgressView().controlSize(.small) }
                if state.isActive {
                    Button("Así") { state.saveAsIs() }.disabled(state.reading)
                        .help("Graba lo que tienes abierto ahora como este entorno, para estos monitores")
                }
                Button(openLabel, action: onOpen).keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent).tint(accent).disabled(state.active == nil || state.layout.layout.windows.isEmpty)
            } else { Spacer() }
        }
    }

    private var openLabel: String { state.isActive ? "Abrir" : "Abrir en «\(state.active?.setup.name ?? "")»" }

    // MARK: questions

    private func ask(_ q: Question, _ initial: String = "") { text = initial; asking = q }
    private var title: String {
        switch asking {
        case .newCaptured, .newEmpty: return "Nuevo entorno"
        case .deleteEnvironment: return "¿Borrar este entorno?"
        case .deleteSetup: return "¿Borrar esta configuración de monitores?"
        default: return "Cambiar nombre"
        }
    }
    private func answer(_ q: Question) {
        let name = text.trimmingCharacters(in: .whitespaces)
        if !q.isDelete, name.isEmpty { return }
        switch q {
        case .newCaptured: state.addEnvironment(name, capturing: true)
        case .newEmpty: state.addEnvironment(name, capturing: false)
        case .renameEnvironment(let id): state.renameEnvironment(id, name)
        case .renameSetup(let id): state.renameSetup(id, name)
        case .deleteEnvironment(let id): state.deleteEnvironment(id)
        case .deleteSetup(let id): state.deleteSetup(id)
        }
    }
}

/// Window background: the system's translucent material, like a native panel.
struct Glass: NSViewRepresentable {
    static var flat = false     // a picture of the window cannot draw what is behind it
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = Glass.flat ? .windowBackground : .popover
        v.blendingMode = Glass.flat ? .withinWindow : .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}
