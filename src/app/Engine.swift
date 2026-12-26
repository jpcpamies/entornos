// Reads what is open into a layout, and opens a layout putting every window in its place.
import AppKit

struct Outcome { var placed: [String] = []; var problems: [String] = []; var cancelled = false }

enum Engine {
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
                                                 folder: content?.folder, title: content?.title ?? w.title))
            }
        }
        layout.windows.sort { ($0.slot, $0.desktop, $0.appName) < ($1.slot, $1.desktop, $1.appName) }
        for s in spaces.values where s.isCurrent && s.isDesktop { if let slot = slotOf[s.display] { layout.visible[slot] = s.desktop } }
        return (layout, problems, outside)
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
        if dryRun {
            for s in layout.windows {
                let w = chosen[s.id]
                let there = w.map { inPlace($0.id, target(s, match, inset)) } ?? false
                let what = blocked.contains(s.bundleID) ? "sin permiso para leerla" : w == nil ? "abrir" : there ? "ya está" : "mover"
                report("\(s.appName) → \(match.screens[s.slot]?.name ?? "?") \(s.desktop): \(what)")
            }
            return outcome
        }
        // Closed apps start all at once; then each one gets its windows.
        func installed(_ bundle: String) -> Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil }
        let asked = groups.filter { bundle, specs in !blocked.contains(bundle) && installed(bundle) && specs.contains { chosen[$0.id] == nil } }.map(\.key)
        let wasRunning = Set(asked.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty })
        if !asked.isEmpty { report("Abriendo apps…") }
        start(asked.filter { !wasRunning.contains($0) || !(Contents.isBrowser($0) || $0 == Contents.finder) })
        for (bundle, specs) in groups {
            let missing = specs.filter { chosen[$0.id] == nil }
            guard !missing.isEmpty, asked.contains(bundle), !cancelled() else { continue }
            report("Abriendo \(specs[0].appName)…")
            for (spec, win) in launch(bundle, missing, wasRunning: wasRunning.contains(bundle), taken: Set(chosen.values.map(\.id)), cancelled: cancelled) { chosen[spec] = win }
        }

        // 2. Place them, display by display and desktop by desktop.
        let pointer = CGEvent(source: nil)?.location
        let order = layout.windows.sorted { ($0.slot, $0.desktop) < ($1.slot, $1.desktop) }
        for spec in order {
            if cancelled() { outcome.cancelled = true; break }
            if blocked.contains(spec.bundleID) { continue }
            let screen = match.screens[spec.slot]?.name ?? "?"
            guard let win = chosen[spec.id] else {
                outcome.problems.append("\(spec.appName): \(installed(spec.bundleID) ? "no ha abierto su ventana" : "no está instalada")"); continue }
            guard let goal = target(spec, match, inset) else { outcome.problems.append("\(spec.appName): falta su pantalla"); continue }
            report("Colocando \(spec.appName) en \(screen), escritorio \(goal.space.desktop)…")
            let problem = place(win, goal, cancelled)
            if cancelled() { outcome.cancelled = true; break }
            if let problem { outcome.problems.append("\(spec.appName): \(problem)") }
            else if goal.space.desktop != spec.desktop {
                outcome.problems.append("\(spec.appName): \(screen) no tiene escritorio \(spec.desktop); la he dejado en el \(goal.space.desktop)")
            } else { outcome.placed.append(spec.appName) }
        }

        // 3. Leave in view the desktops that were in view.
        if !outcome.cancelled {
            for (slot, desktop) in layout.visible {
                guard let id = match.screens[slot]?.id,
                      let s = WindowServer.spaces().first(where: { $0.display == id && $0.desktop == desktop && $0.isDesktop }) else { continue }
                _ = WindowServer.show(s.id)
            }
        }
        if let pointer { CGWarpMouseCursorPosition(pointer) }
        return outcome
    }

    struct Goal { let space: Space; let frame: CGRect }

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
    private static func start(_ bundles: [String]) {
        let group = DispatchGroup()
        for url in bundles.compactMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }) {
            let options = NSWorkspace.OpenConfiguration()
            options.activates = false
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

    private static func wait<T>(_ seconds: Double, _ cancelled: () -> Bool, _ test: () -> T?) -> T? {
        let until = Date().addingTimeInterval(seconds)
        repeat { if let v = test() { return v }; usleep(150_000) } while Date() < until && !cancelled()
        return nil
    }

    /// Nil when the window ends where it should; otherwise, what went wrong.
    private static func place(_ win: Win, _ goal: Goal, _ cancelled: () -> Bool = { false }) -> String? {
        if inPlace(win.id, goal) { return nil }
        for _ in 0..<3 {
            if cancelled() { return "parado" }
            guard let now = WindowServer.space(of: win.id) else { return "la ventana se ha cerrado" }
            guard WindowServer.show(now, cancelled: cancelled) else { return "no he podido cambiar de escritorio" }
            guard let e = wait(3, { false }, { WindowServer.element(for: win.id, pid: win.pid) }) else { continue }
            WindowServer.unminimize(e)
            if now != goal.space.id {
                let from = WindowServer.spaces().first { $0.id == now }?.display
                if from == goal.space.display {
                    // Same display: step aside to another one, change desktop, and come back.
                    let others = WindowServer.spaces().filter { $0.isCurrent && $0.isDesktop && $0.display != from }
                    if let aside = others.first, let b = WindowServer.bounds(of: aside.display) {
                        WindowServer.move(e, to: CGPoint(x: b.minX + 30, y: b.minY + 40))
                        guard wait(2, { false }, { WindowServer.space(of: win.id) == aside.id ? true : nil }) != nil else { continue }
                    } else {
                        guard drag(win, e, to: goal.space.id) else { continue }
                    }
                }
                guard WindowServer.show(goal.space.id, cancelled: cancelled) else { return "no he podido cambiar de escritorio" }
            }
            WindowServer.setFrame(e, goal.frame)
            if wait(1.5, { false }, { inPlace(win.id, goal) ? true : nil }) != nil { return nil }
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
