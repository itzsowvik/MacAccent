import SwiftUI
import MacAccentCore

struct MenuBarPopoverView: View {
    @Bindable var controller: AccentController

    private static let pollOptions: [(label: String, seconds: TimeInterval)] = [
        ("Events Only", 0),
        ("5 sec", 5),
        ("15 sec", 15),
        ("30 sec", 30),
        ("1 min", 60),
        ("5 min", 300)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            WallpaperPreviewCard(
                previewImage: controller.previewImage,
                analysis: controller.analysis,
                activeAccent: controller.activeAccent,
                activeHighlight: controller.activeHighlightColor,
                selectedSwatchColor: controller.selectedSwatchColor,
                isAnalyzing: controller.isAnalyzing,
                onSelectSwatch: { swatch in
                    controller.selectExtractedSwatch(swatch)
                }
            )

            if let error = controller.lastError {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 11))
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if controller.suggestsLiveCapture && !controller.hasScreenRecordingPermission {
                liveCaptureNotice
            }

            // Auto-Sync primary toggle
            Toggle(isOn: Binding(
                get: { controller.settings.autoSyncEnabled },
                set: { controller.setAutoSync($0) }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Match Wallpaper Automatically")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Updates accent color whenever your wallpaper changes")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            // Extraction Strategy
            VStack(alignment: .leading, spacing: 5) {
                Text("Color Extraction")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Picker("Color Extraction", selection: Binding(
                    get: { controller.settings.extractionStrategy },
                    set: { controller.setExtractionStrategy($0) }
                )) {
                    ForEach(ExtractionStrategy.allCases) { strategy in
                        Text(strategy.displayName).tag(strategy)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Highlight Sync Mode
            VStack(alignment: .leading, spacing: 5) {
                Text("Text Highlight Color")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Picker("Highlight Color", selection: Binding(
                    get: { controller.settings.highlightSyncMode },
                    set: { controller.setHighlightSyncMode($0) }
                )) {
                    ForEach(HighlightSyncMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Manual System Accent Color Picker
            AccentColorPickerRow(
                activeAccent: controller.activeAccent,
                isAutoSync: controller.settings.autoSyncEnabled,
                onSelect: { accent in
                    controller.selectManualAccent(accent)
                }
            )

            if controller.showSettings {
                Divider()
                settingsSection
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Divider()
            footerSection
        }
        .padding(14)
        .frame(width: 326)
        .onAppear {
            controller.refreshSystemStatus()
        }
    }

    // MARK: - Subviews

    private var headerSection: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(controller.settings.autoSyncEnabled ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                Text("MacAccent")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(controller.settings.autoSyncEnabled ? "Auto" : "Manual")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(controller.settings.autoSyncEnabled ? .green : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        (controller.settings.autoSyncEnabled ? Color.green : Color.secondary).opacity(0.14),
                        in: Capsule()
                    )
            }

            Spacer()

            Button {
                controller.refreshNow(forceReapply: true, reason: "Manual Refresh")
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .help("Re-analyze wallpaper now")

            Button {
                withAnimation(.snappy(duration: 0.18)) {
                    controller.showSettings.toggle()
                }
            } label: {
                Image(systemName: controller.showSettings ? "gearshape.fill" : "gearshape")
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .help("Preferences")
        }
    }

    private var liveCaptureNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles.tv")
                .font(.system(size: 13))
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text("Animated / Aerial Wallpaper Detected")
                    .font(.system(size: 11, weight: .semibold))
                Text("Grant optional Screen Recording access to sample live wallpaper frames.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Enable") {
                controller.requestScreenRecordingPermission()
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Preferences")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            // Launch at Login
            VStack(alignment: .leading, spacing: 2) {
                Toggle(isOn: Binding(
                    get: { controller.loginItemStatus == .enabled },
                    set: { controller.setLaunchAtLogin($0) }
                )) {
                    Text("Launch at Login")
                        .font(.system(size: 12))
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(controller.loginItemStatus == .unavailableUnbundled)

                if controller.loginItemStatus == .unavailableUnbundled ||
                    controller.loginItemStatus == .requiresApproval {
                    Text(controller.loginItemStatus.description)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            // Colored Menu Bar Icon
            Toggle(isOn: Binding(
                get: { controller.settings.coloredMenuBarIcon },
                set: { controller.setColoredMenuBarIcon($0) }
            )) {
                Text("Colored Menu Bar Icon")
                    .font(.system(size: 12))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            // Background Poll Interval
            HStack {
                Text("Fallback Check")
                    .font(.system(size: 12))
                Spacer()
                Picker("Fallback Check", selection: Binding(
                    get: { controller.settings.pollingIntervalSeconds },
                    set: { controller.setPollingInterval($0) }
                )) {
                    ForEach(Self.pollOptions, id: \.seconds) { opt in
                        Text(opt.label).tag(opt.seconds)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 118)
            }

            // Live Capture (ScreenCaptureKit)
            Toggle(isOn: Binding(
                get: { controller.settings.liveCaptureFallbackEnabled },
                set: { controller.setLiveCaptureFallback($0) }
            )) {
                Text("Live Capture Fallback (Aerials)")
                    .font(.system(size: 12))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: Binding(
                get: { controller.settings.preferLiveCapture },
                set: { controller.setPreferLiveCapture($0) }
            )) {
                Text("Always Sample Live Desktop")
                    .font(.system(size: 12))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            HStack {
                Text("Screen Recording:")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(controller.hasScreenRecordingPermission ? "Granted" : "Not Granted")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(controller.hasScreenRecordingPermission ? .green : .secondary)
                Spacer()
                if !controller.hasScreenRecordingPermission {
                    Button("Grant…") {
                        controller.requestScreenRecordingPermission()
                    }
                    .controlSize(.mini)
                } else {
                    Button("Settings") {
                        controller.openScreenRecordingSettings()
                    }
                    .controlSize(.mini)
                }
            }

            HStack {
                Button("Reset to Multicolor") {
                    controller.resetToMacOSDefault()
                }
                .controlSize(.small)

                Spacer()
            }
            .padding(.top, 2)
        }
    }

    private var footerSection: some View {
        HStack {
            if let date = controller.lastSyncDate {
                Text("Synced \(date, style: .relative) ago")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            } else {
                Text("Watching wallpaper changes")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}
