// What is stored: monitor setups, and environments with one layout per setup.
import AppKit

/// One display inside a setup.
struct Slot: Codable, Identifiable, Equatable {
    var id: String              // "builtin", "ipad", a display UUID, or "any-…" for "any other monitor"
    var name: String
    var kind: ScreenKind
    var x, y, w, h: Double      // where it sits, y down
    var desktops: Int
    var isMain: Bool
    var isAny: Bool { id.hasPrefix("any-") }
    var frame: CGRect { CGRect(x: x, y: y, width: w, height: h) }

    init(id: String, name: String, kind: ScreenKind, frame: CGRect, desktops: Int, isMain: Bool) {
        self.id = id; self.name = name; self.kind = kind; self.desktops = max(1, desktops); self.isMain = isMain
        x = frame.minX; y = frame.minY; w = frame.width; h = frame.height
    }
    init(_ s: Screen) { self.init(id: Slot.id(for: s), name: s.name, kind: s.kind, frame: s.frame, desktops: s.desktops, isMain: s.isMain) }
    static func id(for s: Screen) -> String { s.kind == .external ? s.id : s.kind.rawValue }
}

/// A combination of monitors: one tab.
struct Setup: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var slots: [Slot]
}

struct Place: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case fill, left, right, exact }
    var kind: Kind = .fill
    var rect: [Double]?         // exact: x, y, width, height as fractions of the display

    /// The rectangle on a display, leaving the menu bar free.
    func frame(on screen: CGRect, menuBar: CGFloat) -> CGRect {
        let area = CGRect(x: screen.minX, y: screen.minY + menuBar, width: screen.width, height: screen.height - menuBar)
        switch kind {
        case .fill: return area
        case .left: return CGRect(x: area.minX, y: area.minY, width: (area.width / 2).rounded(), height: area.height)
        case .right: return CGRect(x: area.minX + (area.width / 2).rounded(), y: area.minY, width: (area.width / 2).rounded(), height: area.height)
        case .exact:
            guard let r = rect, r.count == 4 else { return area }
            return CGRect(x: (screen.minX + r[0] * screen.width).rounded(), y: (screen.minY + r[1] * screen.height).rounded(),
                          width: (r[2] * screen.width).rounded(), height: (r[3] * screen.height).rounded())
        }
    }

    /// Reads a window's rectangle back, preferring the presets when it matches one.
    init(window: CGRect, screen: CGRect, menuBar: CGFloat) {
        for k in [Kind.fill, .left, .right] {
            let p = Place(k).frame(on: screen, menuBar: menuBar)
            if p.isClose(to: window, 6) { self.init(k); return }
        }
        self.init(.exact)
        rect = [(window.minX - screen.minX) / screen.width, (window.minY - screen.minY) / screen.height,
                window.width / screen.width, window.height / screen.height]
    }
    init(_ kind: Kind) { self.kind = kind }
}

extension CGRect {
    func isClose(to r: CGRect, _ t: CGFloat) -> Bool {
        abs(minX - r.minX) <= t && abs(minY - r.minY) <= t && abs(width - r.width) <= t && abs(height - r.height) <= t
    }
}

struct WindowSpec: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var bundleID: String
    var appName: String
    var slot: String
    var desktop: Int            // 1-based, on that display
    var place = Place(.fill)
    var urls: [String] = []     // browsers: the tabs of this window
    var profile: String?        // browsers: the profile folder the window belongs to
    var folder: String?         // Finder: the folder it shows
    var inside: String?         // OBS: its scene; Claude: the address of its conversation
    var title: String?          // helps to tell windows of the same app apart
}

struct Layout: Codable, Equatable {
    var windows: [WindowSpec] = []
    var visible: [String: Int] = [:]   // slot → desktop left in view at the end
    var desktops: [String: Int]?       // slot → how many desktops it has; what was saved before 0.2 gets it when read
    var apps: [String]?                // the apps that were running when it was recorded, with windows or not;
                                       // nil in what was saved before 0.4: then no app is closed

    func highest(_ slot: String) -> Int { windows.filter { $0.slot == slot }.map(\.desktop).max() ?? 0 }

    /// How many desktops a display has in this layout. It never depends on the desktops that happen to be open.
    func count(_ slot: String) -> Int { min(Desktops.most, max(desktops?[slot] ?? 1, highest(slot), visible[slot] ?? 1, 1)) }

    /// The same, or nil for a display whose desktops were never recorded: then none is closed on a guess.
    func recorded(_ slot: String) -> Int? { desktops?[slot] == nil ? nil : count(slot) }

    /// The apps that stay open with this layout; nil when it does not know.
    var keeps: Set<String>? { apps.map { Set($0).union(windows.map(\.bundleID)) } }
}

struct WorkEnvironment: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var layouts: [String: Layout] = [:]   // setup id → layout
}

struct Library: Codable {
    static let current = 1
    var version = Library.current
    var setups: [Setup] = []
    var environments: [WorkEnvironment] = []

    /// A file edited by hand may hold what the app never writes: a display with no desktops, a desktop zero.
    func sanitized() -> Library {
        var l = self
        for i in l.setups.indices { for j in l.setups[i].slots.indices { l.setups[i].slots[j].desktops = max(1, l.setups[i].slots[j].desktops) } }
        l.setups.removeAll { $0.slots.isEmpty }
        for i in l.environments.indices {
            for key in l.environments[i].layouts.keys {
                var layout = l.environments[i].layouts[key]!
                layout.desktops = layout.desktops?.mapValues { min(Desktops.most, max(1, $0)) }
                for j in layout.windows.indices { layout.windows[j].desktop = min(Desktops.most, max(1, layout.windows[j].desktop)) }
                // A display with no desktops recorded (all of them before 0.2; later, one that was not connected)
                // gets the ones its tab was saved with, once and for all. Until 0.4 the map showed the desktops
                // open at each moment, as if the environment changed on its own.
                let tab = Dictionary(l.setups.first { $0.id == key }?.slots.map { ($0.id, $0.desktops) } ?? [], uniquingKeysWith: { a, _ in a })
                var desktops = layout.desktops ?? [:]
                for slot in Set(tab.keys).union(layout.windows.map(\.slot)).union(layout.visible.keys) where desktops[slot] == nil {
                    desktops[slot] = min(Desktops.most, max(tab[slot] ?? 1, layout.count(slot)))
                }
                layout.desktops = desktops
                l.environments[i].layouts[key] = layout
            }
        }
        return l
    }
}

// MARK: matching the connected displays with a setup

struct Match {
    var setup: Setup
    var screens: [String: Screen]    // slot id → display
    var missing: [Slot]
}

enum Matcher {
    /// The setup in use: every connected display has its slot, and only an iPad may be missing.
    /// "Any other monitor" takes only monitors that no setup knows by name.
    static func find(_ screens: [Screen], in setups: [Setup]) -> Match? {
        let known = Set(setups.flatMap(\.slots).filter { !$0.isAny }.map(\.id))
        var best: Match?
        for setup in setups {
            var free = screens, taken: [String: Screen] = [:], missing: [Slot] = []
            for slot in setup.slots.sorted(by: { !$0.isAny && $1.isAny }) {
                let i = free.firstIndex { slot.isAny ? $0.kind == .external && !known.contains($0.id) : Slot.id(for: $0) == slot.id }
                if let i { taken[slot.id] = free.remove(at: i) } else { missing.append(slot) }
            }
            guard free.isEmpty, !taken.isEmpty, missing.allSatisfy({ $0.kind == .ipad }) else { continue }
            if best == nil || missing.count < best!.missing.count { best = Match(setup: setup, screens: taken, missing: missing) }
        }
        return best
    }

    /// The displays for a setup picked by hand: more may be connected, and they are left alone. "Any other
    /// monitor" prefers one that no setup knows, and then the main one. Nil when a monitor of the setup is not there.
    static func use(_ setup: Setup, _ screens: [Screen], in setups: [Setup]) -> Match? {
        let known = Set(setups.flatMap(\.slots).filter { !$0.isAny }.map(\.id))
        var free = screens, taken: [String: Screen] = [:], missing: [Slot] = []
        for slot in setup.slots.sorted(by: { !$0.isAny && $1.isAny }) {
            let i = !slot.isAny ? free.firstIndex { Slot.id(for: $0) == slot.id }
                : free.firstIndex { $0.kind == .external && !known.contains($0.id) }
                ?? free.firstIndex { $0.kind == .external && $0.isMain } ?? free.firstIndex { $0.kind == .external }
            if let i { taken[slot.id] = free.remove(at: i) } else { missing.append(slot) }
        }
        guard !taken.isEmpty, missing.allSatisfy({ $0.kind == .ipad }) else { return nil }
        return Match(setup: setup, screens: taken, missing: missing)
    }
}

// MARK: suggesting a layout for other monitors

enum Planner {
    /// Same windows on other monitors. What still has its display stays; the main display's windows go to the
    /// new main one; the rest fill empty desktops, biggest display first, and then get new ones: windows are
    /// never piled up, since opening the layout adds the desktops it needs. A display keeps the desktops the
    /// layout has for it; one that the layout does not know starts with the ones its slot says.
    static func adapt(_ layout: Layout, from old: [Slot], to new: [Slot]) -> Layout {
        guard !new.isEmpty else { return Layout() }
        var out = Layout(windows: [], visible: layout.visible.filter { v in new.contains { $0.id == v.key } })
        var load: [String: Int] = [:]
        var count = Dictionary(new.map { ($0.id, layout.recorded($0.id) ?? max($0.desktops, layout.count($0.id))) }, uniquingKeysWith: { a, _ in a })
        func key(_ s: String, _ d: Int) -> String { "\(s)#\(d)" }
        func put(_ w: WindowSpec, _ slot: Slot, _ desktop: Int, keepPlace: Bool) {
            var w = w
            w.slot = slot.id; w.desktop = min(max(1, desktop), Desktops.most)
            count[slot.id] = max(count[slot.id] ?? 1, w.desktop)
            if !keepPlace { w.place = Place(.fill) }
            load[key(w.slot, w.desktop), default: 0] += 1
            out.windows.append(w)
        }
        let mainBefore = old.first(where: \.isMain), mainNow = new.first(where: \.isMain) ?? new[0]
        let mainMoved = mainBefore.map { m in !new.contains { $0.id == m.id } } ?? false
        var pending: [WindowSpec] = []
        for w in layout.windows { if let s = new.first(where: { $0.id == w.slot }) { put(w, s, w.desktop, keepPlace: true) } }
        let kept = load     // a desktop that already has windows is not for the ones that come from another display
        for w in layout.windows where !new.contains(where: { $0.id == w.slot }) {
            if mainMoved, w.slot == mainBefore?.id, kept[key(mainNow.id, w.desktop)] == nil { put(w, mainNow, w.desktop, keepPlace: w.place.kind != .exact) }
            else { pending.append(w) }
        }
        let bySize = new.sorted { $0.w * $0.h > $1.w * $1.h }
        for w in pending.sorted(by: { ($0.slot, $0.desktop) < ($1.slot, $1.desktop) }) {
            let all = bySize.flatMap { s in (1...max(1, count[s.id] ?? 1)).map { (s, $0) } }
            if let (s, d) = all.first(where: { load[key($0.0.id, $0.1), default: 0] == 0 }) { put(w, s, d, keepPlace: false); continue }
            let fewest = bySize.map { count[$0.id] ?? 1 }.min() ?? 1
            if fewest < Desktops.most, let s = bySize.first(where: { count[$0.id] == fewest }) { put(w, s, fewest + 1, keepPlace: false); continue }
            let least = all.map { load[key($0.0.id, $0.1), default: 0] }.min() ?? 0
            let (s, d) = all.last { load[key($0.0.id, $0.1), default: 0] == least }!
            put(w, s, d, keepPlace: false)
        }
        out.desktops = count
        out.apps = layout.apps
        return out
    }
}

// MARK: disk

enum Disk {
    /// ENTORNOS_DATA points the terminal helpers at another folder, to try things without touching the real one.
    static let folder = ProcessInfo.processInfo.environment["ENTORNOS_DATA"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Entornos")
    static let file = folder.appendingPathComponent("entornos.json")

    /// What was read, what to tell the user if it went wrong, and whether saving is safe: a file that
    /// could not be read or set aside is never written over.
    struct Loaded { var library = Library(); var problem: String?; var writable = true }

    static func load() -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path) else { return Loaded() }
        guard let data = try? Data(contentsOf: file) else {
            return Loaded(problem: "No he podido leer \(file.lastPathComponent). No guardo cambios para no pisarlo.", writable: false)
        }
        return read(data) { name in (try? FileManager.default.moveItem(at: file, to: folder.appendingPathComponent(name))) != nil }
    }

    static func read(_ data: Data, setAside: (String) -> Bool) -> Loaded {
        if let library = try? JSONDecoder().decode(Library.self, from: data) {
            if library.version > Library.current {
                return Loaded(library: library.sanitized(), problem: "Estos entornos son de una versión más nueva de Entornos. Actualiza la app: hasta entonces no guardo cambios.", writable: false)
            }
            return Loaded(library: library.sanitized())
        }
        let name = "entornos-ilegible-\(Int(Date().timeIntervalSince1970)).json"
        if setAside(name) { return Loaded(problem: "No he podido entender el archivo de entornos. Lo he apartado como «\(name)» y empiezo de cero.") }
        return Loaded(problem: "No he podido entender el archivo de entornos. No guardo cambios para no pisarlo.", writable: false)
    }

    static func save(_ library: Library) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(library).write(to: file, options: .atomic)
    }
}
