// What some apps show inside their window: the scene of OBS and the conversation of Claude. macOS offers no
// general way to save it, so each app needs its own: here is what works for these two.
import AppKit

enum Inside {
    static let obs = "com.obsproject.obs-studio", claude = "com.anthropic.claudefordesktop"
    static func knows(_ bundle: String) -> Bool { bundle == obs || bundle == claude }

    /// What a window shows. Claude only tells while its desktop is in view (nil otherwise); OBS always.
    static func read(_ w: Win) -> String? {
        let e = WindowServer.element(for: w.id, pid: w.pid)
        if w.bundleID == obs { return e.flatMap(markedScene) ?? log().flatMap { scene(inLog: $0) } }
        if w.bundleID == claude { return e.flatMap(page) }
        return nil
    }

    /// Whether it can be brought back. A new conversation, or Claude's settings, have nothing to go back to.
    static func canRestore(_ bundle: String, _ value: String) -> Bool { bundle == claude ? link(for: value) != nil : bundle == obs && !value.isEmpty }

    /// Brings back what a window showed; its desktop must be in view. Nil when it did, otherwise what went wrong.
    static func restore(_ w: Win, _ value: String, cancelled: () -> Bool) -> String? {
        w.bundleID == obs ? choose(scene: value, w, cancelled) : open(conversation: value, w, cancelled)
    }

    // MARK: OBS

    /// The last scene OBS says it changed to.
    static func scene(inLog text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline).reversed() {
            guard let mark = line.range(of: "witched to scene '"), line.hasSuffix("'"), mark.upperBound < line.endIndex else { continue }
            return String(line[mark.upperBound...].dropLast())
        }
        return nil
    }

    /// Recording, streaming or being the camera of a call: then other people see the scene.
    static func isLive(log text: String) -> Bool {
        ["Recording", "Streaming", "Virtual Camera"].contains { what in
            text.components(separatedBy: "==== \(what) Start =").count > text.components(separatedBy: "==== \(what) Stop =").count
        }
    }

    private static func log() -> String? {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("obs-studio/logs")
        // Named by date and time, one for each time OBS is opened.
        guard let last = try? FileManager.default.contentsOfDirectory(atPath: folder.path).filter({ $0.hasSuffix(".txt") }).max(),
              let data = try? Data(contentsOf: folder.appendingPathComponent(last)) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private static func sceneList(_ window: AXUIElement) -> AXUIElement? {
        first(in: window, depth: 6) { (attribute($0, "AXIdentifier") as? String)?.hasSuffix(".scenes") ?? false }
    }
    private static func markedScene(_ window: AXUIElement) -> String? {
        sceneList(window).flatMap { (attribute($0, kAXSelectedChildrenAttribute) as? [AXUIElement])?.first }.map(label).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// OBS says yes to a press through Accessibility and does nothing (33.0, macOS 26.6): only a real click works.
    private static func choose(scene: String, _ w: Win, _ cancelled: () -> Bool) -> String? {
        guard let e = wait(5, cancelled, { WindowServer.element(for: w.id, pid: w.pid) }) else { return "no he podido leer su escena" }
        guard let list = wait(5, cancelled, { sceneList(e) }) else { return "no encuentro su lista de escenas" }
        if markedScene(e) == scene { return nil }
        // Without its log there is no telling whether it is live, and then nothing is touched.
        guard let log = log() else { return "no puedo saber si está grabando: no he cambiado la escena" }
        guard !isLive(log: log) else { return "está grabando o emitiendo: no he cambiado la escena" }
        func cell() -> CGPoint? {
            let area = frame(list)
            for row in children(list) { for c in children(row) where label(c) == scene { let f = frame(c); if area.contains(CGPoint(x: f.midX, y: f.midY)), f.height > 4 { return CGPoint(x: f.minX + min(30, f.width / 2), y: f.midY) } } }
            return nil
        }
        let middle = CGPoint(x: frame(list).midX, y: frame(list).midY)
        func scroll(_ lines: Int32) {
            CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
            usleep(120_000)
        }
        /// Another window on top would take the click.
        func reachable(_ p: CGPoint) -> Bool {
            if WindowServer.topWindow(at: p) == w.id { return true }
            WindowServer.raise(e); usleep(250_000)
            return WindowServer.topWindow(at: p) == w.id
        }
        guard reachable(middle) else { return "otra ventana tapa su lista de escenas" }
        if cell() == nil {          // further up or down a list that does not fit
            CGWarpMouseCursorPosition(middle); WindowServer.mouse(.mouseMoved, middle); usleep(60_000)
            for _ in 0..<8 where cell() == nil { scroll(10) }
            for _ in 0..<60 where cell() == nil && !cancelled() { scroll(-2) }
        }
        for _ in 0..<2 {
            guard !cancelled(), let p = cell(), reachable(p) else { break }
            WindowServer.mouse(.mouseMoved, p); usleep(60_000)
            WindowServer.mouse(.leftMouseDown, p); usleep(50_000)
            WindowServer.mouse(.leftMouseUp, p)
            if wait(1.5, cancelled, { markedScene(e) == scene ? true : nil }) != nil { return nil }
        }
        return cancelled() ? nil : "no encuentro la escena «\(scene)»"
    }

    // MARK: Claude

    /// Claude's own link to a page of its window: a code session, a chat or a project. Nil for anything else, so
    /// that a saved file can only ever open one of these.
    static func link(for page: String) -> URL? {
        guard let c = URLComponents(string: page), c.scheme == "https", c.host == "claude.ai" else { return nil }
        let parts = c.path.split(separator: "/").map(String.init)
        guard parts.count == 2, parts[1].range(of: "^[A-Za-z0-9_-]{1,80}$", options: .regularExpression) != nil else { return nil }
        switch parts[0] {
        case "epitaxy" where parts[1].hasPrefix("local_"): return URL(string: "claude://code/continue?session=\(parts[1])")
        case "epitaxy", "chat", "project", "local_sessions": return URL(string: "claude://claude.ai/\(parts[0])/\(parts[1])")
        default: return nil
        }
    }

    private static func page(_ window: AXUIElement) -> String? {
        guard let web = first(in: window, depth: 16, where: { attribute($0, kAXRoleAttribute) as? String == "AXWebArea" }),
              let url = attribute(web, "AXURL") as? URL, var c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.host != nil else { return nil }
        c.query = nil; c.fragment = nil
        return c.string
    }

    private static func open(conversation: String, _ w: Win, _ cancelled: () -> Bool) -> String? {
        func now() -> String? { WindowServer.element(for: w.id, pid: w.pid).flatMap(page) }
        guard let link = link(for: conversation), let app = NSRunningApplication(processIdentifier: w.pid)?.bundleURL else { return "no sé volver a su conversación" }
        // Just opened, it takes a few seconds to load.
        guard let first = wait(20, cancelled, now) else { return cancelled() ? nil : "no he podido leer su conversación" }
        if first == conversation { return nil }
        for _ in 0..<2 where !cancelled() {
            let options = NSWorkspace.OpenConfiguration()
            options.activates = false
            NSWorkspace.shared.open([link], withApplicationAt: app, configuration: options) { _, _ in }
            if wait(6, cancelled, { now() == conversation ? true : nil }) != nil { return nil }
        }
        return cancelled() ? nil : "no he podido volver a su conversación"
    }

    // MARK: accessibility

    private static func attribute(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success ? value : nil
    }
    private static func children(_ e: AXUIElement) -> [AXUIElement] { attribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private static func label(_ e: AXUIElement) -> String {
        [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { attribute(e, $0) as? String }.first { !$0.isEmpty } ?? ""
    }
    private static func frame(_ e: AXUIElement) -> CGRect {
        var o = CGPoint.zero, s = CGSize.zero
        guard let p = attribute(e, kAXPositionAttribute), let z = attribute(e, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(z) == AXValueGetTypeID() else { return .zero }
        AXValueGetValue(p as! AXValue, .cgPoint, &o); AXValueGetValue(z as! AXValue, .cgSize, &s)
        return CGRect(origin: o, size: s)
    }
    /// The nearest to the top that passes the test, looking at a bounded number of elements.
    private static func first(in root: AXUIElement, depth: Int, where test: (AXUIElement) -> Bool) -> AXUIElement? {
        var level = [root], seen = 0
        for _ in 0...depth {
            for e in level { seen += 1; if seen > 600 { return nil }; if test(e) { return e } }
            level = level.flatMap(children)
        }
        return nil
    }
    private static func wait<T>(_ seconds: Double, _ cancelled: () -> Bool, _ test: () -> T?) -> T? {
        let until = Date().addingTimeInterval(seconds)
        repeat { if let v = test() { return v }; usleep(50_000) } while Date() < until && !cancelled()
        return nil
    }
}
