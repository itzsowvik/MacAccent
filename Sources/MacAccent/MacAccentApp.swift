import AppKit
import SwiftUI
import MacAccentCore

@MainActor
final class MacAccentAppDelegate: NSObject, NSApplicationDelegate {
    let controller = AccentController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure background menu-bar-only presence (no Dock icon)
        NSApp.setActivationPolicy(.accessory)
        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
    }
}

private struct MenuBarLabelView: View {
    let controller: AccentController

    var body: some View {
        let icon = MenuBarIconRenderer.render(
            accent: controller.activeAccent,
            autoSyncEnabled: controller.settings.autoSyncEnabled,
            colored: controller.settings.coloredMenuBarIcon
        )
        Image(nsImage: icon)
    }
}

@main
struct MacAccentApp: App {
    @NSApplicationDelegateAdaptor(MacAccentAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(controller: appDelegate.controller)
        } label: {
            MenuBarLabelView(controller: appDelegate.controller)
        }
        .menuBarExtraStyle(.window)
    }
}
