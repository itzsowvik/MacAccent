import Foundation

/// Abstraction over macOS global preferences (`NSGlobalDomain`) and distributed color notifications,
/// allowing unit tests to verify behavior without mutating the host system's accent color.
public protocol GlobalColorPreferencesBackend: Sendable {
    func readAccentDefaultsValue() -> Int?
    func readAquaVariantDefaultsValue() -> Int?
    func readHighlightDefaultsValue() -> String?
    func writeAccentDefaultsValue(_ value: Int?)
    func writeAquaVariantDefaultsValue(_ value: Int?)
    func writeHighlightDefaultsValue(_ value: String?)
    func synchronizeAndNotify()
}

/// Production backend writing directly to `kCFPreferencesAnyApplication` (`NSGlobalDomain`)
/// and broadcasting system-wide CoreFoundation & Distributed notifications with
/// `kCFNotificationDeliverImmediately | kCFNotificationPostToAllSessions` so running apps
/// immediately reload `NSColor.controlAccentColor` and `AppleHighlightColor`.
public final class CFPreferencesColorBackend: GlobalColorPreferencesBackend, Sendable {
    private static let accentKey = "AppleAccentColor"
    private static let aquaVariantKey = "AppleAquaColorVariant"
    private static let highlightKey = "AppleHighlightColor"

    public init() {}

    public func readAccentDefaultsValue() -> Int? {
        synchronizeRead()
        guard let raw = CFPreferencesCopyValue(
            Self.accentKey as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) else {
            return nil
        }
        return (raw as? NSNumber)?.intValue
    }

    public func readAquaVariantDefaultsValue() -> Int? {
        synchronizeRead()
        guard let raw = CFPreferencesCopyValue(
            Self.aquaVariantKey as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) else {
            return nil
        }
        return (raw as? NSNumber)?.intValue
    }

    public func readHighlightDefaultsValue() -> String? {
        synchronizeRead()
        guard let raw = CFPreferencesCopyValue(
            Self.highlightKey as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) else {
            return nil
        }
        return raw as? String
    }

    public func writeAccentDefaultsValue(_ value: Int?) {
        let cfValue: CFPropertyList? = value.map { NSNumber(value: $0) }
        CFPreferencesSetValue(
            Self.accentKey as CFString,
            cfValue,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
    }

    public func writeAquaVariantDefaultsValue(_ value: Int?) {
        let cfValue: CFPropertyList? = value.map { NSNumber(value: $0) }
        CFPreferencesSetValue(
            Self.aquaVariantKey as CFString,
            cfValue,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
    }

    public func writeHighlightDefaultsValue(_ value: String?) {
        let cfValue: CFPropertyList? = value.map { $0 as CFString }
        CFPreferencesSetValue(
            Self.highlightKey as CFString,
            cfValue,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
    }

    public func synchronizeAndNotify() {
        CFPreferencesSynchronize(
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)

        // Post via CoreFoundation Distributed Center with both DeliverImmediately and PostToAllSessions
        // so running AppKit/SwiftUI processes and system UI services reload controlAccentColor live.
        let cfCenter = CFNotificationCenterGetDistributedCenter()
        let options = CFOptionFlags(kCFNotificationDeliverImmediately | kCFNotificationPostToAllSessions)

        CFNotificationCenterPostNotificationWithOptions(
            cfCenter,
            CFNotificationName("AppleAquaColorVariantChanged" as CFString),
            nil,
            nil,
            options
        )
        CFNotificationCenterPostNotificationWithOptions(
            cfCenter,
            CFNotificationName("AppleColorPreferencesChangedNotification" as CFString),
            nil,
            nil,
            options
        )
    }

    private func synchronizeRead() {
        CFPreferencesSynchronize(
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
    }
}

/// Result describing whether system preferences were actually changed.
public struct AccentApplyResult: Equatable, Sendable {
    public let accent: MacOSAccentColor
    public let highlightValue: String?
    public let didChangeSystemPreferences: Bool

    public init(accent: MacOSAccentColor, highlightValue: String?, didChangeSystemPreferences: Bool) {
        self.accent = accent
        self.highlightValue = highlightValue
        self.didChangeSystemPreferences = didChangeSystemPreferences
    }
}

/// Applies macOS system accent, Aqua color variant, and highlight colors cleanly with deduplication.
public final class SystemAccentApplicator: Sendable {
    private let backend: GlobalColorPreferencesBackend

    public init(backend: GlobalColorPreferencesBackend = CFPreferencesColorBackend()) {
        self.backend = backend
    }

    public func currentAccentColor() -> MacOSAccentColor {
        MacOSAccentColor(defaultsValue: backend.readAccentDefaultsValue())
    }

    public func currentHighlightColor() -> SRGBColor? {
        guard let raw = backend.readHighlightDefaultsValue() else {
            return nil
        }
        return SRGBColor.fromHighlightDefaultsString(raw)
    }

    /// Applies the requested accent color, Aqua variant (6 for Graphite, 1 for chromatic/default),
    /// and highlight sync mode to macOS. Avoids redundant writes and notifications when already in sync.
    @discardableResult
    public func apply(
        accent: MacOSAccentColor,
        highlightMode: HighlightSyncMode,
        customHighlightColor: SRGBColor? = nil,
        forceNotify: Bool = false
    ) -> AccentApplyResult {
        let existingAccent = backend.readAccentDefaultsValue()
        let desiredAccent = accent.defaultsValue

        let existingVariant = backend.readAquaVariantDefaultsValue()
        let desiredVariant = (accent == .graphite) ? 6 : 1

        let existingHighlight = backend.readHighlightDefaultsValue()
        let desiredHighlight: String?
        let shouldTouchHighlight: Bool

        switch highlightMode {
        case .disabled:
            shouldTouchHighlight = false
            desiredHighlight = existingHighlight

        case .matchingPreset:
            shouldTouchHighlight = true
            desiredHighlight = accent.presetHighlightDefaultsString

        case .customWallpaperRGB:
            shouldTouchHighlight = true
            if accent == .multicolor {
                desiredHighlight = nil
            } else if let customHighlightColor {
                desiredHighlight = customHighlightColor.highlightDefaultsString(label: "Other")
            } else {
                desiredHighlight = accent.presetHighlightDefaultsString
            }
        }

        let accentChanged = existingAccent != desiredAccent
        let variantChanged = existingVariant != desiredVariant
        let highlightChanged = shouldTouchHighlight && (existingHighlight != desiredHighlight)

        guard accentChanged || variantChanged || highlightChanged || forceNotify else {
            return AccentApplyResult(
                accent: accent,
                highlightValue: desiredHighlight,
                didChangeSystemPreferences: false
            )
        }

        if accentChanged || forceNotify {
            backend.writeAccentDefaultsValue(desiredAccent)
        }
        if variantChanged || forceNotify {
            backend.writeAquaVariantDefaultsValue(desiredVariant)
        }
        if shouldTouchHighlight && (highlightChanged || forceNotify) {
            backend.writeHighlightDefaultsValue(desiredHighlight)
        }

        backend.synchronizeAndNotify()

        return AccentApplyResult(
            accent: accent,
            highlightValue: desiredHighlight,
            didChangeSystemPreferences: true
        )
    }

    /// Resets `AppleAccentColor`, `AppleAquaColorVariant`, and `AppleHighlightColor` back to macOS defaults.
    @discardableResult
    public func resetToSystemDefault() -> AccentApplyResult {
        backend.writeAccentDefaultsValue(nil)
        backend.writeAquaVariantDefaultsValue(1)
        backend.writeHighlightDefaultsValue(nil)
        backend.synchronizeAndNotify()
        return AccentApplyResult(accent: .multicolor, highlightValue: nil, didChangeSystemPreferences: true)
    }
}
