import Foundation
import Testing
@testable import ScribelineUI

struct PaletteTests {
    static let modes = [(false, false), (false, true), (true, false), (true, true)]
    static let backgrounds = [Palette.canvas, Palette.surface, Palette.sunken, Palette.laserSoft]

    @Test(arguments: modes)
    func textIsReadable(isDark: Bool, isHighContrast: Bool) {
        for text in [Palette.ink, Palette.inkSecondary, Palette.laserText] {
            for background in Self.backgrounds {
                #expect(contrast(text, background, isDark, isHighContrast) >= 4.5)
            }
        }
        #expect(contrast(Palette.onAction, Palette.action, isDark, isHighContrast) >= 7)
    }

    @Test(arguments: modes)
    func linesAreVisible(isDark: Bool, isHighContrast: Bool) {
        for line in [Palette.mark, Palette.laser, Palette.action] {
            for background in Self.backgrounds {
                #expect(contrast(line, background, isDark, isHighContrast) >= 3)
            }
        }
    }

    private func contrast(_ a: Shade, _ b: Shade, _ isDark: Bool, _ isHighContrast: Bool) -> Double {
        let values = [a, b].map { luminance($0.hex(isDark: isDark, isHighContrast: isHighContrast)) }
        return (values.max()! + 0.05) / (values.min()! + 0.05)
    }

    private func luminance(_ hex: UInt32) -> Double {
        let channels = [16, 8, 0].map { shift -> Double in
            let value = Double((hex >> UInt32(shift)) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
}
