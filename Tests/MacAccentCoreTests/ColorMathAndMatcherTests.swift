import Foundation
import Testing
@testable import MacAccentCore

@Suite("Color Math & Accent Matching")
struct ColorMathAndMatcherTests {
    let matcher = AccentColorMatcher()

    @Test("Hex round-trip parsing and formatting")
    func hexRoundTrip() throws {
        let color = try #require(SRGBColor(hex: "#1E90FF"))
        #expect(color.hexString == "#1E90FF")
        #expect(SRGBColor(hex: "invalid") == nil)
    }

    @Test("OKLab forward and inverse conversions stay accurate")
    func okLabRoundTrip() throws {
        let samples = ["#E0383E", "#F7821B", "#FFC600", "#62BA46", "#007AFF", "#953D96", "#F74F9E", "#808080"]
        for hex in samples {
            let original = try #require(SRGBColor(hex: hex))
            let converted = SRGBColor.fromOKLab(original.okLab).color
            #expect(abs(original.red - converted.red) < 0.002)
            #expect(abs(original.green - converted.green) < 0.002)
            #expect(abs(original.blue - converted.blue) < 0.002)
        }
    }

    @Test("macOS accent integer defaults round-trip")
    func defaultsValueRoundTrip() {
        for accent in MacOSAccentColor.allCases {
            let roundTripped = MacOSAccentColor(defaultsValue: accent.defaultsValue)
            #expect(roundTripped == accent)
        }
        #expect(MacOSAccentColor.graphite.defaultsValue == -1)
        #expect(MacOSAccentColor.red.defaultsValue == 0)
        #expect(MacOSAccentColor.orange.defaultsValue == 1)
        #expect(MacOSAccentColor.yellow.defaultsValue == 2)
        #expect(MacOSAccentColor.green.defaultsValue == 3)
        #expect(MacOSAccentColor.blue.defaultsValue == 4)
        #expect(MacOSAccentColor.purple.defaultsValue == 5)
        #expect(MacOSAccentColor.pink.defaultsValue == 6)
        #expect(MacOSAccentColor.multicolor.defaultsValue == nil)
    }

    @Test("Real-world chromatic colors match intuitive macOS accent colors")
    func chromaticMatching() throws {
        let cases: [(String, MacOSAccentColor)] = [
            ("#DC2626", .red),     // Crimson
            ("#8B1A1A", .red),     // Dark Red
            ("#F97316", .orange),  // Tangerine
            ("#C26D2D", .orange),  // Warm Terracotta
            ("#FACC15", .yellow),  // Sunny Yellow
            ("#EAB308", .yellow),  // Gold
            ("#22C55E", .green),   // Emerald
            ("#0F4C25", .green),   // Dark Forest Green
            ("#84CC16", .green),   // Lime Green
            ("#007AFF", .blue),    // Apple Blue
            ("#1E3A8A", .blue),    // Deep Navy
            ("#38BDF8", .blue),    // Sky Blue
            ("#0EA5E9", .blue),    // Ocean Cyan-Blue
            ("#7C3AED", .purple),  // Royal Violet
            ("#9333EA", .purple),  // Deep Purple
            ("#EC4899", .pink),    // Hot Pink
            ("#F472B6", .pink)     // Soft Rose Pink
        ]

        for (hex, expected) in cases {
            let rgb = try #require(SRGBColor(hex: hex))
            let matched = matcher.matchAccentColor(for: rgb)
            #expect(matched == expected, "Expected \(hex) to match \(expected.displayName), got \(matched.displayName)")
        }
    }

    @Test("Achromatic and monochrome colors match Graphite")
    func achromaticMatching() throws {
        let neutrals = ["#000000", "#111111", "#2B2D2F", "#6B7280", "#A3A3A3", "#E5E7EB", "#FFFFFF"]
        for hex in neutrals {
            let rgb = try #require(SRGBColor(hex: hex))
            #expect(matcher.matchAccentColor(for: rgb) == .graphite, "Expected \(hex) to map to Graphite")
        }
    }

    @Test("Custom pastel highlight preserves hue and stays readable")
    func pastelHighlightGeneration() throws {
        let deepOcean = try #require(SRGBColor(hex: "#0B3D91"))
        let highlight = matcher.makeCustomHighlightColor(from: deepOcean)

        let sourceLab = deepOcean.okLab
        let highlightLab = highlight.okLab

        // High readability lightness matching macOS text highlight ergonomics
        #expect(highlightLab.L > 0.80 && highlightLab.L < 0.94)
        // Preserves hue closely
        let hueDiff = SRGBColor.angularHueDistance(sourceLab.hueDegrees, highlightLab.hueDegrees)
        #expect(hueDiff < 12.0)

        // Formatting and parsing round-trip
        let formatted = highlight.highlightDefaultsString(label: "Other")
        #expect(formatted.hasSuffix(" Other"))
        let parsed = try #require(SRGBColor.fromHighlightDefaultsString(formatted))
        #expect(abs(parsed.red - highlight.red) < 0.001)
    }
}
