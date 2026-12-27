// Adds and closes desktops. macOS gives apps no call for it, so this presses Mission Control's own buttons
// through Accessibility: it opens, the desktops change on every display at once, and it closes.
import AppKit

@_silgen_name("CoreDockSendNotification") private func CoreDockSendNotification(_ name: CFString, _ unknown: Int32) -> Int32

enum Desktops {
    static let most = 16        // what macOS allows on a display

    /// How many desktops a display ends with, and how many have to be added first. A count that was never
    /// recorded (nil) only grows: nothing is closed on a guess.
    static func plan(configured: Int?, highestUsed: Int, now: Int) -> (add: Int, close: Int) {
        let wanted = min(most, max(configured ?? now, highestUsed, 1))
        return (max(0, wanted - now), max(0, now - wanted))
    }

    /// Adds desktops at the end of each display. False when any is missing at the end.
    static func add(_ counts: [String: Int]) -> Bool {
        let goal = Dictionary(uniqueKeysWithValues: counts.map { ($0.key, spaces(of: $0.key).count + $0.value) })
        return insisting { inMissionControl {
            var all = true
            for (display, count) in goal {
                while spaces(of: display).count < count {
                    let before = spaces(of: display).count
                    guard let button = child(of: bar(display), "mc.spaces.add"),
                          AXUIElementPerformAction(button, kAXPressAction as CFString) == .success,
                          wait(2, { spaces(of: display).count > before && buttons(display).count == spaces(of: display).count }) else { all = false; break }
                }
            }
            return all
        } }
    }

    /// Closes desktops; macOS sends their windows to another one of the display. A desktop in view takes a slide
    /// and may be refused, so the caller brings one that stays into view first. False when any is still there.
    static func close(_ ids: Set<Int>) -> Bool {
        insisting { inMissionControl {
            for display in Set(WindowServer.spaces().filter { ids.contains($0.id) }.map(\.display)) {
                for id in spaces(of: display).reversed().map(\.id) where ids.contains(id) {
                    // The buttons are in the order of the desktops, full-screen apps included: only when both lists agree.
                    let list = spaces(of: display), row = buttons(display)
                    guard list.count == row.count, let i = list.firstIndex(where: { $0.id == id }), list[i].isDesktop else { continue }
                    AXUIElementPerformAction(row[i], "AXRemoveDesktop" as CFString)
                    _ = wait(1.5) { !spaces(of: display).contains { $0.id == id } && buttons(display).count == spaces(of: display).count }
                }
            }
            return !WindowServer.spaces().contains { ids.contains($0.id) }
        } }
    }

    /// Mission Control now and then does not come, or a click of the user sends it away half way. Each try
    /// does only what is still missing.
    private static func insisting(_ work: () -> Bool) -> Bool {
        for attempt in 0..<3 {
            if attempt > 0 { usleep(700_000); Engine.watch?.add("desktops: tried again", 0) }
            if work() { return true }
        }
        return false
    }

    // MARK: Mission Control

    private static func spaces(of display: String) -> [Space] { WindowServer.spaces().filter { $0.display == display } }

    private static func inMissionControl(_ work: () -> Bool) -> Bool {
        let displays = Set(WindowServer.spaces().map(\.display))
        func ready() -> Bool { displays.allSatisfy { !buttons($0).isEmpty } }
        if root() == nil { toggle() }
        guard wait(3, ready) else { if root() != nil { toggle() }; return false }
        let done = work()
        if root() != nil { toggle() }
        _ = wait(2) { root() == nil }
        usleep(500_000)         // while it closes, a change of desktop is ignored
        return done
    }

    private static func toggle() { _ = CoreDockSendNotification("com.apple.expose.awake" as CFString, 0) }

    private static func root() -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 2)
        return child(of: app, "mc")
    }

    /// The strip of desktops of a display.
    private static func bar(_ display: String) -> AXUIElement? {
        guard let id = WindowServer.displayID(of: display), let root = root() else { return nil }
        let group = children(root).first { identifier($0) == "mc.display" && (attribute($0, "AXDisplayID") as? NSNumber)?.uint32Value == id }
        return child(of: group, "mc.spaces")
    }
    private static func buttons(_ display: String) -> [AXUIElement] { child(of: bar(display), "mc.spaces.list").map(children) ?? [] }

    private static func attribute(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success ? value : nil
    }
    private static func children(_ e: AXUIElement) -> [AXUIElement] { attribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private static func identifier(_ e: AXUIElement) -> String { attribute(e, "AXIdentifier") as? String ?? "" }
    private static func child(of e: AXUIElement?, _ id: String) -> AXUIElement? { e.flatMap { children($0).first { identifier($0) == id } } }

    private static func wait(_ seconds: Double, _ test: () -> Bool) -> Bool {
        let until = Date().addingTimeInterval(seconds)
        repeat { if test() { return true }; usleep(20_000) } while Date() < until
        return test()
    }
}
