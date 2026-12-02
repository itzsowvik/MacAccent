import Foundation
import Testing
@testable import MacAccentCore

private final class MockColorPreferencesBackend: GlobalColorPreferencesBackend, @unchecked Sendable {
    var accentValue: Int?
    var aquaVariantValue: Int?
    var highlightValue: String?
    var notifyCount = 0

    func readAccentDefaultsValue() -> Int? { accentValue }
    func readAquaVariantDefaultsValue() -> Int? { aquaVariantValue }
    func readHighlightDefaultsValue() -> String? { highlightValue }
    func writeAccentDefaultsValue(_ value: Int?) { accentValue = value }
    func writeAquaVariantDefaultsValue(_ value: Int?) { aquaVariantValue = value }
    func writeHighlightDefaultsValue(_ value: String?) { highlightValue = value }
    func synchronizeAndNotify() { notifyCount += 1 }
}

@Suite("System Accent Applicator")
struct SystemAccentApplicatorTests {

    @Test("Applies custom wallpaper RGB highlight, sets Aqua variant 1, and deduplicates repeat calls")
    func applyAndDeduplicate() {
        let backend = MockColorPreferencesBackend()
        let applicator = SystemAccentApplicator(backend: backend)
        let customTint = SRGBColor(red: 0.72, green: 0.88, blue: 0.98)

        let first = applicator.apply(
            accent: .blue,
            highlightMode: .customWallpaperRGB,
            customHighlightColor: customTint
        )
        #expect(first.didChangeSystemPreferences == true)
        #expect(backend.accentValue == 4)
        #expect(backend.aquaVariantValue == 1)
        #expect(backend.highlightValue == customTint.highlightDefaultsString(label: "Other"))
        #expect(backend.notifyCount == 1)

        // Second identical apply should be a no-op
        let second = applicator.apply(
            accent: .blue,
            highlightMode: .customWallpaperRGB,
            customHighlightColor: customTint
        )
        #expect(second.didChangeSystemPreferences == false)
        #expect(backend.notifyCount == 1)
    }

    @Test("Graphite sets AppleAccentColor -1 and AppleAquaColorVariant 6")
    func graphiteSetsVariantSix() {
        let backend = MockColorPreferencesBackend()
        let applicator = SystemAccentApplicator(backend: backend)

        _ = applicator.apply(accent: .graphite, highlightMode: .matchingPreset)
        #expect(backend.accentValue == -1)
        #expect(backend.aquaVariantValue == 6)
        #expect(backend.highlightValue == MacOSAccentColor.graphite.presetHighlightDefaultsString)
        #expect(backend.notifyCount == 1)
    }

    @Test("Preset highlight mode writes Apple preset highlight string")
    func presetHighlightMode() {
        let backend = MockColorPreferencesBackend()
        let applicator = SystemAccentApplicator(backend: backend)

        _ = applicator.apply(accent: .green, highlightMode: .matchingPreset)
        #expect(backend.accentValue == 3)
        #expect(backend.aquaVariantValue == 1)
        #expect(backend.highlightValue == MacOSAccentColor.green.presetHighlightDefaultsString)
        #expect(backend.notifyCount == 1)
    }

    @Test("Disabled highlight mode leaves existing AppleHighlightColor untouched")
    func disabledHighlightMode() {
        let backend = MockColorPreferencesBackend()
        backend.highlightValue = "1.000000 0.749020 0.823529 Pink"
        let applicator = SystemAccentApplicator(backend: backend)

        _ = applicator.apply(accent: .orange, highlightMode: .disabled)
        #expect(backend.accentValue == 1)
        #expect(backend.aquaVariantValue == 1)
        #expect(backend.highlightValue == "1.000000 0.749020 0.823529 Pink")
        #expect(backend.notifyCount == 1)
    }

    @Test("Reset clears AppleAccentColor and AppleHighlightColor and restores Aqua variant 1")
    func resetToDefault() {
        let backend = MockColorPreferencesBackend()
        backend.accentValue = -1
        backend.aquaVariantValue = 6
        backend.highlightValue = "0.847059 0.847059 0.862745 Graphite"
        let applicator = SystemAccentApplicator(backend: backend)

        _ = applicator.resetToSystemDefault()
        #expect(backend.accentValue == nil)
        #expect(backend.aquaVariantValue == 1)
        #expect(backend.highlightValue == nil)
        #expect(applicator.currentAccentColor() == .multicolor)
        #expect(backend.notifyCount == 1)
    }
}
