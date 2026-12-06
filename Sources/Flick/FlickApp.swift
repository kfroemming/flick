import AppKit
import FlickCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var trustPollTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        startEngineIfTrusted(prompt: true)
    }

    private func startEngineIfTrusted(prompt: Bool) {
        if AccessibilityHelper.shared.isTrusted(prompt: prompt) {
            GestureEngine.shared.start()
            trustPollTimer?.invalidate()
            trustPollTimer = nil
        } else {
            trustPollTimer?.invalidate()
            trustPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                if AccessibilityHelper.shared.isTrusted(prompt: false) {
                    GestureEngine.shared.start()
                    self?.trustPollTimer?.invalidate()
                    self?.trustPollTimer = nil
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        GestureEngine.shared.stop()
    }
}

@main
struct FlickApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @ObservedObject var settings = Settings.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            menuContent
        } label: {
            Image(systemName: settings.isEnabled ? "square.grid.2x2.fill" : "square.grid.2x2")
        }

        Window("Flick Preferences", id: "settings") {
            SettingsView()
        }
        .windowResizability(.contentSize)
    }

    @ViewBuilder
    private var menuContent: some View {
        let trusted = AccessibilityHelper.shared.isTrusted(prompt: false)

        if !trusted {
            Button("Grant Accessibility Access...") {
                AccessibilityHelper.shared.openAccessibilityPreferences()
            }
            Divider()
        }

        Toggle("Enable Flick Gestures", isOn: $settings.isEnabled)
            .onChange(of: settings.isEnabled) { _, newValue in
                if newValue && trusted {
                    GestureEngine.shared.start()
                } else if !newValue {
                    GestureEngine.shared.stop()
                }
            }

        Menu("Grid Layout (\(settings.gridPreset.displayName))") {
            ForEach(GridPreset.allCases) { preset in
                Button {
                    settings.gridPreset = preset
                } label: {
                    if settings.gridPreset == preset {
                        Label(preset.displayName, systemImage: "checkmark")
                    } else {
                        Text(preset.displayName)
                    }
                }
            }
        }

        if let frontApp = NSWorkspace.shared.frontmostApplication,
           let bundleID = frontApp.bundleIdentifier,
           bundleID != Bundle.main.bundleIdentifier {
            let excluded = settings.isAppExcluded(bundleID)
            Button(excluded ? "Enable for \(frontApp.localizedName ?? "Current App")" : "Ignore \(frontApp.localizedName ?? "Current App")") {
                settings.toggleExclusion(bundleID: bundleID)
            }
        }

        Divider()

        Button("Settings & Gesture Guide...") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "settings")
        }
        .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button("Quit Flick") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
