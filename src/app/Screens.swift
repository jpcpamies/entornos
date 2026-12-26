// Which displays are connected right now, and how many desktops each one has.
import AppKit

// Private, read-only window server calls: macOS has no public way to list desktops.
@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> UInt32
@_silgen_name("CGSCopyManagedDisplaySpaces") private func CGSCopyManagedDisplaySpaces(_ connection: UInt32) -> CFArray?

struct Screen: Identifiable, Equatable {
    let id: String          // display UUID: the same physical display keeps it between restarts
    let name: String
    let frame: CGRect       // AppKit coordinates (y up)
    let desktops: Int?      // nil when macOS does not say
    let isMain: Bool
}

enum Screens {
    static func connected() -> [Screen] {
        let desktops = desktopCounts()
        return NSScreen.screens.enumerated().compactMap { index, screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return nil }
            let id = CFUUIDCreateString(nil, uuid) as String
            return Screen(id: id, name: shortName(screen.localizedName, builtin: CGDisplayIsBuiltin(number) != 0),
                          frame: screen.frame, desktops: desktops[id], isMain: index == 0)
        }
    }

    /// Identifies a combination of displays whatever their order: a layout is saved for each one.
    static func key(_ screens: [Screen]) -> String { screens.map(\.id).sorted().joined(separator: "+") }

    private static func shortName(_ name: String, builtin: Bool) -> String {
        if builtin { return "MacBook" }
        if name.localizedCaseInsensitiveContains("sidecar") { return "iPad" }
        return name
    }

    private static func desktopCounts() -> [String: Int] {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else { return [:] }
        var counts: [String: Int] = [:]
        for display in displays {
            guard let id = display["Display Identifier"] as? String, let spaces = display["Spaces"] as? [[String: Any]] else { continue }
            counts[id] = spaces.filter { $0["type"] as? Int == 0 }.count   // 0 = desktop; 4 = a full-screen app
        }
        return counts
    }
}

/// Keeps the list up to date while the window is open.
final class ScreenModel: ObservableObject {
    @Published private(set) var screens: [Screen]
    private var observer: NSObjectProtocol?

    /// With `fixed`, shows that made-up list instead of reading the Mac (snapshots).
    init(fixed: [Screen]? = nil) {
        screens = fixed ?? Screens.connected()
        guard fixed == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                          object: nil, queue: .main) { [weak self] _ in self?.refresh() }
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func refresh() { if observer != nil { screens = Screens.connected() } }
}
