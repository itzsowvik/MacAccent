import Foundation
import CoreGraphics

/// Represents an sRGB color with normalized channel components in [0, 1],
/// along with perceptual OKLab / OKLCh and HSL conversions.
public struct SRGBColor: Hashable, Codable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = Self.clamp01(red)
        self.green = Self.clamp01(green)
        self.blue = Self.clamp01(blue)
    }

    public init(r8: UInt8, g8: UInt8, b8: UInt8) {
        self.init(
            red: Double(r8) / 255.0,
            green: Double(g8) / 255.0,
            blue: Double(b8) / 255.0
        )
    }

    public init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return nil
        }
        let r = UInt8((value >> 16) & 0xFF)
        let g = UInt8((value >> 8) & 0xFF)
        let b = UInt8(value & 0xFF)
        self.init(r8: r, g8: g, b8: b)
    }

    public var hexString: String {
        let r = Int((red * 255.0).rounded())
        let g = Int((green * 255.0).rounded())
        let b = Int((blue * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Formats as the macOS `AppleHighlightColor` defaults value (`"R G B Label"`).
    public func highlightDefaultsString(label: String = "Other") -> String {
        String(format: "%.6f %.6f %.6f %@", red, green, blue, label)
    }

    /// Parses an `AppleHighlightColor` defaults string like `"0.698039 0.843137 1.000000 Blue"`.
    public static func fromHighlightDefaultsString(_ raw: String) -> SRGBColor? {
        let parts = raw.split(separator: " ")
        guard parts.count >= 3,
              let r = Double(parts[0]),
              let g = Double(parts[1]),
              let b = Double(parts[2]) else {
            return nil
        }
        return SRGBColor(red: r, green: g, blue: b)
    }

    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
    }

    // MARK: - HSL

    public struct HSL: Hashable, Sendable {
        /// Hue in degrees [0, 360)
        public let hue: Double
        /// Saturation in [0, 1]
        public let saturation: Double
        /// Lightness in [0, 1]
        public let lightness: Double
    }

    public var hsl: HSL {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let delta = maxC - minC
        let lightness = (maxC + minC) * 0.5

        guard delta > 1e-6 else {
            return HSL(hue: 0, saturation: 0, lightness: lightness)
        }

        let saturation = lightness > 0.5
            ? delta / (2.0 - maxC - minC)
            : delta / (maxC + minC)

        var hue: Double
        if maxC == red {
            hue = ((green - blue) / delta).truncatingRemainder(dividingBy: 6.0)
        } else if maxC == green {
            hue = ((blue - red) / delta) + 2.0
        } else {
            hue = ((red - green) / delta) + 4.0
        }
        hue *= 60.0
        if hue < 0 { hue += 360.0 }

        return HSL(hue: hue, saturation: Self.clamp01(saturation), lightness: Self.clamp01(lightness))
    }

    // MARK: - OKLab & OKLCh (Björn Ottosson's perceptual color space)

    public struct OKLab: Hashable, Sendable {
        public let L: Double
        public let a: Double
        public let b: Double

        public init(L: Double, a: Double, b: Double) {
            self.L = L
            self.a = a
            self.b = b
        }

        public var chroma: Double {
            hypot(a, b)
        }

        /// Hue in degrees [0, 360)
        public var hueDegrees: Double {
            var deg = atan2(b, a) * 180.0 / .pi
            if deg < 0 { deg += 360.0 }
            return deg
        }

        public func distance(to other: OKLab) -> Double {
            let dL = L - other.L
            let da = a - other.a
            let db = b - other.b
            return sqrt(dL * dL + da * da + db * db)
        }
    }

    public var okLab: OKLab {
        let r = Self.sRGBToLinear(red)
        let g = Self.sRGBToLinear(green)
        let b = Self.sRGBToLinear(blue)

        let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

        let l_ = cbrt(max(0.0, l))
        let m_ = cbrt(max(0.0, m))
        let s_ = cbrt(max(0.0, s))

        let L = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        let a = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        let bv = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_

        return OKLab(L: L, a: a, b: bv)
    }

    public static func fromOKLab(_ lab: OKLab) -> (color: SRGBColor, inGamut: Bool) {
        let l_ = lab.L + 0.3963377774 * lab.a + 0.2158037573 * lab.b
        let m_ = lab.L - 0.1055613458 * lab.a - 0.0638541728 * lab.b
        let s_ = lab.L - 0.0894841775 * lab.a - 1.2914855480 * lab.b

        let l = l_ * l_ * l_
        let m = m_ * m_ * m_
        let s = s_ * s_ * s_

        let rLin = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let gLin = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let bLin = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s

        let eps = 1e-4
        let inGamut =
            rLin >= -eps && rLin <= 1.0 + eps &&
            gLin >= -eps && gLin <= 1.0 + eps &&
            bLin >= -eps && bLin <= 1.0 + eps

        let color = SRGBColor(
            red: linearToSRGB(clamp01(rLin)),
            green: linearToSRGB(clamp01(gLin)),
            blue: linearToSRGB(clamp01(bLin))
        )
        return (color, inGamut)
    }

    /// Creates a readable pastel highlight color matching macOS text highlight ergonomics
    /// while preserving the exact perceptual hue of the source wallpaper color.
    public func pastelHighlightTint() -> SRGBColor {
        let lab = okLab
        let sourceChroma = lab.chroma

        // Keep neutral/grayscale sources as clean light graphite tint
        if sourceChroma < 0.032 {
            let targetLab = OKLab(L: 0.87, a: lab.a * 0.3, b: lab.b * 0.3)
            return Self.fromOKLab(targetLab).color
        }

        let hueRadians = atan2(lab.b, lab.a)
        let targetL = 0.875
        // Match the subtle, crisp saturation of Apple's built-in highlight colors
        let desiredChroma = min(max(sourceChroma * 0.65, 0.068), 0.115)

        // Binary-search chroma down if needed so we stay strictly inside sRGB gamut with zero hue shift
        let candidate = OKLab(
            L: targetL,
            a: desiredChroma * cos(hueRadians),
            b: desiredChroma * sin(hueRadians)
        )
        let direct = Self.fromOKLab(candidate)
        if direct.inGamut {
            return direct.color
        }

        var lo = 0.0
        var hi = desiredChroma
        var best = direct.color
        for _ in 0..<14 {
            let mid = (lo + hi) * 0.5
            let probe = OKLab(L: targetL, a: mid * cos(hueRadians), b: mid * sin(hueRadians))
            let result = Self.fromOKLab(probe)
            if result.inGamut {
                best = result.color
                lo = mid
            } else {
                hi = mid
            }
        }
        return best
    }

    /// Shortest angular distance between two hues in degrees [0, 180].
    public static func angularHueDistance(_ h1: Double, _ h2: Double) -> Double {
        let diff = abs(h1 - h2).truncatingRemainder(dividingBy: 360.0)
        return diff > 180.0 ? 360.0 - diff : diff
    }

    public func perceptualDistance(to other: SRGBColor) -> Double {
        okLab.distance(to: other.okLab)
    }

    public var relativeLuminance: Double {
        0.2126 * Self.sRGBToLinear(red)
            + 0.7152 * Self.sRGBToLinear(green)
            + 0.0722 * Self.sRGBToLinear(blue)
    }

    // MARK: - Transfer functions

    private static func sRGBToLinear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func linearToSRGB(_ c: Double) -> Double {
        c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1.0 / 2.4) - 0.055
    }

    private static func clamp01(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }
}
