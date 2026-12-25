// What the panel and the desktop widget share: the colors and the bar.
import AppKit
import SwiftUI

extension NSColor {
    /// One color for light surroundings and one for dark.
    static func pair(_ light: UInt32, _ dark: UInt32) -> NSColor {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark) : color(light) }
    }
}

extension Risk {
    /// For words, dark enough to read.
    var ink: NSColor {
        switch self {
        case .fine: return .labelColor
        case .warm: return .pair(0x8A6A00, 0xFFD60A)
        case .hot: return .pair(0xD01F3C, 0xFF5A66)
        }
    }
    var tint: Color { self == .fine ? .primary : Color(nsColor: ink) }

    /// For bars and rings. A yellow dark enough for words on white would be brown.
    var paint: NSColor { self == .warm ? .pair(0xF0B400, 0xFFD60A) : ink }
    var fill: Color { self == .fine ? .primary : Color(nsColor: paint) }
}

/// How much is used, with a line for how much of the time has passed.
struct Bar: View {
    var pct: Int
    var passed: Double?
    var tint: Color
    var width: CGFloat = 20
    var height: CGFloat = 104
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(Color.primary.opacity(contrast == .increased ? 0.3 : 0.1))
            RoundedRectangle(cornerRadius: width * 0.35).fill(tint).frame(height: height * CGFloat(pct) / 100)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.35))
        .mask(alignment: .bottom) { // a gap around the line, so it reads on any background
            if let passed {
                VStack(spacing: 5) {
                    Rectangle()
                    Rectangle().frame(height: max(0, height * CGFloat(passed) - 2.5))
                }
            } else {
                Rectangle()
            }
        }
        .overlay(alignment: .bottom) {
            if let passed {
                Capsule().fill(Color.primary).frame(width: width * 1.5, height: 2).offset(y: 1 - height * CGFloat(passed))
            }
        }
    }
}

/// How much is used, as a ring that starts at the top.
struct Ring<Label: View>: View {
    var pct: Int
    var tint: Color
    var size: CGFloat
    var line: CGFloat
    @ViewBuilder var label: () -> Label
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            Circle().inset(by: line / 2).stroke(Color.primary.opacity(contrast == .increased ? 0.3 : 0.1), lineWidth: line)
            if pct > 0 {
                Circle().inset(by: line / 2).trim(from: 0, to: CGFloat(pct) / 100)
                    .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: pct < 100 ? .round : .butt)).rotationEffect(.degrees(-90))
            }
            label()
        }
        .frame(width: size, height: size)
    }
}

/// A bar lying down, as wide as there is room for.
struct Meter: View {
    var pct: Int
    var passed: Double?
    var tint: Color
    var height: CGFloat = 12
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { space in
            let wide = space.size.width, at = wide * CGFloat(passed ?? 0)
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.primary.opacity(contrast == .increased ? 0.3 : 0.1))
                RoundedRectangle(cornerRadius: height * 0.35).fill(tint).frame(width: wide * CGFloat(pct) / 100)
            }
            .clipShape(RoundedRectangle(cornerRadius: height * 0.35))
            .mask(alignment: .leading) {
                if passed != nil {
                    HStack(spacing: 5) {
                        Rectangle().frame(width: max(0, at - 2.5))
                        Rectangle()
                    }
                } else {
                    Rectangle()
                }
            }
            .overlay(alignment: .leading) {
                if passed != nil { Capsule().fill(Color.primary).frame(width: 2, height: height * 1.5).offset(x: at - 1) }
            }
        }
        .frame(height: height)
    }
}
