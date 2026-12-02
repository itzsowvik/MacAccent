import Foundation

/// All system accent colors supported by macOS `NSGlobalDomain` (`AppleAccentColor`).
public enum MacOSAccentColor: String, CaseIterable, Codable, Identifiable, Sendable {
    case multicolor
    case blue
    case purple
    case pink
    case red
    case orange
    case yellow
    case green
    case graphite

    public var id: String { rawValue }

    /// The concrete matchable accent colors (everything except `.multicolor`).
    public static let matchableCases: [MacOSAccentColor] = [
        .blue, .purple, .pink, .red, .orange, .yellow, .green, .graphite
    ]

    /// The chromatic (non-neutral) accent colors used for hue-aware matching.
    public static let chromaticCases: [MacOSAccentColor] = [
        .blue, .purple, .pink, .red, .orange, .yellow, .green
    ]

    /// Integer value written to `NSGlobalDomain` -> `AppleAccentColor`.
    /// `nil` represents Multicolor (key removed).
    public var defaultsValue: Int? {
        switch self {
        case .multicolor: return nil
        case .graphite:   return -1
        case .red:        return 0
        case .orange:     return 1
        case .yellow:     return 2
        case .green:      return 3
        case .blue:       return 4
        case .purple:     return 5
        case .pink:       return 6
        }
    }

    public init(defaultsValue: Int?) {
        guard let defaultsValue else {
            self = .multicolor
            return
        }
        switch defaultsValue {
        case -1: self = .graphite
        case 0:  self = .red
        case 1:  self = .orange
        case 2:  self = .yellow
        case 3:  self = .green
        case 4:  self = .blue
        case 5:  self = .purple
        case 6:  self = .pink
        default: self = .multicolor
        }
    }

    public var displayName: String {
        switch self {
        case .multicolor: return "Multicolor"
        case .blue:       return "Blue"
        case .purple:     return "Purple"
        case .pink:       return "Pink"
        case .red:        return "Red"
        case .orange:     return "Orange"
        case .yellow:     return "Yellow"
        case .green:      return "Green"
        case .graphite:   return "Graphite"
        }
    }

    /// Reference sRGB swatch color matching macOS System Settings appearance.
    public var swatchColor: SRGBColor {
        switch self {
        case .multicolor: return SRGBColor(red: 0.000, green: 0.478, blue: 1.000)
        case .blue:       return SRGBColor(red: 0.000, green: 0.478, blue: 1.000) // #007AFF
        case .purple:     return SRGBColor(red: 0.584, green: 0.239, blue: 0.588) // #953D96
        case .pink:       return SRGBColor(red: 0.969, green: 0.310, blue: 0.620) // #F74F9E
        case .red:        return SRGBColor(red: 0.878, green: 0.220, blue: 0.243) // #E0383E
        case .orange:     return SRGBColor(red: 0.969, green: 0.510, blue: 0.106) // #F7821B
        case .yellow:     return SRGBColor(red: 1.000, green: 0.776, blue: 0.000) // #FFC600
        case .green:      return SRGBColor(red: 0.384, green: 0.729, blue: 0.275) // #62BA46
        case .graphite:   return SRGBColor(red: 0.549, green: 0.549, blue: 0.549) // #8C8C8C
        }
    }

    /// Standard macOS preset `AppleHighlightColor` string for this accent color.
    /// `nil` for `.multicolor` (deletes custom highlight key to restore default).
    public var presetHighlightDefaultsString: String? {
        switch self {
        case .multicolor: return nil
        case .blue:       return "0.698039 0.843137 1.000000 Blue"
        case .purple:     return "0.968627 0.831373 1.000000 Purple"
        case .pink:       return "1.000000 0.749020 0.823529 Pink"
        case .red:        return "1.000000 0.733333 0.721569 Red"
        case .orange:     return "1.000000 0.874510 0.701961 Orange"
        case .yellow:     return "1.000000 0.937255 0.690196 Yellow"
        case .green:      return "0.752941 0.964706 0.678431 Green"
        case .graphite:   return "0.847059 0.847059 0.862745 Graphite"
        }
    }

    public var presetHighlightColor: SRGBColor {
        guard let str = presetHighlightDefaultsString,
              let parsed = SRGBColor.fromHighlightDefaultsString(str) else {
            return SRGBColor(red: 0.698039, green: 0.843137, blue: 1.000000)
        }
        return parsed
    }
}
