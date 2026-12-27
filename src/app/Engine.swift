// Reads what is open into a layout, and opens a layout putting every window in its place.
import AppKit

/// Where the time of a run goes, by kind of step. Only kept when asked for, to tune the waits.
final class Stopwatch {
    private var totals: [String: (seconds: Double, times: Int)] = [:]
    private let lock = NSLock()
    func add(_ label: String, _ seconds: Double) { lock.lock(); totals[label, default: (0, 0)].seconds += seconds; totals[label]!.times += 1; lock.unlock() }
    var summary: String {
        totals.sorted { $0.value.seconds > $1.value.seconds }.map { String(format: "%6.1fs  %3d×  %@", $0.value.seconds, $0.value.times, $0.key) }.joined(separator: "\n")
    }
}

struct Outcome { var placed: [String] = []; var problems: [String] = []; var cancelled = false
    var added = 0, closed = 0           // desktops
    var displaced = 0                   // windows that were on the desktops closed
    var quit = 0                        // apps that were not part of the layout, and closed
    var waiting: [String] = []          // the ones still open: they may be asking whether to save
    var asking: pid_t?                  // the first of them, to leave it in front

    var aboutApps: String { quit == 0 ? "" : quit == 1 ? " He cerrado una app que no es del entorno." : " He cerrado \(quit) apps que no son del entorno." }

    /// What happened to the desktops, for the notice; empty when nothing did.
    var aboutDesktops: String {
        func desktops(_ n: Int) -> String { "\(n) \(n == 1 ? "escritorio" : "escritorios")" }
        let did = [added > 0 ? "creado \(desktops(added))" : nil, closed > 0 ? "cerrado \(desktops(closed))" : nil].compactMap { $0 }
        guard !did.isEmpty else { return "" }
        let moved = displaced == 0 ? "" : displaced == 1 ? " Una ventana que no es del entorno ha pasado a otro escritorio."
            : " \(displaced) ventanas que no son del entorno han pasado a otro escritorio."
        return " He \(did.joined(separator: " y "))." + moved
    }
}

enum Engine {
    static var watch: Stopwatch?
    static func timed<T>(_ label: String, _ work: () -> T) -> T {
        guard let watch else { return work() }
        let start = Date()
        defer { watch.add(label, Date().timeIntervalSince(start)) }
        return work()
    }

    /// Height kept free at the top of a display, measured from the main one.
    static func topInset() -> CGFloat {
        guard let main = NSScreen.screens.first else { return 24 }
        let inset = main.frame.maxY - main.visibleFrame.maxY
        return inset > 0 ? inset : 24
    }

    // MARK: capture

    /// `outside` counts the windows on displays that the setup does not use: they are not part of the layout.
    static func capture(_ match: Match, inset: CGFloat) -> (layout: Layout, problems: [String], outside: Int) {
        let spaces = Dictionary(uniqueKeysWithValues: WindowServer.spaces().map { ($0.id, $0) })
        let slotOf = Dictionary(uniqueKeysWithValues: match.screens.map { ($0.value.id, $0.key) })
        var layout = Layout(), problems: [String] = [], outside = 0
        let all = WindowServer.windows()
        let profiles = browserProfiles(all)
        let inside = insides(all.filter { w in spaces[w.space].map { slotOf[$0.display] != nil } ?? false })
        for w in all where w.bundleID == Inside.claude && inside[w.id] == nil && slotOf[spaces[w.space]?.display ?? ""] != nil {
            problems.append("\(w.app): no he podido ver qué conversación tiene abierta")
        }
        for (bundle, windows) in Dictionary(grouping: all, by: \.bundleID) {
            let contents = Contents.read(bundle)
            if contents == nil { problems.append("\(windows[0].app): macOS no me deja leer qué tiene abierto") }
            let paired = pair(windows, contents ?? []) { identify(bundle, $0, among: $1) }
            for w in windows {
                guard let space = spaces[w.space] else { continue }
                let content = paired[w.id]
                // A browser window with no content is private, or already closed and still listed.
                if Contents.isBrowser(bundle), contents != nil, content == nil { continue }
                guard let slot = slotOf[space.display], let screen = match.screens[slot] else { outside += 1; continue }
                layout.windows.append(WindowSpec(bundleID: bundle, appName: w.app, slot: slot, desktop: space.desktop,
                                                 place: Place(window: w.frame, screen: screen.frame, menuBar: inset),
                                                 urls: content?.urls ?? [], profile: profiles[w.id],
                                                 folder: content?.folder, inside: inside[w.id]?.value.flatMap { Inside.canRestore(bundle, $0) ? $0 : nil },
                                                 title: content?.title ?? inside[w.id]?.title ?? w.title))
            }
        }
        layout.windows.sort { ($0.slot, $0.desktop, $0.appName) < ($1.slot, $1.desktop, $1.appName) }
        for s in spaces.values where s.isCurrent && s.isDesktop { if let slot = slotOf[s.display] { layout.visible[slot] = s.desktop } }
        layout.desktops = Dictionary(spaces.values.filter(\.isDesktop).compactMap { s in slotOf[s.display].map { ($0, 1) } }, uniquingKeysWith: +)
        // Every app in the Dock that is running, with windows or not: opening the layout closes the rest.
        layout.apps = Set(dockApps().compactMap(\.bundleIdentifier)).sorted()
        return (layout, problems, outside)
    }

    /// What OBS and Claude show. Claude only tells with its desktop in view, so a hidden one is shown for a moment.
    private static func insides(_ windows: [Win]) -> [Int: (value: String?, title: String?)] {
        var out: [Int: (value: String?, title: String?)] = [:]
        func look(_ w: Win) -> Bool {
            guard let value = Inside.read(w) else { return false }
            out[w.id] = (value, WindowServer.element(for: w.id, pid: w.pid).flatMap(WindowServer.title) ?? w.title)
            return true
        }
        let hidden = windows.filter { Inside.knows($0.bundleID) && !look($0) && $0.bundleID == Inside.claude }
        guard !hidden.isEmpty, AXIsProcessTrusted() else { return out }
        let inView = WindowServer.spaces().filter(\.isCurrent), pointer = CGEvent(source: nil)?.location
        for (space, group) in Dictionary(grouping: hidden, by: \.space) where WindowServer.show(space) {
            for w in group { _ = wait(2, { false }, { look(w) ? true : nil }) }
        }
        for s in inView { _ = WindowServer.show(s.id) }
        if let pointer { CGWarpMouseCursorPosition(pointer) }
        return out
    }

    /// The profile of each browser window. It comes at the end of the title the app gives, and apps only give
    /// the windows in view: the desktops that hold the other browser windows are shown for a moment.
    /// A window keeps its profile while it lives, so what was learnt once is remembered by process and window number.
    private static func browserProfiles(_ windows: [Win], visit: Bool = true) -> [Int: String] {
        var out: [Int: String] = [:], known: [String: [BrowserProfile]] = [:]
        for bundle in Set(windows.map(\.bundleID)) where Contents.isBrowser(bundle) { known[bundle] = Contents.profiles(bundle) }
        let wanted = windows.filter { (known[$0.bundleID]?.count ?? 0) > 1 }       // with a single profile there is nothing to tell
        let alive = Set(wanted.map { "\($0.pid):\($0.id)" })
        var memory = (UserDefaults.standard.dictionary(forKey: "browserProfiles") as? [String: String] ?? [:]).filter { alive.contains($0.key) }
        defer { UserDefaults.standard.set(memory, forKey: "browserProfiles") }
        for w in wanted {
            let valid = { (p: String) in known[w.bundleID]?.contains { $0.id == p } ?? false }
            out[w.id] = Contents.profile(of: w) ?? memory["\(w.pid):\(w.id)"].flatMap { valid($0) ? $0 : nil }
            memory["\(w.pid):\(w.id)"] = out[w.id]
        }
        defer { for w in wanted { memory["\(w.pid):\(w.id)"] = out[w.id] } }
        let hidden = wanted.filter { out[$0.id] == nil }
        guard visit, !hidden.isEmpty, AXIsProcessTrusted() else { return out }
        let inView = WindowServer.spaces().filter(\.isCurrent), pointer = CGEvent(source: nil)?.location
        for (space, group) in Dictionary(grouping: hidden, by: \.space) where WindowServer.show(space) {
            for w in group {
                guard let title = wait(2, { false }, { WindowServer.element(for: w.id, pid: w.pid).flatMap(WindowServer.title) }) else { continue }
                out[w.id] = Contents.profile(bundle: w.bundleID, app: w.app, title: title, among: known[w.bundleID] ?? [])
            }
        }
        for s in inView { _ = WindowServer.show(s.id) }
        if let pointer { CGWarpMouseCursorPosition(pointer) }
        return out
    }

    /// Which content belongs to which window: by number (Finder), by title, by frame, and then by order.
    /// A browser's own title is the page's plus " - Browser - Profile", so the page's title is its beginning.
    /// `identify` settles windows that share a frame and give no title.
    static func pair(_ windows: [Win], _ contents: [Content], identify: ((Content, [Win]) -> Int?)? = nil) -> [Int: Content] {
        var left = contents.sorted { $0.title.count > $1.title.count }, out: [Int: Content] = [:]
        func take(_ w: Win, _ test: (Content) -> Bool) { if out[w.id] == nil, let i = left.firstIndex(where: test) { out[w.id] = left.remove(at: i) } }
        for w in windows { take(w) { $0.id == w.id } }
        for w in windows { if let t = w.title { take(w) { $0.title == t } } }
        for w in windows { if let t = w.fullTitle ?? w.title { take(w) { !$0.title.isEmpty && t.hasPrefix($0.title + " - ") } } }
        for c in left {
            guard let f = c.frame else { continue }
            let candidates = windows.filter { out[$0.id] == nil && $0.frame.isClose(to: f, 2) }
            let rivals = left.filter { $0.frame?.isClose(to: f, 2) == true }
            guard let id = candidates.count == 1 && rivals.count == 1 ? candidates[0].id : candidates.isEmpty ? nil : identify?(c, candidates) else { continue }
            out[id] = c
            left.removeAll { $0.id == c.id }
        }
        left = contents.filter { c in left.contains { $0.id == c.id } }     // back to front-to-back order
        for w in windows where w.title == nil { take(w) { _ in true } }
        return out
    }

    /// Tells which of several windows with the same frame holds a content: the browser moves its window a few
    /// points and back, and the one that moves is it. Works on any desktop and needs no title.
    static func identify(_ bundle: String, _ content: Content, among windows: [Win]) -> Int? {
        guard let frame = content.frame, Contents.move(bundle, window: content.id, toX: frame.minX + 9) else { return nil }
        defer { _ = Contents.move(bundle, window: content.id, toX: frame.minX) }
        return wait(1.5, { false }) { windows.first { w in WindowServer.frame(of: w.id).map { abs($0.minX - frame.minX - 9) < 1 } ?? false }?.id }
    }

    // MARK: open

    /// Runs off the main thread. `report` gets a line of text for each step.
    static func open(_ saved: Layout, _ match: Match, inset: CGFloat, dryRun: Bool = false,
                     cancelled: @escaping () -> Bool, report: @escaping (String) -> Void) -> Outcome {
        var outcome = Outcome()
        let began = Date()
        // An iPad that is not connected: its windows go to the displays that are.
        let live = match.screens.map { id, s in Slot(id: id, name: s.name, kind: s.kind, frame: s.frame, desktops: s.desktops, isMain: s.isMain) }
        let layout = match.missing.isEmpty ? saved : Planner.adapt(saved, from: match.setup.slots, to: live)

        // 1. Find the windows that are already open; open the rest.
        var chosen: [String: Win] = [:], blocked: Set<String> = []
        let groups = Dictionary(grouping: layout.windows, by: \.bundleID)
        for (bundle, specs) in groups {
            // Without knowing what its windows hold, opening more would pile up copies at every run.
            guard let found = assign(specs, bundle, resolve: !dryRun) else {
                blocked.insert(bundle)
                outcome.problems.append("\(specs[0].appName): macOS no me deja leer sus ventanas. Permite que Entornos la controle en Ajustes › Privacidad y seguridad › Automatización.")
                continue
            }
            for (spec, win) in found { chosen[spec] = win }
        }
        // The apps that are not part of the layout, to close at the end. A layout that does not know its apps, or
        // that has no window yet, closes none.
        func installed(_ bundle: String) -> Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil }
        let strangers = layout.windows.isEmpty ? [] : layout.keeps.map { Engine.strangers(keeping: $0, match) } ?? []
        // The ones it had running without a window are started again.
        let windowless = (layout.apps ?? []).filter { groups[$0] == nil && !own.contains($0) && installed($0) && NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        // How many desktops each display needs, against the ones it has.
        func desktops(_ slot: String) -> [Space] { match.screens[slot].map { s in WindowServer.spaces().filter { $0.display == s.id && $0.isDesktop } } ?? [] }
        func need(_ slot: String) -> (add: Int, close: Int) {
            Desktops.plan(configured: layout.recorded(slot), highestUsed: layout.highest(slot), now: desktops(slot).count)
        }
        if dryRun {
            for app in strangers { report("\(app.localizedName ?? app.bundleIdentifier ?? "?"): cerrar") }
            for bundle in windowless { report("\(Engine.name(of: bundle)): abrir, sin ventana") }
            for (slot, s) in match.screens.sorted(by: { $0.key < $1.key }) {
                let n = need(slot)
                if n.add > 0 { report("\(s.name): crear \(n.add) \(n.add == 1 ? "escritorio" : "escritorios")") }
                if n.close > 0 { report("\(s.name): cerrar \(n.close) \(n.close == 1 ? "escritorio" : "escritorios")") }
            }
            for s in layout.windows {
                let w = chosen[s.id]
                let goal = target(s, match, inset).flatMap { $0.space.desktop == s.desktop ? $0 : nil }
                let there = w.map { inPlace($0.id, goal) } ?? false
                let what = blocked.contains(s.bundleID) ? "sin permiso para leerla" : w == nil ? "abrir" : there ? "ya está" : "mover"
                report("\(s.appName) → \(match.screens[s.slot]?.name ?? "?") \(s.desktop): \(what)")
            }
            return outcome
        }
        // The desktops that are missing come first, so that every window has where to go.
        let add = Dictionary(uniqueKeysWithValues: match.screens.map { ($0.value.id, need($0.key).add) }).filter { $0.value > 0 }
        if !add.isEmpty, !cancelled() {
            report("Creando escritorios…")
            let before = WindowServer.spaces().count
            let all = timed("add desktops", { Desktops.add(add) })
            outcome.added = max(0, WindowServer.spaces().count - before)
            if !all { outcome.problems.append("No he podido crear todos los escritorios que faltaban") }
        }
        // Desktops beyond the ones the layout has are closed at the end, when its windows are already in place.
        func closeSpare() {
            var spare: Set<Int> = []
            for slot in match.screens.keys {
                let n = need(slot).close, list = desktops(slot)
                guard n > 0, n < list.count else { continue }
                let going = list.suffix(n)
                if going.contains(where: \.isCurrent), !WindowServer.show(list[list.count - n - 1].id) { continue }
                spare.formUnion(going.map(\.id))
            }
            guard !spare.isEmpty, !cancelled() else { return }
            report("Cerrando escritorios que sobran…")
            let guests = WindowServer.windows().filter { spare.contains($0.space) }.count
            let all = timed("close desktops", { Desktops.close(spare) })
            outcome.closed = spare.subtracting(WindowServer.spaces().map(\.id)).count
            if outcome.closed > 0 { outcome.displaced = guests }
            if !all { outcome.problems.append("No he podido cerrar todos los escritorios que sobraban") }
        }
        // Closed apps start all at once; then each one gets its windows.
        let asked = groups.filter { bundle, specs in !blocked.contains(bundle) && installed(bundle) && specs.contains { chosen[$0.id] == nil } }.map(\.key)
        let wasRunning = Set(asked.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty })
        if !asked.isEmpty { report("Abriendo apps…") }
        // OBS takes its scene when it starts.
        let scene = groups[Inside.obs]?.first?.inside.flatMap { Inside.canRestore(Inside.obs, $0) ? $0 : nil }
        if !cancelled() { start(asked.filter { !wasRunning.contains($0) || !(Contents.isBrowser($0) || $0 == Contents.finder) } + windowless, arguments: scene.map { [Inside.obs: ["--scene", $0]] } ?? [:], hidden: Set(windowless)) }
        for (bundle, specs) in groups {
            let missing = specs.filter { chosen[$0.id] == nil }
            guard !missing.isEmpty, asked.contains(bundle), !cancelled() else { continue }
            report("Abriendo \(specs[0].appName)…")
            for (spec, win) in launch(bundle, missing, wasRunning: wasRunning.contains(bundle), taken: Set(chosen.values.map(\.id)), cancelled: cancelled) { chosen[spec] = win }
        }

        watch?.add("find and open the apps", Date().timeIntervalSince(began))
        // 2. Place them.
        let pointer = CGEvent(source: nil)?.location
        var jobs: [Job] = []
        for spec in layout.windows.sorted(by: { ($0.slot, $0.desktop) < ($1.slot, $1.desktop) }) where !blocked.contains(spec.bundleID) {
            guard let win = chosen[spec.id] else {
                outcome.problems.append("\(spec.appName): \(installed(spec.bundleID) ? "no ha abierto su ventana" : "no está instalada")"); continue }
            guard let goal = target(spec, match, inset) else { outcome.problems.append("\(spec.appName): falta su pantalla"); continue }
            jobs.append(Job(spec: spec, win: win, goal: goal, screen: match.screens[spec.slot]?.name ?? "?", done: inPlace(win.id, goal)))
        }
        arrange(&jobs, cancelled: cancelled, report: report)
        outcome.cancelled = cancelled()
        for job in jobs {
            if let problem = job.problem { if !outcome.cancelled { outcome.problems.append("\(job.spec.appName): \(problem)") } }
            else if !job.done { continue }
            else if job.goal.space.desktop != job.spec.desktop {
                outcome.problems.append("\(job.spec.appName): \(job.screen) no tiene escritorio \(job.spec.desktop); la he dejado en el \(job.goal.space.desktop)")
            } else { outcome.placed.append(job.spec.appName) }
        }

        // 3. The scene of OBS and the conversation of Claude, with their windows in place and in view.
        for job in jobs where job.done && !cancelled() {
            guard let value = job.spec.inside, Inside.canRestore(job.spec.bundleID, value), Inside.read(job.win) != value else { continue }
            // Claude's links go to whichever of its windows it likes.
            if job.spec.bundleID == Inside.claude, jobs.filter({ $0.spec.bundleID == Inside.claude }).count > 1 {
                outcome.problems.append("\(job.spec.appName): con varias ventanas no puedo elegir la conversación de cada una"); break }
            report(job.spec.bundleID == Inside.obs ? "Poniendo la escena de OBS…" : "Volviendo a la conversación de Claude…")
            let problem = timed("scene and conversation", { () -> String? in
                guard WindowServer.show(job.goal.space.id, cancelled: cancelled) else { return "no he podido cambiar de escritorio" }
                return Inside.restore(job.win, value, cancelled: cancelled)
            })
            if let problem, !cancelled() { outcome.problems.append("\(job.spec.appName): \(problem)") }
        }
        outcome.cancelled = cancelled()

        // 4. Leave in view the desktops that were in view.
        if !outcome.cancelled {
            for (slot, desktop) in layout.visible {
                guard let id = match.screens[slot]?.id,
                      let s = WindowServer.spaces().first(where: { $0.display == id && $0.desktop == desktop && $0.isDesktop }) else { continue }
                _ = timed("back to the desktops in view", { WindowServer.show(s.id) })
            }
            closeSpare()
        }
        if let pointer { CGWarpMouseCursorPosition(pointer) }
        // 5. The apps that are not part of the layout are asked to quit, as the Dock does: one with changes to save
        // asks its own question, and is never forced. It comes last, when nothing else moves the pointer or presses
        // a key, and Esc no longer stops anything: it may be the answer to that question. A run that was stopped
        // closes none.
        if !strangers.isEmpty, !outcome.cancelled {
            report("Cerrando las apps que no son del entorno…")
            let asked = strangers.filter(isAlive)
            asked.forEach { $0.terminate() }
            _ = timed("close apps", { wait(6, { false }) { asked.contains(where: isAlive) ? nil : true } })
            let left = asked.filter(isAlive)
            outcome.quit = asked.count - left.count
            outcome.waiting = left.compactMap(\.bundleIdentifier)
            // The first one comes forward, so that its question is in view.
            outcome.asking = left.first?.processIdentifier
            left.first?.activate(options: [])
        }
        return outcome
    }

    // MARK: the other apps

    static let own: Set<String> = ["com.jordipamies.entornos", Bundle.main.bundleIdentifier ?? "", Contents.finder]

    /// Whether opening a layout closes an app: it is not one of the layout's, nor this app, nor the Finder, which macOS needs.
    static func isStranger(_ bundle: String, keeping wanted: Set<String>) -> Bool { !wanted.contains(bundle) && !own.contains(bundle) }

    /// The apps of the Dock, the only ones that are ever closed: not the ones that live in the menu bar or out of
    /// sight, even while one of them shows in the Dock because its settings are open.
    static func dockApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() && !isAgent($0) && $0.bundleIdentifier.map { !own.contains($0) } ?? false }
    }

    /// An app made to live in the menu bar or in the background, as its own bundle says.
    private static func isAgent(_ app: NSRunningApplication) -> Bool {
        guard let info = app.bundleURL.flatMap({ Bundle(url: $0) })?.infoDictionary else { return false }
        return ["LSUIElement", "LSBackgroundOnly"].contains { key in
            (info[key] as? NSNumber)?.boolValue ?? ["1", "true", "yes"].contains((info[key] as? String ?? "").lowercased())
        }
    }

    /// The running apps that a layout closes. One with a window on a display that the setup leaves alone stays:
    /// any window counts, also full screen, hidden or on another desktop.
    static func strangers(keeping wanted: Set<String>, _ match: Match) -> [NSRunningApplication] {
        let used = Set(match.screens.values.map(\.id))
        let unused = Screens.connected().filter { !used.contains($0.id) }.map(\.frame)
        var elsewhere: Set<pid_t> = []
        if !unused.isEmpty {
            for w in CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] {
                guard w[kCGWindowLayer as String] as? Int == 0, let pid = w[kCGWindowOwnerPID as String] as? pid_t, let bounds = w[kCGWindowBounds as String],
                      let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary), frame.width >= 50, frame.height >= 50,
                      unused.contains(where: { $0.contains(CGPoint(x: frame.midX, y: frame.midY)) }) else { continue }
                elsewhere.insert(pid)
            }
        }
        return dockApps().filter { isStranger($0.bundleIdentifier ?? "", keeping: wanted) && !elsewhere.contains($0.processIdentifier) }
    }

    /// The process is asked, not the app's own record of it, which only changes while the main thread is free.
    private static func isAlive(_ app: NSRunningApplication) -> Bool { kill(app.processIdentifier, 0) == 0 }

    static func name(of bundle: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundle
    }

    struct Goal { let space: Space; let frame: CGRect }
    private struct Job {
        let spec: WindowSpec, win: Win, goal: Goal, screen: String
        var done: Bool
        var handle: AXUIElement?
        var problem: String?
    }

    /// The order to pass by some desktops of a display from the one in view: towards the nearest end first,
    /// which is the shortest way past all of them.
    static func sweep(_ positions: [Int], from here: Int) -> [Int] {
        let sorted = Set(positions).sorted()
        guard let low = sorted.first, let high = sorted.last else { return [] }
        return abs(here - low) <= abs(here - high) ? sorted : sorted.reversed()
    }

    /// Puts every window on its desktop with as few changes of desktop as it takes. An app only hands over a
    /// window while its desktop is in view, but once held the window can be moved from wherever it is, and it
    /// lands on the desktop in view of the display it is sent to (checked on macOS 26.6). So each desktop is
    /// visited once at most to take hold of its windows, and once to receive the ones that go there.
    private static func arrange(_ jobs: inout [Job], cancelled: () -> Bool, report: (String) -> Void) {
        func pending() -> [Int] { jobs.indices.filter { !jobs[$0].done && jobs[$0].problem == nil } }
        func inView() -> [String: Int] { Dictionary(WindowServer.spaces().filter(\.isCurrent).map { ($0.display, $0.id) }, uniquingKeysWith: { a, _ in a }) }

        /// Takes hold of the windows on the desktops in view, and moves the held ones whose desktop is in view.
        func settle() {
            let shown = inView()
            for attempt in 0..<4 {      // an app may take a moment to list the windows of a desktop that has just come
                var lists: [pid_t: [Int: AXUIElement]] = [:], missing = false
                for i in pending() where jobs[i].handle == nil {
                    if let s = WindowServer.space(of: jobs[i].win.id), !shown.values.contains(s) { continue }
                    let pid = jobs[i].win.pid
                    if lists[pid] == nil { lists[pid] = WindowServer.elements(of: pid) }
                    jobs[i].handle = lists[pid]?[jobs[i].win.id]
                    if jobs[i].handle == nil { missing = true }
                }
                if !missing { break }
                if attempt < 3 { usleep(150_000) }
            }
            for i in pending() where jobs[i].handle != nil && shown[jobs[i].goal.space.display] == jobs[i].goal.space.id {
                if cancelled() { return }
                report("Colocando \(jobs[i].spec.appName) en \(jobs[i].screen), escritorio \(jobs[i].goal.space.desktop)…")
                jobs[i].done = timed("move the window", { move(jobs[i].win, jobs[i].handle!, jobs[i].goal) })
            }
        }

        /// Brings into view, display by display, the desktops that `wanted` still asks for.
        func tour(_ label: String, _ wanted: () -> Set<Int>) {
            let all = WindowServer.spaces(), first = wanted()
            for (display, list) in Dictionary(grouping: all.filter { first.contains($0.id) }, by: \.display).sorted(by: { $0.key < $1.key }) {
                guard let here = all.first(where: { $0.display == display && $0.isCurrent }) else { continue }
                for position in sweep(list.map(\.position), from: here.position) {
                    guard !cancelled(), let space = list.first(where: { $0.position == position }), wanted().contains(space.id) else { continue }
                    if timed(label, { WindowServer.show(space.id, cancelled: cancelled) }) { settle() }
                }
            }
        }

        settle()            // what is in view needs no travelling
        tour("visits to take hold of windows") { Set(pending().filter { jobs[$0].handle == nil }.compactMap { WindowServer.space(of: jobs[$0].win.id) }) }
        tour("visits to deliver windows") { Set(pending().filter { jobs[$0].handle != nil }.map { jobs[$0].goal.space.id }) }
        // Whatever is left gets the careful way, one by one: a single display, an app that was slow to answer.
        for i in pending() {
            if cancelled() { return }
            report("Colocando \(jobs[i].spec.appName) en \(jobs[i].screen), escritorio \(jobs[i].goal.space.desktop)…")
            if let problem = timed("one by one", { place(jobs[i].win, jobs[i].goal, cancelled) }) { jobs[i].problem = problem } else { jobs[i].done = true }
        }
    }

    /// Moves a held window to its desktop, which is in view. False when it did not end there.
    private static func move(_ win: Win, _ e: AXUIElement, _ goal: Goal) -> Bool {
        WindowServer.unminimize(e)
        if let now = WindowServer.space(of: win.id), now != goal.space.id {
            let all = WindowServer.spaces()
            if all.first(where: { $0.id == now })?.display == goal.space.display {
                // Same display, another desktop: a window only changes desktop by leaving the display and coming back.
                guard let aside = all.first(where: { $0.isCurrent && $0.isDesktop && $0.display != goal.space.display }),
                      let b = WindowServer.bounds(of: aside.display) else { return false }
                WindowServer.move(e, to: CGPoint(x: b.minX + 30, y: b.minY + 40))
                guard wait(2, { false }, every: 0.03, { WindowServer.space(of: win.id) == aside.id ? true : nil }) != nil else { return false }
            }
        }
        WindowServer.setFrame(e, goal.frame)
        if wait(1, { false }, every: 0.03, { inPlace(win.id, goal) ? true : nil }) != nil { return true }
        WindowServer.setFrame(e, goal.frame)
        usleep(300_000)
        if inPlace(win.id, goal) { return true }
        // Right place, but the app does not accept that size (a minimum, a fixed window).
        if WindowServer.space(of: win.id) == goal.space.id, let f = WindowServer.frame(of: win.id),
           abs(f.minX - goal.frame.minX) < 40, abs(f.minY - goal.frame.minY) < 40 { return true }
        return false
    }

    private static func target(_ spec: WindowSpec, _ match: Match, _ inset: CGFloat) -> Goal? {
        guard let screen = match.screens[spec.slot] else { return nil }
        let desktops = WindowServer.spaces().filter { $0.display == screen.id && $0.isDesktop }
        guard let space = desktops.first(where: { $0.desktop == spec.desktop }) ?? desktops.last else { return nil }
        return Goal(space: space, frame: spec.place.frame(on: screen.frame, menuBar: inset))
    }

    private static func inPlace(_ window: Int, _ goal: Goal?) -> Bool {
        guard let goal, WindowServer.space(of: window) == goal.space.id, let f = WindowServer.frame(of: window) else { return false }
        return f.isClose(to: goal.frame, 8)
    }

    /// Matches wanted windows with the open ones of an app. Browser and Finder windows only match by content:
    /// nil when macOS does not let this app read it. `resolve` may show other desktops to learn a browser profile.
    private static func assign(_ specs: [WindowSpec], _ bundle: String, among only: [Win]? = nil, resolve: Bool = true) -> [(String, Win)]? {
        var windows = only ?? WindowServer.windows().filter { $0.bundleID == bundle }
        guard !windows.isEmpty else { return [] }
        var out: [(String, Win)] = [], left = specs
        func take(_ test: (WindowSpec, Win) -> Bool) {
            for s in left {
                guard let i = windows.firstIndex(where: { test(s, $0) }) else { continue }
                out.append((s.id, windows.remove(at: i)))
                left.removeAll { $0.id == s.id }
            }
        }
        if Contents.isBrowser(bundle) || bundle == Contents.finder {
            guard let read = Contents.read(bundle) else { return nil }
            let content = pair(windows, read) { identify(bundle, $0, among: $1) }
            windows.removeAll { content[$0.id] == nil }
            func clean(_ p: String?) -> String? { p.map { $0.count > 1 && $0.hasSuffix("/") ? String($0.dropLast()) : $0 } }
            // A window of another browser profile is never the one wanted, however alike its pages.
            let multi = Contents.isBrowser(bundle) && Contents.profiles(bundle).count > 1 && specs.contains { $0.profile != nil }
            let profileOf = multi ? browserProfiles(windows, visit: resolve) : [:]
            func fits(_ s: WindowSpec, _ w: Win) -> Bool { s.profile == nil || !multi || s.profile == profileOf[w.id] || (!resolve && profileOf[w.id] == nil) }
            take { s, w in fits(s, w) && !s.urls.isEmpty && content[w.id]?.urls == s.urls }
            take { s, w in fits(s, w) && s.urls.first.flatMap { URL(string: $0)?.host }.map { h in content[w.id]?.urls.first.flatMap { URL(string: $0)?.host } == h } ?? false }
            take { s, w in s.folder != nil && clean(content[w.id]?.folder) == clean(s.folder) }
            take { s, w in fits(s, w) && s.urls.isEmpty && s.folder == nil }
        } else {
            take { s, w in s.title != nil && s.title == w.title }
            take { _, _ in true }
        }
        return out
    }

    /// Opens apps without bringing them forward: activating one could jump to another desktop.
    /// The hidden ones had no window when the layout was recorded: they start without showing one.
    private static func start(_ bundles: [String], arguments: [String: [String]] = [:], hidden: Set<String> = []) {
        let group = DispatchGroup()
        for bundle in bundles {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { continue }
            let options = NSWorkspace.OpenConfiguration()
            options.arguments = arguments[bundle] ?? []
            options.activates = false
            options.hides = hidden.contains(bundle)
            group.enter()
            NSWorkspace.shared.openApplication(at: url, configuration: options) { _, _ in group.leave() }
        }
        _ = group.wait(timeout: .now() + 30)
    }

    private static func launch(_ bundle: String, _ specs: [WindowSpec], wasRunning: Bool, taken: Set<Int>, cancelled: () -> Bool) -> [(String, Win)] {
        func fresh() -> [Win] { WindowServer.windows().filter { $0.bundleID == bundle && !taken.contains($0.id) } }
        let byContent = Contents.isBrowser(bundle) || bundle == Contents.finder
        var before = Set(fresh().map(\.id))
        if byContent {
            if !wasRunning { usleep(2_500_000); before = Set(fresh().map(\.id)) }
            // Windows the browser has just restored count as already open.
            let restored = wasRunning ? [] : assign(specs, bundle) ?? []
            let have = Set(restored.map(\.0))
            var out = restored
            for s in specs where !have.contains(s.id) && !cancelled() {
                let known = before.union(out.map(\.1.id))
                guard Contents.open(bundle, urls: s.urls, folder: s.folder, profile: s.profile) else { continue }
                if let w = wait(10, cancelled, { fresh().first { !known.contains($0.id) } }) { out.append((s.id, w)); before.insert(w.id) }
            }
            return out
        }
        // An app that was already running and shows no window (hidden, full screen, all in use) will not open one by waiting.
        guard wait(wasRunning ? 4 : 30, cancelled, { fresh().first }) != nil else { return [] }
        usleep(1_200_000)                   // a splash screen may come first
        return assign(specs, bundle, among: fresh().sorted { $0.frame.width * $0.frame.height > $1.frame.width * $1.frame.height }) ?? []
    }

    private static func wait<T>(_ seconds: Double, _ cancelled: () -> Bool, every: Double = 0.15, _ test: () -> T?) -> T? {
        let until = Date().addingTimeInterval(seconds)
        repeat { if let v = test() { return v }; usleep(UInt32(every * 1_000_000)) } while Date() < until && !cancelled()
        return nil
    }

    /// Nil when the window ends where it should; otherwise, what went wrong.
    private static func place(_ win: Win, _ goal: Goal, _ cancelled: () -> Bool = { false }) -> String? {
        if inPlace(win.id, goal) { return nil }
        for _ in 0..<3 {
            if cancelled() { return "parado" }
            guard let now = WindowServer.space(of: win.id) else { return "la ventana se ha cerrado" }
            guard timed("go to the window's desktop", { WindowServer.show(now, cancelled: cancelled) }) else { return "no he podido cambiar de escritorio" }
            guard let e = timed("get hold of the window", { wait(3, { false }, { WindowServer.element(for: win.id, pid: win.pid) }) }) else { continue }
            WindowServer.unminimize(e)
            if now != goal.space.id {
                let from = WindowServer.spaces().first { $0.id == now }?.display
                if from == goal.space.display {
                    // Same display: step aside to another one, change desktop, and come back.
                    let others = WindowServer.spaces().filter { $0.isCurrent && $0.isDesktop && $0.display != from }
                    if let aside = others.first, let b = WindowServer.bounds(of: aside.display) {
                        WindowServer.move(e, to: CGPoint(x: b.minX + 30, y: b.minY + 40))
                        guard timed("step aside to another display", { wait(2, { false }, { WindowServer.space(of: win.id) == aside.id ? true : nil }) }) != nil else { continue }
                    } else {
                        guard drag(win, e, to: goal.space.id) else { continue }
                    }
                }
                guard timed("go to the target desktop", { WindowServer.show(goal.space.id, cancelled: cancelled) }) else { return "no he podido cambiar de escritorio" }
            }
            WindowServer.setFrame(e, goal.frame)
            if timed("set the frame and check", { wait(1.5, { false }, { inPlace(win.id, goal) ? true : nil }) }) != nil { return nil }
            WindowServer.setFrame(e, goal.frame)
            usleep(300_000)
            if inPlace(win.id, goal) { return nil }
            // Right place, but the app does not accept that size (a minimum, a fixed window).
            if WindowServer.space(of: win.id) == goal.space.id, let f = WindowServer.frame(of: win.id),
               abs(f.minX - goal.frame.minX) < 40, abs(f.minY - goal.frame.minY) < 40 { return nil }
        }
        return "no ha quedado en su sitio"
    }

    /// With a single display there is nowhere to step aside: hold the title bar while the desktop changes.
    private static func drag(_ win: Win, _ element: AXUIElement, to space: Int) -> Bool {
        guard let f = WindowServer.frame(of: win.id) else { return false }
        NSRunningApplication(processIdentifier: win.pid)?.activate(options: [])
        WindowServer.raise(element)
        usleep(300_000)
        let start = CGPoint(x: f.maxX - min(300, f.width / 3), y: f.minY + 12)
        // Another window on top would take the press: better not to press at all.
        guard WindowServer.topWindow(at: start) == win.id else { return false }
        var p = start
        WindowServer.mouse(.mouseMoved, p); usleep(100_000)
        WindowServer.mouse(.leftMouseDown, p); usleep(120_000)
        for _ in 0..<12 { p.x += 4; p.y += 2; WindowServer.mouse(.leftMouseDragged, p, delta: CGPoint(x: 4, y: 2)); usleep(25_000) }
        usleep(200_000)
        let held = WindowServer.frame(of: win.id).map { $0.origin != f.origin && $0.size == f.size } ?? false    // moved, not resized
        let shown = held && WindowServer.show(space, holding: true)
        WindowServer.mouse(.leftMouseUp, p); usleep(200_000)
        return shown && WindowServer.space(of: win.id) == space
    }
}
