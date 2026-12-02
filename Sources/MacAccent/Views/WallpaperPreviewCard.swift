import SwiftUI
import MacAccentCore

struct WallpaperPreviewCard: View {
    let previewImage: NSImage?
    let analysis: WallpaperColorAnalysis?
    let activeAccent: MacOSAccentColor
    let activeHighlight: SRGBColor?
    let selectedSwatchColor: SRGBColor?
    let isAnalyzing: Bool
    let onSelectSwatch: (ColorSwatch) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let previewImage {
                        Image(nsImage: previewImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(
                            colors: [
                                activeAccent.swiftUIColor.opacity(0.6),
                                activeAccent.swiftUIColor.opacity(0.25)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .overlay {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
                .frame(height: 118)
                .frame(maxWidth: .infinity)
                .clipped()

                // Subtle bottom scrim for crisp badge legibility
                LinearGradient(
                    colors: [.clear, .black.opacity(0.62)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 54)

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(analysis?.sourceDescription ?? "Detecting Wallpaper…")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if let method = analysis?.captureMethod.label {
                            Text(method)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }

                    Spacer(minLength: 8)

                    // Matched Accent Pill
                    HStack(spacing: 5) {
                        Circle()
                            .fill(activeAccent.swiftUIColor)
                            .frame(width: 9, height: 9)
                            .overlay(
                                Circle().stroke(.white.opacity(0.8), lineWidth: 1)
                            )
                        Text(activeAccent.displayName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial.opacity(0.9), in: Capsule())
                    .environment(\.colorScheme, .dark)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

                if isAnalyzing {
                    ProgressView()
                        .controlSize(.small)
                        .padding(8)
                        .background(.ultraThinMaterial, in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(.primary.opacity(0.12), lineWidth: 1)
            )

            // Extracted Swatch Palette + Highlight Preview
            if let swatches = analysis?.swatches, !swatches.isEmpty {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Wallpaper Palette")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            ForEach(swatches) { swatch in
                                let isChosen = (selectedSwatchColor ?? analysis?.primaryColor) == swatch.color
                                Button {
                                    onSelectSwatch(swatch)
                                } label: {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(swatch.color.swiftUIColor)
                                        .frame(width: 26, height: 22)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .stroke(
                                                    isChosen ? Color.primary : Color.primary.opacity(0.15),
                                                    lineWidth: isChosen ? 2 : 1
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .help("\(swatch.color.hexString) (\(Int((swatch.population * 100).rounded()))%) — Click to apply")
                            }
                        }
                    }

                    Spacer()

                    if let activeHighlight {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Highlight")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text("Aa")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.black.opacity(0.85))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(activeHighlight.swiftUIColor)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(.primary.opacity(0.12), lineWidth: 1)
                                )
                                .help("Text highlight color: \(activeHighlight.hexString)")
                        }
                    }
                }
            }
        }
    }
}
