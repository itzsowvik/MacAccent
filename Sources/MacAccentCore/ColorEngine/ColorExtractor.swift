import CoreGraphics
import Foundation

/// Extracts a deterministic, perceptually clustered color palette from a wallpaper image
/// using weighted k-means++ in OKLab color space.
public struct ColorExtractor: Sendable {
    private let sampleDimension: Int
    private let clusterCount: Int
    private let maxIterations: Int

    public init(sampleDimension: Int = 96, clusterCount: Int = 6, maxIterations: Int = 12) {
        self.sampleDimension = max(16, sampleDimension)
        self.clusterCount = max(2, clusterCount)
        self.maxIterations = max(4, maxIterations)
    }

    /// Extracts ordered swatches and selects the primary color according to `strategy`.
    public func extractPalette(
        from image: CGImage,
        strategy: ExtractionStrategy = .vibrant
    ) -> (primary: SRGBColor, swatches: [ColorSwatch]) {
        let pixels = downsampleToSRGB(image)
        return extractPalette(fromPixels: pixels, strategy: strategy)
    }

    /// Pure pixel-array overload (also used directly in unit tests).
    public func extractPalette(
        fromPixels pixels: [SRGBColor],
        strategy: ExtractionStrategy = .vibrant
    ) -> (primary: SRGBColor, swatches: [ColorSwatch]) {
        guard !pixels.isEmpty else {
            let fallback = MacOSAccentColor.blue.swatchColor
            return (fallback, [ColorSwatch(color: fallback, population: 1.0, score: 1.0)])
        }

        // 1. Quantize pixels into 5-bit-per-channel sRGB histogram buckets for fast, deterministic k-means
        struct Bucket {
            var rSum: Double = 0
            var gSum: Double = 0
            var bSum: Double = 0
            var count: Int = 0
        }

        var buckets: [Int: Bucket] = [:]
        buckets.reserveCapacity(min(pixels.count, 1024))

        for px in pixels {
            let rq = min(31, Int((px.red * 31.0).rounded()))
            let gq = min(31, Int((px.green * 31.0).rounded()))
            let bq = min(31, Int((px.blue * 31.0).rounded()))
            let key = (rq << 10) | (gq << 5) | bq

            var bucket = buckets[key] ?? Bucket()
            bucket.rSum += px.red
            bucket.gSum += px.green
            bucket.bSum += px.blue
            bucket.count += 1
            buckets[key] = bucket
        }

        struct WeightedPoint {
            let rgb: SRGBColor
            let lab: SRGBColor.OKLab
            let weight: Double
            let key: Int
        }

        let totalPixels = Double(pixels.count)
        let points: [WeightedPoint] = buckets
            .sorted { $0.key < $1.key } // Deterministic order
            .map { key, bucket in
                let inv = 1.0 / Double(bucket.count)
                let rgb = SRGBColor(
                    red: bucket.rSum * inv,
                    green: bucket.gSum * inv,
                    blue: bucket.bSum * inv
                )
                return WeightedPoint(
                    rgb: rgb,
                    lab: rgb.okLab,
                    weight: Double(bucket.count),
                    key: key
                )
            }

        let k = min(clusterCount, points.count)

        // Single unique color fast path (e.g. solid color wallpaper)
        if k == 1, let only = points.first {
            let swatch = ColorSwatch(color: only.rgb, population: 1.0, score: 1.0)
            return (only.rgb, [swatch])
        }

        // 2. Deterministic k-means++ initialization in OKLab space
        var centroids: [SRGBColor.OKLab] = []
        centroids.reserveCapacity(k)

        // Seed first centroid with highest-weight point (deterministic tie-break by key)
        if let firstSeed = points.max(by: { lhs, rhs in
            if lhs.weight != rhs.weight { return lhs.weight < rhs.weight }
            return lhs.key > rhs.key
        }) {
            centroids.append(firstSeed.lab)
        }

        while centroids.count < k {
            var bestPoint: WeightedPoint?
            var bestValue = -1.0
            for pt in points {
                var minDistSq = Double.infinity
                for c in centroids {
                    let d = squaredOKLabDistance(pt.lab, c)
                    if d < minDistSq { minDistSq = d }
                }
                // Weight by both squared perceptual distance and population so tiny noise specks don't steal centroids
                let value = minDistSq * pow(pt.weight, 0.5)
                if value > bestValue {
                    bestValue = value
                    bestPoint = pt
                }
            }
            guard let chosen = bestPoint else { break }
            centroids.append(chosen.lab)
        }

        // 3. Weighted k-means iterations in OKLab
        var assignments = [Int](repeating: 0, count: points.count)

        for _ in 0..<maxIterations {
            var changed = false
            for idx in points.indices {
                let lab = points[idx].lab
                var bestCluster = 0
                var bestDist = Double.infinity
                for cIdx in centroids.indices {
                    let d = squaredOKLabDistance(lab, centroids[cIdx])
                    if d < bestDist {
                        bestDist = d
                        bestCluster = cIdx
                    }
                }
                if assignments[idx] != bestCluster {
                    assignments[idx] = bestCluster
                    changed = true
                }
            }

            if !changed { break }

            var sumL = [Double](repeating: 0, count: centroids.count)
            var sumA = [Double](repeating: 0, count: centroids.count)
            var sumB = [Double](repeating: 0, count: centroids.count)
            var sumW = [Double](repeating: 0, count: centroids.count)

            for idx in points.indices {
                let c = assignments[idx]
                let w = points[idx].weight
                sumL[c] += points[idx].lab.L * w
                sumA[c] += points[idx].lab.a * w
                sumB[c] += points[idx].lab.b * w
                sumW[c] += w
            }

            for c in centroids.indices where sumW[c] > 0 {
                centroids[c] = SRGBColor.OKLab(
                    L: sumL[c] / sumW[c],
                    a: sumA[c] / sumW[c],
                    b: sumB[c] / sumW[c]
                )
            }
        }

        // 4. Compute weighted sRGB representative color + population per cluster
        struct ClusterSummary {
            var rSum: Double = 0
            var gSum: Double = 0
            var bSum: Double = 0
            var weight: Double = 0
        }

        var summaries = [ClusterSummary](repeating: ClusterSummary(), count: centroids.count)
        for idx in points.indices {
            let c = assignments[idx]
            let w = points[idx].weight
            summaries[c].rSum += points[idx].rgb.red * w
            summaries[c].gSum += points[idx].rgb.green * w
            summaries[c].bSum += points[idx].rgb.blue * w
            summaries[c].weight += w
        }

        var rawClusters: [(color: SRGBColor, population: Double)] = summaries.compactMap { s in
            guard s.weight > 0 else { return nil }
            let inv = 1.0 / s.weight
            let rgb = SRGBColor(red: s.rSum * inv, green: s.gSum * inv, blue: s.bSum * inv)
            return (rgb, s.weight / totalPixels)
        }

        // Merge perceptually near-identical clusters so the UI swatch strip stays crisp and distinct
        rawClusters = mergeSimilarClusters(rawClusters, threshold: 0.048)

        // 5. Score each cluster according to the chosen strategy
        let swatches: [ColorSwatch] = rawClusters
            .map { cluster in
                let score = scoreCluster(
                    color: cluster.color,
                    population: cluster.population,
                    strategy: strategy
                )
                return ColorSwatch(
                    color: cluster.color,
                    population: cluster.population,
                    score: score
                )
            }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.population > rhs.population
            }

        let limitedSwatches = Array(swatches.prefix(5))
        let primary = limitedSwatches.first?.color ?? MacOSAccentColor.blue.swatchColor
        return (primary, limitedSwatches)
    }

    /// Re-scores an existing swatch palette under a new strategy without re-reading the image.
    public func rescore(swatches: [ColorSwatch], strategy: ExtractionStrategy) -> (primary: SRGBColor, swatches: [ColorSwatch]) {
        guard !swatches.isEmpty else {
            let fallback = MacOSAccentColor.blue.swatchColor
            return (fallback, [])
        }
        let rescored = swatches.map { swatch in
            ColorSwatch(
                color: swatch.color,
                population: swatch.population,
                score: scoreCluster(color: swatch.color, population: swatch.population, strategy: strategy)
            )
        }.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.population > rhs.population
        }
        return (rescored[0].color, rescored)
    }

    // MARK: - Scoring

    private func scoreCluster(
        color: SRGBColor,
        population: Double,
        strategy: ExtractionStrategy
    ) -> Double {
        let lab = color.okLab
        let normalizedChroma = min(1.0, lab.chroma / 0.22)

        // Favor well-balanced midtones over near-black or washed-out white
        let distFromMidL = abs(lab.L - 0.58)
        let lightnessWeight = max(0.16, 1.0 - pow(distFromMidL / 0.58, 2.0) * 0.80)

        // Guard against tiny 0.5% specular highlights beating genuine wallpaper subjects
        let effectivePop = max(population, 0.002)
        let presenceGate = population < 0.015 ? (population / 0.015) : 1.0

        switch strategy {
        case .vibrant:
            let chromaBoost = 0.08 + 0.92 * pow(normalizedChroma, 1.35)
            return pow(effectivePop, 0.36) * chromaBoost * lightnessWeight * presenceGate

        case .balanced:
            let chromaBoost = 0.26 + 0.74 * normalizedChroma
            return pow(effectivePop, 0.65) * chromaBoost * (0.45 + 0.55 * lightnessWeight)

        case .dominant:
            return population * (0.88 + 0.12 * lightnessWeight)
        }
    }

    // MARK: - Image Downsampling

    private func downsampleToSRGB(_ image: CGImage) -> [SRGBColor] {
        let width = sampleDimension
        let height = sampleDimension
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var buffer = [UInt8](repeating: 0, count: width * height * 4)

        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return []
        }

        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var result: [SRGBColor] = []
        result.reserveCapacity(width * height)

        for i in stride(from: 0, to: buffer.count, by: 4) {
            let alpha = buffer[i + 3]
            guard alpha >= 128 else { continue }
            let aNorm = Double(alpha) / 255.0
            let r = min(1.0, (Double(buffer[i]) / 255.0) / aNorm)
            let g = min(1.0, (Double(buffer[i + 1]) / 255.0) / aNorm)
            let b = min(1.0, (Double(buffer[i + 2]) / 255.0) / aNorm)
            result.append(SRGBColor(red: r, green: g, blue: b))
        }
        return result
    }

    private func mergeSimilarClusters(
        _ clusters: [(color: SRGBColor, population: Double)],
        threshold: Double
    ) -> [(color: SRGBColor, population: Double)] {
        let sorted = clusters.sorted { $0.population > $1.population }
        var merged: [(color: SRGBColor, population: Double)] = []

        for item in sorted {
            if let existingIdx = merged.firstIndex(where: { $0.color.perceptualDistance(to: item.color) < threshold }) {
                let existing = merged[existingIdx]
                let combinedPop = existing.population + item.population
                let w1 = existing.population / combinedPop
                let w2 = item.population / combinedPop
                let blended = SRGBColor(
                    red: existing.color.red * w1 + item.color.red * w2,
                    green: existing.color.green * w1 + item.color.green * w2,
                    blue: existing.color.blue * w1 + item.color.blue * w2
                )
                merged[existingIdx] = (blended, combinedPop)
            } else {
                merged.append(item)
            }
        }
        return merged
    }

    private func squaredOKLabDistance(_ a: SRGBColor.OKLab, _ b: SRGBColor.OKLab) -> Double {
        let dL = a.L - b.L
        let da = a.a - b.a
        let db = a.b - b.b
        return dL * dL + da * da + db * db
    }
}
