import CoreGraphics
import Foundation
import Testing
@testable import MacAccentCore

@Suite("Color Extractor")
struct ColorExtractorTests {
    let extractor = ColorExtractor(sampleDimension: 48, clusterCount: 6)
    let matcher = AccentColorMatcher()

    @Test("Solid color image extracts exact color with 100% population")
    func solidColorExtraction() throws {
        let teal = try #require(SRGBColor(hex: "#007AFF"))
        let pixels = Array(repeating: teal, count: 400)
        let (primary, swatches) = extractor.extractPalette(fromPixels: pixels, strategy: .vibrant)

        #expect(swatches.count == 1)
        #expect(abs(swatches[0].population - 1.0) < 0.001)
        #expect(primary.perceptualDistance(to: teal) < 0.01)
        #expect(matcher.matchAccentColor(for: primary) == .blue)
    }

    @Test("Vibrant strategy favors vivid accent subject over dark background")
    func vibrantVsDominantStrategy() throws {
        let darkBg = try #require(SRGBColor(hex: "#121417"))
        let neonGreen = try #require(SRGBColor(hex: "#22C55E"))

        // 85% dark background, 15% vivid green subject (like an aurora / neon wallpaper)
        var pixels = Array(repeating: darkBg, count: 850)
        pixels.append(contentsOf: Array(repeating: neonGreen, count: 150))

        let (vibrantPrimary, _) = extractor.extractPalette(fromPixels: pixels, strategy: .vibrant)
        let (dominantPrimary, _) = extractor.extractPalette(fromPixels: pixels, strategy: .dominant)

        #expect(matcher.matchAccentColor(for: vibrantPrimary) == .green)
        #expect(matcher.matchAccentColor(for: dominantPrimary) == .graphite)
    }

    @Test("Extraction is 100% deterministic across repeated runs")
    func deterministicExtraction() throws {
        let c1 = try #require(SRGBColor(hex: "#FF6B35"))
        let c2 = try #require(SRGBColor(hex: "#004E89"))
        let c3 = try #require(SRGBColor(hex: "#F7C59F"))

        let pixels = Array(repeating: c1, count: 300)
            + Array(repeating: c2, count: 500)
            + Array(repeating: c3, count: 200)

        let first = extractor.extractPalette(fromPixels: pixels, strategy: .balanced)
        let second = extractor.extractPalette(fromPixels: pixels, strategy: .balanced)

        #expect(first.primary == second.primary)
        #expect(first.swatches == second.swatches)
    }

    @Test("End-to-end CGImage extraction matches drawn wallpaper colors")
    func cgImagePipeline() throws {
        let width = 64
        let height = 64
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))

        // Draw deep night sky + bright purple sunset band
        ctx.setFillColor(SRGBColor(hex: "#141024")!.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(SRGBColor(hex: "#A855F7")!.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: 24))

        let image = try #require(ctx.makeImage())
        let sample = WallpaperSample(
            image: image,
            solidColor: nil,
            captureMethod: .imageFile,
            sourceDescription: "Synthetic Purple Horizon",
            signature: "test-1"
        )

        let analysis = matcher.analyze(sample: sample, extractor: extractor, strategy: .vibrant)
        #expect(analysis.matchedAccent == .purple)
        #expect(analysis.swatches.count >= 2)
    }
}
