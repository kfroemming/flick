import AppKit
import ApplicationServices
import Carbon
import Foundation

enum HitTarget {
    case window(WindowInfo, inTitlebar: Bool)
    case dockItem(appName: String?, bundleURL: URL?)
    case menuBar(NSScreen)
}

struct WindowInfo {
    let element: AXUIElement
    let pid: pid_t
    let bundleID: String?
    let cocoaFrame: NSRect
    let quartzFrame: CGRect
    let screen: NSScreen
    let hashKey: Int
}

struct AdjacentResizeSession {
    enum Axis { case horizontal, vertical }
    let axis: Axis
    let primaryWindow: AXUIElement
    let secondaryWindow: AXUIElement
    let primaryInitialFrame: NSRect
    let secondaryInitialFrame: NSRect
    let initialMouse: NSPoint
    let gap: CGFloat
    /// true if primary is on the left (horizontal) or bottom (vertical)
    let primaryIsFirst: Bool
}

public final class AccessibilityHelper {
    public static let shared = AccessibilityHelper()

    private let systemWide = AXUIElementCreateSystemWide()
    private var savedOriginalFrames: [Int: NSRect] = [:]
    private var dockCycleIndex: [pid_t: Int] = [:]

    private init() {}

    @discardableResult
    public func isTrusted(prompt: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func openAccessibilityPreferences() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func targetUnderCursor(at cocoaPoint: NSPoint, titlebarHeight: CGFloat) -> HitTarget? {
        guard isTrusted(prompt: false) else { return nil }

        // 1. Check Menu Bar zone first
        if Settings.shared.menuBarGesturesEnabled,
           let menuScreen = ScreenGeometry.isPointInMenuBar(cocoaPoint) {
            return .menuBar(menuScreen)
        }

        let cgPoint = ScreenGeometry.cocoaToQuartz(point: cocoaPoint)
        var hitElement: AXUIElement?
        let err = AXUIElementCopyElementAtPosition(systemWide, Float(cgPoint.x), Float(cgPoint.y), &hitElement)
        guard err == .success, let element = hitElement else {
            return nil
        }

        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)

        let runningApp = NSRunningApplication(processIdentifier: pid)
        let bundleID = runningApp?.bundleIdentifier

        // 2. Check Dock
        if bundleID == "com.apple.dock" {
            if let dockInfo = extractDockItemInfo(from: element) {
                return .dockItem(appName: dockInfo.title, bundleURL: dockInfo.url)
            }
            return nil
        }

        // 3. Respect per-app exclusion list
        if Settings.shared.isAppExcluded(bundleID) {
            return nil
        }

        // 4. Resolve Window
        guard let windowElement = findWindowElement(from: element),
              let quartzFrame = getQuartzFrame(of: windowElement) else {
            return nil
        }

        if quartzFrame.width < 120 || quartzFrame.height < 80 {
            return nil
        }

        let cocoaFrame = ScreenGeometry.quartzToCocoa(rect: quartzFrame)
        let screen = ScreenGeometry.screen(forWindowCocoaFrame: cocoaFrame)
        let inTitlebar = isPointInTitlebar(cgPoint: cgPoint, windowQuartzFrame: quartzFrame, hitElement: element, titlebarHeight: titlebarHeight)

        let info = WindowInfo(
            element: windowElement,
            pid: pid,
            bundleID: bundleID,
            cocoaFrame: cocoaFrame,
            quartzFrame: quartzFrame,
            screen: screen,
            hashKey: Int(CFHash(windowElement))
        )
        return .window(info, inTitlebar: inTitlebar)
    }

    func frontmostWindow() -> WindowInfo? {
        guard isTrusted(prompt: false),
              let app = NSWorkspace.shared.frontmostApplication,
              !Settings.shared.isAppExcluded(app.bundleIdentifier) else {
            return nil
        }
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        var winRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &winRef) == .success,
              let winEl = winRef else {
            return nil
        }
        let windowElement = winEl as! AXUIElement
        guard let quartzFrame = getQuartzFrame(of: windowElement) else { return nil }
        let cocoaFrame = ScreenGeometry.quartzToCocoa(rect: quartzFrame)
        let screen = ScreenGeometry.screen(forWindowCocoaFrame: cocoaFrame)
        return WindowInfo(
            element: windowElement,
            pid: app.processIdentifier,
            bundleID: app.bundleIdentifier,
            cocoaFrame: cocoaFrame,
            quartzFrame: quartzFrame,
            screen: screen,
            hashKey: Int(CFHash(windowElement))
        )
    }

    func hasSavedFrame(for window: WindowInfo) -> Bool {
        savedOriginalFrames[window.hashKey] != nil
    }

    func isFrame(_ a: NSRect, approximatelyEqualTo b: NSRect, tolerance: CGFloat = 24) -> Bool {
        abs(a.minX - b.minX) <= tolerance &&
        abs(a.minY - b.minY) <= tolerance &&
        abs(a.width - b.width) <= tolerance &&
        abs(a.height - b.height) <= tolerance
    }

    func perform(_ action: TileAction, on target: HitTarget, gap: CGFloat) {
        switch (action, target) {
        case (.dockHide, .dockItem(let name, let url)):
            findRunningApp(name: name, bundleURL: url)?.hide()

        case (.dockShow, .dockItem(let name, let url)):
            if let runningApp = findRunningApp(name: name, bundleURL: url) {
                runningApp.unhide()
                runningApp.activate(options: [.activateAllWindows])
            } else if let url = url {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }

        case (.dockQuit, .dockItem(let name, let url)):
            findRunningApp(name: name, bundleURL: url)?.terminate()

        case (.dockNextWindow, .dockItem(let name, let url)):
            cycleDockAppWindow(name: name, bundleURL: url, forward: true)

        case (.dockPrevWindow, .dockItem(let name, let url)):
            cycleDockAppWindow(name: name, bundleURL: url, forward: false)

        case (.missionControl, _):
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))

        case (.appExpose, _):
            postSystemKey(keyCode: UInt16(kVK_DownArrow), flags: .maskControl)

        case (.showDesktop, _):
            postSystemKey(keyCode: UInt16(kVK_F11), flags: [])

        case (.spaceLeft, _):
            postSystemKey(keyCode: UInt16(kVK_LeftArrow), flags: .maskControl)

        case (.spaceRight, _):
            postSystemKey(keyCode: UInt16(kVK_RightArrow), flags: .maskControl)

        case (_, .window(let win, _)):
            performWindowAction(action, on: win, gap: gap)

        default:
            break
        }
    }

    func performWindowAction(_ action: TileAction, on win: WindowInfo, gap: CGFloat) {
        switch action {
        case .minimize:
            AXUIElementSetAttributeValue(win.element, kAXMinimizedAttribute as CFString, kCFBooleanTrue)

        case .close:
            var closeButtonRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(win.element, kAXCloseButtonAttribute as CFString, &closeButtonRef) == .success,
               let closeButton = closeButtonRef {
                AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString)
            }

        case .quitApp:
            NSRunningApplication(processIdentifier: win.pid)?.terminate()

        case .fullscreen:
            var currentFS: CFTypeRef?
            let isFS = (AXUIElementCopyAttributeValue(win.element, "AXFullScreen" as CFString, &currentFS) == .success)
                && ((currentFS as? Bool) == true)
            AXUIElementSetAttributeValue(win.element, "AXFullScreen" as CFString, (!isFS) as CFBoolean)

        case .restore:
            if let original = savedOriginalFrames.removeValue(forKey: win.hashKey) {
                setCocoaFrame(original, on: win.element)
            }

        case .throwToScreen(let destScreen):
            saveOriginalFrameIfNeeded(for: win)
            if let target = action.targetCocoaFrame(on: destScreen, gap: gap) {
                setCocoaFrame(target, on: win.element)
            }

        default:
            saveOriginalFrameIfNeeded(for: win)
            if let target = action.targetCocoaFrame(on: win.screen, gap: gap) {
                setCocoaFrame(target, on: win.element)
            }
        }
    }

    // MARK: - Adjacent Divider Resizing

    func findAdjacentResizeSession(at cocoaPoint: NSPoint, gap: CGFloat) -> AdjacentResizeSession? {
        guard isTrusted(prompt: false) else { return nil }
        let cgPoint = ScreenGeometry.cocoaToQuartz(point: cocoaPoint)
        var hitElement: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(cgPoint.x), Float(cgPoint.y), &hitElement) == .success,
              let element = hitElement,
              let primaryWin = findWindowElement(from: element),
              let primaryQuartz = getQuartzFrame(of: primaryWin) else {
            return nil
        }

        let primaryCocoa = ScreenGeometry.quartzToCocoa(rect: primaryQuartz)
        let edgeTolerance: CGFloat = 10.0

        let nearLeft = abs(cocoaPoint.x - primaryCocoa.minX) <= edgeTolerance
        let nearRight = abs(cocoaPoint.x - primaryCocoa.maxX) <= edgeTolerance
        let nearTop = abs(cocoaPoint.y - primaryCocoa.maxY) <= edgeTolerance
        let nearBottom = abs(cocoaPoint.y - primaryCocoa.minY) <= edgeTolerance

        guard nearLeft || nearRight || nearTop || nearBottom else { return nil }

        // Gather other visible windows on screen
        let otherWindows = visibleApplicationWindows(excluding: primaryWin)
        let neighborTolerance = max(24.0, gap + 18.0)

        for other in otherWindows {
            guard let otherQuartz = getQuartzFrame(of: other) else { continue }
            let otherCocoa = ScreenGeometry.quartzToCocoa(rect: otherQuartz)

            // Horizontal divider (left/right adjacent windows)
            let verticalOverlap = min(primaryCocoa.maxY, otherCocoa.maxY) - max(primaryCocoa.minY, otherCocoa.minY)
            if verticalOverlap > 80 {
                if nearRight && abs(otherCocoa.minX - primaryCocoa.maxX) <= neighborTolerance {
                    return AdjacentResizeSession(
                        axis: .horizontal,
                        primaryWindow: primaryWin,
                        secondaryWindow: other,
                        primaryInitialFrame: primaryCocoa,
                        secondaryInitialFrame: otherCocoa,
                        initialMouse: cocoaPoint,
                        gap: gap,
                        primaryIsFirst: true
                    )
                }
                if nearLeft && abs(primaryCocoa.minX - otherCocoa.maxX) <= neighborTolerance {
                    return AdjacentResizeSession(
                        axis: .horizontal,
                        primaryWindow: primaryWin,
                        secondaryWindow: other,
                        primaryInitialFrame: primaryCocoa,
                        secondaryInitialFrame: otherCocoa,
                        initialMouse: cocoaPoint,
                        gap: gap,
                        primaryIsFirst: false
                    )
                }
            }

            // Vertical divider (top/bottom adjacent windows)
            let horizontalOverlap = min(primaryCocoa.maxX, otherCocoa.maxX) - max(primaryCocoa.minX, otherCocoa.minX)
            if horizontalOverlap > 80 {
                if nearTop && abs(otherCocoa.minY - primaryCocoa.maxY) <= neighborTolerance {
                    return AdjacentResizeSession(
                        axis: .vertical,
                        primaryWindow: primaryWin,
                        secondaryWindow: other,
                        primaryInitialFrame: primaryCocoa,
                        secondaryInitialFrame: otherCocoa,
                        initialMouse: cocoaPoint,
                        gap: gap,
                        primaryIsFirst: true
                    )
                }
                if nearBottom && abs(primaryCocoa.minY - otherCocoa.maxY) <= neighborTolerance {
                    return AdjacentResizeSession(
                        axis: .vertical,
                        primaryWindow: primaryWin,
                        secondaryWindow: other,
                        primaryInitialFrame: primaryCocoa,
                        secondaryInitialFrame: otherCocoa,
                        initialMouse: cocoaPoint,
                        gap: gap,
                        primaryIsFirst: false
                    )
                }
            }
        }
        return nil
    }

    func updateAdjacentResize(_ session: AdjacentResizeSession, currentMouse: NSPoint) {
        let minSize: CGFloat = 200.0
        switch session.axis {
        case .horizontal:
            let dx = currentMouse.x - session.initialMouse.x
            var leftRect = session.primaryIsFirst ? session.primaryInitialFrame : session.secondaryInitialFrame
            var rightRect = session.primaryIsFirst ? session.secondaryInitialFrame : session.primaryInitialFrame
            let leftEl = session.primaryIsFirst ? session.primaryWindow : session.secondaryWindow
            let rightEl = session.primaryIsFirst ? session.secondaryWindow : session.primaryWindow

            let newLeftWidth = max(minSize, min(leftRect.width + rightRect.width - minSize, leftRect.width + dx))
            let appliedDX = newLeftWidth - leftRect.width
            leftRect.size.width = newLeftWidth
            rightRect.origin.x += appliedDX
            rightRect.size.width -= appliedDX

            setCocoaFrame(leftRect, on: leftEl)
            setCocoaFrame(rightRect, on: rightEl)

        case .vertical:
            let dy = currentMouse.y - session.initialMouse.y
            var bottomRect = session.primaryIsFirst ? session.primaryInitialFrame : session.secondaryInitialFrame
            var topRect = session.primaryIsFirst ? session.secondaryInitialFrame : session.primaryInitialFrame
            let bottomEl = session.primaryIsFirst ? session.primaryWindow : session.secondaryWindow
            let topEl = session.primaryIsFirst ? session.secondaryWindow : session.primaryWindow

            let newBottomHeight = max(minSize, min(bottomRect.height + topRect.height - minSize, bottomRect.height + dy))
            let appliedDY = newBottomHeight - bottomRect.height
            bottomRect.size.height = newBottomHeight
            topRect.origin.y += appliedDY
            topRect.size.height -= appliedDY

            setCocoaFrame(bottomRect, on: bottomEl)
            setCocoaFrame(topRect, on: topEl)
        }
    }

    private func visibleApplicationWindows(excluding excludedWin: AXUIElement) -> [AXUIElement] {
        guard let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        var seenPids = Set<pid_t>()
        var result: [AXUIElement] = []

        for entry in infoList {
            guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                  !seenPids.contains(pid) else {
                continue
            }
            seenPids.insert(pid)
            let appEl = AXUIElementCreateApplication(pid)
            var winsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &winsRef) == .success,
               let wins = winsRef as? [AXUIElement] {
                for w in wins where !CFEqual(w, excludedWin) {
                    result.append(w)
                }
            }
        }
        return result
    }

    // MARK: - Helpers

    private func cycleDockAppWindow(name: String?, bundleURL: URL?, forward: Bool) {
        guard let app = findRunningApp(name: name, bundleURL: bundleURL) else { return }
        app.unhide()
        app.activate()
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        var winsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &winsRef) == .success,
              let wins = winsRef as? [AXUIElement], !wins.isEmpty else {
            return
        }
        let current = dockCycleIndex[app.processIdentifier] ?? 0
        let next = (current + (forward ? 1 : -1) + wins.count) % wins.count
        dockCycleIndex[app.processIdentifier] = next
        AXUIElementPerformAction(wins[next], kAXRaiseAction as CFString)
    }

    private func postSystemKey(keyCode: UInt16, flags: CGEventFlags) {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func saveOriginalFrameIfNeeded(for win: WindowInfo) {
        if savedOriginalFrames[win.hashKey] == nil {
            savedOriginalFrames[win.hashKey] = win.cocoaFrame
        }
    }

    private func setCocoaFrame(_ cocoaRect: NSRect, on element: AXUIElement) {
        let quartzRect = ScreenGeometry.cocoaToQuartz(rect: cocoaRect)
        var position = quartzRect.origin
        var size = quartzRect.size

        if let sizeVal = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeVal)
        }
        if let posVal = AXValueCreate(.cgPoint, &position) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, posVal)
        }
        if let sizeVal = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeVal)
        }
    }

    private func getQuartzFrame(of element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef, let sizeVal = sizeRef else {
            return nil
        }

        var point = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posVal as! AXValue, .cgPoint, &point)
        AXValueGetValue(sizeVal as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }

    private func findWindowElement(from start: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = start
        var depth = 0
        while let el = current, depth < 24 {
            if let role = stringAttribute(kAXRoleAttribute as CFString, of: el), role == kAXWindowRole {
                return el
            }
            var parentRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parentRef) == .success,
               let parent = parentRef {
                current = (parent as! AXUIElement)
            } else {
                break
            }
            depth += 1
        }
        return nil
    }

    private func isPointInTitlebar(cgPoint: CGPoint, windowQuartzFrame: CGRect, hitElement: AXUIElement, titlebarHeight: CGFloat) -> Bool {
        let withinX = cgPoint.x >= windowQuartzFrame.minX && cgPoint.x <= windowQuartzFrame.maxX
        let withinTopBand = cgPoint.y >= windowQuartzFrame.minY && cgPoint.y <= (windowQuartzFrame.minY + titlebarHeight)
        if withinX && withinTopBand {
            return true
        }
        if let role = stringAttribute(kAXRoleAttribute as CFString, of: hitElement) {
            if role == kAXToolbarRole || role == "AXTitleBar" {
                return true
            }
        }
        if let subrole = stringAttribute(kAXSubroleAttribute as CFString, of: hitElement) {
            if subrole == kAXCloseButtonSubrole || subrole == kAXMinimizeButtonSubrole || subrole == kAXZoomButtonSubrole || subrole == kAXFullScreenButtonSubrole {
                return true
            }
        }
        return false
    }

    private func extractDockItemInfo(from element: AXUIElement) -> (title: String?, url: URL?)? {
        var current: AXUIElement? = element
        var depth = 0
        while let el = current, depth < 6 {
            let subrole = stringAttribute(kAXSubroleAttribute as CFString, of: el)
            if subrole == "AXApplicationDockItem" {
                let title = stringAttribute(kAXTitleAttribute as CFString, of: el)
                var urlRef: CFTypeRef?
                var url: URL?
                if AXUIElementCopyAttributeValue(el, kAXURLAttribute as CFString, &urlRef) == .success {
                    url = urlRef as? URL
                }
                return (title, url)
            }
            var parentRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parentRef) == .success,
               let parent = parentRef {
                current = (parent as! AXUIElement)
            } else {
                break
            }
            depth += 1
        }
        return nil
    }

    private func findRunningApp(name: String?, bundleURL: URL?) -> NSRunningApplication? {
        let apps = NSWorkspace.shared.runningApplications
        if let url = bundleURL, let match = apps.first(where: { $0.bundleURL == url }) {
            return match
        }
        if let name = name, let match = apps.first(where: { $0.localizedName == name }) {
            return match
        }
        return nil
    }

    private func stringAttribute(_ attr: CFString, of element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr, &ref) == .success else { return nil }
        return ref as? String
    }
}
