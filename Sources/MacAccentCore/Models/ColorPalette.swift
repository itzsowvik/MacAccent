import Foundation

/// Strategy for selecting the primary color from the wallpaper's extracted clusters.
public enum ExtractionStrategy: String, CaseIterable, Codable, Identifiable, Sendable {
    case vibrant
    case balanced
    case dominant

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .vibrant:  return "Vibrant"
        case .balanced: return "Balanced"
        case .dominant: return "Dominant"
        }
    }

    public var summary: String {
        switch self {
        case .vibrant:  return "Prioritizes vivid accent tones over dark or muted backgrounds"
        case .balanced: return "Blends visual coverage and color saturation"
        case .dominant: return "Picks the largest area color across the wallpaper"
        }
    }
}

/// Controls how `AppleHighlightColor` (text selection tint) is synchronized.
public enum HighlightSyncMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case customWallpaperRGB
    case matchingPreset
    case disabled

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .customWallpaperRGB: return "Wallpaper RGB"
        case .matchingPreset:     return "Accent Preset"
        case .disabled:           return "Don't Change"
        }
    }

    public var summary: String {
        switch self {
        case .customWallpaperRGB: return "Sets a custom pastel RGB text highlight derived directly from your wallpaper"
        case .matchingPreset:     return "Matches macOS's standard highlight color for the chosen accent"
        case .disabled:           return "Leaves your macOS Highlight Color untouched"
        }
    }
}

/// A single extracted color cluster swatch from a wallpaper image.
public struct ColorSwatch: Hashable, Codable, Identifiable, Sendable {
    public let id: String
    public let color: SRGBColor
    /// Relative share of analyzed pixels in [0, 1].
    public let population: Double
    /// Composite score under the active extraction strategy.
    public let score: Double

    public init(color: SRGBColor, population: Double, score: Double) {
        self.id = "\(color.hexString)-\(Int((population * 1000).rounded()))"
        self.color = color
        self.population = population
        self.score = score
    }
}

/// Complete analysis result for a wallpaper sample.
public struct WallpaperColorAnalysis: Equatable, Sendable {
    public let primaryColor: SRGBColor
    public let swatches: [ColorSwatch]
    public let matchedAccent: MacOSAccentColor
    public let customHighlightColor: SRGBColor
    public let sourceDescription: String
    public let captureMethod: WallpaperCaptureMethod
    public let strategy: ExtractionStrategy
    public let analyzedAt: Date

    public init(
        primaryColor: SRGBColor,
        swatches: [ColorSwatch],
        matchedAccent: MacOSAccentColor,
        customHighlightColor: SRGBColor,
        sourceDescription: String,
        captureMethod: WallpaperCaptureMethod,
        strategy: ExtractionStrategy,
        analyzedAt: Date = Date()
    ) {
        self.primaryColor = primaryColor
        self.swatches = swatches
        self.matchedAccent = matchedAccent
        self.customHighlightColor = customHighlightColor
        self.sourceDescription = sourceDescription
        self.captureMethod = captureMethod
        self.strategy = strategy
        self.analyzedAt = analyzedAt
    }
}

/// Indicates how the wallpaper pixels or color were obtained.
public enum WallpaperCaptureMethod: String, Codable, Sendable {
    case imageFile
    case dynamicHEIC
    case solidColor
    case aerialVideoFrame
    case liveScreenCapture

    public var label: String {
        switch self {
        case .imageFile:         return "Wallpaper File"
        case .dynamicHEIC:       return "Dynamic Wallpaper"
        case .solidColor:        return "Solid Color"
        case .aerialVideoFrame:  return "Aerial Video"
        case .liveScreenCapture: return "Live Capture"
        }
    }
}
