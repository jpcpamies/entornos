// The window that opens from the Dock: environments on the left, monitors and their apps on the right.
import SwiftUI

struct MainView: View {
    @ObservedObject var state: AppState
    var onOpen: () -> Void
    @State private var asking: Question?
    @State private var text = ""

    /// The drawing of the icon, without its plate.
    private static let logo = Bundle.main.url(forResource: "logo", withExtension: "png").flatMap { NSImage(contentsOf: $0) }

    enum Question: Identifiable {
        case newCaptured, newEmpty, renameEnvironment(String), renameSetup(String), deleteEnvironment(String), deleteSetup(String)
        var id: String { String(describing: self) }
        var isDelete: Bool { if case .deleteEnvironment = self { return true }; if case .deleteSetup = self { return true }; return false }
    }

    var body: some View {
        Group { if let line = state.running { progress(line) } else { main } }
            .foregroundStyle(Style.text).tint(Style.accent)
            .background(Color.white.ignoresSafeArea())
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
            Text("No toques el ratón ni el teclado. Esc para parar.").font(.system(size: 12)).foregroundStyle(Style.muted)
        }
        .padding(22).frame(width: 440)
    }

    private var main: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 250)
                .background(Style.side.ignoresSafeArea())
                .overlay(alignment: .trailing) { Style.sideLine.frame(width: 1).ignoresSafeArea() }
            VStack(alignment: .leading, spacing: 18) {
                header
                tabs
                MapView(state: state).frame(height: 320)
                if let n = state.notice { noticeView(n) }
                footer
            }
            .padding(EdgeInsets(top: 18, leading: 40, bottom: 28, trailing: 40))
            .frame(width: 850)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: what it is and the main action

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(state.environment?.name ?? "Crea tu primer entorno").font(.system(size: 26, weight: .semibold)).tracking(-0.5).lineLimit(1)
                    if !isEmpty {
                        HStack(spacing: 4) {
                            Text(windowless.isEmpty ? summary : summary + " ·")
                            if !windowless.isEmpty { windowlessMenu }
                        }.font(.system(size: 13.5)).foregroundStyle(Style.faint).fixedSize()
                    }
                }
                Spacer(minLength: 0)
                if state.reading { ProgressView().controlSize(.small) }
                if state.environment == nil {
                    mainButton("Grabar lo que tengo abierto…") { ask(.newCaptured) }.disabled(state.reading)
                } else {
                    mainButton("Abrir", action: onOpen).disabled(state.match == nil || state.reading || state.layout.layout.windows.isEmpty)
                        .help(state.match == nil ? "Conecta las pantallas de «\(state.setup?.name ?? "")» para abrirlo así" : state.isOldRecording ? "Abre las apps que falten, lleva cada ventana a su sitio y deja los escritorios justos." : "Deja el Mac como en el entorno: abre lo que falte, lleva cada ventana a su sitio, deja los escritorios justos y cierra las apps que no son del entorno. Si una tiene cambios, te pregunta antes.")
                }
            }
            .frame(height: 40)
            if isEmpty { Text(summary).font(.system(size: 13.5)).foregroundStyle(Style.muted) }
        }
    }

    private var windowlessMenu: some View {
        Menu {
            Section("Se abren con el entorno, sin ventana") {
                ForEach(windowless, id: \.bundle) { app in Button("Quitar \(app.name) del entorno") { state.removeApp(app.bundle) } }
            }
        } label: {
            HStack(spacing: 4) {
                Text(windowless.count == 1 ? "1 app más sin ventana" : "\(windowless.count) apps más sin ventana")
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }.foregroundStyle(Style.muted).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().unmarked()
        .help("Apps que estaban abiertas sin ventana al grabar")
    }

    private func mainButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action).keyboardShortcut(state.takesReturn ? .defaultAction : nil).buttonStyle(Pill(primary: true)).unmarked()
    }

    private var isEmpty: Bool { state.environment == nil || state.layout.layout.windows.isEmpty }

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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                if let logo = MainView.logo { Image(nsImage: logo).resizable().interpolation(.high).scaledToFit().frame(height: 24).accessibilityHidden(true) }
                Text("Entornos").font(.system(size: 17, weight: .semibold)).tracking(-0.2)
            }
            .frame(height: 28)
                .padding(EdgeInsets(top: 0, leading: 10, bottom: 14, trailing: 10))
            // Many environments scroll instead of making the window taller than the display.
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(state.library.environments) { e in
                        Button { state.environmentID = e.id } label: { SideRow(symbol: "rectangle.on.rectangle", label: e.name, on: e.id == state.environmentID) }
                            .buttonStyle(.plain).unmarked()
                            .contextMenu {
                                Button("Cambiar nombre…") { ask(.renameEnvironment(e.id), e.name) }
                                Button("Duplicar") { state.duplicateEnvironment(e.id) }
                                Button("Borrar…") { ask(.deleteEnvironment(e.id)) }
                            }
                    }
                }
            }
            .frame(height: min(CGFloat(state.library.environments.count) * 36, 288))
            if state.library.environments.isEmpty {
                Text("Aún no hay ninguno.").font(.system(size: 13)).foregroundStyle(Style.muted).padding(.horizontal, 10)
            }
            Spacer(minLength: 16)
            Menu {
                Button("Con lo que tengo abierto ahora…") { ask(.newCaptured) }
                Button("Vacío, y añado yo las apps…") { ask(.newEmpty) }
            } label: { SideRow(symbol: "plus", label: "Nuevo entorno") }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).unmarked().disabled(state.reading)
        }
        .padding(EdgeInsets(top: 22, leading: 8, bottom: 18, trailing: 8))
    }

    // MARK: monitors

    private var tabs: some View {
        HStack(spacing: 8) {
            ForEach(state.setups) { s in
                let live = state.active?.setup.id == s.id
                Button { state.setupID = s.id } label: { Chip(label: s.name, on: s.id == state.setupID, live: live) }
                .buttonStyle(.plain).unmarked()
                .help(live ? "Son las pantallas conectadas ahora" : "")
                .contextMenu {
                    Button("Cambiar nombre…") { ask(.renameSetup(s.id), s.name) }
                    Button("Duplicar") { state.duplicateSetup(s.id) }
                    if state.isSaved(s), state.library.setups.count > 1 { Button("Borrar…") { ask(.deleteSetup(s.id)) } }
                }
            }
            Button { state.duplicateSetup(state.setupID) } label: { Image(systemName: "plus").foregroundStyle(Style.icon).padding(8).contentShape(Rectangle()) }
                .buttonStyle(.plain).unmarked().help("Nueva configuración a partir de esta")
            Spacer()
            Text(caption).font(.system(size: 13)).foregroundStyle(Style.faint).lineLimit(1).help(caption)
            Button { Arrangement.show() } label: {
                HStack(spacing: 6) { Image(systemName: "display.2").font(.system(size: 11)); Text("Recolocar pantallas") }
            }
            .buttonStyle(Pill(small: true)).unmarked().fixedSize().padding(.leading, 6)
            .help("Abre los ajustes de pantalla del Mac, donde se recolocan")
        }
    }

    private var caption: String {
        func names(_ n: [String]) -> String { ListFormatter.localizedString(byJoining: n) }
        guard let match = state.match else { return "\(state.absent.count == 1 ? "Falta" : "Faltan") \(names(state.absent.map(\.name)))" }
        if !match.missing.isEmpty { return "Conectadas, sin \(names(match.missing.map(\.name)))" }
        if state.unused.count > 2 { return "No usa las otras \(state.unused.count)" }      // the names would not fit beside the button
        return state.unused.isEmpty ? "Conectadas ahora" : "No usa \(names(state.unused.map(\.name)))"
    }

    private func noticeView(_ n: AppState.Notice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: n.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(n.isProblem ? Style.warning : Style.good)
                Text(n.text).font(.system(size: 13.5)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if n.canUndo { Button("Deshacer") { state.undoSave() }.buttonStyle(Pill(small: true)).unmarked() }
                if n.needsAccess {
                    Button("Dar permiso") { state.askAccess() }.buttonStyle(Pill(primary: true, small: true)).unmarked()
                }
            }
            // The apps that were asked to quit and are still open, each with its icon and its name.
            ForEach(n.waiting, id: \.self) { bundle in
                let name = Engine.name(of: bundle)
                HStack(spacing: 10) {
                    Image(nsImage: Apps.icon(bundle)).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(name) sigue abierta").font(.system(size: 13.5, weight: .medium))
                        Text("Puede que te pregunte si guardas los cambios, o que tarde en cerrarse.").font(.system(size: 13)).foregroundStyle(Style.muted)
                    }
                    Spacer()
                    Button("Ir a \(name)") { state.bringForward(bundle) }.buttonStyle(Pill(small: true)).unmarked()
                }
            }
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 14)).background(RoundedRectangle(cornerRadius: 16).fill(Style.banner))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if state.environment != nil {
                if state.isOldRecording { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Style.warning) }
                Text(hint).font(.system(size: 13)).foregroundStyle(state.isOldRecording ? Style.text : Style.muted).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if state.layout.suggested, !state.layout.layout.windows.isEmpty { Button("Guardar propuesta") { state.editLayout { _ in } }.buttonStyle(Pill()).unmarked() }
                if state.match != nil {
                    Button("Grabar entorno") { state.saveAsIs() }.buttonStyle(Pill()).unmarked().disabled(state.reading)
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

/// The translucent material behind the permission helper, which sits on System Settings.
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
