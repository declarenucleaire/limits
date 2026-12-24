// Limits: a menu bar app that shows Claude's session, week and Fable limits.
import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications
import WidgetKit

#if !SNAPSHOT
@main
#endif
enum Main {
    @MainActor static let delegate = AppDelegate()
    @MainActor static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
        app.run()
    }
}

// MARK: - State

enum Style: String, CaseIterable {
    case bars = "Bars", battery = "Battery", circles = "Circles", number = "Number"
    var isNumbers: Bool { self == .circles || self == .number } // the numbers are the icon, so they can't be off
}

enum Numbers: String, CaseIterable {
    case off = "Off", all = "All three", top = "Closest to its limit", session = "Session", week = "Week", fable = "Fable"
}

enum UpdateState: Equatable {
    case idle, checking, current, available(String), downloading(Double?), installing, checkFailed, installFailed
}

enum Problem {
    case missing, signedOut, failed
    var text: String {
        switch self {
        case .missing: return "Limits reads your usage through Claude Code, which isn't on this Mac. This runs Anthropic's official installer."
        case .signedOut: return "Sign in to Claude Code once so it can report your limits. Your browser will open."
        case .failed: return "Couldn't read your limits. Check your internet connection, and that you're on a paid Claude plan."
        }
    }
    var button: String {
        switch self {
        case .missing: return "Install Claude Code"
        case .signedOut: return "Sign in"
        case .failed: return "Try now"
        }
    }
}

@MainActor
final class Model: ObservableObject {
    @Published private(set) var limits: Limits = [:]
    @Published private(set) var updated: Date?
    @Published private(set) var problem: Problem?
    @Published private(set) var busy: String?
    @Published private(set) var installFailed = false
    @Published var note = ""
    @Published var noteAction: (() -> Void)? // opens the right page of System Settings
    @Published var showsSettings = false
    @Published var checksForUpdates = UserDefaults.standard.object(forKey: "checksForUpdates") as? Bool ?? true { didSet { save(checksForUpdates, "checksForUpdates"); checksChanged() } }
    @Published private(set) var welcomed = UserDefaults.standard.bool(forKey: "welcomed")

    @Published var style = Style(rawValue: UserDefaults.standard.string(forKey: "style") ?? "") ?? .bars { didSet { save(style.rawValue, "style") } }
    @Published var numbers = Numbers(rawValue: UserDefaults.standard.string(forKey: "numbers") ?? "") ?? .off { didSet { save(numbers.rawValue, "numbers") } }
    @Published var color = UserDefaults.standard.bool(forKey: "color") { didSet { save(color, "color") } }
    @Published var minutes = UserDefaults.standard.object(forKey: "minutes") as? Int ?? 5 { didSet { save(minutes, "minutes"); schedule() } }
    @Published private(set) var alerts = UserDefaults.standard.bool(forKey: "alerts")
    @Published private(set) var atLogin = SMAppService.mainApp.status == .enabled

    var changed: () -> Void = {} // redraws the menu bar item
    private var timer: Timer?
    private var reading = false
    private var shown = Reading(limits: [:], at: .distantPast) // what the widget last drew
    private var seen: [String: Seen] = {
        guard let data = UserDefaults.standard.data(forKey: "seen") else { return [:] }
        return (try? JSONDecoder().decode([String: Seen].self, from: data)) ?? [:]
    }()

    /// The limits this plan has. Not every plan has one for Fable, so an empty column isn't shown for it.
    var keys: [Key] { limits.isEmpty ? Key.allCases : Key.allCases.filter { $0 != .fable || limits[$0] != nil } }

    /// A problem worth interrupting for. One missed update isn't, while the last numbers are recent.
    var blocker: Problem? {
        if problem == .failed, !limits.isEmpty, let updated, -updated.timeIntervalSinceNow < 1800 { return nil }
        return problem
    }

    var stale: Bool { blocker != nil || limits.isEmpty }

    func welcome() {
        welcomed = true
        UserDefaults.standard.set(true, forKey: "welcomed")
    }

    private func save(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
        changed()
    }

    // MARK: Reading

    func refresh() async {
        if reading { return }
        reading = true
        await read()
        reading = false
        changed()
        schedule()
    }

    private func read() async {
        guard let claude = await ClaudeCode.find() else { problem = .missing; return }
        let report = await ClaudeCode.run(claude, ["-p", "/usage", "--output-format", "stream-json", "--verbose",
                                                   "--no-session-persistence", "--strict-mcp-config", "--setting-sources", ""], timeout: 45)
        if let found = parseUsage(report.output) {
            limits = found
            updated = Date()
            problem = nil
            shareWithWidget()
            await sendAlerts()
            return
        }
        let account = await ClaudeCode.run(claude, ["auth", "status"], timeout: 20)
        problem = isSignedOut(account.output) ? .signedOut : .failed
    }

    /// Saves the numbers for the desktop widget. macOS limits how often a widget redraws, so only when there is something new.
    private func shareWithWidget() {
        guard let updated, Reading(limits: limits, at: updated).save() else { return }
        if limits != shown.limits || updated.timeIntervalSince(shown.at) > 1500 {
            shown = Reading(limits: limits, at: updated)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Looks again after the chosen interval, or just after the next reset if that is sooner.
    private func schedule() {
        timer?.invalidate()
        let resets = limits.values.compactMap { $0.at?.timeIntervalSinceNow }.filter { $0 > 0 }.map { $0 + 20 }
        let usual = Double(problem == .failed ? min(minutes, 2) : minutes) * 60 // sooner after a miss
        let wait = min(usual, resets.min() ?? .infinity)
        let next = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        next.tolerance = wait / 20
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    func refreshIfOld() {
        if updated.map({ -$0.timeIntervalSinceNow > 60 }) ?? true { Task { await refresh() } }
    }

    func fix() async {
        switch problem {
        case .missing:
            busy = "Installing Claude Code… this can take a few minutes."
            // The documented macOS install command: code.claude.com/docs/en/setup
            _ = await ClaudeCode.run("/bin/bash", ["-c", "curl -fsSL https://claude.ai/install.sh | /bin/bash"], timeout: 600)
            installFailed = await ClaudeCode.find() == nil
        case .signedOut:
            busy = "Finish signing in in your browser…"
            if let claude = await ClaudeCode.find() { _ = await ClaudeCode.run(claude, ["auth", "login", "--claudeai"], timeout: 300) }
        case .failed, nil:
            busy = "Reading your limits…"
        }
        await refresh()
        busy = nil
    }

    // MARK: Updates

    #if SNAPSHOT
    static let version = "1.0.5"
    #else
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    #endif
    static let downloads = URL(string: "https://github.com/declarenucleaire/limits/releases/latest")!

    /// Set by the updater, which copies built from the source don't have.
    @Published var canUpdate = false
    var checkForUpdate: () -> Void = {}
    var installUpdate: () -> Void = {}
    var checksChanged: () -> Void = {}
    @Published var updating = UpdateState.idle

    /// The newer version found earlier, remembered so that restarting the Mac doesn't lose it.
    var waitingUpdate: UpdateState {
        let latest = UserDefaults.standard.string(forKey: "latestVersion") ?? ""
        return isNewer(latest, than: Self.version) ? .available(latest) : .idle
    }

    func found(_ version: String) {
        UserDefaults.standard.set(version, forKey: "latestVersion")
        updating = .available(version)
    }

    // MARK: Alerts

    private func sendAlerts() async {
        for key in Key.allCases {
            guard let limit = limits[key] else { continue }
            let old = seen[key.rawValue]
            let (body, told) = alert(key, limit, seen: old, now: Date())
            // With alerts off nothing counts as told, so switching them on reports what is true then.
            seen[key.rawValue] = Seen(pct: limit.pct, at: limit.at, told: alerts ? told : 0)
            if alerts, let body, !(await notify(body)), told > 0 {
                seen[key.rawValue]?.told = old?.told ?? 0 // not delivered, so try again next time
            }
        }
        if let data = try? JSONEncoder().encode(seen) { UserDefaults.standard.set(data, forKey: "seen") }
    }

    @discardableResult
    private func notify(_ body: String) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = "Limits"
        content.body = body
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            return true
        } catch { return false }
    }

    private func alertsAreOff() {
        alerts = false
        UserDefaults.standard.set(false, forKey: "alerts")
        note = "macOS is blocking notifications from Limits."
        noteAction = { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!) }
    }

    func setAlerts(_ on: Bool) {
        note = ""
        alerts = on
        UserDefaults.standard.set(on, forKey: "alerts")
        guard on else { return }
        Task {
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            guard allowed else { return alertsAreOff() }
            await notify("Alerts are on.")
            await sendAlerts()
        }
    }

    /// The switches follow what System Settings says, which can change behind the app's back.
    func checkSwitches() {
        note = ""
        atLogin = SMAppService.mainApp.status == .enabled
        guard alerts else { return }
        Task {
            if await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied { alertsAreOff() }
        }
    }

    func setAtLogin(_ on: Bool) {
        note = ""
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { note = "That didn't work. You can add Limits yourself in System Settings." }
        atLogin = SMAppService.mainApp.status == .enabled
        if on, SMAppService.mainApp.status == .requiresApproval { note = "Allow Limits in System Settings to finish." }
        noteAction = { SMAppService.openSystemSettingsLoginItems() }
    }

    // MARK: Words

    /// The limits to show a number for: all of them, or the one chosen in settings.
    var numbered: [Key] {
        switch numbers {
        case .off, .all: return keys
        case .top: return keys.max { (limits[$0]?.pct ?? -1) < (limits[$1]?.pct ?? -1) }.map { [$0] } ?? []
        case .session: return [.session]
        case .week: return [.week]
        case .fable: return [.fable]
        }
    }

    /// The text beside the icon: all three in bar order, or the one chosen in settings.
    var digits: String {
        switch numbers {
        case .off, .all: return keys.map { limits[$0].map { "\($0.pct)" } ?? "–" }.joined(separator: " · ")
        case .top: return limits.values.map(\.pct).max().map { "\($0)%" } ?? "–"
        case .session, .week, .fable:
            let key: Key = numbers == .session ? .session : numbers == .week ? .week : .fable
            return limits[key].map { "\($0.pct)%" } ?? "–"
        }
    }
}

// MARK: - Menu bar icon

@MainActor
func menuIcon(_ style: Style, _ model: Model) -> NSImage {
    if style == .circles { return circles(model) }
    let color = model.color && !model.stale, faint: CGFloat = model.stale ? 0.45 : 1
    let values = model.keys.map { key -> (pct: CGFloat, ink: NSColor) in
        let limit = model.limits[key]
        let hue: NSColor = [.systemBlue, .systemOrange, .systemRed][risk(key, limit, now: Date()).rawValue]
        return (CGFloat(limit?.pct ?? 0) / 100, color ? hue : NSColor.black.withAlphaComponent(faint))
    }
    let track = color ? NSColor.gray.withAlphaComponent(0.45) : NSColor.black.withAlphaComponent(0.3 * faint)
    let shell = color ? NSColor.gray : NSColor.black.withAlphaComponent(faint)

    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        func bar(_ box: NSRect, _ radius: CGFloat, _ value: (pct: CGFloat, ink: NSColor), upright: Bool) {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).addClip()
            track.setFill()
            box.fill(using: .sourceOver)
            if value.pct > 0 {
                var fill = box
                if upright { fill.size.height = max(1.25, box.height * value.pct) } else { fill.size.width = max(1.25, box.width * value.pct) }
                value.ink.setFill()
                fill.fill(using: .sourceOver)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        if style == .battery {
            shell.setStroke()
            let outline = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 3, width: 15, height: 12), xRadius: 2.75, yRadius: 2.75)
            outline.lineWidth = 1
            outline.stroke()
            shell.setFill()
            NSBezierPath(roundedRect: NSRect(x: 16.5, y: 7, width: 1.25, height: 4), xRadius: 0.6, yRadius: 0.6).fill()
            for (i, value) in values.enumerated() { // top down, centered
                bar(NSRect(x: 2.5, y: 7.875 + (CGFloat(values.count - 1) / 2 - CGFloat(i)) * 3.125, width: 11.5, height: 2.25), 0.75, value, upright: false)
            }
        } else {
            for (i, value) in values.enumerated() {
                bar(NSRect(x: 1.25 + CGFloat(3 - values.count) * 2.75 + CGFloat(i) * 5.5, y: 1.5, width: 4.5, height: 15), 1.25, value, upright: true)
            }
        }
        return true
    }
    image.isTemplate = !color
    return image
}

/// A ring for each limit with its number inside, side by side.
@MainActor
private func circles(_ model: Model) -> NSImage {
    let color = model.color && !model.stale, faint: CGFloat = model.stale ? 0.45 : 1
    let ink = color ? NSColor.labelColor : NSColor.black.withAlphaComponent(faint)
    let track = color ? NSColor.gray.withAlphaComponent(0.45) : NSColor.black.withAlphaComponent(0.25 * faint)
    let values = model.numbered.map { key -> (pct: Int?, ink: NSColor) in
        let hue: NSColor = [.systemBlue, .systemOrange, .systemRed][risk(key, model.limits[key], now: Date()).rawValue]
        return (model.limits[key]?.pct, color ? hue : ink)
    }
    let size: CGFloat = 20, gap: CGFloat = 4, line: CGFloat = 2
    let image = NSImage(size: NSSize(width: CGFloat(values.count) * (size + gap) - gap, height: size), flipped: false) { _ in
        for (i, value) in values.enumerated() {
            let center = NSPoint(x: CGFloat(i) * (size + gap) + size / 2, y: size / 2), radius = (size - line) / 2
            let ring = NSBezierPath()
            ring.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            ring.lineWidth = line
            track.setStroke()
            ring.stroke()
            if let pct = value.pct, pct > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 3.6 * CGFloat(pct), clockwise: true)
                arc.lineWidth = line
                arc.lineCapStyle = pct < 100 ? .round : .butt
                value.ink.setStroke()
                arc.stroke()
            }
            let full = value.pct == 100
            let font = NSFont.systemFont(ofSize: full ? 7 : 9.5, weight: .bold)
            let text = NSAttributedString(string: value.pct.map { "\($0)" } ?? "–", attributes: [.font: font, .foregroundColor: ink, .kern: full ? -0.3 : -0.2])
            text.draw(at: NSPoint(x: center.x - text.size().width / 2 + 0.1, y: center.y - font.capHeight / 2 + font.descender)) // centered on the digits
        }
        return true
    }
    image.isTemplate = !color
    image.cacheMode = .never // the number's color follows the menu bar, which can turn light or dark
    return image
}

// MARK: - App

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let model = Model()
    private let popover = NSPopover()
    private var item: NSStatusItem?
    #if !SNAPSHOT
    private var updater: Updater?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "Limits"
        item.button?.target = self
        item.button?.action = #selector(pressed)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize(for: .regular), weight: .medium)
        self.item = item

        let host = NSHostingController(rootView: Panel(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            #if OLD
            NotificationCenter.default.addObserver(self, selector: #selector(follow), name: name, object: item.button?.window)
            firstWindow = item.button?.window
            #else
            NotificationCenter.default.addObserver(self, selector: #selector(windowChanged), name: name, object: nil)
            #endif
        }

        UNUserNotificationCenter.current().delegate = self
        model.changed = { [weak self] in self?.draw() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        draw()
        Task { await model.refresh() }
        #if !SNAPSHOT
        updater = Updater(model: model)
        if model.canUpdate { model.updating = model.waitingUpdate }
        #endif
        #if UPDATE_TEST
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [model] in model.installUpdate() } // scripts/test-update.sh
        #endif
        #if PANEL_TEST
        testPanel() // scripts/test-panel.sh
        #endif
        if !model.welcomed { // a menu bar app opens to nothing, so show where it went
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.openPanel() }
        }
    }

    /// The icon changes width with its style and numbers, and the panel's arrow keeps pointing at its middle.
    @objc private func follow() {
        guard popover.isShown, let button = item?.button else { return }
        #if !OLD
        if popover.positioningRect == button.bounds { popover.positioningRect = button.bounds.insetBy(dx: 1, dy: 0) } // or it wouldn't look again
        #endif
        popover.positioningRect = button.bounds
    }

    /// macOS can give the icon another window after launch, so this asks each time which one it is in.
    @objc private func windowChanged(_ change: Notification) {
        if let window = item?.button?.window, change.object as? NSWindow === window { follow() }
    }
    #if OLD
    weak var firstWindow: NSWindow?
    #endif

    /// Opening Limits again from Applications shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openPanel()
        return false
    }

    /// A click on the desktop widget.
    func application(_ application: NSApplication, open urls: [URL]) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.openPanel() } // if it just started, once the icon is there
    }

    private func openPanel() {
        guard let button = item?.button, !popover.isShown else { return }
        model.showsSettings = false
        if model.updating == .current || model.updating == .checkFailed { model.updating = .idle } // old news
        model.checkSwitches()
        model.refreshIfOld()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func draw() {
        guard let button = item?.button else { return }
        let text = model.style == .number || (model.numbers != .off && model.style != .circles)
        // For people who can't go by color, a mark beside the icon when a limit is in trouble.
        let marked = NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor && !model.stale
            && verdict(model.limits, now: Date()).risk != .fine
        button.image = model.style == .number ? nil : menuIcon(model.style, model)
        button.title = (text ? (model.style == .number ? model.digits : " \(model.digits)") : "") + (marked ? " !" : "")
        button.imagePosition = model.style == .number ? .noImage : text || marked ? .imageLeading : .imageOnly
        let summary = model.stale ? "Limits" : "\(verdict(model.limits, now: Date()).text). " + Key.allCases.compactMap { key in
            model.limits[key].map { "\(key.name) \($0.pct)%" }
        }.joined(separator: ", ")
        button.toolTip = summary
        button.setAccessibilityLabel(summary)
        DispatchQueue.main.async { [weak self] in self?.follow() } // once the icon has its new width
    }

    @objc private func pressed() {
        guard let item, let button = item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Refresh", action: #selector(refresh), keyEquivalent: "r").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Limits", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item.menu = menu
            button.performClick(nil)
            item.menu = nil // so a left click opens the panel again
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            openPanel()
        }
    }

    @objc private func refresh() { Task { await model.refresh() } }

    @objc private func woke() {
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000) // give the network a moment
            await model.refresh()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
}

#if PANEL_TEST
extension AppDelegate {
    /// Opens the panel, goes through the icon styles, and prints how far the panel is from the middle of the icon.
    private func testPanel() {
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            openPanel()
            for style in [Style.bars, .circles, .number, .battery, .circles, .bars] {
                model.style = style
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard let icon = item?.button?.window?.frame, let panel = popover.contentViewController?.view.window?.frame else { continue }
                FileHandle.standardError.write(Data("PANEL \(style.rawValue) icon \(Int(icon.width)) wide, off by \(Int((panel.midX - icon.midX).rounded()))\n".utf8))
                #if OLD
                FileHandle.standardError.write(Data("  first window \(firstWindow.map { "\($0.windowNumber)" } ?? "gone"), now \(item?.button?.window?.windowNumber ?? -1), rect \(popover.positioningRect.width), bounds \(item?.button?.bounds.width ?? -1)\n".utf8))
                #endif
            }
            NSApp.terminate(nil)
        }
    }
}
#endif

// MARK: - Panel

struct Panel: View {
    @ObservedObject var model: Model
    var body: some View {
        Group {
            if model.showsSettings { SettingsView(model: model) { model.showsSettings = false } } else { Overview(model: model) { model.showsSettings = true } }
        }
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A small, quiet button with a click area larger than it looks.
struct QuietButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(hovering ? .primary : .secondary)
                .padding(.horizontal, 7)
                .frame(minWidth: 28, minHeight: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(hovering ? 0.06 : 0)))
                .padding(5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

@MainActor
struct Overview: View {
    @ObservedObject var model: Model
    var openSettings: () -> Void

    var body: some View {
        // Redrawn each minute while open, so the time lines stay right.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(model.keys, id: \.self) { key in
                        LimitColumn(key: key, limit: model.limits[key], loaded: !model.limits.isEmpty, now: context.date)
                    }
                }
                .opacity(model.stale ? 0.45 : 1)
                .padding(.top, 20)
                .padding(.bottom, 14)
                message(context.date)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                if !model.welcomed, !model.stale { tip }
                UpdateOffer(model: model)
                footer(context.date)
            }
        }
    }

    @ViewBuilder private func message(_ now: Date) -> some View {
        if let busy = model.busy {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(busy).foregroundStyle(.secondary)
            }
        } else if let problem = model.blocker {
            VStack(spacing: 10) {
                Text(problem == .missing && model.installFailed
                     ? "The install didn't finish. Check your internet connection and try again, or get Claude Code from claude.com/claude-code." : problem.text)
                    .foregroundStyle(.secondary)
                Button(problem.button) { Task { await model.fix() } }.controlSize(.large).buttonStyle(.borderedProminent)
            }
        } else if model.limits.isEmpty {
            Text("Reading your limits…").foregroundStyle(.secondary)
        } else {
            let summary = verdict(model.limits, now: now)
            HStack(spacing: 5) {
                if summary.risk != .fine { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).accessibilityHidden(true) }
                Text(summary.text).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(summary.risk.tint)
        }
    }

    /// Shown until it's dismissed, the first time only.
    private var tip: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("**Limits lives here, in your menu bar.** The line on each bar is how much time has passed. If the fill is below it, you're fine.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Got it") { model.welcome() }
            }
            .padding(.vertical, 11)
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
    }

    private func footer(_ now: Date) -> some View {
        HStack(spacing: 0) {
            if let updated = model.updated {
                Text(model.problem == .failed ? "Couldn't update · Last checked \(when(updated, now: now))" : "Updated \(when(updated, now: now))")
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            QuietButton(action: openSettings) { Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .medium)) }
                .keyboardShortcut(",", modifiers: .command)
                .accessibilityLabel("Settings")
                .help("Settings")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
    }
}

struct LimitColumn: View {
    var key: Key
    var limit: Limit?
    var loaded: Bool
    var now: Date
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityDifferentiateWithoutColor) private var marks

    var body: some View {
        let rate = pace(key, limit, now: now), danger = risk(key, limit, now: now), tint = danger.tint
        VStack(spacing: 0) {
            Text(limit.map { "\($0.pct)%" } ?? "–")
                .font(.system(size: 22, weight: .semibold)).monospacedDigit().foregroundStyle(tint)
            Bar(pct: limit?.pct ?? 0, passed: rate?.passed, tint: tint)
            .padding(.top, 8)
            .padding(.bottom, 10)
            HStack(spacing: 3) {
                if marks, danger != .fine { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(tint) }
                Text(key.name).fontWeight(.semibold)
            }
            if loaded {
                Text(limit.map { $0.at.map { "Resets\n\(when($0, now: now))" } ?? "\n" } ?? "Not reported\n")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity)
        .animation(still ? nil : .spring(duration: 0.5), value: limit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(rate))
        .help(spoken(rate))
    }

    private func spoken(_ pace: Pace?) -> String {
        guard let limit else { return "\(key.name): not reported" }
        var text = "\(key.name): \(limit.pct)% used"
        if let at = limit.at { text += ", resets \(when(at, now: now))" }
        if let pace { text += ", \(Int((pace.passed * 100).rounded()))% of the time has passed" }
        return text
    }
}

// MARK: - Updates

/// In the main panel, and only when there is an update to install.
struct UpdateOffer: View {
    @ObservedObject var model: Model

    var body: some View {
        Group {
            switch model.updating {
            case .available(let version):
                Button("Update to \(version)") { model.installUpdate() }
                    .help("Installs the new version and restarts Limits")
            case .downloading(let done):
                VStack(spacing: 6) {
                    if let done { ProgressView(value: done) } else { ProgressView(value: 0) }
                    Text("Downloading the update…").foregroundStyle(.secondary)
                }
                .padding(.horizontal, 60)
            case .installing:
                Text("Installing. Limits will restart.").foregroundStyle(.secondary)
            case .installFailed:
                VStack(spacing: 8) {
                    Text("The update didn't install.").foregroundStyle(.secondary)
                    Button("Download it instead") { NSWorkspace.shared.open(Model.downloads) }
                }
            case .idle, .checking, .current, .checkFailed:
                EmptyView()
            }
        }
        .font(.system(size: 12))
        .controlSize(.small)
        .padding(.top, shown ? 12 : 0)
    }

    private var shown: Bool {
        switch model.updating {
        case .available, .downloading, .installing, .installFailed: return true
        case .idle, .checking, .current, .checkFailed: return false
        }
    }
}

/// In settings, beside the version. It says what it found in its own place.
struct UpdateButton: View {
    @ObservedObject var model: Model

    var body: some View {
        switch model.updating {
        case .idle: QuietButton(action: model.checkForUpdate) { Text("Check for updates") }
        case .checkFailed: QuietButton(action: model.checkForUpdate) { Text("Couldn't check. Retry") }
        case .installFailed: QuietButton(action: model.installUpdate) { Text("Didn't install. Retry") }
        case .available(let version): QuietButton(action: model.installUpdate) { Text("Update to \(version)").fontWeight(.semibold) }
        case .checking: status("Checking…")
        case .current: status("You're up to date")
        case .downloading(let done): status(done.map { "Downloading… \(Int($0 * 100))%" } ?? "Downloading…")
        case .installing: status("Installing…")
        }
    }

    private func status(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).padding(.horizontal, 12)
    }
}

// MARK: - Settings

struct Card<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }
}

struct Row<Control: View>: View {
    var title: String
    @ViewBuilder var control: () -> Control
    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            control().labelsHidden().accessibilityLabel(title)
        }
        .frame(minHeight: 38)
    }
}

@MainActor
struct SettingsView: View {
    @ObservedObject var model: Model
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            QuietButton(action: close) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                    Text("Back").fontWeight(.medium)
                }
            }
            .keyboardShortcut(.cancelAction)
            .padding(.leading, -5)
            .padding(.bottom, -8)

            Card {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow { choice(.bars); choice(.battery) }
                    GridRow { choice(.circles); choice(.number) }
                }
                .padding(.vertical, 12)
                Row(title: "Color") { Toggle("Color", isOn: $model.color).toggleStyle(.switch).controlSize(.small) }
                    .disabled(model.style == .number)
                Divider()
                Row(title: "Numbers") {
                    Picker("Numbers", selection: numbers) {
                        // When the numbers are the icon, they can't be off.
                        ForEach(Numbers.allCases.filter { ($0 != .off || !model.style.isNumbers) && ($0 != .fable || model.keys.contains(.fable) || model.numbers == .fable) }, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu).fixedSize()
                }
            }
            Card {
                Row(title: "Alerts") {
                    Toggle("Alerts", isOn: Binding(get: { model.alerts }, set: { model.setAlerts($0) })).toggleStyle(.switch).controlSize(.small)
                }
                Text("When you're on course to run out, when a limit is used up, and when it resets.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.bottom, 11)
            }
            Card {
                Row(title: "Check every") {
                    Picker("Check every", selection: $model.minutes) {
                        ForEach([2, 5, 15], id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    .pickerStyle(.menu).fixedSize()
                }
                Divider()
                Row(title: "Start at login") {
                    Toggle("Start at login", isOn: Binding(get: { model.atLogin }, set: { model.setAtLogin($0) })).toggleStyle(.switch).controlSize(.small)
                }
            }
            Card {
                if model.canUpdate {
                    Row(title: "Tell me about updates") {
                        Toggle("Tell me about updates", isOn: $model.checksForUpdates).toggleStyle(.switch).controlSize(.small)
                    }
                    Divider()
                    HStack(spacing: 4) {
                        Text("Version \(Model.version)")
                        Spacer(minLength: 4)
                        UpdateButton(model: model).lineLimit(1).fixedSize().padding(.trailing, -12)
                    }
                    .frame(minHeight: 38)
                } else {
                    Row(title: "Version") { Text("Built from source").foregroundStyle(.secondary) }
                }
            }
            if !model.note.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.note).foregroundStyle(Risk.hot.tint).fixedSize(horizontal: false, vertical: true)
                    if let open = model.noteAction { Button("Open System Settings", action: open) }
                }
                .padding(.horizontal, 4)
            }
            HStack {
                Spacer()
                QuietButton(action: { NSApp.terminate(nil) }) { Text("Quit Limits") }.keyboardShortcut("q", modifiers: .command)
                Spacer()
            }
            .padding(.vertical, -6)
        }
        .font(.system(size: 13))
        .padding(12)
    }

    private var numbers: Binding<Numbers> {
        Binding(get: { model.style.isNumbers && model.numbers == .off ? .all : model.numbers }, set: { model.numbers = $0 })
    }

    private func choice(_ style: Style) -> some View {
        let chosen = model.style == style
        return Button { model.style = style } label: {
            VStack(spacing: 6) {
                if style == .number {
                    Text(model.digits).font(.system(size: 11, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(height: 18)
                } else {
                    let icon = menuIcon(style, model)
                    Image(nsImage: icon).renderingMode(icon.isTemplate ? .template : .original).frame(height: 18)
                }
                Text(style.rawValue).font(.system(size: 12, weight: chosen ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(chosen ? 0.9 : 0.15), lineWidth: chosen ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(style.rawValue) icon")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: - Pictures

#if SNAPSHOT
extension Model {
    /// Made-up numbers, for the pictures in the README and for checking the design.
    static func sample(_ session: Int?, _ week: Int, _ fable: Int?, problem: Problem? = nil, welcomed: Bool = true, update: UpdateState = .idle) -> Model {
        let model = Model(), now = Date()
        func at(_ hours: Double) -> Date { Date(timeIntervalSince1970: ((now.timeIntervalSince1970 + hours * 3600) / 3600).rounded() * 3600) }
        if let session { model.limits[.session] = Limit(pct: session, at: at(3)) }
        model.limits[.week] = Limit(pct: week, at: at(70))
        if let fable { model.limits[.fable] = Limit(pct: fable, at: at(70)) }
        model.updated = now
        model.problem = problem
        model.welcomed = welcomed
        model.canUpdate = true
        model.updating = update
        if problem == .signedOut { model.limits = [:]; model.updated = nil }
        return model
    }
}
#endif
