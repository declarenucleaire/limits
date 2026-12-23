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
                ("on-track", .sample(24, 41, 38)), ("running-out", .sample(35, 41, 82)), ("used-up", .sample(100, 41, 60)),
                ("missing-row", .sample(nil, 6, 10)), ("sign-in", .sample(0, 0, 0, problem: .signedOut)),
                ("welcome", .sample(24, 41, 38, welcomed: false)), ("update", .sample(24, 41, 38, update: .available("1.0.5"))), ("downloading", .sample(24, 41, 38, update: .downloading(0.4))), ("update-failed", .sample(24, 41, 38, update: .installFailed)),
                ("no-fable", .sample(24, 41, nil)), ("offline", .sample(24, 41, 38, problem: .failed)),
            ]
            for (state, model) in states {
                try save(Overview(model: model) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "\(state)-\(name)")
            }
            try save(SettingsView(model: .sample(24, 41, 38)) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "settings-\(name)")
            for (state, name2) in [(UpdateState.current, "current"), (.available("1.0.5"), "available"), (.checkFailed, "failed")] {
                try save(SettingsView(model: .sample(24, 41, 38, update: state)) {}.frame(width: 300).fixedSize(horizontal: false, vertical: true), look, folder, "settings-\(name2)-\(name)")
            }
            try save(Icons(), look, folder, "icons-\(name)")
        }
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
                ForEach([Style.bars, .battery], id: \.self) { style in
                    let model = Model.sample(35, 41, 82), icon = image(style, model, color)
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
