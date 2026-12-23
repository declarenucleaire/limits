// What the panel and the desktop widget share: the colors and the bar.
import AppKit
import SwiftUI

extension Color {
    static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { look in
            look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark) : color(light)
        })
    }
}

extension Risk {
    var tint: Color {
        switch self {
        case .fine: return .primary
        case .warm: return .pair(0xA86200, 0xFFB340)
        case .hot: return .pair(0xCF3310, 0xFF6A48)
        }
    }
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
