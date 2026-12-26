// What is inside the windows that can be reopened: browser tabs, with their profile, and Finder folders.
import AppKit

struct Content { let id: Int; let title: String; let urls: [String]; let folder: String?; var frame: CGRect? = nil }

struct BrowserProfile: Identifiable, Equatable { let id: String; let name: String }    // id: its folder's name

enum Contents {
    /// Chromium browsers and where each keeps its profiles, inside Application Support.
    private static let chromium = ["com.google.Chrome": "Google/Chrome", "com.brave.Browser": "BraveSoftware/Brave-Browser", "com.microsoft.edgemac": "Microsoft Edge"]
    static let finder = "com.apple.finder"
    static func isBrowser(_ bundle: String) -> Bool { chromium[bundle] != nil }

    // MARK: profiles

    static func profiles(_ bundle: String) -> [BrowserProfile] {
        guard let folder = chromium[bundle] else { return [] }
        let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(folder + "/Local State")
        guard let data = try? Data(contentsOf: file), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cache = (root["profile"] as? [String: Any])?["info_cache"] as? [String: [String: Any]] else { return [] }
        return cache.compactMap { dir, info in (info["name"] as? String).map { BrowserProfile(id: dir, name: $0) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The profile of a browser window, read from the end of the title the app gives: "Page - Browser - Person (Profile)".
    static func profile(of w: Win) -> String? { w.fullTitle.flatMap { profile(bundle: w.bundleID, app: w.app, title: $0, among: profiles(w.bundleID)) } }

    static func profile(bundle: String, app: String, title: String, among all: [BrowserProfile]) -> String? {
        guard isBrowser(bundle), let mark = title.range(of: " - \(app) - ", options: .backwards) else { return nil }
        let label = String(title[mark.upperBound...])
        return all.filter { label == $0.name || label.hasSuffix("(\($0.name))") }.max { $0.name.count < $1.name.count }?.id
    }

    // MARK: reading

    /// Front to back, the same order the window server uses.
    static func read(_ bundle: String) -> [Content]? {
        let script: String
        if isBrowser(bundle) {
            script = """
            function run(a){const A=Application(a[0]);return JSON.stringify(A.windows().filter(w=>w.mode()!='incognito')
              .map(w=>{const b=w.bounds();return {id:String(w.id()),title:w.name(),urls:w.tabs.url(),frame:[b.x,b.y,b.width,b.height]}}))}
            """
        } else if bundle == finder {
            script = """
            function run(a){return JSON.stringify(Application(a[0]).finderWindows().map(w=>{let f=null;
              try{f=decodeURIComponent(w.target().url().replace(/^file:\\/\\//,''))}catch(e){}
              return {id:String(w.id()),title:w.name(),urls:[],folder:f}}))}
            """
        } else { return [] }
        guard let out = run(script, [bundle]), let list = try? JSONSerialization.jsonObject(with: Data(out.utf8)) as? [[String: Any]] else { return nil }
        return list.map {
            let f = ($0["frame"] as? [NSNumber])?.map(\.doubleValue)
            return Content(id: Int($0["id"] as? String ?? "") ?? 0, title: $0["title"] as? String ?? "", urls: $0["urls"] as? [String] ?? [],
                           folder: $0["folder"] as? String, frame: f.flatMap { $0.count == 4 ? CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) : nil })
        }
    }

    /// Moves a browser window sideways, by the number the browser gives it. See Engine.identify.
    static func move(_ bundle: String, window: Int, toX x: CGFloat) -> Bool {
        guard isBrowser(bundle) else { return false }
        return run("""
        function run(a){const w=Application(a[0]).windows().find(w=>String(w.id())==a[1]);if(!w)throw 0;
          const b=w.bounds();w.bounds={x:Number(a[2]),y:b.y,width:b.width,height:b.height};return 'ok'}
        """, [bundle, String(window), String(Int(x))]) != nil
    }

    // MARK: opening

    /// Opens a new window; the app must be running.
    static func open(_ bundle: String, urls: [String], folder: String?, profile: String?) -> Bool {
        let urls = urls.filter(isWeb)
        if isBrowser(bundle) {
            // A profile is only named when the browser has it: an unknown name would make it create one.
            if let profile, profiles(bundle).contains(where: { $0.id == profile }),
               let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                // A second launch hands the request to the browser that is running, and ends.
                return launch("/usr/bin/open", ["-g", "-n", "-a", app.path, "--args", "--profile-directory=\(profile)", "--new-window"] + urls) != nil
            }
            return run("""
            function run(a){const A=Application(a[0]);const w=A.Window().make();const u=a.slice(1);
              if(u.length)w.tabs[0].url=u[0];
              for(const x of u.slice(1))w.tabs.push(A.Tab({url:x}));
              if(u.length)w.activeTabIndex=1;return 'ok'}
            """, [bundle] + urls) != nil
        }
        if bundle == finder {
            // The window is made on its folder in one go: giving it the folder afterwards fails ("cannot access
            // the object", macOS 26.6) and leaves a stray window on the default place.
            return run("""
            function run(a){const F=Application(a[0]);
              if(a[1])F.make({new:'finderWindow',to:Path(a[1])});else F.FinderWindow().make();return 'ok'}
            """, [bundle, folder ?? ""]) != nil
        }
        return false
    }

    /// What a saved environment may open: an address, never something the browser could read as an option or run.
    static func isWeb(_ url: String) -> Bool {
        guard let scheme = URL(string: url)?.scheme?.lowercased() else { return false }
        return ["http", "https", "file", "about", "chrome"].contains(scheme)
    }

    /// JavaScript for Automation. Values travel as arguments, never inside the script.
    private static func run(_ script: String, _ arguments: [String]) -> String? { launch("/usr/bin/osascript", ["-l", "JavaScript", "-e", script] + arguments) }

    private static func launch(_ tool: String, _ arguments: [String]) -> String? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = arguments
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        // An app that does not answer, or a permission question nobody answers, must not hold the run for ever.
        DispatchQueue.global().asyncAfter(deadline: .now() + 45) { if p.isRunning { p.terminate() } }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }
}
