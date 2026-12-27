// The way to the panel of System Settings where the displays are dragged into place.
import AppKit

enum Arrangement {
    private static let pane = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension?arrangementSection")!
    private static var timer: Timer?

    /// The link takes a closed System Settings, or one on another pane, only as far as Displays. Sent again once
    /// Displays is in view, it opens the arrangement, which counts as a second window. With a single display there
    /// is none, so it tries a few times and stays in Displays.
    static func show(done: @escaping (Bool) -> Void = { _ in }) {
        timer?.invalidate()
        NSWorkspace.shared.open(pane)
        let started = Date()
        var sent = started, times = 1
        let t = Timer(timeInterval: 0.2, repeats: true) { t in
            let windows = AccessGuide.settingsWindows().count
            if windows > 1 || times == 4 && Date().timeIntervalSince(sent) > 1.5 || Date().timeIntervalSince(started) > 10 {
                t.invalidate()
                return done(windows > 1)
            }
            guard windows == 1, times < 4, Date().timeIntervalSince(sent) > 1.2 else { return }
            sent = Date(); times += 1
            NSWorkspace.shared.open(pane)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
