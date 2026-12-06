import Combine
import SwiftUI

public struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @State private var isTrusted: Bool = AccessibilityHelper.shared.isTrusted(prompt: false)
    @State private var runningApps: [NSRunningApplication] = []
    private let trustTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    public init() {}

    public var body: some View {
        TabView {
            gesturesTab
                .tabItem {
                    Label("Gestures", systemImage: "hand.draw")
                }

            behaviorTab
                .tabItem {
                    Label("Behavior", systemImage: "slider.horizontal.3")
                }

            ignoredAppsTab
                .tabItem {
                    Label("Ignored Apps", systemImage: "nosign")
                }

            permissionsTab
                .tabItem {
                    Label("Permissions", systemImage: "lock.shield")
                }
        }
        .padding(20)
        .frame(width: 580, height: 520)
        .onAppear {
            refreshRunningApps()
        }
        .onReceive(trustTimer) { _ in
            let trusted = AccessibilityHelper.shared.isTrusted(prompt: false)
            if trusted != isTrusted {
                isTrusted = trusted
                if trusted && settings.isEnabled {
                    GestureEngine.shared.start()
                }
            }
        }
    }

    private var gesturesTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Perform two-finger trackpad gestures on a window's titlebar (or anywhere on a window while holding \(settings.modifierKey.displayName)), on Dock icons, or on the Menu Bar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                sectionHeader("Window Titlebar")
                gestureRow(
                    icon: "arrow.left.and.right",
                    title: "Swipe Left / Right",
                    detail: "Snap to Left/Right half. Swipe again at edge (or super-swipe) to throw to adjacent display."
                )
                gestureRow(
                    icon: "arrow.up.left.and.arrow.down.right",
                    title: "Swipe Up / Down",
                    detail: "Swipe Up to Maximize. Swipe Down to Restore (if maximized) or Minimize."
                )
                gestureRow(
                    icon: "square.grid.2x2",
                    title: "Diagonal Swipes (Quarters)",
                    detail: "Swipe toward any corner to snap into a 2×2 quarter tile."
                )
                gestureRow(
                    icon: "hand.tap",
                    title: "Swipe & Hold (or Hold Shift ⇧)",
                    detail: "Hold 0.36s to open the \(settings.gridPreset.displayName) overlay; swipe across cells to span multiple tiles."
                )
                gestureRow(
                    icon: "arrow.down.forward.and.arrow.up.backward",
                    title: "Pinch In / Out",
                    detail: "Pinch In to Close window (hold ⇧ to Quit app). Pinch Out to toggle native Fullscreen."
                )
                gestureRow(
                    icon: "arrow.left.and.right.square",
                    title: "Adjacent Divider Drag",
                    detail: "Drag the shared border between two tiled windows to resize both simultaneously."
                )

                sectionHeader("Dock & Menu Bar")
                gestureRow(
                    icon: "dock.rectangle",
                    title: "Dock Icon Gestures",
                    detail: "Swipe Down to Hide, Up to Show, Left/Right to cycle app windows, Pinch In to Quit."
                )
                gestureRow(
                    icon: "menubar.rectangle",
                    title: "Menu Bar Gestures",
                    detail: "Swipe Down for Mission Control, Up for App Exposé, Left/Right for Spaces, Pinch In for Desktop."
                )

                sectionHeader("Keyboard Fallback")
                gestureRow(
                    icon: "keyboard",
                    title: "⌃⌥ + Arrow Keys / Return / Delete",
                    detail: "Snap Left/Right/Maximize/Restore with Control+Option shortcuts."
                )
            }
            .padding(.vertical, 4)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.top, 6)
    }

    private func gestureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }

    private var behaviorTab: some View {
        Form {
            Section("General") {
                Toggle("Enable Flick Gestures", isOn: $settings.isEnabled)
                Toggle("Launch at Login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.launchAtLogin = $0 }
                ))
                Toggle("Haptic Feedback", isOn: $settings.hapticFeedback)
                Picker("Anywhere Modifier Key", selection: $settings.modifierKey) {
                    ForEach(ModifierKeyOption.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
            }

            Section("Tiling & Grid") {
                Picker("Hold Grid Layout", selection: $settings.gridPreset) {
                    ForEach(GridPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                HStack {
                    Text("Window Gap")
                    Slider(value: $settings.windowGap, in: 0...24, step: 2)
                    Text("\(Int(settings.windowGap)) px")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Text("Titlebar Height")
                    Slider(value: $settings.titlebarHeight, in: 24...64, step: 2)
                    Text("\(Int(settings.titlebarHeight)) pt")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Text("Swipe Sensitivity")
                    Slider(value: $settings.swipeSensitivity, in: 12...50, step: 2)
                    Text("\(Int(settings.swipeSensitivity))")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }

            Section("Gesture Zones & Features") {
                Toggle("Diagonal Quarter Swipes", isOn: $settings.diagonalSwipesEnabled)
                Toggle("Pinch to Close / Fullscreen / Quit", isOn: $settings.pinchGesturesEnabled)
                Toggle("Swipe & Hold Grid Overlay", isOn: $settings.swipeAndHoldGrid)
                Toggle("Restore Before Minimizing", isOn: $settings.restoreBeforeMinimize)
                Toggle("Multi-Display Throw", isOn: $settings.multiMonitorThrowEnabled)
                Toggle("Resize Adjacent Windows Together", isOn: $settings.adjacentResizeEnabled)
                Toggle("Dock Icon Gestures", isOn: $settings.dockGesturesEnabled)
                Toggle("Menu Bar & Spaces Gestures", isOn: $settings.menuBarGesturesEnabled)
                Toggle("Keyboard Shortcuts (⌃⌥ + Arrows)", isOn: $settings.keyboardShortcutsEnabled)
            }
        }
        .formStyle(.grouped)
    }

    private var ignoredAppsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Select running apps to exclude from Flick gestures:")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") {
                    refreshRunningApps()
                }
            }

            List {
                ForEach(runningApps, id: \.processIdentifier) { app in
                    if let bundleID = app.bundleIdentifier {
                        let isExcluded = settings.isAppExcluded(bundleID)
                        HStack(spacing: 10) {
                            if let icon = app.icon {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 22, height: 22)
                            }
                            VStack(alignment: .leading) {
                                Text(app.localizedName ?? bundleID)
                                    .font(.body)
                                Text(bundleID)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { isExcluded },
                                set: { _ in settings.toggleExclusion(bundleID: bundleID) }
                            ))
                            .labelsHidden()
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private var permissionsTab: some View {
        VStack(spacing: 18) {
            Image(systemName: isTrusted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 46))
                .foregroundStyle(isTrusted ? .green : .orange)

            Text(isTrusted ? "Accessibility Access Granted" : "Accessibility Access Required")
                .font(.title2.bold())

            Text("Flick needs Accessibility permission to detect window titlebars, intercept trackpad gestures over windows, and resize/move windows.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            HStack(spacing: 12) {
                Button("Open Accessibility Settings") {
                    AccessibilityHelper.shared.openAccessibilityPreferences()
                }
                .buttonStyle(.borderedProminent)

                if !isTrusted {
                    Button("Prompt System Dialog") {
                        _ = AccessibilityHelper.shared.isTrusted(prompt: true)
                    }
                    .buttonStyle(.bordered)
                }
            }

            Spacer()
        }
        .padding(.top, 24)
    }

    private func refreshRunningApps() {
        runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }
}
