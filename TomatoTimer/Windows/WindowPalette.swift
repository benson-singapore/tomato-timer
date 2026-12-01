import SwiftUI

struct WindowPalette {
    let panel: Color
    let field: Color
    let ink: Color
    let muted: Color
    let line: Color
    let accent: Color
    let updateDot: Color
    let updateLink: Color
    let toggle = Color(red: 71 / 255, green: 118 / 255, blue: 85 / 255)

    init(_ scheme: ColorScheme) {
        let dark = scheme == .dark
        panel = Self.color(dark ? 0x272B28 : 0xFCFBF7)
        field = Self.color(dark ? 0x303630 : 0xF0EEE8)
        ink = Self.color(dark ? 0xF4F1E8 : 0x292D29)
        muted = Self.color(dark ? 0xB5BDAF : 0x60675E)
        line = Self.color(dark ? 0x484F48 : 0xDCDDD4)
        accent = Self.color(dark ? 0xF68A70 : 0xAA4031)
        updateDot = Self.color(dark ? 0xFF7967 : 0xBC392C)
        updateLink = Self.color(dark ? 0xFFAB94 : 0x8B3D30)
    }

    private static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }
}
