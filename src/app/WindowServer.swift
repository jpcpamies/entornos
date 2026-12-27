// Desktops and windows as the window server sees them, and how to change desktop.
//
// macOS has no public API for desktops. The private calls used here only read. A window of another app
// cannot be sent to a desktop directly (macOS ignores it), so desktops are changed with the system's own
// shortcut, with the pointer on the display that has to change.
import AppKit

@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> UInt32
@_silgen_name("CGSCopyManagedDisplaySpaces") private func CGSCopyManagedDisplaySpaces(_ connection: UInt32) -> CFArray?
@_silgen_name("CGSCopySpacesForWindows") private func CGSCopySpacesForWindows(_ connection: UInt32, _ mask: Int32, _ windows: CFArray) -> CFArray?
@_silgen_name("_AXUIElementGetWindow") private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

struct Space { let id: Int; let display: String; let position: Int; let desktop: Int; let isDesktop: Bool; let isCurrent: Bool }

struct Win {
    let id: Int; let pid: pid_t; let bundleID: String; let app: String; let frame: CGRect; let space: Int
    let title: String?       // as the window server gives it (only with Screen Recording) or, failing that, as the app does
    let fullTitle: String?   // as the app gives it, only for windows in view: browsers add the profile's name
}

enum WindowServer {
    static func spaces() -> [Space] {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else { return [] }
        return displays.flatMap { display -> [Space] in
            guard let id = display["Display Identifier"] as? String, let list = display["Spaces"] as? [[String: Any]] else { return [] }
            let current = (display["Current Space"] as? [String: Any])?["id64"] as? Int
            var desktop = 0
            return list.enumerated().compactMap { i, s in
                guard let space = s["id64"] as? Int else { return nil }
                let isDesktop = s["type"] as? Int == 0     // 4 = a full-screen app
                if isDesktop { desktop += 1 }
                return Space(id: space, display: id, position: i, desktop: isDesktop ? desktop : 0, isDesktop: isDesktop, isCurrent: space == current)
            }
        }
    }

    static func space(of window: Int) -> Int? {
        let ids = CGSCopySpacesForWindows(CGSMainConnectionID(), 7, [window] as CFArray) as? [Int] ?? []
        return ids.count == 1 ? ids[0] : nil
    }

    static func frame(of window: Int) -> CGRect? {
        guard let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(window)) as? [[String: Any]])?.first,
              let bounds = info[kCGWindowBounds as String] else { return nil }
        return CGRect(dictionaryRepresentation: bounds as! CFDictionary)
    }

    // MARK: hidden windows

    /// Some apps keep windows they never show, with a size and a desktop like any other (Claude has two, checked on
    /// macOS 26.6). The window server knows them: they are out of the screen's list and not minimised. If a call
    /// is missing in some macOS, no window counts as hidden.
    private static let hiddenTest: ((Int) -> Bool)? = {
        typealias OrderedIn = @convention(c) (UInt32, UInt32, UnsafeMutablePointer<UInt8>) -> Int32
        typealias Query = @convention(c) (UInt32, CFArray, Int32) -> Unmanaged<CFTypeRef>?
        typealias Copy = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
        typealias Advance = @convention(c) (CFTypeRef) -> Bool
        typealias Tags = @convention(c) (CFTypeRef) -> UInt64
        guard let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
              let a = dlsym(lib, "SLSWindowIsOrderedIn"), let b = dlsym(lib, "SLSWindowQueryWindows"), let c = dlsym(lib, "SLSWindowQueryResultCopyWindows"),
              let d = dlsym(lib, "SLSWindowIteratorAdvance"), let e = dlsym(lib, "SLSWindowIteratorGetTags") else { return nil }
        let orderedIn = unsafeBitCast(a, to: OrderedIn.self), query = unsafeBitCast(b, to: Query.self), copy = unsafeBitCast(c, to: Copy.self)
        let advance = unsafeBitCast(d, to: Advance.self), tags = unsafeBitCast(e, to: Tags.self)
        let minimised: UInt64 = 1 << 60
        return { id in
            let connection = CGSMainConnectionID()
            var on: UInt8 = 1
            guard orderedIn(connection, UInt32(id), &on) == 0, on == 0,
                  let result = query(connection, [NSNumber(value: id)] as CFArray, 1)?.takeRetainedValue(),
                  let windows = copy(result)?.takeRetainedValue(), advance(windows) else { return false }
            return tags(windows) & minimised == 0
        }
    }()
    static func isHidden(_ window: Int) -> Bool { hiddenTest?(window) ?? false }

    /// Normal windows of normal apps, front to back, on every desktop.
    static func windows() -> [Win] {
        // Asked for by process: the workspace's own list lags behind when an app has just been launched.
        var apps: [pid_t: NSRunningApplication?] = [:]
        func app(_ pid: pid_t) -> NSRunningApplication? {
            if let known = apps[pid] { return known }
            let found = NSRunningApplication(processIdentifier: pid).flatMap { $0.activationPolicy == .regular && !$0.isHidden ? $0 : nil }
            apps[pid] = .some(found)
            return found
        }
        // The window server only gives titles with Screen Recording, which this app never asks for. Accessibility,
        // needed anyway, gives those of the windows in view. ENTORNOS_NO_TITLES tries that case from a terminal.
        let serverTitles = ProcessInfo.processInfo.environment["ENTORNOS_NO_TITLES"] == nil
        var titles: [pid_t: [Int: String]] = [:]
        func fullTitle(_ pid: pid_t, _ id: Int) -> String? {
            guard AXIsProcessTrusted() else { return nil }
            if titles[pid] == nil { titles[pid] = elements(of: pid).compactMapValues(title) }
            return titles[pid]?[id]
        }
        let desktops = Set(spaces().filter(\.isDesktop).map(\.id))
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(), let app = app(pid),
                  let bundle = app.bundleIdentifier, bundle != Bundle.main.bundleIdentifier, bundle != "com.jordipamies.entornos",
                  let id = w[kCGWindowNumber as String] as? Int, let bounds = w[kCGWindowBounds as String],
                  let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary), frame.width >= 200, frame.height >= 150,
                  let space = space(of: id), desktops.contains(space), !isHidden(id) else { return nil }
            let title = serverTitles ? (w[kCGWindowName as String] as? String).flatMap { $0.isEmpty ? nil : $0 } : nil
            let full = title == nil || Contents.isBrowser(bundle) ? fullTitle(pid, id) : nil
            return Win(id: id, pid: pid, bundleID: bundle, app: app.localizedName ?? bundle, frame: frame, space: space, title: title ?? full, fullTitle: full)
        }
    }

    // MARK: accessibility

    /// The windows of an app by their window number. Apps only list the windows of the desktops in view.
    static func elements(of pid: pid_t) -> [Int: AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 2)
        var value: CFTypeRef?, out: [Int: AXUIElement] = [:]
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success, let list = value as? [AXUIElement] else { return out }
        for e in list {
            var id: CGWindowID = 0
            if _AXUIElementGetWindow(e, &id) == .success, id != 0, out[Int(id)] == nil { out[Int(id)] = e }
        }
        return out
    }

    static func element(for window: Int, pid: pid_t) -> AXUIElement? { elements(of: pid)[window] }

    static func title(_ e: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXTitleAttribute as CFString, &value) == .success, let t = value as? String, !t.isEmpty else { return nil }
        return t
    }

    static func move(_ e: AXUIElement, to point: CGPoint) {
        var p = point
        AXUIElementSetAttributeValue(e, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
    }

    static func setFrame(_ e: AXUIElement, _ r: CGRect) {
        var s = r.size
        move(e, to: r.origin)
        AXUIElementSetAttributeValue(e, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &s)!)
        move(e, to: r.origin)   // a window that was too big for the old size may have been pushed
    }

    static func unminimize(_ e: AXUIElement) { AXUIElementSetAttributeValue(e, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
    static func raise(_ e: AXUIElement) { AXUIElementPerformAction(e, kAXRaiseAction as CFString) }

    /// The window a click at that point would reach: the first one from the front, below the Dock and the menu bar.
    static func topWindow(at p: CGPoint) -> Int? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in list {
            guard let layer = w[kCGWindowLayer as String] as? Int, layer >= 0, layer < 20, let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b), r.contains(p), (w[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { continue }
            return w[kCGWindowNumber as String] as? Int
        }
        return nil
    }

    // MARK: changing desktop

    struct Shortcut { var key: CGKeyCode; var flags: CGEventFlags }

    /// "Move left/right a space" from the user's keyboard settings; nil when it is switched off.
    static func shortcut(right: Bool) -> Shortcut? {
        let usual = Shortcut(key: right ? 124 : 123, flags: [.maskControl, .maskSecondaryFn, .maskNumericPad])
        let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys")
        guard let entry = all?[right ? "81" : "79"] as? [String: Any] else { return usual }
        if let on = entry["enabled"] as? NSNumber, !on.boolValue { return nil }
        guard let p = (entry["value"] as? [String: Any])?["parameters"] as? [Int], p.count == 3, p[1] != 65535 else { return usual }
        return Shortcut(key: CGKeyCode(p[1]), flags: CGEventFlags(rawValue: UInt64(p[2])))
    }

    static func press(_ s: Shortcut) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: s.key, keyDown: down) else { return }
            e.flags = s.flags
            e.post(tap: .cghidEventTap)
            usleep(30_000)
        }
        release()
    }

    /// Lets go of the modifier keys. The system takes the Control of a posted shortcut as a key held down, and
    /// from then on every click is a Control-click: checked on macOS 26.6, where it stayed so until cleared.
    static func release() {
        guard let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: 59, keyDown: false) else { return }
        e.type = .flagsChanged
        e.flags = []
        e.post(tap: .cghidEventTap)
        usleep(20_000)
    }

    static func mouse(_ type: CGEventType, _ p: CGPoint, delta: CGPoint = .zero) {
        guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.x))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.y))
        e.post(tap: .cghidEventTap)
    }

    /// Brings a desktop into view on its display. False when it could not.
    static func show(_ target: Int, holding: Bool = false, cancelled: () -> Bool = { false }) -> Bool {
        for _ in 0..<24 {
            if cancelled() { return false }
            let all = spaces()
            guard let goal = all.first(where: { $0.id == target }),
                  let now = all.first(where: { $0.display == goal.display && $0.isCurrent }) else { return false }
            if now.id == target { return true }
            guard let keys = shortcut(right: goal.position > now.position) else { return false }
            if !holding, let bounds = bounds(of: goal.display) {
                let centre = CGPoint(x: bounds.midX, y: bounds.midY)
                CGWarpMouseCursorPosition(centre)
                mouse(.mouseMoved, centre)
                usleep(30_000)
            }
            let start = Date()
            press(keys)
            // The change shows when the slide ends, some 0.6 s later, and a press right after it is obeyed:
            // measured on macOS 26.6, where six steps in a row never missed with no wait at all.
            let until = Date().addingTimeInterval(1.5)
            while Date() < until, spaces().first(where: { $0.display == goal.display && $0.isCurrent })?.id == now.id { usleep(20_000) }
            usleep(50_000)
            Engine.watch?.add("change of desktop", Date().timeIntervalSince(start))
        }
        return false
    }

    static func bounds(of display: String) -> CGRect? { displayID(of: display).map(CGDisplayBounds) }

    static func displayID(of display: String) -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first {
            CGDisplayCreateUUIDFromDisplayID($0).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String == display } ?? false
        }
    }
}
