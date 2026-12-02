import Foundation

/// Maps an extracted wallpaper color to the closest macOS system accent color
/// and synthesizes a readable custom pastel RGB highlight tint.
public struct AccentColorMatcher: Sendable {
    public init() {}

    /// Matches `color` to the closest perceptual `MacOSAccentColor`
    /// (one of Red, Orange, Yellow, Green, Blue, Purple, Pink, or Graphite).
    public func matchAccentColor(for color: SRGBColor) -> MacOSAccentColor {
        let lab = color.okLab
        let hsl = color.hsl

        // 1. Monochrome / achromatic / near-black / near-white -> Graphite
        if lab.chroma < 0.036 ||
            hsl.saturation < 0.11 ||
            lab.L < 0.09 ||
            (lab.L > 0.96 && lab.chroma < 0.048) {
            return .graphite
        }

        // 2. Hue-anchored OKLCh perceptual matching across macOS's 7 chromatic accents.
        //    We anchor primarily on perceptual OKLab hue so dark forest greens still match Green
        //    and sky/navy blues still match Blue, with gentle lightness & chroma tie-breaking
        //    (e.g. light rose leans Pink while deep crimson leans Red).
        var bestAccent: MacOSAccentColor = .blue
        var bestCost = Double.infinity

        for candidate in MacOSAccentColor.chromaticCases {
            let refLab = candidate.swatchColor.okLab
            let hueDist = SRGBColor.angularHueDistance(lab.hueDegrees, refLab.hueDegrees) / 180.0
            let lightnessDist = abs(lab.L - refLab.L)
            let chromaDist = abs(lab.chroma - refLab.chroma)

            let cost = hueDist + 0.14 * lightnessDist + 0.05 * chromaDist
            if cost < bestCost {
                bestCost = cost
                bestAccent = candidate
            }
        }

        return bestAccent
    }

    /// Generates a readable custom RGB highlight color derived directly from `color`.
    public func makeCustomHighlightColor(from color: SRGBColor) -> SRGBColor {
        color.pastelHighlightTint()
    }

    /// Convenience pipeline that analyzes a `WallpaperSample` end-to-end.
    public func analyze(
        sample: WallpaperSample,
        extractor: ColorExtractor = ColorExtractor(),
        strategy: ExtractionStrategy
    ) -> WallpaperColorAnalysis {
        if let solid = sample.solidColor {
            let matched = matchAccentColor(for: solid)
            let highlight = makeCustomHighlightColor(from: solid)
            return WallpaperColorAnalysis(
                primaryColor: solid,
                swatches: [ColorSwatch(color: solid, population: 1.0, score: 1.0)],
                matchedAccent: matched,
                customHighlightColor: highlight,
                sourceDescription: sample.sourceDescription,
                captureMethod: sample.captureMethod,
                strategy: strategy
            )
        }

        guard let image = sample.image else {
            let fallback = MacOSAccentColor.blue.swatchColor
            return WallpaperColorAnalysis(
                primaryColor: fallback,
                swatches: [ColorSwatch(color: fallback, population: 1.0, score: 1.0)],
                matchedAccent: .blue,
                customHighlightColor: makeCustomHighlightColor(from: fallback),
                sourceDescription: sample.sourceDescription,
                captureMethod: sample.captureMethod,
                strategy: strategy
            )
        }

        let (primary, swatches) = extractor.extractPalette(from: image, strategy: strategy)
        let matched = matchAccentColor(for: primary)
        let highlight = makeCustomHighlightColor(from: primary)

        return WallpaperColorAnalysis(
            primaryColor: primary,
            swatches: swatches,
            matchedAccent: matched,
            customHighlightColor: highlight,
            sourceDescription: sample.sourceDescription,
            captureMethod: sample.captureMethod,
            strategy: strategy
        )
    }
}
