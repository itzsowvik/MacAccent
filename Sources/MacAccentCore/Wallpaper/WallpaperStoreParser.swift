import Foundation

/// Parsed representation of the active desktop wallpaper entry inside macOS's
/// `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`.
public enum WallpaperStoreEntry: Equatable, Sendable {
    case imageFile(URL)
    case imageFolder(URL)
    case solidColor(SRGBColor, name: String?)
    case aerial(assetID: String, provider: String)
    case procedural(provider: String)
}

/// Pure parser for macOS 14+ `com.apple.wallpaper/Store/Index.plist`.
public struct WallpaperStoreParser: Sendable {
    public init() {}

    public static var defaultIndexPlistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("com.apple.wallpaper")
            .appendingPathComponent("Store")
            .appendingPathComponent("Index.plist")
    }

    public static var defaultStoreDirectoryURL: URL {
        defaultIndexPlistURL.deletingLastPathComponent()
    }

    /// Parses `Index.plist` data and resolves the most likely active desktop wallpaper entry
    /// for the optional display UUID.
    public func parse(data: Data, displayUUID: String? = nil) throws -> WallpaperStoreEntry? {
        let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let root = plist as? [String: Any] else {
            return nil
        }
        return parseRootDictionary(root, displayUUID: displayUUID)
    }

    public func parseRootDictionary(_ root: [String: Any], displayUUID: String? = nil) -> WallpaperStoreEntry? {
        struct Candidate {
            let entry: WallpaperStoreEntry
            let lastSet: Date
            let priority: Int
        }

        var candidates: [Candidate] = []

        func considerDesktopDict(_ container: [String: Any]?, priority: Int) {
            guard let container,
                  let desktop = container["Desktop"] as? [String: Any],
                  let content = desktop["Content"] as? [String: Any],
                  let choices = content["Choices"] as? [[String: Any]],
                  let firstChoice = choices.first,
                  let entry = parseChoice(firstChoice) else {
                return
            }
            let lastSet = (desktop["LastSet"] as? Date)
                ?? (desktop["LastUse"] as? Date)
                ?? Date.distantPast
            candidates.append(Candidate(entry: entry, lastSet: lastSet, priority: priority))
        }

        // 1. AllSpacesAndDisplays (when "Show on all Spaces" is active)
        considerDesktopDict(root["AllSpacesAndDisplays"] as? [String: Any], priority: 30)

        // 2. Display-specific entries
        if let displays = root["Displays"] as? [String: Any] {
            if let displayUUID, let matching = displays[displayUUID] as? [String: Any] {
                considerDesktopDict(matching, priority: 40)
            } else {
                for (_, value) in displays {
                    considerDesktopDict(value as? [String: Any], priority: 20)
                }
            }
        }

        // 3. Space-specific entries
        if let spaces = root["Spaces"] as? [String: Any] {
            for (_, spaceObj) in spaces {
                guard let spaceDict = spaceObj as? [String: Any] else { continue }
                if let displayUUID,
                   let spaceDisplays = spaceDict["Displays"] as? [String: Any],
                   let matching = spaceDisplays[displayUUID] as? [String: Any] {
                    considerDesktopDict(matching, priority: 35)
                }
                considerDesktopDict(spaceDict["Default"] as? [String: Any], priority: 25)
            }
        }

        // 4. SystemDefault fallback
        considerDesktopDict(root["SystemDefault"] as? [String: Any], priority: 10)

        guard !candidates.isEmpty else { return nil }

        // Prefer the entry with the latest LastSet timestamp; break ties by priority.
        let best = candidates.max { lhs, rhs in
            if abs(lhs.lastSet.timeIntervalSince(rhs.lastSet)) > 0.5 {
                return lhs.lastSet < rhs.lastSet
            }
            return lhs.priority < rhs.priority
        }
        return best?.entry
    }

    // MARK: - Choice Parsing

    private func parseChoice(_ choice: [String: Any]) -> WallpaperStoreEntry? {
        let provider = (choice["Provider"] as? String) ?? ""
        let lowerProvider = provider.lowercased()

        // Decode nested binary plist inside Configuration (if present)
        let configDict: [String: Any]? = {
            guard let configData = choice["Configuration"] as? Data, !configData.isEmpty else {
                return nil
            }
            return (try? PropertyListSerialization.propertyList(
                from: configData,
                options: [],
                format: nil
            )) as? [String: Any]
        }()

        // 1. Solid color wallpapers
        if lowerProvider.contains("color") || configDict?["color"] != nil {
            if let rgb = extractColor(from: configDict) {
                let name = (configDict?["colorName"] as? String) ?? (configDict?["name"] as? String)
                return .solidColor(rgb, name: name)
            }
        }

        // 2. Aerial / video wallpapers
        if let assetID = extractAssetID(from: configDict) {
            if lowerProvider.contains("aerial") || lowerProvider.contains("video") {
                return .aerial(assetID: assetID, provider: provider)
            }
            // Some macOS dynamic assets also carry an assetID and may have local image/video files
            if let fileURL = extractFileURL(from: choice, config: configDict) {
                return .imageFile(fileURL)
            }
            return .aerial(assetID: assetID, provider: provider)
        }

        // 3. Explicit image folder / slideshow
        if let fileURL = extractFileURL(from: choice, config: configDict) {
            let configType = (configDict?["type"] as? String)?.lowercased() ?? ""
            if lowerProvider.contains("folder") || configType.contains("folder") || configType.contains("collection") {
                return .imageFolder(fileURL)
            }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir), isDir.boolValue {
                return .imageFolder(fileURL)
            }
            return .imageFile(fileURL)
        }

        // 4. Procedural / shader / dynamic wallpaper with no direct file URL
        if !provider.isEmpty && !lowerProvider.contains("image") {
            return .procedural(provider: provider)
        }

        return nil
    }

    private func extractFileURL(from choice: [String: Any], config: [String: Any]?) -> URL? {
        // Check choice["Files"][0]["relative"]
        if let files = choice["Files"] as? [[String: Any]] {
            for fileDict in files {
                if let relative = fileDict["relative"] as? String,
                   let url = resolveURLString(relative) {
                    return url
                }
            }
        }

        // Check config["url"]["relative"] or config["url"] string
        if let config {
            if let urlDict = config["url"] as? [String: Any],
               let relative = urlDict["relative"] as? String,
               let url = resolveURLString(relative) {
                return url
            }
            if let urlString = config["url"] as? String,
               let url = resolveURLString(urlString) {
                return url
            }
            if let pathString = config["path"] as? String, !pathString.isEmpty {
                return URL(fileURLWithPath: pathString)
            }
        }

        return nil
    }

    private func resolveURLString(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("file://") {
            return URL(string: trimmed)
        }
        if trimmed.hasPrefix("/") {
            return URL(fileURLWithPath: trimmed)
        }
        return URL(string: trimmed)
    }

    private func extractAssetID(from config: [String: Any]?) -> String? {
        guard let config else { return nil }
        if let id = config["assetID"] as? String, !id.isEmpty {
            return id
        }
        if let id = config["assetId"] as? String, !id.isEmpty {
            return id
        }
        if let values = config["values"] as? [String: Any],
           let id = values["assetID"] as? String, !id.isEmpty {
            return id
        }
        return nil
    }

    private func extractColor(from config: [String: Any]?) -> SRGBColor? {
        guard let config else { return nil }

        // Common macOS Sonoma+ format: config["color"]["components"] = [r, g, b, a]
        if let colorDict = config["color"] as? [String: Any] {
            if let components = colorDict["components"] as? [NSNumber], components.count >= 3 {
                return SRGBColor(
                    red: components[0].doubleValue,
                    green: components[1].doubleValue,
                    blue: components[2].doubleValue
                )
            }
            if let r = (colorDict["red"] as? NSNumber)?.doubleValue,
               let g = (colorDict["green"] as? NSNumber)?.doubleValue,
               let b = (colorDict["blue"] as? NSNumber)?.doubleValue {
                return SRGBColor(red: r, green: g, blue: b)
            }
        }

        // Alternate format: top-level components
        if let components = config["components"] as? [NSNumber], components.count >= 3 {
            return SRGBColor(
                red: components[0].doubleValue,
                green: components[1].doubleValue,
                blue: components[2].doubleValue
            )
        }

        return nil
    }
}
