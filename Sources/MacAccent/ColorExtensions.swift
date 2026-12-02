import AppKit
import SwiftUI
import MacAccentCore

extension SRGBColor {
    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: 1.0)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
    }

    /// Returns a readable foreground color (white or dark charcoal) over this color.
    var contrastingForeground: Color {
        relativeLuminance > 0.42 ? Color.black.opacity(0.85) : Color.white
    }
}

extension MacOSAccentColor {
    var swiftUIColor: Color {
        swatchColor.swiftUIColor
    }
}

/// Renders a crisp Retina macOS menu bar icon reflecting the active accent color or paused state.
enum MenuBarIconRenderer {
    static func render(
        accent: MacOSAccentColor,
        autoSyncEnabled: Bool,
        colored: Bool
    ) -> NSImage {
        let size = NSSize(width: 18, height: 18)

        if !colored {
            let symbolName = autoSyncEnabled ? "paintpalette.fill" : "paintpalette"
            if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MacAccent") {
                let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                let configured = symbol.withSymbolConfiguration(config) ?? symbol
                configured.isTemplate = true
                return configured
            }
        }

        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)

            // Outer ring
            let outerRect = NSRect(x: 2, y: 2, width: 14, height: 14)
            let outerPath = NSBezierPath(ovalIn: outerRect)
            outerPath.lineWidth = 1.6

            if accent == .multicolor && autoSyncEnabled {
                // Draw subtle segmented multicolor ring
                let colors: [NSColor] = [
                    MacOSAccentColor.red.swatchColor.nsColor,
                    MacOSAccentColor.orange.swatchColor.nsColor,
                    MacOSAccentColor.yellow.swatchColor.nsColor,
                    MacOSAccentColor.green.swatchColor.nsColor,
                    MacOSAccentColor.blue.swatchColor.nsColor,
                    MacOSAccentColor.purple.swatchColor.nsColor,
                    MacOSAccentColor.pink.swatchColor.nsColor
                ]
                let step = 360.0 / Double(colors.count)
                for (i, color) in colors.enumerated() {
                    let seg = NSBezierPath()
                    seg.appendArc(
                        withCenter: center,
                        radius: 6.5,
                        startAngle: CGFloat(Double(i) * step),
                        endAngle: CGFloat(Double(i + 1) * step + 4),
                        clockwise: false
                    )
                    seg.lineWidth = 2.0
                    color.setStroke()
                    seg.stroke()
                }
            } else {
                let ringAlpha: CGFloat = autoSyncEnabled ? 0.95 : 0.45
                accent.swatchColor.nsColor.withAlphaComponent(ringAlpha).setStroke()
                outerPath.stroke()
            }

            // Inner swatch dot (filled when auto-sync is active, hollow/muted when paused)
            let innerRect = NSRect(x: 5.25, y: 5.25, width: 7.5, height: 7.5)
            let innerPath = NSBezierPath(ovalIn: innerRect)
            if autoSyncEnabled {
                accent.swatchColor.nsColor.setFill()
                innerPath.fill()
            } else {
                accent.swatchColor.nsColor.withAlphaComponent(0.35).setFill()
                innerPath.fill()
            }

            return true
        }

        image.isTemplate = false
        return image
    }
}
