import SwiftUI
import MacAccentCore

struct AccentColorPickerRow: View {
    let activeAccent: MacOSAccentColor
    let isAutoSync: Bool
    let onSelect: (MacOSAccentColor) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("System Accent")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(isAutoSync ? "Auto: \(activeAccent.displayName)" : "Manual: \(activeAccent.displayName)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                ForEach(MacOSAccentColor.allCases) { accent in
                    let isSelected = (accent == activeAccent)
                    Button {
                        onSelect(accent)
                    } label: {
                        ZStack {
                            if accent == .multicolor {
                                Circle()
                                    .fill(
                                        AngularGradient(
                                            colors: [
                                                MacOSAccentColor.red.swiftUIColor,
                                                MacOSAccentColor.orange.swiftUIColor,
                                                MacOSAccentColor.yellow.swiftUIColor,
                                                MacOSAccentColor.green.swiftUIColor,
                                                MacOSAccentColor.blue.swiftUIColor,
                                                MacOSAccentColor.purple.swiftUIColor,
                                                MacOSAccentColor.pink.swiftUIColor,
                                                MacOSAccentColor.red.swiftUIColor
                                            ],
                                            center: .center
                                        )
                                    )
                                    .frame(width: 20, height: 20)
                            } else {
                                Circle()
                                    .fill(accent.swiftUIColor)
                                    .frame(width: 20, height: 20)
                            }

                            Circle()
                                .stroke(.black.opacity(0.14), lineWidth: 0.75)
                                .frame(width: 20, height: 20)

                            if isSelected {
                                Circle()
                                    .fill(.white)
                                    .frame(width: 7, height: 7)
                                    .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(accent.displayName)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
