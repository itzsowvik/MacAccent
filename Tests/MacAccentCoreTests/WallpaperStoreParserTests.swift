import Foundation
import Testing
@testable import MacAccentCore

@Suite("Wallpaper Store Index.plist Parser")
struct WallpaperStoreParserTests {
    let parser = WallpaperStoreParser()

    private func encodePlist(_ dict: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
    }

    @Test("Parses custom image file from AllSpacesAndDisplays")
    func parseImageFile() throws {
        let innerConfig = try encodePlist([
            "type": "imageFile",
            "url": ["relative": "file:///Users/test/Pictures/sunset.heic"]
        ])

        let root: [String: Any] = [
            "AllSpacesAndDisplays": [
                "Desktop": [
                    "LastSet": Date(),
                    "Content": [
                        "Choices": [
                            [
                                "Provider": "com.apple.wallpaper.choice.image",
                                "Configuration": innerConfig,
                                "Files": [
                                    ["relative": "file:///Users/test/Pictures/sunset.heic"]
                                ]
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let data = try encodePlist(root)
        let entry = try parser.parse(data: data)

        #expect(entry == .imageFile(URL(fileURLWithPath: "/Users/test/Pictures/sunset.heic")))
    }

    @Test("Parses solid color wallpaper from nested Configuration binary plist")
    func parseSolidColor() throws {
        let innerConfig = try encodePlist([
            "color": [
                "components": [0.15, 0.55, 0.90, 1.0]
            ],
            "colorName": "Cerulean"
        ])

        let root: [String: Any] = [
            "AllSpacesAndDisplays": [
                "Desktop": [
                    "LastSet": Date(),
                    "Content": [
                        "Choices": [
                            [
                                "Provider": "com.apple.wallpaper.choice.color",
                                "Configuration": innerConfig
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let data = try encodePlist(root)
        let entry = try parser.parse(data: data)

        #expect(entry == .solidColor(SRGBColor(red: 0.15, green: 0.55, blue: 0.90), name: "Cerulean"))
    }

    @Test("Parses Aerial wallpaper assetID")
    func parseAerialAssetID() throws {
        let innerConfig = try encodePlist([
            "assetID": "9949F321-1B24-4A7C-9D81-7F2B47C30ABC"
        ])

        let root: [String: Any] = [
            "AllSpacesAndDisplays": [
                "Desktop": [
                    "LastSet": Date(),
                    "Content": [
                        "Choices": [
                            [
                                "Provider": "com.apple.wallpaper.choice.aerials",
                                "Configuration": innerConfig
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let data = try encodePlist(root)
        let entry = try parser.parse(data: data)

        #expect(entry == .aerial(
            assetID: "9949F321-1B24-4A7C-9D81-7F2B47C30ABC",
            provider: "com.apple.wallpaper.choice.aerials"
        ))
    }

    @Test("Prefers most recent LastSet across Spaces and AllSpacesAndDisplays")
    func prefersMostRecentLastSet() throws {
        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_750_000_000)

        let root: [String: Any] = [
            "AllSpacesAndDisplays": [
                "Desktop": [
                    "LastSet": olderDate,
                    "Content": [
                        "Choices": [
                            [
                                "Provider": "com.apple.wallpaper.choice.image",
                                "Files": [["relative": "file:///old.jpg"]]
                            ]
                        ]
                    ]
                ]
            ],
            "Spaces": [
                "space-1": [
                    "Displays": [
                        "DISPLAY-UUID-1": [
                            "Desktop": [
                                "LastSet": newerDate,
                                "Content": [
                                    "Choices": [
                                        [
                                            "Provider": "com.apple.wallpaper.choice.image",
                                            "Files": [["relative": "file:///newer.heic"]]
                                        ]
                                    ]
                                ]
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let data = try encodePlist(root)
        let entry = try parser.parse(data: data, displayUUID: "DISPLAY-UUID-1")

        #expect(entry == .imageFile(URL(fileURLWithPath: "/newer.heic")))
    }
}
