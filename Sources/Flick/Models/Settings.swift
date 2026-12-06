import AppKit
import Combine
import Foundation
import ServiceManagement

enum ModifierKeyOption: String, CaseIterable, Identifiable {
    case option = "option"
    case control = "control"
    case command = "command"
    case shift = "shift"
    case none = "none"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        case .shift: return "Shift (⇧)"
        case .none: return "Disabled (Titlebar Only)"
        }
    }

    func isPressed(in flags: NSEvent.ModifierFlags) -> Bool {
        switch self {
        case .option: return flags.contains(.option)
        case .control: return flags.contains(.control)
        case .command: return flags.contains(.command)
        case .shift: return flags.contains(.shift)
        case .none: return false
        }
    }
}

public enum GridPreset: String, CaseIterable, Identifiable {
    case twoByTwo = "2x2"
    case threeByTwo = "3x2"
    case threeByThree = "3x3"

    public var id: String { rawValue }

    public var columns: Int {
        switch self {
        case .twoByTwo: return 2
        case .threeByTwo: return 3
        case .threeByThree: return 3
        }
    }

    public var rows: Int {
        switch self {
        case .twoByTwo: return 2
        case .threeByTwo: return 2
        case .threeByThree: return 3
        }
    }

    public var displayName: String {
        switch self {
        case .twoByTwo: return "2 × 2 Grid"
        case .threeByTwo: return "3 × 2 Grid"
        case .threeByThree: return "3 × 3 Grid"
        }
    }
}

public final class Settings: ObservableObject {
    public static let shared = Settings()

    @Published public var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: "swish.isEnabled") }
    }
    @Published var hapticFeedback: Bool {
        didSet { UserDefaults.standard.set(hapticFeedback, forKey: "swish.hapticFeedback") }
    }
    @Published var windowGap: Double {
        didSet { UserDefaults.standard.set(windowGap, forKey: "swish.windowGap") }
    }
    @Published var titlebarHeight: Double {
        didSet { UserDefaults.standard.set(titlebarHeight, forKey: "swish.titlebarHeight") }
    }
    @Published var modifierKey: ModifierKeyOption {
        didSet { UserDefaults.standard.set(modifierKey.rawValue, forKey: "swish.modifierKey") }
    }
    @Published public var gridPreset: GridPreset {
        didSet { UserDefaults.standard.set(gridPreset.rawValue, forKey: "swish.gridPreset") }
    }
    @Published var restoreBeforeMinimize: Bool {
        didSet { UserDefaults.standard.set(restoreBeforeMinimize, forKey: "swish.restoreBeforeMinimize") }
    }
    @Published var swipeAndHoldGrid: Bool {
        didSet { UserDefaults.standard.set(swipeAndHoldGrid, forKey: "swish.swipeAndHoldGrid") }
    }
    @Published var dockGesturesEnabled: Bool {
        didSet { UserDefaults.standard.set(dockGesturesEnabled, forKey: "swish.dockGesturesEnabled") }
    }
    @Published var menuBarGesturesEnabled: Bool {
        didSet { UserDefaults.standard.set(menuBarGesturesEnabled, forKey: "swish.menuBarGesturesEnabled") }
    }
    @Published var multiMonitorThrowEnabled: Bool {
        didSet { UserDefaults.standard.set(multiMonitorThrowEnabled, forKey: "swish.multiMonitorThrowEnabled") }
    }
    @Published var pinchGesturesEnabled: Bool {
        didSet { UserDefaults.standard.set(pinchGesturesEnabled, forKey: "swish.pinchGesturesEnabled") }
    }
    @Published var diagonalSwipesEnabled: Bool {
        didSet { UserDefaults.standard.set(diagonalSwipesEnabled, forKey: "swish.diagonalSwipesEnabled") }
    }
    @Published var adjacentResizeEnabled: Bool {
        didSet { UserDefaults.standard.set(adjacentResizeEnabled, forKey: "swish.adjacentResizeEnabled") }
    }
    @Published var keyboardShortcutsEnabled: Bool {
        didSet { UserDefaults.standard.set(keyboardShortcutsEnabled, forKey: "swish.keyboardShortcutsEnabled") }
    }
    @Published var swipeSensitivity: Double {
        didSet { UserDefaults.standard.set(swipeSensitivity, forKey: "swish.swipeSensitivity") }
    }
    @Published var excludedBundleIDs: [String] {
        didSet { UserDefaults.standard.set(excludedBundleIDs, forKey: "swish.excludedBundleIDs") }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                objectWillChange.send()
            } catch {
                // Ignore registration errors when running outside a signed bundle
            }
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        self.isEnabled = defaults.object(forKey: "swish.isEnabled") as? Bool ?? true
        self.hapticFeedback = defaults.object(forKey: "swish.hapticFeedback") as? Bool ?? true
        self.windowGap = defaults.object(forKey: "swish.windowGap") as? Double ?? 8.0
        self.titlebarHeight = defaults.object(forKey: "swish.titlebarHeight") as? Double ?? 42.0
        if let rawMod = defaults.string(forKey: "swish.modifierKey"),
           let mod = ModifierKeyOption(rawValue: rawMod) {
            self.modifierKey = mod
        } else {
            self.modifierKey = .option
        }
        if let rawGrid = defaults.string(forKey: "swish.gridPreset"),
           let grid = GridPreset(rawValue: rawGrid) {
            self.gridPreset = grid
        } else {
            self.gridPreset = .twoByTwo
        }
        self.restoreBeforeMinimize = defaults.object(forKey: "swish.restoreBeforeMinimize") as? Bool ?? true
        self.swipeAndHoldGrid = defaults.object(forKey: "swish.swipeAndHoldGrid") as? Bool ?? true
        self.dockGesturesEnabled = defaults.object(forKey: "swish.dockGesturesEnabled") as? Bool ?? true
        self.menuBarGesturesEnabled = defaults.object(forKey: "swish.menuBarGesturesEnabled") as? Bool ?? true
        self.multiMonitorThrowEnabled = defaults.object(forKey: "swish.multiMonitorThrowEnabled") as? Bool ?? true
        self.pinchGesturesEnabled = defaults.object(forKey: "swish.pinchGesturesEnabled") as? Bool ?? true
        self.diagonalSwipesEnabled = defaults.object(forKey: "swish.diagonalSwipesEnabled") as? Bool ?? true
        self.adjacentResizeEnabled = defaults.object(forKey: "swish.adjacentResizeEnabled") as? Bool ?? true
        self.keyboardShortcutsEnabled = defaults.object(forKey: "swish.keyboardShortcutsEnabled") as? Bool ?? true
        self.swipeSensitivity = defaults.object(forKey: "swish.swipeSensitivity") as? Double ?? 26.0
        self.excludedBundleIDs = defaults.stringArray(forKey: "swish.excludedBundleIDs") ?? []
    }

    public func isAppExcluded(_ bundleID: String?) -> Bool {
        guard let bundleID = bundleID else { return false }
        return excludedBundleIDs.contains(bundleID)
    }

    public func toggleExclusion(bundleID: String) {
        if let idx = excludedBundleIDs.firstIndex(of: bundleID) {
            excludedBundleIDs.remove(at: idx)
        } else {
            excludedBundleIDs.append(bundleID)
        }
    }
}
