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
