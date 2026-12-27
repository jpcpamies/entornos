// Entornos — opens a named set of apps with every window on its display and desktop.
//
// A click on the Dock icon shows the window. Closing it quits: nothing stays running.
//
// Development helpers (they print and quit):
//   Entornos --screens            connected displays and the setup they match.
//   Entornos --capture            what is open, as a layout.
//   Entornos --plan "Name"        what opening an environment would do, without doing it.
//   Entornos --open "Name"        opens it from the terminal. Both take --setup "Name"; otherwise, the detected one.
//                                 With ENTORNOS_TRACE set, it ends with where the time went.
//   Entornos --arrange            opens the panel of System Settings where the displays are moved.
//   Entornos --snapshot out.png   draws the window with made-up data (add --waiting for the notice of apps still open,
//                                 or --real for the saved data; never for docs;
//                                 --access-guide for the permission helper; --dark for dark mode).
//   Entornos --access-guide       shows the permission helper although the permission is there.
//
// Updates: Sparkle (Contents/Frameworks) reads the feed named in Info.plist at launch and once a day,
// shows the new version and replaces the app. Off in snapshots and in the terminal helpers.
import AppKit
import Sparkle
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private var updater: SPUStandardUpdaterController?
    private let access = AccessGuide()
    private var window: NSWindow!
    private var spot = Spot.centre
    private var settled = Date.distantPast      // until then, a change of size places the window again
    private enum Spot { case centre, bottom }
    private var home: NSScreen?
    private let snapshotPath: String?
    private var front: Date?                 // since when the window has the keyboard
    private let state: AppState

    init(snapshotPath: String?) {
        self.snapshotPath = snapshotPath
        state = snapshotPath == nil || CommandLine.arguments.contains("--real") ? AppState() : Demo.state()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Entornos"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = [.moveToActiveSpace]
        window.backgroundColor = NSColor(Style.page)
        let host = NSHostingController(rootView: MainView(state: state, onOpen: { [weak self] in self?.open() }))
        host.sizingOptions = [.preferredContentSize]
        window.contentViewController = host
        let tryGuide = CommandLine.arguments.contains("--access-guide")
        if tryGuide, snapshotPath != nil { window.contentViewController = NSHostingController(rootView: AccessGuideView().padding(20)) }
        if let snapshotPath { return snapshot(to: snapshotPath) }
        state.askAccess = { [weak self] in self?.askAccess() }
        show()
        if tryGuide { askAccess(keep: true) }
        ejectInstallerDisk()
        // Sparkle checks once a day on its own (Info.plist); this adds a quiet check at every launch.
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        updater = controller
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if controller.updater.automaticallyChecksForUpdates, self?.state.running == nil { controller.updater.checkForUpdatesInBackground() }
        }
    }

    // MARK: permission

    /// System Settings comes forward, with the helper under it.
    private func askAccess(keep: Bool = false) {
        access.show(keep: keep) { [weak self] granted in
            guard let self, granted else { return }
            self.state.accessGranted()
            NSApp.activate(ignoringOtherApps: true)
            self.window.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: updates

    @objc private func checkForUpdates() { updater?.checkForUpdates(nil) }

    /// No update window while windows are being placed: it would take the keyboard and the pointer.
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if state.running != nil { throw NSError(domain: "Entornos", code: 1, userInfo: [NSLocalizedDescriptionKey: "Entornos está colocando ventanas."]) }
    }

    // MARK: stopping

    /// Closing or quitting half way would leave a window on the wrong display: ask the run to stop, and wait for it.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if state.running != nil { state.cancel(); return false }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if state.running != nil { state.cancel(); return .terminateCancel }
        return .terminateNow
    }
    @objc private func toggleAutomaticUpdates() { updater?.updater.automaticallyChecksForUpdates.toggle() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleAutomaticUpdates) {
            // The title says what the click does: a check mark would indent the whole menu.
            item.title = updater?.updater.automaticallyChecksForUpdates == true ? "Desactivar búsqueda automática" : "Activar búsqueda automática"
            return updater != nil
        }
        if item.action == #selector(checkForUpdates) { return updater != nil }
        return true
    }

    /// Once the app runs from somewhere else the installer disk is no longer needed, and while it
    /// stays mounted macOS lists the copy inside it as a second app. Sparkle's own mounts are hidden.
    private func ejectInstallerDisk() {
        let own = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        let name = Bundle.main.bundleURL.lastPathComponent
        guard let id = Bundle.main.bundleIdentifier else { return }
        DispatchQueue.global(qos: .utility).async {
            let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsReadOnlyKey], options: [.skipHiddenVolumes]) ?? []
            for volume in volumes where volume.path.hasPrefix("/Volumes/") && !own.hasPrefix(volume.path + "/") {
                guard (try? volume.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true,
                      Bundle(url: volume.appendingPathComponent(name))?.bundleIdentifier == id else { continue }
                try? NSWorkspace.shared.unmountAndEjectDevice(at: volume)
            }
        }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { if state.running == nil { show() }; return false }
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { snapshotPath == nil }
    func applicationDidBecomeActive(_ n: Notification) { state.refresh() }

    /// While windows are being placed the window stays in view above the rest and on every desktop, at the bottom
    /// of the main display. Otherwise it is a window like any other, and goes behind the one that is clicked.
    private func open() {
        state.open { [weak self] result in
            guard let self else { return }
            self.window.level = .normal
            self.window.collectionBehavior = [.moveToActiveSpace]
            if !result.cancelled, result.problems.isEmpty, result.waiting.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if self.state.running == nil, self.state.notice?.isProblem != true { self.window.close() } }
            }
            DispatchQueue.main.async {
                self.show()
                // An app that may be asking whether to save stays in front, with this window and its notice in view.
                if let pid = result.asking { NSRunningApplication(processIdentifier: pid)?.activate(options: []) }
            }
        }
        guard state.running != nil else { return }
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        DispatchQueue.main.async {
            if let main = NSScreen.screens.first { self.place(.bottom, on: main) }
        }
    }

    /// SwiftUI gives the window its size a moment after it is shown (it starts at zero), so placing it
    /// once is not enough: it is placed again with every change of size until it settles.
    private func place(_ spot: Spot, on screen: NSScreen) {
        self.spot = spot
        home = screen
        settled = Date().addingTimeInterval(1)
        if let view = window.contentViewController?.view {
            view.layoutSubtreeIfNeeded()
            if view.fittingSize.width > 1 { window.setContentSize(view.fittingSize) }
        }
        moveToSpot()
    }

    private func moveToSpot() {
        guard let area = home?.visibleFrame else { return }
        let size = window.frame.size
        let y = spot == .centre ? area.midY - size.height / 2 : area.minY + 60
        window.setFrameOrigin(Fit.origin(NSPoint(x: area.midX - size.width / 2, y: y), size, in: area))
    }

    /// Someone typing elsewhere when the window comes forward may press Return on it without meaning to, and
    /// opening an environment closes apps: Return counts only after a moment in front.
    func windowDidBecomeKey(_ n: Notification) {
        let since = Date()
        front = since
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if self.front == since { self.state.takesReturn = true } }
    }
    func windowDidResignKey(_ n: Notification) { front = nil; state.takesReturn = false }

    /// Later changes of size (a notice) keep the window where the user left it, but whole.
    func windowDidResize(_ n: Notification) {
        guard snapshotPath == nil else { return }
        if Date() < settled { return moveToSpot() }
        guard let area = window.screen?.visibleFrame else { return }
        window.setFrameOrigin(Fit.origin(window.frame.origin, window.frame.size, in: area))
    }

    /// Centred on the display that holds the pointer, i.e. where the Dock was clicked.
    private func show() {
        state.refresh()
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.screens.first { place(.centre, on: screen) }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()       // in front once, even if macOS does not make the app active
    }

    private func snapshot(to path: String) {
        window.appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
            if let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
        }
    }

    private func buildMenu() {
        let app = NSMenu()
        app.addItem(withTitle: "Acerca de Entornos", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(withTitle: "Versión \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")", action: nil, keyEquivalent: "")
        app.addItem(withTitle: "Buscar actualizaciones…", action: #selector(checkForUpdates), keyEquivalent: "")
        app.addItem(withTitle: "Desactivar búsqueda automática", action: #selector(toggleAutomaticUpdates), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Minimizar", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        app.addItem(withTitle: "Cerrar ventana", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: "Salir de Entornos", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edición")     // names and pages are typed: copy and paste need their menu
        edit.addItem(withTitle: "Cortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Pegar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Seleccionar todo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let bar = NSMenu()
        for menu in [app, edit] { let item = NSMenuItem(); item.submenu = menu; bar.addItem(item) }
        NSApp.mainMenu = bar
    }
}

enum Demo {
    static func state() -> AppState {
        let screens = [
            Screen(id: "A", name: "Monitor", kind: .external, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), desktops: 3, isMain: true),
            Screen(id: "B", name: "MacBook", kind: .builtin, frame: CGRect(x: 1920, y: 202, width: 1352, height: 878), desktops: 2, isMain: false),
        ]
        let home = Setup(name: "Casa", slots: screens.map(Slot.init))
        let travel = Setup(name: "Solo el Mac", slots: [Slot(screens[1])])
        func w(_ id: String, _ name: String, _ slot: String, _ d: Int) -> WindowSpec { WindowSpec(bundleID: id, appName: name, slot: slot, desktop: d) }
        let layout = Layout(windows: [w("com.apple.Safari", "Safari", "A", 1), w("com.apple.Notes", "Notas", "A", 2), w("com.apple.iCal", "Calendario", "A", 2),
                                      w("com.apple.mail", "Mail", "A", 3), w("com.apple.finder", "Finder", "builtin", 1), w("com.apple.Music", "Música", "builtin", 2)], desktops: ["A": 3, "builtin": 2], apps: [])
        return AppState(demo: Library(setups: [home, travel], environments: [
            WorkEnvironment(name: "Escritura", layouts: [home.id: layout]), WorkEnvironment(name: "Reuniones"),
        ]), screens: screens, notice: CommandLine.arguments.contains("--waiting")
            ? AppState.Notice(text: "6 de 6 ventanas en su sitio. He cerrado 3 apps que no son del entorno.", isProblem: true, waiting: ["com.apple.TextEdit", "com.apple.Preview"]) : nil)
    }
}

/// The terminal helpers. Returns false when there is none to run.
func runHelper(_ a: [String]) -> Bool {
    func value(_ flag: String) -> String? { a.firstIndex(of: flag).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    if a.contains("--screens") {
        let screens = Screens.connected()
        for s in screens { print("\(s.name)\t\(Int(s.frame.width))x\(Int(s.frame.height))\t\(s.desktops) desktops\(s.isMain ? "\tmain" : "")") }
        print("setup: \(Matcher.find(screens, in: Disk.load().library.setups)?.setup.name ?? "none")")
        exit(0)
    }
    if a.contains("--capture") {
        let screens = Screens.connected()
        let match = Matcher.find(screens, in: Disk.load().library.setups) ?? Match(setup: Setup(name: "now", slots: screens.map(Slot.init)),
                                                                          screens: Dictionary(uniqueKeysWithValues: screens.map { (Slot.id(for: $0), $0) }), missing: [])
        let r = Engine.capture(match, inset: Engine.topInset())
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        print(String(decoding: try! e.encode(r.layout), as: UTF8.self)); r.problems.forEach { print("!", $0) }
        exit(0)
    }
    if a.contains("--arrange") {
        let start = Date()
        Arrangement.show { print($0 ? "arrangement" : "only Displays", String(format: "%.1fs", Date().timeIntervalSince(start))); exit(0) }
        return true
    }
    guard let name = value("--open") ?? value("--plan") else { return false }
    let state = AppState(), dry = a.contains("--plan")
    if let s = value("--setup") { state.setupID = state.setups.first { $0.name == s }?.id ?? "" }
    guard let e = state.library.environments.first(where: { $0.name == name }), let match = state.match else { print("no such environment, or its displays are not connected"); exit(1) }
    state.environmentID = e.id
    let layout = state.layout.layout, inset = Engine.topInset(), start = Date()
    if ProcessInfo.processInfo.environment["ENTORNOS_TRACE"] != nil { Engine.watch = Stopwatch() }
    DispatchQueue.global().async {
        let r = Engine.open(layout, match, inset: inset, dryRun: dry, cancelled: { CGEventSource.keyState(.combinedSessionState, key: 53) }) { print(String(format: "%5.1fs ", Date().timeIntervalSince(start)) + $0) }
        if let watch = Engine.watch { print(watch.summary) }
        if !dry { print("placed \(r.placed.count)/\(layout.windows.count)\(r.cancelled ? " (stopped)" : "")\(r.aboutDesktops)\(r.aboutApps)"); r.problems.forEach { print("!", $0) }; r.waiting.forEach { print("!", Engine.name(of: $0), "sigue abierta") } }
        exit(0)
    }
    return true
}

setvbuf(stdout, nil, _IOLBF, 0)
// macOS 26 puts icons on some menu items by itself and indents the rest: menus are text only.
UserDefaults.standard.register(defaults: ["NSMenuEnableActionImages": false])
let app = NSApplication.shared
if runHelper(CommandLine.arguments) {
    RunLoop.main.run()
} else {
    var snapshotPath: String?
    if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count { snapshotPath = CommandLine.arguments[i + 1] }
    Glass.flat = snapshotPath != nil
    let delegate = AppDelegate(snapshotPath: snapshotPath)
    app.delegate = delegate
    app.setActivationPolicy(snapshotPath == nil ? .regular : .prohibited)
    app.run()
}
