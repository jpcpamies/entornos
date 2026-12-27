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
                header
                tabs
                MapView(state: state).frame(height: 310)
                if let n = state.notice { noticeView(n) }
                footer
            }
            .padding(EdgeInsets(top: 8, leading: 22, bottom: 20, trailing: 22))
            .frame(width: 800)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: what it is and the main action

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(state.environment?.name ?? "Crea tu primer entorno").font(.system(size: 20, weight: .semibold)).lineLimit(1)
                HStack(spacing: 4) {
                    Text(windowless.isEmpty ? summary : summary + " ·").lineLimit(1)
                    if !windowless.isEmpty {
                        Menu(windowless.count == 1 ? "1 app más sin ventana" : "\(windowless.count) apps más sin ventana") {
                            Section("Se abren con el entorno, sin ventana") {
                                ForEach(windowless, id: \.bundle) { app in Button("Quitar \(app.name) del entorno") { state.removeApp(app.bundle) } }
                            }
                        }.menuStyle(.borderlessButton).fixedSize().help("Apps que estaban abiertas sin ventana al grabar")
                    }
                }.font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if state.reading { ProgressView().controlSize(.small) }
            if state.environment == nil {
                bigButton("Grabar lo que tengo abierto…") { ask(.newCaptured) }.disabled(state.reading)
            } else {
                bigButton("Abrir", action: onOpen).disabled(state.match == nil || state.reading || state.layout.layout.windows.isEmpty)
                    .help(state.match == nil ? "Conecta las pantallas de «\(state.setup?.name ?? "")» para abrirlo así" : state.isOldRecording ? "Abre las apps que falten, lleva cada ventana a su sitio y deja los escritorios justos." : "Deja el Mac como en el entorno: abre lo que falte, lleva cada ventana a su sitio, deja los escritorios justos y cierra las apps que no son del entorno. Si una tiene cambios, te pregunta antes.")
            }
        }
    }

    private func bigButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(label).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 12) }
            .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).controlSize(.large).tint(accent)
    }

    /// The apps the environment keeps open with no window on the map.
    private var windowless: [(bundle: String, name: String)] {
        let l = state.layout.layout
        guard !l.windows.isEmpty else { return [] }
        return Set(l.apps ?? []).subtracting(l.windows.map(\.bundleID)).subtracting(Engine.own).map { ($0, Engine.name(of: $0)) }.sorted { $0.1 < $1.1 }
    }

    private var summary: String {
        guard state.environment != nil else { return "Un entorno es un conjunto de apps con cada ventana en su sitio." }
        let l = state.layout, n = l.layout.windows.count, screens = Set(l.layout.windows.map(\.slot)).count
        if n == 0 { return "Aún está vacío: coloca tus ventanas y pulsa «Grabar entorno», o añade apps con el «+» de cada escritorio." }
        let what = "\(n) \(n == 1 ? "ventana" : "ventanas") en \(screens) \(screens == 1 ? "pantalla" : "pantallas")"
        return l.suggested ? what + " · reparto propuesto, sin guardar" : what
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
                Text("Aún no hay ninguno.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            Menu {
                Button("Con lo que tengo abierto ahora…") { ask(.newCaptured) }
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
            Text("Pantallas").font(.system(size: 12)).foregroundStyle(.secondary).padding(.trailing, 4)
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
                .help(live ? "Son las pantallas conectadas ahora" : "")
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
        func names(_ n: [String]) -> String { ListFormatter.localizedString(byJoining: n) }
        guard let match = state.match else { return "No conectadas: falta \(names(state.absent.map(\.name)))" }
        if !match.missing.isEmpty { return "Conectadas, sin \(names(match.missing.map(\.name)))" }
        return state.unused.isEmpty ? "Conectadas ahora" : "No usa \(names(state.unused.map(\.name)))"
    }

    private func noticeView(_ n: AppState.Notice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: n.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(n.isProblem ? Color.orange : Color.green)
                Text(n.text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if n.canUndo { Button("Deshacer") { state.undoSave() }.controlSize(.small) }
                if n.needsAccess {
                    Button("Dar permiso") { state.askAccess() }.controlSize(.small)
                }
            }
            // The apps that were asked to quit and are still open, each with its icon and its name.
            ForEach(n.waiting, id: \.self) { bundle in
                let name = Engine.name(of: bundle)
                HStack(spacing: 10) {
                    Image(nsImage: Apps.icon(bundle)).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(name) sigue abierta").font(.system(size: 13, weight: .semibold))
                        Text("Puede que te pregunte si guardas los cambios, o que tarde en cerrarse.").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Ir a \(name)") { state.bringForward(bundle) }.controlSize(.small)
                }
            }
        }
        .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if state.environment != nil {
                if state.isOldRecording { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                Text(hint).font(.system(size: 12)).foregroundStyle(state.isOldRecording ? .primary : .secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if state.layout.suggested, !state.layout.layout.windows.isEmpty { Button("Guardar propuesta") { state.editLayout { _ in } } }
                if state.match != nil {
                    Button("Grabar entorno") { state.saveAsIs() }.disabled(state.reading)
                        .help("Guarda en este entorno lo que tienes abierto ahora, tal como está. Se puede deshacer.")
                }
            }
        }
    }

    private var hint: String {
        if state.isOldRecording { return "Este entorno se grabó con una versión anterior: todavía no cierra las apps que sobran. Cuando lo tengas como lo quieres, pulsa «Grabar entorno»." }
        if !state.unused.isEmpty { return "Con «\(state.setup?.name ?? "")» elegido se usan solo estas pantallas. Las demás no se tocan." }
        if state.match != nil { return "¿Has cambiado algo de sitio? «Grabar entorno» guarda lo que tienes abierto ahora." }
        return "Arrastra una app a otro escritorio, o haz clic en ella para ajustarla."
    }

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
    var material = NSVisualEffectView.Material.popover
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = Glass.flat ? .windowBackground : material
        v.blendingMode = Glass.flat ? .withinWindow : .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}
