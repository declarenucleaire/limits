// Draws the panel, settings and menu bar icons to PNG files. Run with: bash scripts/snapshot.sh <folder>
import AppKit
import SwiftUI

@main
enum Snapshot {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)

        for (look, name) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            let states: [(String, Model)] = [
                ("on-track", .sample(24, 41, 38)), ("running-out", .sample(35, 41, 82)), ("early", .sample(24, 41, 68)), ("used-up", .sample(100, 41, 60)),
                ("missing-row", .sample(nil, 6, 10)), ("sign-in", .sample(0, 0, 0, problem: .signedOut)),
                ("welcome", .sample(24, 41, 38, welcomed: false)), ("update", .sample(24, 41, 38, update: .available("1.0.8"))), ("downloading", .sample(24, 41, 38, update: .downloading(0.4))), ("update-failed", .sample(24, 41, 38, update: .installFailed)),
                ("no-fable", .sample(24, 41, nil)), ("offline", .sample(24, 41, 38, problem: .failed)),
            ]
            for (state, model) in states {
                try save(Overview(model: model) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "\(state)-\(name)")
            }
            try save(SettingsView(model: .sample(24, 41, 38)) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "settings-\(name)")
            for (state, name2) in [(UpdateState.current, "current"), (.available("1.0.8"), "available"), (.checkFailed, "failed")] {
                try save(SettingsView(model: .sample(24, 41, 38, update: state)) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "settings-\(name2)-\(name)")
            }
            for (state, reading) in readings {
                for (layout, wide, kind) in [(Layout.bars, false, "bars-small"), (.bars, true, "bars-medium"), (.circles, false, "circles-small"), (.circles, true, "circles-medium"), (.closest, false, "closest-small")] {
                    let view = WidgetView(entry: Entry(date: Date(), reading: reading), layout: layout, wide: wide).padding(16).frame(width: wide ? 364 : 170, height: 170)
                    try save(view, look, folder, "widget-\(state)-\(kind)-\(name)")
                }
            }
            for style in [Style.circles, .number] {
                let model = Model.sample(24, 41, 38)
                let before = model.style
                model.style = style
                try save(SettingsView(model: model) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "settings-\(style.rawValue.lowercased())-\(name)")
                model.style = before
            }
            try save(Icons(), look, folder, "icons-\(name)")
        }
    }

    @MainActor static var readings: [(String, Reading?)] {
        [("on-track", (24, 41, 38, 0.0)), ("running-out", (35, 41, 82, 0)), ("early", (24, 41, 68, 0)), ("used-up", (24, 100, 60, 0)), ("no-fable", (24, 41, nil, 0)), ("old", (24, 41, 38, -2.0))]
            .map { (name: String, n: (Int, Int, Int?, Double)) in
                (name, Reading(limits: Model.sample(n.0, n.1, n.2).limits, at: Date().addingTimeInterval(n.3 * 3600)))
            } + [("empty", nil)]
    }

    @MainActor static func save(_ view: some View, _ look: NSAppearance.Name, _ folder: URL, _ name: String) throws {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: look)
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: 100, y: 100))
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        let size = host.bounds.size
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name).png"))
        print(name, Int(size.width), Int(size.height))
        window.orderOut(nil)
    }
}

struct Icons: View {
    var body: some View {
        HStack(spacing: 14) {
            ForEach([false, true], id: \.self) { color in
                ForEach([Style.bars, .battery, .circles], id: \.self) { style in
                    let model = Model.sample(35, 100, 82), icon = image(style, model, color)
                    Image(nsImage: icon).renderingMode(icon.isTemplate ? .template : .original)
                }
            }
        }
        .padding(10)
    }

    @MainActor private func image(_ style: Style, _ model: Model, _ color: Bool) -> NSImage {
        let before = model.color
        model.color = color
        defer { model.color = before }
        return menuIcon(style, model)
    }
}
