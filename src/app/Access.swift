// The helper that sits under System Settings while the Accessibility permission is given: macOS lets no app
// add itself to that list, so it offers the app as a tile to drag in, and leaves when the permission arrives.
import AppKit
import SwiftUI

final class AccessGuide {
    static let pane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    private static let settings = "com.apple.systempreferences"
    private var panel: NSPanel?
    private var timer: Timer?
    private var seen = false            // System Settings has shown its window
    private var started = Date()
    private var keep = false            // for trying it out: stays although the permission is there
    private var done: (Bool) -> Void = { _ in }

    /// Opens the list in System Settings and stays under it. `done` gets true once the permission is given,
    /// false when the helper or System Settings is closed first.
    func show(keep: Bool = false, done: @escaping (Bool) -> Void) {
        guard panel == nil else { NSWorkspace.shared.open(AccessGuide.pane); return }
        self.keep = keep; self.done = done
        seen = false; started = Date()
        let view = NSHostingView(rootView: AccessGuideView(close: { [weak self] in self?.finish(false) }))
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = view
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.level = .floating; p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel = p
        NSWorkspace.shared.open(AccessGuide.pane)
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)       // also while the tile is being dragged
        timer = t
    }

    private func tick() {
        guard let panel else { return }
        if !keep, AXIsProcessTrusted() { return finish(true) }
        if let window = AccessGuide.settingsWindow() {
            seen = true
            let origin = Fit.origin(under: window, size: panel.frame.size)
            if origin != panel.frame.origin { panel.setFrameOrigin(origin) }
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if seen {
            // Closed: System Settings quits with its window. On another desktop: wait for it out of view.
            if NSRunningApplication.runningApplications(withBundleIdentifier: AccessGuide.settings).isEmpty { finish(false) } else { panel.orderOut(nil) }
        } else if Date().timeIntervalSince(started) > 4, !panel.isVisible, let area = NSScreen.screens.first?.visibleFrame {
            // System Settings did not come: the helper shows anyway, with its own way in.
            panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.minY + 80))
            panel.orderFrontRegardless()
        }
    }

    private func finish(_ granted: Bool) {
        timer?.invalidate(); timer = nil
        panel?.close(); panel = nil
        done(granted)
    }

    /// The window of System Settings in view, y down. Its position needs no permission.
    private static func settingsWindow() -> CGRect? { settingsWindows().max { $0.width * $0.height < $1.width * $1.height } }

    /// The windows of System Settings in view: its own and, when there is one, the panel over it.
    static func settingsWindows() -> [CGRect] {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: settings).first?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0 }
            .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
            .filter { $0.width > 300 && $0.height > 200 }
    }
}

struct AccessGuideView: View {
    var close: () -> Void = {}
    private let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Entornos"

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text(name).font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 12)
                Image(systemName: "circle.grid.2x3.fill").font(.system(size: 11)).foregroundStyle(.secondary).rotationEffect(.degrees(90))
            }
            .padding(.horizontal, 12).frame(width: 250, height: 46)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.18)))
            .overlay(DragSource())
            .help("Arrástrala a la lista de Accesibilidad")
            Text("Arrastra \(name) a la lista de arriba").font(.system(size: 15, weight: .semibold))
            Text("Con el permiso de Accesibilidad puede llevar cada ventana a su sitio.").font(.system(size: 12)).foregroundStyle(.secondary)
            Text("¿Ya estaba en la lista? Quítala con «−» y arrástrala otra vez.").font(.system(size: 11)).foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .padding(EdgeInsets(top: 16, leading: 28, bottom: 16, trailing: 28))
        .background(Glass(material: .hudWindow))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.primary.opacity(0.12)))
        .overlay(alignment: .topTrailing) {
            Button(action: close) { Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(.secondary) }
                .buttonStyle(.plain).padding(8).accessibilityLabel("Cerrar")
        }
        .fixedSize()
    }
}

/// Dragging the tile carries the app itself, as dragging it from the Finder would.
private struct DragSource: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Source() }
    func updateNSView(_ v: NSView, context: Context) {}

    final class Source: NSView, NSDraggingSource {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func mouseDragged(with event: NSEvent) {
            let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
            let p = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(NSRect(x: p.x - 28, y: p.y - 28, width: 56, height: 56), contents: NSApp.applicationIconImage)
            beginDraggingSession(with: [item], event: event, source: self)
        }
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? [.copy, .link, .generic] : []
        }
    }
}
