import Foundation

/// Persistent user configuration for MacAccent.
public struct AppSettings: Equatable, Codable, Sendable {
    /// Whether MacAccent automatically tracks wallpaper changes and updates system accent color.
    public var autoSyncEnabled: Bool

    /// How the primary color is chosen from the wallpaper's clusters.
    public var extractionStrategy: ExtractionStrategy

    /// How `AppleHighlightColor` is synced alongside `AppleAccentColor`.
    public var highlightSyncMode: HighlightSyncMode

    /// Optional fallback to ScreenCaptureKit for procedural/Aerial/video wallpapers when file reading isn't available.
    public var liveCaptureFallbackEnabled: Bool

    /// Optional preference to always use Live Capture (when Screen Recording permission is granted).
    public var preferLiveCapture: Bool

    /// Lightweight periodic poll interval in seconds (0 disables periodic polling; event watchers stay active).
    public var pollingIntervalSeconds: TimeInterval

    /// Whether to show a colored indicator dot in the macOS menu bar icon.
    public var coloredMenuBarIcon: Bool

    /// Optional manual accent override when auto-sync is paused.
    public var manualOverrideAccent: MacOSAccentColor?

    public init(
        autoSyncEnabled: Bool = true,
        extractionStrategy: ExtractionStrategy = .vibrant,
        highlightSyncMode: HighlightSyncMode = .customWallpaperRGB,
        liveCaptureFallbackEnabled: Bool = true,
        preferLiveCapture: Bool = false,
        pollingIntervalSeconds: TimeInterval = 5,
        coloredMenuBarIcon: Bool = true,
        manualOverrideAccent: MacOSAccentColor? = nil
    ) {
        self.autoSyncEnabled = autoSyncEnabled
        self.extractionStrategy = extractionStrategy
        self.highlightSyncMode = highlightSyncMode
        self.liveCaptureFallbackEnabled = liveCaptureFallbackEnabled
        self.preferLiveCapture = preferLiveCapture
        self.pollingIntervalSeconds = pollingIntervalSeconds
        self.coloredMenuBarIcon = coloredMenuBarIcon
        self.manualOverrideAccent = manualOverrideAccent
    }
}

/// Persists `AppSettings` in `UserDefaults`.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "com.macaccent.settings.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    public func save(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
