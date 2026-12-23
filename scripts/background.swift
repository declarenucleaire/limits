// Draws the picture behind the icons in the download's window, at normal and Retina size.
// Usage: background <folder>. The icon positions match scripts/disk.py.
import AppKit

let size = NSSize(width: 640, height: 400)
let folder = URL(fileURLWithPath: CommandLine.arguments[1])

func draw() {
    // A middle tone on purpose: Finder writes the names in black or white depending on the Mac, and both read well on it.
    NSColor(srgbRed: 0.769, green: 0.337, blue: 0.169, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()

    let middle = NSMutableParagraphStyle()
    middle.alignment = .center
    func line(_ text: String, _ y: CGFloat, _ font: NSFont, _ alpha: CGFloat) {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha), .paragraphStyle: middle])
            .draw(in: NSRect(x: 0, y: size.height - y - 40, width: size.width, height: 40))
    }
    line("Drag Limits into Applications", 44, .systemFont(ofSize: 24, weight: .semibold), 1)

    // The arrow, level with the middle of the icons.
    let y = size.height - 205, arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 281, y: y))
    arrow.line(to: NSPoint(x: 357, y: y))
    arrow.move(to: NSPoint(x: 337, y: y + 20))
    arrow.line(to: NSPoint(x: 357, y: y))
    arrow.line(to: NSPoint(x: 337, y: y - 20))
    arrow.lineWidth = 6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor.white.setStroke()
    arrow.stroke()
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    draw()
    NSGraphicsContext.current?.flushGraphics()
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(scale == 1 ? "background.png" : "background@2x.png"))
}
