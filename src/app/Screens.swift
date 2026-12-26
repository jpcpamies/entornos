// Which displays are connected right now, and how many desktops each one has.
import AppKit

enum ScreenKind: String, Codable { case builtin, ipad, external }

struct Screen: Identifiable, Equatable {
    let id: String          // display UUID: the same physical display keeps it between restarts
    let name: String
    let kind: ScreenKind
    let frame: CGRect       // global coordinates with y down, as the window server uses
    let desktops: Int
    let isMain: Bool
}

enum Screens {
    static func connected() -> [Screen] {
        let spaces = WindowServer.spaces()
        return NSScreen.screens.enumerated().compactMap { index, screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return nil }
            let id = CFUUIDCreateString(nil, uuid) as String
            let raw = screen.localizedName
            let kind: ScreenKind = CGDisplayIsBuiltin(number) != 0 ? .builtin : raw.localizedCaseInsensitiveContains("sidecar") ? .ipad : .external
            let name = kind == .builtin ? "MacBook" : kind == .ipad ? "iPad" : raw
            return Screen(id: id, name: name, kind: kind, frame: CGDisplayBounds(number),
                          desktops: max(1, spaces.filter { $0.display == id && $0.isDesktop }.count), isMain: index == 0)
        }
    }
}

enum Fit {
    /// The nearest origin that keeps a window whole inside an area; a window too big for it keeps its top left corner in view.
    static func origin(_ o: CGPoint, _ size: CGSize, in area: CGRect) -> CGPoint {
        CGPoint(x: max(area.minX, min(o.x, area.maxX - size.width)),
                y: min(area.maxY - size.height, max(o.y, area.minY)))
    }

    /// Where a helper goes to sit centred just under another app's window (given y down; the answer is y up),
    /// or over its bottom edge when there is no room below.
    static func origin(under window: CGRect, size: CGSize,
                       screens: [(frame: CGRect, visible: CGRect)] = NSScreen.screens.map { ($0.frame, $0.visibleFrame) }) -> CGPoint {
        guard let main = screens.first else { return .zero }
        let flipped = CGRect(x: window.minX, y: main.frame.height - window.maxY, width: window.width, height: window.height)
        let area = (screens.first { $0.frame.contains(CGPoint(x: flipped.midX, y: flipped.midY)) } ?? main).visible
        var o = CGPoint(x: flipped.midX - size.width / 2, y: flipped.minY - size.height - 10)
        if o.y < area.minY { o.y = flipped.minY + 14 }
        return origin(o, size, in: area)
    }
}
