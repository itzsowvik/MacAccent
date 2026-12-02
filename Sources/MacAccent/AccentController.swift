import AppKit
import Foundation
import Observation
import MacAccentCore

/// Central background orchestrator for MacAccent.
/// Connects wallpaper monitoring, perceptual color analysis, and macOS system preference updates.
@MainActor
@Observable
public final class AccentController {
    public var settings: AppSettings
    public private(set) var analysis: WallpaperColorAnalysis?
    public private(set) var previewImage: NSImage?
    public private(set) var activeAccent: MacOSAccentColor
    public private(set) var activeHighlightColor: SRGBColor?
    public private(set) var isAnalyzing: Bool = false
    public private(set) var lastError: String?
    public private(set) var lastTriggerLabel: String?
    public private(set) var lastSyncDate: Date?
    public private(set) var suggestsLiveCapture: Bool = false
    public private(set) var hasScreenRecordingPermission: Bool = false
    public private(set) var loginItemStatus: LoginItemManager.Status = .disabled
    public private(set) var selectedSwatchColor: SRGBColor?
    public var showSettings: Bool = false

    private let settingsStore: SettingsStore
    private let wallpaperProvider: WallpaperProvider
    private let wallpaperMonitor: WallpaperMonitor
    private let colorExtractor: ColorExtractor
    private let matcher: AccentColorMatcher
    private let applicator: SystemAccentApplicator
    private let loginItemManager: LoginItemManager

    private var lastSignature: String?
    private var lastSample: WallpaperSample?
    private var refreshTask: Task<Void, Never>?
    private var hasStarted = false

    public init(
        settingsStore: SettingsStore = SettingsStore(),
        wallpaperProvider: WallpaperProvider = WallpaperProvider(),
        wallpaperMonitor: WallpaperMonitor = WallpaperMonitor(),
        colorExtractor: ColorExtractor = ColorExtractor(),
        matcher: AccentColorMatcher = AccentColorMatcher(),
        applicator: SystemAccentApplicator = SystemAccentApplicator(),
        loginItemManager: LoginItemManager = LoginItemManager()
    ) {
        self.settingsStore = settingsStore
        self.wallpaperProvider = wallpaperProvider
        self.wallpaperMonitor = wallpaperMonitor
        self.colorExtractor = colorExtractor
        self.matcher = matcher
        self.applicator = applicator
        self.loginItemManager = loginItemManager

        let loaded = settingsStore.load()
        self.settings = loaded
        self.activeAccent = applicator.currentAccentColor()
        self.activeHighlightColor = applicator.currentHighlightColor()
        self.hasScreenRecordingPermission = WallpaperProvider.hasScreenRecordingPermission()
        self.loginItemStatus = loginItemManager.status()
    }

    public func start() {
        guard !hasStarted else { return }
        hasStarted = true

        refreshSystemStatus()

        wallpaperMonitor.start(pollingInterval: settings.pollingIntervalSeconds) { [weak self] reason in
            guard let self else { return }
            self.handleWallpaperTrigger(reason)
        }

        // Perform initial wallpaper scan and enforce system accent sync immediately on launch
        refreshNow(forceReapply: true, reason: "Startup")
    }

    public func stop() {
        hasStarted = false
        refreshTask?.cancel()
        wallpaperMonitor.stop()
    }

    public func refreshSystemStatus() {
        hasScreenRecordingPermission = WallpaperProvider.hasScreenRecordingPermission()
        loginItemStatus = loginItemManager.status()
        activeAccent = applicator.currentAccentColor()
        activeHighlightColor = applicator.currentHighlightColor()
    }

    // MARK: - User Actions

    public func refreshNow(forceReapply: Bool = true, reason: String = "Manual Refresh") {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performSync(forceReapply: forceReapply, reason: reason)
        }
    }

    public func setAutoSync(_ enabled: Bool) {
        settings.autoSyncEnabled = enabled
        if enabled {
            settings.manualOverrideAccent = nil
            selectedSwatchColor = nil
        }
        persistSettings()

        if enabled {
            refreshNow(forceReapply: true, reason: "Auto-Sync Enabled")
        }
    }

    public func setExtractionStrategy(_ strategy: ExtractionStrategy) {
        guard settings.extractionStrategy != strategy else { return }
        settings.extractionStrategy = strategy
        selectedSwatchColor = nil
        persistSettings()

        if let sample = lastSample {
            let updated = matcher.analyze(sample: sample, extractor: colorExtractor, strategy: strategy)
            analysis = updated
            if settings.autoSyncEnabled {
                applyAnalysis(updated, forceNotify: true)
            }
        } else {
            refreshNow(forceReapply: true, reason: "Strategy Changed")
        }
    }

    public func setHighlightSyncMode(_ mode: HighlightSyncMode) {
        guard settings.highlightSyncMode != mode else { return }
        settings.highlightSyncMode = mode
        persistSettings()

        if settings.autoSyncEnabled, let analysis {
            let customHighlight = selectedSwatchColor.map { matcher.makeCustomHighlightColor(from: $0) }
                ?? analysis.customHighlightColor
            let accent = selectedSwatchColor.map { matcher.matchAccentColor(for: $0) }
                ?? analysis.matchedAccent
            applyColor(accent: accent, customHighlight: customHighlight, forceNotify: true)
        } else {
            let customHighlight = selectedSwatchColor.map { matcher.makeCustomHighlightColor(from: $0) }
                ?? analysis?.customHighlightColor
            applyColor(accent: activeAccent, customHighlight: customHighlight, forceNotify: true)
        }
    }

    /// Selects a specific extracted swatch from the wallpaper palette.
    public func selectExtractedSwatch(_ swatch: ColorSwatch) {
        selectedSwatchColor = swatch.color
        let matched = matcher.matchAccentColor(for: swatch.color)
        let customHighlight = matcher.makeCustomHighlightColor(from: swatch.color)
        settings.manualOverrideAccent = nil
        persistSettings()
        applyColor(accent: matched, customHighlight: customHighlight, forceNotify: true)
    }

    /// Manually sets a specific macOS system accent color (pauses auto-sync until re-enabled).
    public func selectManualAccent(_ accent: MacOSAccentColor) {
        settings.autoSyncEnabled = false
        settings.manualOverrideAccent = accent
        selectedSwatchColor = nil
        persistSettings()

        let customHighlight: SRGBColor? = (settings.highlightSyncMode == .customWallpaperRGB)
            ? accent.presetHighlightColor
            : nil
        applyColor(accent: accent, customHighlight: customHighlight, forceNotify: true)
    }

    /// Resets macOS back to Multicolor & default Highlight Color and pauses auto-sync.
    public func resetToMacOSDefault() {
        settings.autoSyncEnabled = false
        settings.manualOverrideAccent = .multicolor
        selectedSwatchColor = nil
        persistSettings()

        _ = applicator.resetToSystemDefault()
        activeAccent = .multicolor
        activeHighlightColor = nil
        lastSyncDate = Date()
        lastTriggerLabel = "Reset to Multicolor"
    }

    public func setPollingInterval(_ interval: TimeInterval) {
        settings.pollingIntervalSeconds = interval
        persistSettings()
        wallpaperMonitor.updatePollingInterval(interval)
    }

    public func setColoredMenuBarIcon(_ enabled: Bool) {
        settings.coloredMenuBarIcon = enabled
        persistSettings()
    }

    public func setLiveCaptureFallback(_ enabled: Bool) {
        settings.liveCaptureFallbackEnabled = enabled
        persistSettings()
        if enabled && hasScreenRecordingPermission {
            refreshNow(forceReapply: true, reason: "Live Capture Updated")
        }
    }

    public func setPreferLiveCapture(_ enabled: Bool) {
        settings.preferLiveCapture = enabled
        persistSettings()
        if enabled && !hasScreenRecordingPermission {
            requestScreenRecordingPermission()
        } else {
            refreshNow(forceReapply: true, reason: "Capture Mode Updated")
        }
    }

    public func requestScreenRecordingPermission() {
        WallpaperProvider.requestScreenRecordingPermission()
        hasScreenRecordingPermission = WallpaperProvider.hasScreenRecordingPermission()
        if hasScreenRecordingPermission {
            refreshNow(forceReapply: true, reason: "Live Capture Granted")
        }
    }

    public func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try loginItemManager.setEnabled(enabled)
            lastError = nil
        } catch {
            lastError = "Launch at Login failed: \(error.localizedDescription)"
        }
        loginItemStatus = loginItemManager.status()
    }

    // MARK: - Internal Sync Pipeline

    private func handleWallpaperTrigger(_ reason: WallpaperMonitor.TriggerReason) {
        // Periodic checks only run when auto-sync is active
        if reason == .periodicCheck && !settings.autoSyncEnabled {
            return
        }
        refreshNow(forceReapply: false, reason: reason.rawValue)
    }

    private func performSync(forceReapply: Bool, reason: String) async {
        isAnalyzing = true
        defer { isAnalyzing = false }

        hasScreenRecordingPermission = WallpaperProvider.hasScreenRecordingPermission()
        let isDarkMode = isSystemDarkAppearance()
        let preferLive = settings.preferLiveCapture
        let allowFallback = settings.liveCaptureFallbackEnabled
        let strategy = settings.extractionStrategy

        do {
            let sample = try await wallpaperProvider.fetchCurrentWallpaper(
                preferLiveCapture: preferLive,
                allowLiveCaptureFallback: allowFallback,
                isDarkMode: isDarkMode
            )

            guard !Task.isCancelled else { return }

            suggestsLiveCapture = sample.suggestsLiveCapturePermission && !hasScreenRecordingPermission
            lastError = nil

            let signatureChanged = (sample.signature != lastSignature)
            if !signatureChanged && !forceReapply, let existingAnalysis = analysis {
                // Even if wallpaper didn't change, verify macOS didn't drift from our expected accent when auto-sync is on
                if settings.autoSyncEnabled {
                    let targetAccent = selectedSwatchColor.map { matcher.matchAccentColor(for: $0) }
                        ?? existingAnalysis.matchedAccent
                    if applicator.currentAccentColor() != targetAccent {
                        let targetHighlight = selectedSwatchColor.map { matcher.makeCustomHighlightColor(from: $0) }
                            ?? existingAnalysis.customHighlightColor
                        applyColor(accent: targetAccent, customHighlight: targetHighlight, forceNotify: true)
                    }
                }
                return
            }

            lastSignature = sample.signature
            lastSample = sample
            selectedSwatchColor = nil

            if let cgImage = sample.image {
                previewImage = NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: cgImage.width, height: cgImage.height)
                )
            } else {
                previewImage = nil
            }

            // Run color extraction off the main actor so UI never stutters
            let extractor = self.colorExtractor
            let matcher = self.matcher
            let computedAnalysis = await Task.detached(priority: .userInitiated) {
                matcher.analyze(sample: sample, extractor: extractor, strategy: strategy)
            }.value

            guard !Task.isCancelled else { return }

            self.analysis = computedAnalysis
            self.lastTriggerLabel = reason

            if settings.autoSyncEnabled {
                applyAnalysis(computedAnalysis, forceNotify: forceReapply)
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.lastError = error.localizedDescription
            self.suggestsLiveCapture = !hasScreenRecordingPermission
        }
    }

    private func applyAnalysis(_ analysis: WallpaperColorAnalysis, forceNotify: Bool) {
        applyColor(
            accent: analysis.matchedAccent,
            customHighlight: analysis.customHighlightColor,
            forceNotify: forceNotify
        )
    }

    private func applyColor(accent: MacOSAccentColor, customHighlight: SRGBColor?, forceNotify: Bool) {
        let result = applicator.apply(
            accent: accent,
            highlightMode: settings.highlightSyncMode,
            customHighlightColor: customHighlight,
            forceNotify: forceNotify
        )
        activeAccent = result.accent
        if let rawHighlight = result.highlightValue {
            activeHighlightColor = SRGBColor.fromHighlightDefaultsString(rawHighlight)
        } else {
            activeHighlightColor = applicator.currentHighlightColor()
        }
        if result.didChangeSystemPreferences || lastSyncDate == nil {
            lastSyncDate = Date()
        }
    }

    private func isSystemDarkAppearance() -> Bool {
        let match = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        if let match {
            return match == .darkAqua
        }
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
        return style?.lowercased() == "dark"
    }

    private func persistSettings() {
        settingsStore.save(settings)
    }
}
