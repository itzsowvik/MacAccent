#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputPath = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(
    at: outputPath.deletingLastPathComponent(),
    withIntermediateDirectories: true
)

/// Standard Apple ICNS PNG chunk types covering 1x and 2x Retina resolutions (16px..1024px).
let chunks: [(ostype: String, pixels: Int)] = [
    ("icp4", 16),    // 16x16
    ("ic11", 32),    // 16x16@2x
    ("icp5", 32),    // 32x32
    ("ic12", 64),    // 32x32@2x
    ("ic07", 128),   // 128x128
    ("ic13", 256),   // 128x128@2x
    ("ic08", 256),   // 256x256
    ("ic14", 512),   // 256x256@2x
    ("ic09", 512),   // 512x512
    ("ic10", 1024)   // 512x512@2x
]

func drawIcon(pixelSize: Int) -> CGImage? {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: pixelSize * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = size * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Deep slate gradient background card
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let bgColors = [
        CGColor(srgbRed: 0.12, green: 0.14, blue: 0.20, alpha: 1.0),
        CGColor(srgbRed: 0.06, green: 0.07, blue: 0.11, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: size * 0.5, y: size),
            end: CGPoint(x: size * 0.5, y: 0),
            options: []
        )
    }

    // Subtle specular sheen at top
    let sheenColors = [
        CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16),
        CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: size * 0.5, y: size * 0.95),
            end: CGPoint(x: size * 0.5, y: size * 0.45),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp rim border
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.setLineWidth(max(1.0, size * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // Prismatic macOS accent spectrum ring
    let center = CGPoint(x: size * 0.5, y: size * 0.5)
    let ringRadius = size * 0.275
    let ringThickness = size * 0.11

    let palette: [(CGFloat, CGFloat, CGFloat)] = [
        (0.000, 0.478, 1.000), // Blue
        (0.584, 0.239, 0.588), // Purple
        (0.969, 0.310, 0.620), // Pink
        (0.878, 0.220, 0.243), // Red
        (0.969, 0.510, 0.106), // Orange
        (1.000, 0.776, 0.000), // Yellow
        (0.384, 0.729, 0.275)  // Green
    ]

    let steps = 140
    for i in 0..<steps {
        let t0 = CGFloat(i) / CGFloat(steps)
        let t1 = CGFloat(i + 1) / CGFloat(steps) + 0.006
        let angle0 = t0 * 2.0 * .pi
        let angle1 = t1 * 2.0 * .pi

        let scaled = t0 * CGFloat(palette.count)
        let idx0 = Int(scaled) % palette.count
        let idx1 = (idx0 + 1) % palette.count
        let frac = scaled - floor(scaled)

        let r = palette[idx0].0 * (1 - frac) + palette[idx1].0 * frac
        let g = palette[idx0].1 * (1 - frac) + palette[idx1].1 * frac
        let b = palette[idx0].2 * (1 - frac) + palette[idx1].2 * frac

        ctx.saveGState()
        ctx.setStrokeColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1.0))
        ctx.setLineWidth(ringThickness)
        ctx.setLineCap(.butt)
        ctx.addArc(center: center, radius: ringRadius, startAngle: angle0, endAngle: angle1, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Center glowing accent swatch jewel
    let coreRadius = size * 0.145
    let coreRect = CGRect(
        x: center.x - coreRadius,
        y: center.y - coreRadius,
        width: coreRadius * 2,
        height: coreRadius * 2
    )
    ctx.saveGState()
    ctx.addEllipse(in: coreRect)
    ctx.clip()

    let jewelColors = [
        CGColor(srgbRed: 0.26, green: 0.76, blue: 1.0, alpha: 1.0),
        CGColor(srgbRed: 0.00, green: 0.44, blue: 1.0, alpha: 1.0)
    ] as CFArray
    if let jewelGrad = CGGradient(colorsSpace: colorSpace, colors: jewelColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            jewelGrad,
            start: CGPoint(x: center.x, y: coreRect.maxY),
            end: CGPoint(x: center.x, y: coreRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    ctx.saveGState()
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.75))
    ctx.setLineWidth(max(1.0, size * 0.015))
    ctx.strokeEllipse(in: coreRect)
    ctx.restoreGState()

    return ctx.makeImage()
}

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

var body = Data()
var cachedPNGs: [Int: Data] = [:]

for chunk in chunks {
    let pngData: Data
    if let cached = cachedPNGs[chunk.pixels] {
        pngData = cached
    } else {
        guard let cgImage = drawIcon(pixelSize: chunk.pixels) else {
            fputs("Failed to draw \(chunk.pixels)px icon\n", stderr)
            exit(1)
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let encoded = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to encode \(chunk.pixels)px PNG\n", stderr)
            exit(1)
        }
        cachedPNGs[chunk.pixels] = encoded
        pngData = encoded
    }

    body.append(contentsOf: chunk.ostype.utf8)
    appendUInt32BE(UInt32(8 + pngData.count), to: &body)
    body.append(pngData)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icns)
icns.append(body)

try icns.write(to: outputPath, options: .atomic)
