// Entornos — opens a named set of apps with every window on its display and desktop.
//
// A click on the Dock icon shows the picker. Closing it quits: nothing stays running.
//
// Development helpers:
//   Entornos --screens            prints the connected displays and quits.
//   Entornos --snapshot out.png   draws the picker with made-up displays into a PNG and quits.
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private let snapshotPath: String?
    private let model: ScreenModel

    init(snapshotPath: String?) {
        self.snapshotPath = snapshotPath
        model = ScreenModel(fixed: snapshotPath == nil ? nil : [
            Screen(id: "A", name: "Monitor", frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), desktops: 3, isMain: true),
            Screen(id: "B", name: "MacBook", frame: CGRect(x: 1920, y: 0, width: 1352, height: 878), desktops: 2, isMain: false),
        ])
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Entornos"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.moveToActiveSpace]
        window.contentViewController = NSHostingController(rootView: PickerView(model: model))
        if let snapshotPath { return snapshot(to: snapshotPath) }
        show()
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return false }
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { snapshotPath == nil }

    /// Centred on the display that holds the pointer, i.e. where the Dock was clicked.
    private func show() {
        model.refresh()
        window.layoutIfNeeded()
        let mouse = NSEvent.mouseLocation
        let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        window.setFrameOrigin(NSPoint(x: area.midX - window.frame.width / 2, y: area.midY - window.frame.height / 2))
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func snapshot(to path: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            if let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                window.appearance = NSAppearance(named: .aqua)
                view.wantsLayer = true
                view.layer?.backgroundColor = NSColor.white.cgColor
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
        }
    }

    private func buildMenu() {
        let app = NSMenu()
        app.addItem(withTitle: "Acerca de Entornos", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Cerrar ventana", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: "Salir de Entornos", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let bar = NSMenu(), item = NSMenuItem()
        item.submenu = app
        bar.addItem(item)
        NSApp.mainMenu = bar
    }
}

let arguments = CommandLine.arguments
let app = NSApplication.shared
if arguments.contains("--screens") {
    let screens = Screens.connected()
    for s in screens {
        print("\(s.name)\t\(Int(s.frame.width))x\(Int(s.frame.height))\t\(s.desktops.map(String.init) ?? "?") desktops\(s.isMain ? "\tmain" : "")")
    }
    exit(0)
}
var snapshotPath: String?
if let i = arguments.firstIndex(of: "--snapshot"), i + 1 < arguments.count { snapshotPath = arguments[i + 1] }
let delegate = AppDelegate(snapshotPath: snapshotPath)
app.delegate = delegate
app.setActivationPolicy(snapshotPath == nil ? .regular : .prohibited)
app.run()
