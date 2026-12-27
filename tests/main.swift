// Checks the logic that needs no display: which tab is in use, and how a layout adapts to other monitors.
// Run with scripts/test.sh
import AppKit

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok   " : "FAIL ", what); if !ok { failures += 1 } }
func screen(_ id: String, _ kind: ScreenKind, _ w: CGFloat = 1920, _ h: CGFloat = 1080, desktops: Int = 3, main: Bool = false) -> Screen {
    Screen(id: id, name: id, kind: kind, frame: CGRect(x: 0, y: 0, width: w, height: h), desktops: desktops, isMain: main)
}
let big = screen("BIG", .external, main: true), side = screen("SIDE", .external, desktops: 4), mac = screen("MAC", .builtin, 1352, 878)
let pad = screen("PAD", .ipad, 1194, 834, desktops: 2), office = screen("OFFICE", .external, main: true), room = screen("ROOM", .external)
let anyMonitor = Slot(id: "any-1", name: "Work", kind: .external, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), desktops: 3, isMain: true)
let full = Setup(name: "full", slots: [big, side, mac, pad].map(Slot.init)), noSide = Setup(name: "noSide", slots: [big, mac, pad].map(Slot.init))
let work = Setup(name: "work", slots: [anyMonitor, Slot(mac)])
let all = [full, noSide, work]
func name(_ s: [Screen]) -> String? { Matcher.find(s, in: all)?.setup.name }

check(name([big, side, mac, pad]) == "full", "all displays → full")
check(name([pad, mac, side, big]) == "full", "the order does not matter")
check(name([big, mac, pad]) == "noSide", "without the side monitor")
check(name([big, side, mac]) == "full", "full without the iPad is still full")
check(name([big, mac]) == "noSide", "noSide without the iPad is still noSide")
check(name([mac, office]) == "work" && name([mac, room]) == "work", "any unknown monitor → work")
check(name([mac, side]) == nil, "a home monitor is never the work one")
check(name([mac]) == nil && name([mac, office, room]) == nil && name([]) == nil, "other combinations match nothing")
check(Matcher.find([big, mac], in: all)?.missing.map(\.id) == ["ipad"], "the missing iPad is reported")
func used(_ s: Setup, _ on: [Screen]) -> [String: String]? { Matcher.use(s, on, in: all)?.screens.mapValues(\.id) }
check(used(noSide, [big, side, mac, pad]) == ["BIG": "BIG", "builtin": "MAC", "ipad": "PAD"], "picked by hand, noSide leaves the side monitor alone")
check(used(noSide, [side, mac]) == nil && used(full, [big, mac, pad]) == nil, "a setup with a monitor missing cannot be used")
check(used(work, [side, big, mac]) == ["any-1": "BIG", "builtin": "MAC"], "picked by hand, work takes the main monitor")
check(used(work, [big, office, mac])?["any-1"] == "OFFICE", "and prefers one that no setup knows")
check(used(work, [mac]) == nil, "work needs a monitor")

func w(_ n: String, _ s: String, _ d: Int, _ k: Place.Kind = .fill) -> WindowSpec { WindowSpec(bundleID: n, appName: n, slot: s, desktop: d, place: Place(k)) }
let layout = Layout(windows: [w("a", "SIDE", 1), w("b", "SIDE", 2), w("c", "SIDE", 3), w("d", "SIDE", 4), w("e", "BIG", 2, .left), w("f", "builtin", 2), w("g", "ipad", 1), w("h", "ipad", 2)],
                    visible: ["SIDE": 4, "BIG": 2])
let less = Planner.adapt(layout, from: full.slots, to: noSide.slots)
func at(_ l: Layout, _ n: String) -> String { l.windows.first { $0.appName == n }.map { "\($0.slot)\($0.desktop)" } ?? "-" }
check(less.windows.count == 8, "no window is lost without the side monitor")
check(at(less, "e") == "BIG2" && at(less, "f") == "builtin2" && at(less, "g") == "ipad1", "what keeps its display does not move")
check(Set(["a", "b", "c", "d"].map { at(less, $0) }) == ["BIG1", "BIG3", "builtin1", "builtin3"], "the rest take the empty desktops")
check(less.visible == ["BIG": 2], "a display that is gone leaves no desktop to show")
let office2 = Planner.adapt(layout, from: full.slots, to: work.slots)
check(office2.windows.count == 8 && at(office2, "e") == "any-12", "at work the main window goes to the main monitor")
check(Set(office2.windows.map { "\($0.slot)#\($0.desktop)" }).count == 8, "with fewer desktops than windows, new desktops instead of piles")
check(office2.desktops != nil && office2.windows.allSatisfy { $0.desktop <= office2.desktops![$0.slot] ?? 0 }, "every display gets the desktops its windows need")
var counted = layout; counted.desktops = ["BIG": 3, "SIDE": 4, "builtin": 3, "ipad": 2]
let onePad = [big, mac].map(Slot.init) + [Slot(screen("PAD", .ipad, 1194, 834, desktops: 1))]
let less2 = Planner.adapt(counted, from: full.slots, to: onePad)
check(at(less2, "h") == "ipad2" && less2.desktops?["ipad"] == 2, "an iPad with one desktop still gets its two windows on two desktops")
check(Set(less2.windows.map { "\($0.slot)#\($0.desktop)" }).count == 8 && less2.windows.allSatisfy { $0.desktop <= less2.desktops![$0.slot]! }, "and nothing is piled up elsewhere")
let alone = Planner.adapt(counted, from: full.slots, to: [Slot(mac)])
check(alone.windows.count == 8 && Set(alone.windows.map(\.desktop)).count == 8 && at(alone, "f") == "builtin2", "on the Mac alone, every window gets a desktop of its own")

// The scene of OBS and the conversation of Claude.
let obsLog = "07:20:49.834: Switched to scene 'A'\n07:21:52.585: User switched to scene 'It's B (2)'\n07:22:00.000: ==== Recording Start ====\n"
check(Inside.scene(inLog: obsLog) == "It's B (2)" && Inside.scene(inLog: "nothing") == nil, "the scene is the last one in the log, with any name")
check(Inside.isLive(log: obsLog) && !Inside.isLive(log: obsLog + "07:23:00.000: ==== Recording Stop ====\n"), "recording is seen from start to stop")
check(Inside.isLive(log: "==== Virtual Camera Start =====") && !Inside.isLive(log: ""), "a virtual camera counts as live")
check(Inside.link(for: "https://claude.ai/epitaxy/local_ab-12")?.absoluteString == "claude://code/continue?session=local_ab-12", "a code session has its link")
check(Inside.link(for: "https://claude.ai/chat/ab-12")?.absoluteString == "claude://claude.ai/chat/ab-12", "a chat has its link")
check(["https://claude.ai/new", "https://claude.ai/epitaxy", "https://claude.ai/settings/x", "https://evil.com/chat/a", "https://claude.ai/chat/a?q=x&b", "https://claude.ai/chat/a%26b", "claude://code/new?q=x"].filter { Inside.link(for: $0) != nil }
      == ["https://claude.ai/chat/a?q=x&b"] && Inside.link(for: "https://claude.ai/chat/a?q=x&b")?.query == nil, "nothing else is opened, and no text travels with it")

// Desktops to add and to close.
check(Desktops.plan(configured: 2, highestUsed: 2, now: 1) == (1, 0), "one missing is added")
check(Desktops.plan(configured: 2, highestUsed: 1, now: 5) == (0, 3), "the spare ones are closed")
check(Desktops.plan(configured: 3, highestUsed: 2, now: 3) == (0, 0), "the exact number is left alone")
check(Desktops.plan(configured: nil, highestUsed: 2, now: 5) == (0, 0) && Desktops.plan(configured: nil, highestUsed: 4, now: 2) == (2, 0), "with no recorded number nothing is closed, but what is missing is added")
check(Desktops.plan(configured: 1, highestUsed: 3, now: 4) == (0, 1), "a desktop with windows of the environment is never closed")
check(Desktops.plan(configured: 40, highestUsed: 1, now: 3) == (13, 0), "never more than macOS allows")
let before02 = #"{"version":1,"setups":[],"environments":[{"id":"e","name":"x","layouts":{"s":{"windows":[],"visible":{"a":2}}}}]}"#
let old02 = Disk.read(Data(before02.utf8)) { _ in false }
check(old02.problem == nil && old02.library.environments.first?.layouts["s"]?.desktops == ["a": 2] && old02.library.environments.first?.layouts["s"]?.visible == ["a": 2], "a file saved before desktops were counted still reads")

// An environment is what was recorded: the desktops and apps that are open now never change it.
func saved(_ l: Layout, tab: Setup) -> Layout {
    let data = try! JSONEncoder().encode(Library(setups: [tab], environments: [WorkEnvironment(name: "x", layouts: [tab.id: l])]))
    return Disk.read(data) { _ in false }.library.environments[0].layouts[tab.id]!
}
let old = saved(layout, tab: full)
check(old.desktops == ["BIG": 3, "SIDE": 4, "builtin": 3, "ipad": 2], "an old recording gets the desktops its tab was saved with")
check(saved(old, tab: full) == old && old.windows == layout.windows && old.apps == nil, "and nothing else in it changes, however often it is read")
var grown = full; for i in grown.slots.indices { grown.slots[i].desktops = 9 }
check(saved(counted, tab: grown).desktops == counted.desktops, "a recording with its desktops keeps them, whatever the tab says")
check(counted.count("BIG") == 3 && counted.count("SIDE") == 4 && Layout(windows: [w("a", "X", 5)]).count("X") == 5 && Layout().count("X") == 1, "the desktops of a display come from the layout alone")
for now in [1, 3, 4, 9] { let p = Desktops.plan(configured: counted.count("BIG"), highestUsed: counted.highest("BIG"), now: now); check(now + p.add - p.close == 3, "from \(now) desktops open, opening leaves the 3 recorded") }
var withApps = counted; withApps.apps = ["z", "a"]
check(counted.recorded("BIG") == 3 && counted.recorded("OTHER") == nil && layout.recorded("BIG") == nil, "a display with no desktops recorded has no number to go back to")
var partial = counted; partial.desktops?["ipad"] = nil
check(saved(partial, tab: full).desktops == counted.desktops, "a display that was not connected when recording gets the desktops of its tab")
check(Planner.adapt(Layout(windows: [w("a", "BIG", 1)], desktops: ["BIG": 1]), from: full.slots, to: work.slots).desktops == ["any-1": 3, "builtin": 3], "a display the layout does not know starts with the desktops of its slot")
check(Layout().keeps == nil && layout.keeps == nil, "a layout that does not know its apps closes none")
check(withApps.keeps == ["a", "b", "c", "d", "e", "f", "g", "h", "z"], "the apps of a layout are the ones recorded and the ones with windows")
check(Engine.isStranger("other", keeping: withApps.keeps!) && !Engine.isStranger("z", keeping: withApps.keeps!) && !Engine.isStranger("a", keeping: withApps.keeps!), "only an app that is not in the layout is closed")
check(!Engine.isStranger(Contents.finder, keeping: []) && !Engine.isStranger("com.jordipamies.entornos", keeping: []), "never the Finder, nor this app")
check(Planner.adapt(withApps, from: full.slots, to: noSide.slots).apps == ["z", "a"] && Planner.adapt(layout, from: full.slots, to: noSide.slots).apps == nil, "on other monitors the apps are the same")
check(String(decoding: try! JSONEncoder().encode(withApps), as: UTF8.self).contains("\"apps\""), "the apps are saved with the layout")
check(Planner.adapt(layout, from: full.slots, to: full.slots).windows.count == 8, "same monitors, same windows")

let area = CGRect(x: -3114, y: 0, width: 1920, height: 1080)
for k in [Place.Kind.fill, .left, .right] { check(Place(window: Place(k).frame(on: area, menuBar: 30), screen: area, menuBar: 30).kind == k, "\(k) is recognised") }
let odd = CGRect(x: -2900, y: 150, width: 1000, height: 700)
check(Place(window: odd, screen: area, menuBar: 30).frame(on: area, menuBar: 30) == odd, "any other rectangle comes back exactly")

// Which page belongs to which browser window, when the two lists come from different places.
func win(_ id: Int, _ title: String?, _ full: String? = nil) -> Win {
    Win(id: id, pid: 1, bundleID: "com.google.Chrome", app: "Google Chrome", frame: .zero, space: 1, title: title, fullTitle: full)
}
let pages = [Content(id: 901, title: "Google", urls: ["g"], folder: nil), Content(id: 902, title: "Google Calendar - December", urls: ["c"], folder: nil)]
let byServer = Engine.pair([win(1, "Google Calendar - December"), win(2, "Google")], pages)
check(byServer[1]?.urls == ["c"] && byServer[2]?.urls == ["g"], "pages pair by the window's title")
let byApp = Engine.pair([win(1, "Google Calendar - December - Google Chrome - Ana (Work)", "Google Calendar - December - Google Chrome - Ana (Work)"),
                         win(2, "Google - Google Chrome - Ana", "Google - Google Chrome - Ana")], pages)
check(byApp[1]?.urls == ["c"] && byApp[2]?.urls == ["g"], "and by the title the app gives, which adds browser and profile")
let untitled = Engine.pair([win(1, nil), win(2, nil)], pages)
check(untitled[1]?.urls == ["g"] && untitled[2]?.urls == ["c"], "with no titles, by order")
check(Engine.pair([win(7, nil)], [Content(id: 7, title: "x", urls: [], folder: "/tmp/")])[7]?.folder == "/tmp/", "Finder windows pair by number")
check(Engine.pair([win(1, "Other")], pages).isEmpty, "a window with another title gets no page")
let same = CGRect(x: 0, y: 30, width: 1920, height: 1050), other = CGRect(x: 0, y: 30, width: 960, height: 1050)
func page(_ id: Int, _ u: String, _ f: CGRect) -> Content { Content(id: id, title: u, urls: [u], folder: nil, frame: f) }
func bare(_ id: Int, _ f: CGRect) -> Win { Win(id: id, pid: 1, bundleID: "com.google.Chrome", app: "Google Chrome", frame: f, space: 1, title: nil, fullTitle: nil) }
let byFrame = Engine.pair([bare(1, same), bare(2, other)], [page(901, "a", other), page(902, "b", same)])
check(byFrame[1]?.urls == ["b"] && byFrame[2]?.urls == ["a"], "with no titles, pages pair by the window's frame")
var asked = 0
let twins = Engine.pair([bare(1, same), bare(2, same)], [page(901, "a", same), page(902, "b", same)]) { c, among in asked += 1; return c.id == 901 ? 2 : among.first?.id }
check(twins[2]?.urls == ["a"] && twins[1]?.urls == ["b"] && asked == 1, "windows with the same frame are told apart by asking, once")
let people = [BrowserProfile(id: "P1", name: "Work"), BrowserProfile(id: "P2", name: "(Personal)"), BrowserProfile(id: "P3", name: "Home")]
func prof(_ t: String) -> String? { Contents.profile(bundle: "com.google.Chrome", app: "Google Chrome", title: t, among: people) }
check(prof("Mail - Google Chrome - Ana (Work)") == "P1" && prof("A - B - Google Chrome - Ana ((Personal))") == "P2" && prof("X - Google Chrome - Home") == "P3",
      "the browser profile is read from the end of the title")
check(prof("Mail - Google Chrome") == nil && prof("Mail - Google Chrome - Someone else") == nil, "and no profile is made up")
let garbage = Data("{ not json".utf8)
let aside = Disk.read(garbage) { _ in true }, stuck = Disk.read(garbage) { _ in false }
check(aside.problem != nil && aside.writable && aside.library.setups.isEmpty, "an unreadable file is set aside and said so")
check(stuck.problem != nil && !stuck.writable, "and if it cannot be set aside, nothing is written over it")
let newer = Disk.read(Data(#"{"version":99,"setups":[],"environments":[]}"#.utf8)) { _ in true }
check(newer.problem != nil && !newer.writable, "a file from a newer version is not written over")
let zero = Disk.read(Data(#"{"version":1,"environments":[],"setups":[{"id":"s","name":"S","slots":[{"id":"builtin","name":"Mac","kind":"builtin","x":0,"y":0,"w":100,"h":100,"desktops":0,"isMain":true}]}]}"#.utf8)) { _ in true }
check(zero.problem == nil && zero.library.setups.first?.slots.first?.desktops == 1, "a display never has zero desktops")
check(Contents.isWeb("https://example.com/") && Contents.isWeb("about:blank") && !Contents.isWeb("--load-extension=/x") && !Contents.isWeb("-g"),
      "only addresses travel to the browser, never options")

let library = Library(setups: all, environments: [WorkEnvironment(name: "x", layouts: [full.id: layout])])
let back = try! JSONDecoder().decode(Library.self, from: JSONEncoder().encode(library))
check(back.setups == library.setups && back.environments == library.environments, "what is saved reads back the same")

// The window opens whole, also on a display with negative coordinates.
let laptop = CGRect(x: -1272, y: -878, width: 1352, height: 849)
func whole(_ o: CGPoint, _ s: CGSize) -> Bool { laptop.contains(CGRect(origin: Fit.origin(o, s, in: laptop), size: s)) }
check(whole(CGPoint(x: -596, y: -900), CGSize(width: 1011, height: 470)) && whole(CGPoint(x: -3000, y: 500), CGSize(width: 1011, height: 470)), "a window half outside comes back whole")
check(Fit.origin(CGPoint(x: -1100, y: -700), CGSize(width: 1011, height: 470), in: laptop) == CGPoint(x: -1100, y: -700), "a whole window is not moved")
check(Fit.origin(.zero, CGSize(width: 2000, height: 1000), in: laptop) == CGPoint(x: -1272, y: -1029), "a window too big keeps its top left corner in view")

// Passing by several desktops of a display takes the shortest way.
check(Engine.sweep([0, 1, 2], from: 3) == [2, 1, 0] && Engine.sweep([1, 3], from: 0) == [1, 3], "from one end, straight to the other")
check(Engine.sweep([0, 3], from: 1) == [0, 3] && Engine.sweep([0, 3], from: 2) == [3, 0], "from the middle, the nearest end first")
check(Engine.sweep([2, 2], from: 2) == [2] && Engine.sweep([], from: 1).isEmpty, "one desktop is one visit, none is none")

// The permission helper goes under the window of System Settings, on its display.
let two = [(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), visible: CGRect(x: 0, y: 0, width: 1920, height: 1050)),
           (frame: CGRect(x: -1272, y: -878, width: 1352, height: 878), visible: CGRect(x: -1272, y: -878, width: 1352, height: 849))]
let helper = CGSize(width: 400, height: 150)
check(Fit.origin(under: CGRect(x: 500, y: 100, width: 900, height: 700), size: helper, screens: two) == CGPoint(x: 750, y: 120), "the helper sits centred under System Settings")
check(Fit.origin(under: CGRect(x: 500, y: 100, width: 900, height: 950), size: helper, screens: two) == CGPoint(x: 750, y: 44), "with no room below it goes over the bottom edge")
check(two[1].visible.contains(CGRect(origin: Fit.origin(under: CGRect(x: -1200, y: 1130, width: 900, height: 800), size: helper, screens: two), size: helper)), "on another display it stays whole on that display")

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
