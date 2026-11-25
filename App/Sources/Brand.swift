import AppKit
import SwiftUI

enum Brand {
    static let deepTeal = Color(light: 0x004F71, dark: 0x4FB3D9)
    static let brightTeal = Color(light: 0x00B398, dark: 0x2FD3B6)
    static let amber = Color(light: 0xF2A900, dark: 0xF5BF3A)
    static let burntOrange = Color(light: 0xCF4520, dark: 0xF06A45)
    static let cream = Color(light: 0xF1E6B2, dark: 0x3A3522)
    static let canvas = Color(light: 0xFFFFFF, dark: 0x1C1E21)
    static let card = Color(light: 0xFFFFFF, dark: 0x26292D)
    static let cardBorder = Color(light: 0xE3E4E6, dark: 0x3A3D42)
    static let secondaryText = Color(light: 0x626365, dark: 0xA9ABAE)
    static let tertiaryText = Color(light: 0x939597, dark: 0x7D8084)

    static let accentGradient = LinearGradient(colors: [Color(hex: 0x00B398), Color(hex: 0x004F71)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

struct CardStyle: ViewModifier {
    var selected = false

    func body(content: Content) -> some View {
        content
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? Brand.brightTeal : Brand.cardBorder, lineWidth: selected ? 2 : 1))
            .shadow(color: .black.opacity(selected ? 0.12 : 0.05), radius: selected ? 8 : 3, y: selected ? 3 : 1)
    }
}

extension View {
    func card(selected: Bool = false) -> some View { modifier(CardStyle(selected: selected)) }
}

struct Badge: View {
    var text: String
    var color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold, design: .rounded))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }
}

struct SectionHeader: View {
    var title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title2.weight(.semibold)).foregroundStyle(Brand.deepTeal)
            if let subtitle { Text(subtitle).font(.callout).foregroundStyle(Brand.secondaryText) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
