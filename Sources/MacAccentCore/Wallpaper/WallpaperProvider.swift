import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit

/// Result returned by `WallpaperProvider` representing the active wallpaper's visual content.
public struct WallpaperSample: @unchecked Sendable {
    public let image: CGImage?
    public let solidColor: SRGBColor?
    public let captureMethod: WallpaperCaptureMethod
    public let sourceDescription: String
    /// Fast change fingerprint used to avoid redundant recomputation.
    public let signature: String
    /// True when the current wallpaper is procedural/aerial and could benefit from optional Live Capture permission.
    public let suggestsLiveCapturePermission: Bool

    public init(
        image: CGImage?,
        solidColor: SRGBColor?,
        captureMethod: WallpaperCaptureMethod,
        sourceDescription: String,
        signature: String,
        suggestsLiveCapturePermission: Bool = false
    ) {
        self.image = image
        self.solidColor = solidColor
        self.captureMethod = captureMethod
        self.sourceDescription = sourceDescription
        self.signature = signature
        self.suggestsLiveCapturePermission = suggestsLiveCapturePermission
    }
}

public enum WallpaperProviderError: LocalizedError, Sendable {
    case noScreenAvailable
    case wallpaperUnavailable(String)
    case screenRecordingPermissionDenied

    public var errorDescription: String? {
        switch self {
        case .noScreenAvailable:
            return "No active display was found."
        case .wallpaperUnavailable(let detail):
            return "Could not read current wallpaper (\(detail))."
        case .screenRecordingPermissionDenied:
            return "Screen Recording permission is required for Live Wallpaper Capture."
        }
    }
}

/// Multi-tier macOS wallpaper reader:
/// 1. Zero-permission reading via `Index.plist` + `NSWorkspace.desktopImageURL` (static images,
///    dynamic light/dark HEIC wallpapers, solid colors, and locally cached Aerial videos).
/// 2. Optional `ScreenCaptureKit` desktop-layer-only capture for animated/shader/procedural wallpapers.
public final class WallpaperProvider: Sendable {
    private let parser = WallpaperStoreParser()

    public init() {}

    /// Checks whether Screen Recording permission is currently granted without triggering any prompt.
    public static func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Prompts the user to grant Screen Recording permission (should only be called on explicit user action).
    @discardableResult
    public static func requestScreenRecordingPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    /// Fetches the current wallpaper for the main display.
    public func fetchCurrentWallpaper(
        preferLiveCapture: Bool,
        allowLiveCaptureFallback: Bool,
        isDarkMode: Bool
    ) async throws -> WallpaperSample {
        let displayInfo = await MainActor.run { () -> (displayID: CGDirectDisplayID, displayUUID: String?, workspaceURL: URL?)? in
            guard let screen = NSScreen.main ?? NSScreen.screens.first else {
                return nil
            }
            let screenNumber = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
            let uuidString: String? = {
                guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(screenNumber)?.takeRetainedValue() else {
                    return nil
                }
                return CFUUIDCreateString(nil, cfUUID) as String
            }()
            let workspaceURL = NSWorkspace.shared.desktopImageURL(for: screen)
            return (screenNumber, uuidString, workspaceURL)
        }

        guard let displayInfo else {
            throw WallpaperProviderError.noScreenAvailable
        }

        // Optional user preference: always use live desktop capture when permission is granted
        if preferLiveCapture && Self.hasScreenRecordingPermission() {
            if let liveSample = try? await captureLiveWallpaper(displayID: displayInfo.displayID) {
                return liveSample
            }
        }

        // Tier 1: Zero-permission Index.plist + file decoding
        let indexEntry = readIndexPlistEntry(displayUUID: displayInfo.displayUUID)

        if let indexEntry {
            switch indexEntry {
            case .solidColor(let rgb, let name):
                let label = name ?? "Solid Color (\(rgb.hexString))"
                return WallpaperSample(
                    image: makeSolidColorPreview(rgb),
                    solidColor: rgb,
                    captureMethod: .solidColor,
                    sourceDescription: label,
                    signature: "solid:\(rgb.hexString)"
                )

            case .imageFile(let url):
                if let sample = loadMediaFile(url: url, isDarkMode: isDarkMode) {
                    return sample
                }

            case .aerial(let assetID, let provider):
                if let aerialURL = findLocalAerialAsset(assetID: assetID),
                   let sample = loadMediaFile(url: aerialURL, isDarkMode: isDarkMode, forceAerialLabel: "Aerial (\(assetID.prefix(8)))") {
                    return sample
                }
                // Try ScreenCaptureKit fallback if enabled & permitted
                if allowLiveCaptureFallback && Self.hasScreenRecordingPermission(),
                   let liveSample = try? await captureLiveWallpaper(displayID: displayInfo.displayID) {
                    return liveSample
                }
                // Fall back to NSWorkspace URL if usable, while noting Live Capture can read the real frame
                if let wsURL = displayInfo.workspaceURL,
                   let sample = loadMediaFile(url: wsURL, isDarkMode: isDarkMode, suggestsLiveCapture: true) {
                    return sample
                }
                throw WallpaperProviderError.wallpaperUnavailable("Aerial wallpaper '\(provider)' is not cached locally; enable Live Capture in Settings")

            case .imageFolder(let folderURL):
                // NSWorkspace.desktopImageURL often resolves the active image inside the folder
                if let wsURL = displayInfo.workspaceURL,
                   !isDirectory(wsURL),
                   let sample = loadMediaFile(url: wsURL, isDarkMode: isDarkMode) {
                    return sample
                }
                // Otherwise try live capture if permitted
                if allowLiveCaptureFallback && Self.hasScreenRecordingPermission(),
                   let liveSample = try? await captureLiveWallpaper(displayID: displayInfo.displayID) {
                    return liveSample
                }
                // Fall back to first image inside the folder so zero-permission mode still works
                if let firstImg = firstImageInFolder(folderURL),
                   let sample = loadMediaFile(url: firstImg, isDarkMode: isDarkMode, suggestsLiveCapture: true) {
                    return sample
                }

            case .procedural(let provider):
                if allowLiveCaptureFallback && Self.hasScreenRecordingPermission(),
                   let liveSample = try? await captureLiveWallpaper(displayID: displayInfo.displayID) {
                    return liveSample
                }
                if let wsURL = displayInfo.workspaceURL,
                   let sample = loadMediaFile(url: wsURL, isDarkMode: isDarkMode, suggestsLiveCapture: true) {
                    return sample
                }
                throw WallpaperProviderError.wallpaperUnavailable("Procedural wallpaper '\(provider)' requires Live Capture")
            }
        }

        // Tier 1b: Direct NSWorkspace.desktopImageURL fallback
        if let wsURL = displayInfo.workspaceURL, !isDirectory(wsURL) {
            if let sample = loadMediaFile(url: wsURL, isDarkMode: isDarkMode) {
                return sample
            }
        }

        // Tier 2: ScreenCaptureKit fallback
        if allowLiveCaptureFallback && Self.hasScreenRecordingPermission() {
            return try await captureLiveWallpaper(displayID: displayInfo.displayID)
        }

        throw WallpaperProviderError.wallpaperUnavailable("No readable wallpaper image found")
    }

    // MARK: - Index.plist reading

    private func readIndexPlistEntry(displayUUID: String?) -> WallpaperStoreEntry? {
        let url = WallpaperStoreParser.defaultIndexPlistURL
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? parser.parse(data: data, displayUUID: displayUUID)
    }

    // MARK: - Static, Dynamic HEIC, and Video Frame Decoding

    private func loadMediaFile(
        url: URL,
        isDarkMode: Bool,
        forceAerialLabel: String? = nil,
        suggestsLiveCapture: Bool = false
    ) -> WallpaperSample? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        let ext = url.pathExtension.lowercased()
        let fileSignature = makeFileSignature(url: url, isDarkMode: isDarkMode)

        // Video file (Aerial .mov / .mp4)
        if ["mov", "mp4", "m4v"].contains(ext) {
            if let frame = extractVideoFrame(from: url) {
                return WallpaperSample(
                    image: frame,
                    solidColor: nil,
                    captureMethod: .aerialVideoFrame,
                    sourceDescription: forceAerialLabel ?? url.deletingPathExtension().lastPathComponent,
                    signature: "video:\(fileSignature)",
                    suggestsLiveCapturePermission: suggestsLiveCapture
                )
            }
            return nil
        }

        // Image / Dynamic HEIC
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let count = CGImageSourceGetCount(imageSource)
        guard count > 0 else { return nil }

        let isDynamic = count > 1
        let frameIndex = isDynamic
            ? selectDynamicFrameIndex(source: imageSource, count: count, isDarkMode: isDarkMode)
            : 0

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(imageSource, frameIndex, options as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(imageSource, frameIndex, nil) else {
            return nil
        }

        let name = forceAerialLabel ?? url.deletingPathExtension().lastPathComponent
        return WallpaperSample(
            image: cgImage,
            solidColor: nil,
            captureMethod: isDynamic ? .dynamicHEIC : .imageFile,
            sourceDescription: name,
            signature: "img:\(fileSignature):f\(frameIndex)",
            suggestsLiveCapturePermission: suggestsLiveCapture
        )
    }

    /// Picks the best frame inside a multi-frame macOS Dynamic Wallpaper `.heic` file
    /// using Apple's `apple_desktop:apr` appearance metadata or current time of day.
    private func selectDynamicFrameIndex(source: CGImageSource, count: Int, isDarkMode: Bool) -> Int {
        // Inspect XMP metadata for Apple's appearance plist (`apple_desktop:apr`)
        if let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) {
            let aprTag = CGImageMetadataCopyTagWithPath(metadata, nil, "apple_desktop:apr" as CFString)
            if let aprTag,
               let base64String = CGImageMetadataTagCopyValue(aprTag) as? String,
               let plistData = Data(base64Encoded: base64String),
               let dict = (try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)) as? [String: Any] {
                let key = isDarkMode ? "d" : "l"
                if let idx = (dict[key] as? NSNumber)?.intValue, idx >= 0 && idx < count {
                    return idx
                }
            }
        }

        // Two-frame light/dark HEIC convention: index 0 = Light, index 1 = Dark
        if count == 2 {
            return isDarkMode ? 1 : 0
        }

        // Multi-frame solar HEIC fallback: map local hour (0..23) across frames
        let hour = Calendar.current.component(.hour, from: Date())
        if isDarkMode {
            // Evening/night frames are usually near the end of solar HEIC sets
            return max(0, min(count - 1, Int(Double(count) * 0.8)))
        }
        let normalized = Double(hour) / 24.0
        return max(0, min(count - 1, Int((normalized * Double(count)).rounded(.down))))
    }

    private func extractVideoFrame(from url: URL) -> CGImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 512, height: 512)
        let targetTime = CMTime(seconds: 2.0, preferredTimescale: 600)
        if let image = try? generator.copyCGImage(at: targetTime, actualTime: nil) {
            return image
        }
        return try? generator.copyCGImage(at: .zero, actualTime: nil)
    }

    private func findLocalAerialAsset(assetID: String) -> URL? {
        let searchRoots = [
            URL(fileURLWithPath: "/Library/Application Support/com.apple.idleassetsd/Customer/4KSDR240FPS"),
            URL(fileURLWithPath: "/Library/Application Support/com.apple.idleassetsd/Customer"),
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/com.apple.mobileAssetDesktop"),
            URL(fileURLWithPath: "/System/Library/Desktop Pictures")
        ]

        let candidateNames = [
            "\(assetID).mov",
            "\(assetID).heic",
            "\(assetID).jpg",
            "\(assetID).png"
        ]

        let fm = FileManager.default
        for root in searchRoots {
            for name in candidateNames {
                let direct = root.appendingPathComponent(name)
                if fm.fileExists(atPath: direct.path) {
                    return direct
                }
            }
            if let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let fileURL as URL in enumerator {
                    if fileURL.lastPathComponent.contains(assetID) {
                        let ext = fileURL.pathExtension.lowercased()
                        if ["mov", "mp4", "heic", "jpg", "jpeg", "png"].contains(ext) {
                            return fileURL
                        }
                    }
                }
            }
        }
        return nil
    }

    private func firstImageInFolder(_ folderURL: URL) -> URL? {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let imageExts: Set<String> = ["heic", "jpg", "jpeg", "png", "tiff", "tif", "webp", "bmp"]
        return contents
            .filter { imageExts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .first
    }

    // MARK: - Tier 2: ScreenCaptureKit Live Desktop Capture

    private func captureLiveWallpaper(displayID: CGDirectDisplayID) async throws -> WallpaperSample {
        guard Self.hasScreenRecordingPermission() else {
            throw WallpaperProviderError.screenRecordingPermissionDenied
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw WallpaperProviderError.noScreenAvailable
        }

        // Exclude all normal/floating/Dock/Menu Bar windows (windowLayer >= 0)
        // plus Finder desktop icon overlay windows so ONLY the rendered desktop wallpaper remains.
        let desktopIconLayer = Int(CGWindowLevelForKey(.desktopIconWindow))
        let windowsToExclude = content.windows.filter { window in
            if window.windowLayer >= 0 {
                return true
            }
            if window.windowLayer >= desktopIconLayer &&
                window.owningApplication?.bundleIdentifier == "com.apple.finder" {
                return true
            }
            return false
        }

        let filter = SCContentFilter(display: display, excludingWindows: windowsToExclude)

        let config = SCStreamConfiguration()
        let aspect = max(0.5, min(3.0, Double(display.width) / max(1.0, Double(display.height))))
        config.width = 384
        config.height = max(128, Int((384.0 / aspect).rounded()))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )

        let pixelSig = fastImageSignature(image)
        return WallpaperSample(
            image: image,
            solidColor: nil,
            captureMethod: .liveScreenCapture,
            sourceDescription: "Live Desktop Capture",
            signature: "live:\(displayID):\(pixelSig)"
        )
    }

    // MARK: - Helpers

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func makeFileSignature(url: URL, isDarkMode: Bool) -> String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modDate = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        return "\(url.path):\(Int64(modDate)):\(size):dark=\(isDarkMode)"
    }

    private func makeSolidColorPreview(_ color: SRGBColor) -> CGImage? {
        let width = 128
        let height = 80
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.setFillColor(color.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    /// Computes a lightweight 16×16 perceptual pixel hash for live capture deduplication.
    private func fastImageSignature(_ image: CGImage) -> String {
        let side = 16
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        guard let ctx = CGContext(
            data: &bytes,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return UUID().uuidString
        }
        ctx.interpolationQuality = .low
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        // Quantize to 4-bit channels so minor animated video noise doesn't spam updates
        var hash: UInt64 = 14695981039346656037
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let r = UInt64(bytes[i] >> 4)
            let g = UInt64(bytes[i + 1] >> 4)
            let b = UInt64(bytes[i + 2] >> 4)
            let packed = (r << 8) | (g << 4) | b
            hash ^= packed
            hash &*= 1099511628211
        }
        return String(hash, radix: 16)
    }
}
