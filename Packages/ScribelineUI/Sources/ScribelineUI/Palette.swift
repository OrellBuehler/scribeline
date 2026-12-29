import SwiftUI

struct Shade: Sendable {
    let light: UInt32
    let dark: UInt32
    let lightHighContrast: UInt32
    let darkHighContrast: UInt32

    init(light: UInt32, dark: UInt32, lightHighContrast: UInt32? = nil, darkHighContrast: UInt32? = nil) {
        self.light = light
        self.dark = dark
        self.lightHighContrast = lightHighContrast ?? light
        self.darkHighContrast = darkHighContrast ?? dark
    }

    func hex(isDark: Bool, isHighContrast: Bool) -> UInt32 {
        if isHighContrast {
            isDark ? darkHighContrast : lightHighContrast
        } else {
            isDark ? dark : light
        }
    }

    var color: Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: hex(
                isDark: traits.userInterfaceStyle == .dark,
                isHighContrast: traits.accessibilityContrast == .high
            ))
        })
    }
}

enum Palette {
    static let canvas = Shade(light: 0xF1F4F6, dark: 0x0D161B)
    static let surface = Shade(light: 0xFFFFFF, dark: 0x17232A)
    static let sunken = Shade(light: 0xE3EAED, dark: 0x22323B)
    static let hairline = Shade(light: 0xD3DDE2, dark: 0x2C3F49, lightHighContrast: 0x708590, darkHighContrast: 0x7D949F)
    static let mark = Shade(light: 0x708590, dark: 0x7D949F, lightHighContrast: 0x50636C, darkHighContrast: 0x9DB1BA)
    static let ink = Shade(light: 0x14272F, dark: 0xEDF3F5)
    static let inkSecondary = Shade(light: 0x50636C, dark: 0x9DB1BA, lightHighContrast: 0x2F424B, darkHighContrast: 0xD0DCE1)
    static let action = Shade(light: 0x1D3B48, dark: 0xDDE7EB)
    static let onAction = Shade(light: 0xFFFFFF, dark: 0x0D161B)
    static let laser = Shade(light: 0xE5183F, dark: 0xFF3B5C)
    static let laserText = Shade(light: 0xC81034, dark: 0xFF6680)
    static let laserSoft = Shade(light: 0xFCE8EC, dark: 0x3A1A24)
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

public extension Color {
    static let canvas = Palette.canvas.color
    static let surface = Palette.surface.color
    static let sunken = Palette.sunken.color
    static let hairline = Palette.hairline.color
    static let mark = Palette.mark.color
    static let ink = Palette.ink.color
    static let inkSecondary = Palette.inkSecondary.color
    static let action = Palette.action.color
    static let onAction = Palette.onAction.color
    static let laser = Palette.laser.color
    static let laserText = Palette.laserText.color
    static let laserSoft = Palette.laserSoft.color
}

public extension ShapeStyle where Self == Color {
    static var canvas: Color { Color.canvas }
    static var surface: Color { Color.surface }
    static var sunken: Color { Color.sunken }
    static var hairline: Color { Color.hairline }
    static var mark: Color { Color.mark }
    static var ink: Color { Color.ink }
    static var inkSecondary: Color { Color.inkSecondary }
    static var action: Color { Color.action }
    static var onAction: Color { Color.onAction }
    static var laser: Color { Color.laser }
    static var laserText: Color { Color.laserText }
    static var laserSoft: Color { Color.laserSoft }
}
