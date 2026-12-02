<div align="center">
  <img src="docs/screenshots/app-icon.png" width="120" height="120" alt="MacAccent App Icon" />
  <h1>MacAccent</h1>
  <p><strong>Automatic wallpaper-driven macOS System Accent &amp; Text Highlight color picker.</strong></p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B%20(Sonoma%20%E2%80%93%2027)-007AFF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
    <img src="https://img.shields.io/badge/Universal-Apple%20Silicon%20%2B%20Intel-5856D6?style=flat-square&logo=apple&logoColor=white" alt="Universal Binary" />
    <img src="https://img.shields.io/badge/License-MIT-8E8E93?style=flat-square" alt="MIT License" />
  </p>
  <p>
    <a href="https://github.com/itzsowvik/MacAccent/releases/latest"><strong>Download Latest DMG (v1.0.0)</strong></a>
  </p>
</div>

---

**MacAccent** is a lightweight, native Swift/SwiftUI macOS menu bar utility that runs quietly in the background (with no Dock icon) and automatically updates your macOS **System Accent Color** and **Text Highlight Color** whenever your desktop wallpaper changes.

## Screenshot

<div align="center">
  <img src="docs/screenshots/menubar-popover.jpg" width="340" alt="MacAccent Menu Bar Popover" />
  <br />
  <sub><em>MacAccent detecting a sunset mountain wallpaper, extracting a 5-color OKLab palette, matching <strong>Purple</strong> as the live macOS accent color, and generating a custom pastel RGB text highlight.</em></sub>
</div>

## Features

- **Silent Menu Bar Background App (`LSUIElement`)**: Runs out of sight in the macOS menu bar with no Dock icon, displaying a live color-tinted status dot (or monochrome template icon).
- **Perceptual OKLab Color Engine**:
  - Downsamples your wallpaper in sRGB and runs deterministic weighted **k-means++ clustering in OKLab color space**.
  - Choose between **Vibrant** (highlights vivid subjects over dark/muted backgrounds), **Balanced**, and **Dominant** extraction modes.
  - Maps the extracted color perceptually to macOS's built-in accent colors (`Blue`, `Purple`, `Pink`, `Red`, `Orange`, `Yellow`, `Green`, or `Graphite` for monochrome wallpapers).
- **Interactive Wallpaper Palette**: Click any of the 5 extracted swatches from your wallpaper to switch the accent & highlight to that tone immediately.
- **Custom Wallpaper RGB Text Highlight**:
  - Because macOS supports arbitrary RGB for `AppleHighlightColor`, MacAccent synthesizes a readable pastel highlight preserving your wallpaper's exact perceptual hue—or lets you choose **Accent Preset** or **Don't Change**.
- **Event-Driven Wallpaper Detection**:
  - Watches both `~/Library/Application Support/com.apple.wallpaper/Store/` and `Index.plist` via `DispatchSource` for instant updates on macOS 14+.
  - Reacts immediately to wallpaper notifications, Desktop Space switches, display changes, wake from sleep, and Light/Dark appearance shifts (including multi-frame dynamic `.heic` wallpapers).
- **Zero-Permission First + Optional Live Capture**:
  - Reads custom images, dynamic Light/Dark HEIC frames, solid color wallpapers, and locally cached Aerial videos directly with **no Screen Recording permission required**.
  - Optionally supports desktop-layer-only **ScreenCaptureKit** capture (excluding all app windows, Dock, and Menu Bar) for animated Aerial or procedural wallpapers.
- **Live System-Wide Refresh**:
  - Updates `AppleAccentColor`, `AppleAquaColorVariant`, and `AppleHighlightColor` via `CFPreferences` and broadcasts `AppleAquaColorVariantChanged` + `AppleColorPreferencesChangedNotification` across sessions so running AppKit/SwiftUI apps update live.
- **Manual Override & Launch at Login**: Pick any macOS accent color directly from the popover, reset back to Multicolor, or enable Launch at Login (`SMAppService.mainApp`).

## How It Works

```mermaid
flowchart LR
    A["Wallpaper Change<br/>(Index.plist / Space / Appearance)"] --> B["WallpaperProvider<br/>(File / Dynamic HEIC / Solid / Optional Live Capture)"]
    B --> C["ColorExtractor<br/>(96×96 OKLab Weighted k-means++)"]
    C --> D["AccentColorMatcher<br/>(OKLCh Hue Match + Pastel Highlight)"]
    D --> E["SystemAccentApplicator<br/>(CFPreferences + Distributed Notify)"]
```

### macOS Preference Keys Updated

| Preference (`NSGlobalDomain`) | Values |
| :--- | :--- |
| `AppleAccentColor` | `nil` (Multicolor), `-1` (Graphite), `0` (Red), `1` (Orange), `2` (Yellow), `3` (Green), `4` (Blue), `5` (Purple), `6` (Pink) |
| `AppleAquaColorVariant` | `6` for Graphite, `1` for all other colors |
| `AppleHighlightColor` | Custom `"R G B Other"` pastel tint derived from wallpaper, matching Apple preset string, or untouched |

## Requirements

- **macOS 14.0 (Sonoma) or later** (Apple Silicon or Intel; verified through macOS Sequoia and macOS 26/27)
- **Swift 6.0+** — either [Xcode](https://developer.apple.com/xcode/) or Apple Command Line Tools (`xcode-select --install`)
- **Zero third-party dependencies** — built purely with Apple system frameworks (`SwiftUI`, `AppKit`, `CoreGraphics`, `ImageIO`, `AVFoundation`, `ScreenCaptureKit`, `ServiceManagement`)

## Download & Install (Prebuilt DMG)

1. Download **`MacAccent-1.0.0.dmg`** from the [**Latest GitHub Release**](https://github.com/itzsowvik/MacAccent/releases/latest) (Universal binary for Apple Silicon & Intel Macs).
2. Open the downloaded `.dmg` and drag **MacAccent.app** into your **Applications** folder.
3. Launch **MacAccent** from Applications — look for the color-tinted circular icon in your macOS menu bar.

> **First launch note (unsigned / ad-hoc signed build):** Because the prebuilt DMG is ad-hoc signed rather than Apple-notarized, macOS Gatekeeper may show an *"Apple could not verify"* warning on first launch. To open it:
> - Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**, **or**
> - Run `xattr -cr /Applications/MacAccent.app` in Terminal and open it normally.

## Build from Source

### 1. Clone the repository

```bash
git clone https://github.com/itzsowvik/MacAccent.git
cd MacAccent
```

### 2. Build the macOS `.app` bundle or `.dmg` installer

Build a local `.app` bundle:

```bash
./scripts/build-app.sh
```

Or build a compressed Universal (`arm64` + `x86_64`) `.dmg` installer + SHA-256 checksum:

```bash
./scripts/build-dmg.sh
```

> **Optional — Sign with your own Apple Developer certificate:**
> ```bash
> SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/build-dmg.sh
> ```

### 3. Run or Install to `/Applications`

```bash
# Run directly from build/
open build/MacAccent.app

# Or install permanently to /Applications (recommended for Launch at Login)
cp -R build/MacAccent.app /Applications/
open /Applications/MacAccent.app
```

### 4. Development & Unit Tests

Run the unit test suite (covers OKLab/OKLCh math, perceptual accent matching, deterministic k-means++ extraction, `Index.plist` parsing, and `CFPreferences` deduplication):

```bash
./scripts/test.sh
```

*(If you have full Xcode installed, `swift test` and `open Package.swift` also work directly.)*

## Permissions & Privacy

- **100% local & offline**: MacAccent makes zero network requests and sends no telemetry.
- **No permissions needed by default**: Static images, dynamic HEIC wallpapers, solid colors, and locally cached Aerials are read directly from disk without prompting for any macOS privacy permissions.
- **Optional Screen Recording permission**: Only requested if you explicitly enable **Live Capture** in Preferences to sample live frames from animated Aerial or procedural shaders. MacAccent excludes all application windows, Dock, and Menu Bar layers and captures only the desktop wallpaper layer.
- **Non-sandboxed by design**: Writing to `NSGlobalDomain` (`AppleAccentColor` / `AppleHighlightColor`) and watching `~/Library/Application Support/com.apple.wallpaper/Store/` requires running outside the Mac App Store sandbox.

## Project Structure

```text
MacAccent/
├── Package.swift
├── Resources/
│   └── Info.plist                       # LSUIElement = true, app metadata
├── scripts/
│   ├── build-app.sh                     # Builds release binary, .icns icon & signed .app bundle
│   ├── build-dmg.sh                     # Builds Universal .app & compressed drag-to-Applications .dmg
│   ├── generate-icon.swift              # Generates multi-resolution Retina AppIcon.icns
│   └── test.sh                          # Runs Swift Testing suite (Xcode & CLT compatible)
├── Sources/
│   ├── MacAccentCore/                   # Pure testable core library
│   │   ├── Models/                      # SRGBColor (OKLab/OKLCh), MacOSAccentColor, AppSettings
│   │   ├── ColorEngine/                 # ColorExtractor (k-means++), AccentColorMatcher
│   │   ├── Wallpaper/                   # WallpaperStoreParser, WallpaperProvider, WallpaperMonitor
│   │   └── System/                      # SystemAccentApplicator, LoginItemManager
│   └── MacAccent/                       # SwiftUI MenuBarExtra app
│       ├── MacAccentApp.swift
│       ├── AccentController.swift
│       ├── ColorExtensions.swift
│       └── Views/                       # MenuBarPopoverView, WallpaperPreviewCard, AccentColorPickerRow
├── Tests/
│   └── MacAccentCoreTests/              # 19 unit tests across 4 suites
└── docs/
    └── screenshots/
```

## Notes & Troubleshooting

- **Some third-party / Electron apps**: Native AppKit and SwiftUI controls update live when `AppleColorPreferencesChangedNotification` is broadcast. A few apps (such as Electron apps or already-open Finder sidebar icons) cache system colors and may require opening a new window or relaunching the app to reflect the new accent.
- **Launch at Login disabled in Preferences**: `SMAppService.mainApp` only activates when launched from the bundled `MacAccent.app` (ideally located in `/Applications`), not from `swift run`.
- **Animated Aerial / Shader wallpapers**: If macOS doesn't have a locally cached image/video file for an active shader/Aerial wallpaper, open the gear icon in MacAccent's popover and click **Grant…** next to Screen Recording to enable Live Capture fallback.

## License

MIT License — see [LICENSE](LICENSE) for details.
