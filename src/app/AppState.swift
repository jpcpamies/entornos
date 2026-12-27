// Everything the window shows and does.
import AppKit
import SwiftUI

/// A yes or no that one thread sets and another reads.
final class Flag {
    private let lock = NSLock()
    private var on = false
    var isOn: Bool { lock.lock(); defer { lock.unlock() }; return on }
    func set(_ value: Bool) { lock.lock(); on = value; lock.unlock() }
}

final class AppState: ObservableObject {
    @Published private(set) var library: Library
    @Published private(set) var screens: [Screen]
    @Published var environmentID: String?
    @Published var setupID: String = ""
    @Published var running: String?          // progress line while an environment opens
    @Published var notice: Notice?
    @Published private(set) var guide: Bool          // the three steps, in view until dismissed
    @Published private(set) var reading = false      // while what is open is being read
    let persistent: Bool                     // false for made-up data: nothing is read from the Mac nor written
    private let writable: Bool               // false when the saved file could not be read: it is never written over
    private var transient: Setup?            // monitors connected now that match no saved setup
    private let stop = Flag()
    private var escape: [Any] = []
    private var before: (environment: String, setup: String, layout: Layout?)?   // what «Así» replaced last
    private var observer: NSObjectProtocol?
    var askAccess: () -> Void = {}           // shows how to give the Accessibility permission

    struct Notice: Equatable { var text: String; var isProblem: Bool; var needsAccess = false; var canUndo = false }

    init() {
        let loaded = Disk.load()
        library = loaded.library
        screens = Screens.connected()
        persistent = true
        guide = !UserDefaults.standard.bool(forKey: "guideSeen")
        writable = loaded.writable
        detect()
        if let problem = loaded.problem { notice = Notice(text: problem, isProblem: true) }
        else if !NSScreen.screensHaveSeparateSpaces {
            notice = Notice(text: "Entornos necesita que cada pantalla tenga sus escritorios: activa «Las pantallas tienen Spaces separados» en Ajustes › Escritorio y Dock › Mission Control y cierra la sesión.", isProblem: true)
        }
        environmentID = UserDefaults.standard.string(forKey: "lastEnvironment").flatMap { id in library.environments.contains { $0.id == id } ? id : nil }
            ?? library.environments.first?.id
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            // Displays arrive one by one: wait for the last one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.refresh() }
        }
    }

    /// Made-up data for snapshots: nothing is read from the Mac nor written.
    init(demo library: Library, screens: [Screen]) {
        self.library = library; self.screens = screens; persistent = false; writable = false
        guide = CommandLine.arguments.contains("--guide")
        environmentID = library.environments.first?.id
        detect()
    }

    func showGuide(_ on: Bool) {
        guide = on
        if persistent { UserDefaults.standard.set(!on, forKey: "guideSeen") }
    }

    // MARK: setups

    /// The setup that fits what is connected, exactly.
    var active: Match? { Matcher.find(screens, in: setups) }
    /// The tab in view, when its displays are connected. It rules: any other display is left alone.
    var match: Match? { isActive ? active : setup.flatMap { Matcher.use($0, screens, in: setups) } }
    /// Connected displays that the tab in view does not use.
    var unused: [Screen] { match.map { m in screens.filter { s in !m.screens.values.contains { $0.id == s.id } } } ?? [] }
    /// Monitors of the tab in view that are not connected.
    var absent: [Slot] { setup?.slots.filter { slot in slot.kind != .ipad && !(slot.isAny ? screens.contains { $0.kind == .external } : screens.contains { Slot.id(for: $0) == slot.id }) } ?? [] }
    var setups: [Setup] { library.setups + (transient.map { [$0] } ?? []) }
    var setup: Setup? { setups.first { $0.id == setupID } }
    var isActive: Bool { active?.setup.id == setupID }
    func isSaved(_ s: Setup) -> Bool { library.setups.contains { $0.id == s.id } }

    /// The displays of the tab in view, with the desktops that the environment has: opening it leaves exactly those.
    var slots: [Slot] {
        guard environment != nil else { return present }
        let l = layout.layout
        return present.map { var s = $0; s.desktops = max(l.desktops?[s.id] ?? s.desktops, l.highest(s.id)); return s }
    }

    /// The displays of a tab; the connected ones, with the desktops they have right now.
    private var present: [Slot] {
        guard let setup else { return [] }
        guard let match else { return setup.slots }
        return setup.slots.map { slot in
            guard let s = match.screens[slot.id] else { return slot }
            var live = Slot(id: slot.id, name: slot.name, kind: slot.kind, frame: s.frame, desktops: s.desktops, isMain: s.isMain)
            if slot.isAny { live.name = s.name }
            return live
        }
    }

    func refresh() {
        guard running == nil, persistent else { return }
        let now = Screens.connected()
        let changed = Set(now.map(\.id)) != Set(screens.map(\.id))
        screens = now
        if changed || setup == nil { detect() }
    }

    /// Selects the tab of the connected displays; unknown combinations get a tab of their own.
    private func detect() {
        transient = nil
        if Matcher.find(screens, in: library.setups) == nil, !screens.isEmpty {
            let new = Setup(name: library.setups.isEmpty ? "Mis pantallas" : "Nueva", slots: screens.map(Slot.init))
            if library.setups.isEmpty { library.setups = [new] } else { transient = new }
        }
        setupID = active?.setup.id ?? setups.first?.id ?? ""
    }

    func keepTransient() { if let t = transient { library.setups.append(t); transient = nil; save() } }

    func renameSetup(_ id: String, _ name: String) { keep(id); edit { l in if let i = l.setups.firstIndex(where: { $0.id == id }) { l.setups[i].name = name } } }

    func duplicateSetup(_ id: String) {
        guard var copy = setups.first(where: { $0.id == id }) else { return }
        copy.id = UUID().uuidString; copy.name += " (copia)"
        edit { l in
            l.setups.append(copy)
            for i in l.environments.indices { l.environments[i].layouts[copy.id] = l.environments[i].layouts[id] }
        }
        setupID = copy.id
    }

    func deleteSetup(_ id: String) {
        edit { l in
            l.setups.removeAll { $0.id == id }
            for i in l.environments.indices { l.environments[i].layouts[id] = nil }
        }
        detect()
    }

    func editSlots(_ change: (inout [Slot]) -> Void) {
        guard var s = setup else { return }
        let old = s.slots
        change(&s.slots)
        guard !s.slots.isEmpty, s.slots != old else { return }
        if !s.slots.contains(where: \.isMain) { s.slots[0].isMain = true }
        keep(s.id)
        edit { l in
            if let i = l.setups.firstIndex(where: { $0.id == s.id }) { l.setups[i] = s }
            for i in l.environments.indices {
                if let layout = l.environments[i].layouts[s.id] { l.environments[i].layouts[s.id] = Planner.adapt(layout, from: old, to: s.slots) }
            }
        }
        if active == nil || !setups.contains(where: { $0.id == setupID }) { let shown = setupID; detect(); if setups.contains(where: { $0.id == shown }) { setupID = shown } }
    }

    private func keep(_ id: String) { if transient?.id == id { keepTransient() } }

    // MARK: environments

    var environment: WorkEnvironment? { library.environments.first { $0.id == environmentID } }

    /// The saved layout of this tab, or one worked out from another tab.
    var layout: (layout: Layout, suggested: Bool) {
        guard let e = environment, let setup else { return (Layout(), false) }
        if let saved = e.layouts[setup.id] { return (saved, false) }
        let other = library.setups.first { e.layouts[$0.id]?.windows.isEmpty == false }
        guard let other, let base = e.layouts[other.id] else { return (Layout(), false) }
        return (Planner.adapt(base, from: other.slots, to: present), true)
    }

    func editLayout(_ change: (inout Layout) -> Void) {
        guard let id = environmentID, let setup else { return }
        var l = layout.layout
        // From the first change on, the desktops in the map are the ones the environment has.
        if l.desktops == nil { l.desktops = Dictionary(slots.map { ($0.id, $0.desktops) }, uniquingKeysWith: { a, _ in a }) }
        change(&l)
        keep(setup.id)
        edit { lib in if let i = lib.environments.firstIndex(where: { $0.id == id }) { lib.environments[i].layouts[setup.id] = l } }
    }

    /// One desktop more or less on a display. The windows of the one that goes move to the one before it.
    func changeDesktops(_ slot: Slot, by n: Int) {
        let count = min(Desktops.most, max(1, slot.desktops + n))
        guard environment != nil else { return editSlots { all in if let i = all.firstIndex(where: { $0.id == slot.id }) { all[i].desktops = count } } }
        editLayout { l in
            l.desktops?[slot.id] = count
            for i in l.windows.indices where l.windows[i].slot == slot.id { l.windows[i].desktop = min(l.windows[i].desktop, count) }
            if let v = l.visible[slot.id] { l.visible[slot.id] = min(v, count) }
        }
    }

    func moveWindow(_ id: String, to slot: String, _ desktop: Int) {
        editLayout { l in
            guard let i = l.windows.firstIndex(where: { $0.id == id }) else { return }
            if l.windows[i].slot != slot, l.windows[i].place.kind == .exact { l.windows[i].place = Place(.fill) }
            l.windows[i].slot = slot; l.windows[i].desktop = desktop
        }
    }

    func addEnvironment(_ name: String, capturing: Bool) {
        guard capturing else {
            let e = WorkEnvironment(name: name)
            edit { $0.environments.append(e) }
            environmentID = e.id
            return
        }
        capture({ self.active }) { [self] _, layout, problems, _ in
            keepTransient()
            var e = WorkEnvironment(name: name)
            if let id = active?.setup.id { e.layouts[id] = layout; setupID = id }
            edit { $0.environments.append(e) }
            environmentID = e.id
            notice = Notice(text: (["«\(name)» grabado con \(layout.windows.count) ventanas."] + problems).joined(separator: "\n"), isProblem: !problems.isEmpty)
        }
    }

    /// «Así»: what is open right now becomes this environment's layout for the connected monitors.
    func saveAsIs() {
        guard let id = environmentID else { return }
        capture({ self.match }) { [self] used, layout, problems, outside in
            guard environment?.id == id, setupID == used.setup.id else {
                notice = Notice(text: "No he grabado nada: el entorno o las pantallas elegidas han cambiado mientras leía. Vuelve a pulsar «Grabar así».", isProblem: true)
                return
            }
            keepTransient()
            before = (id, used.setup.id, environment?.layouts[used.setup.id])
            editLayout { $0 = layout }
            notice = Notice(text: (["Grabado así: \(layout.windows.count) ventanas en «\(used.setup.name)»."]
                                    + (outside > 0 ? ["\(outside) en pantallas que «\(used.setup.name)» no usa se quedan fuera."] : []) + problems).joined(separator: "\n"),
                            isProblem: !problems.isEmpty, canUndo: true)
        }
    }

    func undoSave() {
        guard let b = before else { return }
        edit { l in if let i = l.environments.firstIndex(where: { $0.id == b.environment }) { l.environments[i].layouts[b.setup] = b.layout } }
        before = nil
        notice = Notice(text: "Deshecho: el entorno vuelve a estar como antes.", isProblem: false)
    }

    /// Reads what is open without holding the window: macOS may stop to ask for permission meanwhile.
    private func capture(_ which: () -> Match?, _ done: @escaping (Match, Layout, [String], Int) -> Void) {
        guard !reading, running == nil, hasAccess() else { return }
        screens = Screens.connected()
        guard let match = which() else { return }
        let inset = Engine.topInset()
        reading = true; notice = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Engine.capture(match, inset: inset)
            DispatchQueue.main.async {
                self.reading = false
                done(match, r.layout, r.problems, r.outside)
            }
        }
    }

    /// Moving windows and reading their titles needs Accessibility: without it, the helper for giving it comes up.
    private func hasAccess() -> Bool {
        if AXIsProcessTrusted() { return true }
        notice = Notice(text: "Entornos necesita el permiso de Accesibilidad para leer y colocar ventanas.", isProblem: true, needsAccess: true)
        askAccess()
        return false
    }

    func accessGranted() { notice = Notice(text: "Permiso concedido. Ya puedes abrir y grabar entornos.", isProblem: false) }

    func renameEnvironment(_ id: String, _ name: String) { edit { l in if let i = l.environments.firstIndex(where: { $0.id == id }) { l.environments[i].name = name } } }
    func duplicateEnvironment(_ id: String) {
        guard var copy = library.environments.first(where: { $0.id == id }) else { return }
        copy.id = UUID().uuidString; copy.name += " (copia)"
        edit { $0.environments.append(copy) }
        environmentID = copy.id
    }
    func deleteEnvironment(_ id: String) {
        edit { $0.environments.removeAll { $0.id == id } }
        if environmentID == id { environmentID = library.environments.first?.id }
    }

    private func edit(_ change: (inout Library) -> Void) { change(&library); save() }
    private func save() {
        guard persistent, writable else { return }
        do { try Disk.save(library) } catch { notice = Notice(text: "No he podido guardar: \(error.localizedDescription)", isProblem: true) }
    }

    // MARK: opening

    func open(finished: @escaping (Outcome) -> Void = { _ in }) {
        guard running == nil, !reading else { return }
        refresh()
        guard let match, environment != nil, hasAccess() else { return }
        guard WindowServer.shortcut(right: true) != nil, WindowServer.shortcut(right: false) != nil else {
            notice = Notice(text: "Activa «Moverse un espacio a la izquierda/derecha» en Ajustes › Teclado › Funciones rápidas › Mission Control.", isProblem: true)
            return
        }
        let layout = self.layout.layout, inset = Engine.topInset()
        if persistent { UserDefaults.standard.set(environmentID, forKey: "lastEnvironment") }
        stop.set(false); notice = nil; running = "Preparando…"
        // Esc stops it, wherever the keyboard is: a tap is remembered, since the run only looks between steps.
        escape = [NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in if e.keyCode == 53 { self?.cancel() } },
                  NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in if e.keyCode == 53 { self?.cancel(); return nil }; return e }].compactMap { $0 }
        let stop = self.stop
        // The monitors miss keys in some setups; looking at the key itself, often enough to catch a tap, misses none.
        let watch = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
        watch.schedule(deadline: .now(), repeating: .milliseconds(15))
        watch.setEventHandler { if CGEventSource.keyState(.combinedSessionState, key: 53) { stop.set(true) } }
        watch.resume()
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let result = Engine.open(layout, match, inset: inset,
                                     cancelled: { stop.isOn },
                                     report: { line in DispatchQueue.main.async { if self.running != nil { self.running = stop.isOn ? "Parando…" : line } } })
            DispatchQueue.main.async {
                watch.cancel()
                self.escape.forEach(NSEvent.removeMonitor); self.escape = []
                self.running = nil
                let head = result.cancelled ? "Parado. " : ""
                self.notice = Notice(text: head + "\(result.placed.count) de \(layout.windows.count) ventanas en su sitio." + result.aboutDesktops
                                     + result.problems.map { "\n· " + $0 }.joined(), isProblem: result.cancelled || !result.problems.isEmpty)
                finished(result)
            }
        }
    }

    func cancel() { stop.set(true); if running != nil { running = "Parando…" } }
}
