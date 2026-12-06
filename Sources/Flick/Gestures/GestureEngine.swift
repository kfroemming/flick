import AppKit
import Carbon
import Foundation

public final class GestureEngine {
    public static let shared = GestureEngine()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var activeSession: GestureSession?
    private var adjacentResizeSession: AdjacentResizeSession?
    private var lastGestureEndedAt: Date = .distantPast
    private var holdTimer: Timer?

    private init() {}

    public func start() {
        guard eventTap == nil else { return }

        let mask: CGEventMask =
            (1 << CGEventType.scrollWheel.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << 29) | // NSEventTypeGesture
            (1 << 30) | // NSEventTypeMagnify
            (1 << 31)   // NSEventTypeSwipe

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let engine = Unmanaged<GestureEngine>.fromOpaque(refcon).takeUnretainedValue()
                return engine.handleCGEvent(type: type, event: event)
            },
            userInfo: userInfo
        ) else {
            return
        }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    public func stop() {
        holdTimer?.invalidate()
        holdTimer = nil
        activeSession = nil
        adjacentResizeSession = nil
        PreviewOverlayController.shared.hide()

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func handleCGEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let settings = Settings.shared
        guard settings.isEnabled else {
            return Unmanaged.passUnretained(event)
        }

        if type == .leftMouseDown || type == .leftMouseDragged || type == .leftMouseUp {
            if settings.adjacentResizeEnabled {
                return handleMouseForAdjacentResize(type: type, event: event)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown {
            let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
            if keyCode == kVK_Escape, activeSession != nil {
                holdTimer?.invalidate()
                holdTimer = nil
                activeSession = nil
                lastGestureEndedAt = Date()
                PreviewOverlayController.shared.hide()
                return nil
            }
            if settings.keyboardShortcutsEnabled {
                return handleKeyDown(event: event)
            }
            return Unmanaged.passUnretained(event)
        }

        guard let nsEvent = NSEvent(cgEvent: event) else {
            return Unmanaged.passUnretained(event)
        }

        switch nsEvent.type {
        case .scrollWheel:
            return handleScrollEvent(nsEvent, rawEvent: event)
        case .magnify:
            return handleMagnifyEvent(nsEvent, rawEvent: event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    // MARK: - Simultaneous Adjacent Window Resizing

    private func handleMouseForAdjacentResize(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .leftMouseDown:
            adjacentResizeSession = AccessibilityHelper.shared.findAdjacentResizeSession(
                at: NSEvent.mouseLocation,
                gap: CGFloat(Settings.shared.windowGap)
            )
        case .leftMouseDragged:
            if let session = adjacentResizeSession {
                AccessibilityHelper.shared.updateAdjacentResize(session, currentMouse: NSEvent.mouseLocation)
            }
        case .leftMouseUp:
            adjacentResizeSession = nil
        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }

    // MARK: - Keyboard Shortcuts Fallback (⌃⌥ + Arrows / Return / Delete)

    private func handleKeyDown(event: CGEvent) -> Unmanaged<CGEvent>? {
        let flags = event.flags
        let required: CGEventFlags = [.maskControl, .maskAlternate]
        guard flags.contains(required),
              !flags.contains(.maskCommand),
              !flags.contains(.maskShift) else {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let action: TileAction?
        switch keyCode {
        case kVK_LeftArrow: action = .leftHalf
        case kVK_RightArrow: action = .rightHalf
        case kVK_UpArrow, kVK_Return: action = .maximize
        case kVK_DownArrow:
            if let win = AccessibilityHelper.shared.frontmostWindow(),
               AccessibilityHelper.shared.hasSavedFrame(for: win) {
                action = .restore
            } else {
                action = .minimize
            }
        case kVK_Delete: action = .restore
        default: action = nil
        }

        guard let chosen = action, let win = AccessibilityHelper.shared.frontmostWindow() else {
            return Unmanaged.passUnretained(event)
        }

        AccessibilityHelper.shared.performWindowAction(chosen, on: win, gap: CGFloat(Settings.shared.windowGap))
        triggerHapticIfNeeded()
        return nil
    }

    // MARK: - Two-Finger Scroll (Swipe)

    private func handleScrollEvent(_ nsEvent: NSEvent, rawEvent: CGEvent) -> Unmanaged<CGEvent>? {
        guard nsEvent.hasPreciseScrollingDeltas else {
            return Unmanaged.passUnretained(rawEvent)
        }

        if nsEvent.momentumPhase != [] {
            if Date().timeIntervalSince(lastGestureEndedAt) < 0.45 {
                return nil
            }
            return Unmanaged.passUnretained(rawEvent)
        }

        let phase = nsEvent.phase

        if phase == .began || (phase == .changed && activeSession == nil && Date().timeIntervalSince(lastGestureEndedAt) > 0.25) {
            if phase == .began {
                if let session = tryBeginSession(modifierFlags: nsEvent.modifierFlags, isPinch: false) {
                    activeSession = session
                    scheduleHoldTimer(for: session)
                    return nil
                }
            }
            return Unmanaged.passUnretained(rawEvent)
        }

        guard let session = activeSession, !session.isPinch else {
            return Unmanaged.passUnretained(rawEvent)
        }

        if phase == .changed {
            let inverted = nsEvent.isDirectionInvertedFromDevice
            let fingerDX = inverted ? nsEvent.scrollingDeltaX : -nsEvent.scrollingDeltaX
            let fingerDY = inverted ? -nsEvent.scrollingDeltaY : nsEvent.scrollingDeltaY

            session.accumulatedDX += fingerDX
            session.accumulatedDY += fingerDY

            if nsEvent.modifierFlags.contains(.shift), case .window = session.target, Settings.shared.swipeAndHoldGrid {
                if !session.isGridMode {
                    enterGridMode(session)
                }
            }

            updateSessionAction(session)
            return nil
        }

        if phase == .ended || phase == .cancelled {
            holdTimer?.invalidate()
            holdTimer = nil

            if phase == .ended, let action = session.currentAction {
                AccessibilityHelper.shared.perform(action, on: session.target, gap: CGFloat(Settings.shared.windowGap))
                triggerHapticIfNeeded()
            }

            activeSession = nil
            lastGestureEndedAt = Date()
            PreviewOverlayController.shared.hide()
            return nil
        }

        return Unmanaged.passUnretained(rawEvent)
    }

    // MARK: - Two-Finger Pinch (Magnify)

    private func handleMagnifyEvent(_ nsEvent: NSEvent, rawEvent: CGEvent) -> Unmanaged<CGEvent>? {
        guard Settings.shared.pinchGesturesEnabled else {
            return Unmanaged.passUnretained(rawEvent)
        }

        let phase = nsEvent.phase

        if phase == .began {
            if let session = tryBeginSession(modifierFlags: nsEvent.modifierFlags, isPinch: true) {
                activeSession = session
                return nil
            }
            return Unmanaged.passUnretained(rawEvent)
        }

        guard let session = activeSession, session.isPinch else {
            return Unmanaged.passUnretained(rawEvent)
        }

        if phase == .changed {
            session.accumulatedMagnification += nsEvent.magnification
            let threshold: CGFloat = 0.14
            var nextAction: TileAction? = nil

            switch session.target {
            case .window:
                if session.accumulatedMagnification <= -threshold {
                    nextAction = nsEvent.modifierFlags.contains(.shift) ? .quitApp : .close
                } else if session.accumulatedMagnification >= threshold {
                    nextAction = .fullscreen
                }
            case .dockItem:
                if session.accumulatedMagnification <= -threshold {
                    nextAction = .dockQuit
                }
            case .menuBar:
                if session.accumulatedMagnification <= -threshold {
                    nextAction = .showDesktop
                } else if session.accumulatedMagnification >= threshold {
                    nextAction = .missionControl
                }
            }

            if nextAction != session.currentAction {
                session.currentAction = nextAction
                if let action = nextAction {
                    triggerHapticIfNeeded()
                    let screen = targetScreen(for: session.target)
                    PreviewOverlayController.shared.showActionPreview(
                        action: action,
                        targetScreen: screen,
                        gap: CGFloat(Settings.shared.windowGap)
                    )
                } else {
                    PreviewOverlayController.shared.hide()
                }
            }
            return nil
        }

        if phase == .ended || phase == .cancelled {
            if phase == .ended, let action = session.currentAction {
                AccessibilityHelper.shared.perform(action, on: session.target, gap: CGFloat(Settings.shared.windowGap))
                triggerHapticIfNeeded()
            }
            activeSession = nil
            lastGestureEndedAt = Date()
            PreviewOverlayController.shared.hide()
            return nil
        }

        return Unmanaged.passUnretained(rawEvent)
    }

    // MARK: - Session & Action Resolution

    private func tryBeginSession(modifierFlags: NSEvent.ModifierFlags, isPinch: Bool) -> GestureSession? {
        let settings = Settings.shared
        let mouseLoc = NSEvent.mouseLocation
        guard let target = AccessibilityHelper.shared.targetUnderCursor(
            at: mouseLoc,
            titlebarHeight: CGFloat(settings.titlebarHeight)
        ) else {
            return nil
        }

        switch target {
        case .dockItem:
            guard settings.dockGesturesEnabled else { return nil }
            return GestureSession(target: target, isPinch: isPinch)

        case .menuBar:
            guard settings.menuBarGesturesEnabled else { return nil }
            return GestureSession(target: target, isPinch: isPinch)

        case .window(_, let inTitlebar):
            let modifierActive = settings.modifierKey.isPressed(in: modifierFlags)
            guard inTitlebar || modifierActive else { return nil }
            return GestureSession(target: target, isPinch: isPinch)
        }
    }

    private func scheduleHoldTimer(for session: GestureSession) {
        holdTimer?.invalidate()
        guard Settings.shared.swipeAndHoldGrid, case .window = session.target else { return }

        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.36, repeats: false) { [weak self, weak session] _ in
            guard let self = self, let session = session, self.activeSession === session else { return }
            let dist = hypot(session.accumulatedDX, session.accumulatedDY)
            if dist < CGFloat(Settings.shared.swipeSensitivity) * 2.4 {
                self.enterGridMode(session)
                self.updateSessionAction(session)
            }
        }
    }

    private func enterGridMode(_ session: GestureSession) {
        session.isGridMode = true
        session.gridOriginDX = session.accumulatedDX
        session.gridOriginDY = session.accumulatedDY
        let preset = Settings.shared.gridPreset
        session.gridAnchorCol = preset.columns / 2
        session.gridAnchorRow = preset.rows / 2
    }

    private func updateSessionAction(_ session: GestureSession) {
        let settings = Settings.shared
        let threshold = CGFloat(settings.swipeSensitivity)

        switch session.target {
        case .dockItem:
            let dx = session.accumulatedDX
            let dy = session.accumulatedDY
            var nextAction: TileAction? = nil
            if hypot(dx, dy) >= threshold {
                if abs(dy) >= abs(dx) {
                    nextAction = dy < 0 ? .dockHide : .dockShow
                } else {
                    nextAction = dx < 0 ? .dockPrevWindow : .dockNextWindow
                }
            }
            if nextAction != session.currentAction {
                session.currentAction = nextAction
                if let action = nextAction {
                    triggerHapticIfNeeded()
                    let screen = ScreenGeometry.screen(containing: NSEvent.mouseLocation)
                    PreviewOverlayController.shared.showActionPreview(action: action, targetScreen: screen, gap: 0)
                } else {
                    PreviewOverlayController.shared.hide()
                }
            }

        case .menuBar(let screen):
            let dx = session.accumulatedDX
            let dy = session.accumulatedDY
            var nextAction: TileAction? = nil
            if hypot(dx, dy) >= threshold {
                if abs(dy) >= abs(dx) {
                    nextAction = dy < 0 ? .missionControl : .appExpose
                } else {
                    nextAction = dx < 0 ? .spaceLeft : .spaceRight
                }
            }
            if nextAction != session.currentAction {
                session.currentAction = nextAction
                if let action = nextAction {
                    triggerHapticIfNeeded()
                    PreviewOverlayController.shared.showActionPreview(action: action, targetScreen: screen, gap: 0)
                } else {
                    PreviewOverlayController.shared.hide()
                }
            }

        case .window(let win, _):
            if session.isGridMode {
                let preset = settings.gridPreset
                let cols = preset.columns
                let rows = preset.rows
                let step: CGFloat = 42.0
                let relX = session.accumulatedDX - session.gridOriginDX
                let relY = session.accumulatedDY - session.gridOriginDY

                let colOffset = Int(round(relX / step))
                let rowOffset = Int(round(-relY / step))

                let endCol = max(0, min(cols - 1, session.gridAnchorCol + colOffset))
                let endRow = max(0, min(rows - 1, session.gridAnchorRow + rowOffset))

                let action = TileAction.gridRegion(
                    startCol: session.gridAnchorCol, startRow: session.gridAnchorRow,
                    endCol: endCol, endRow: endRow,
                    cols: cols, rows: rows
                )
                if action != session.currentAction {
                    session.currentAction = action
                    triggerHapticIfNeeded()
                }
                PreviewOverlayController.shared.showGridOverlay(
                    on: win.screen,
                    cols: cols, rows: rows,
                    startCol: session.gridAnchorCol, startRow: session.gridAnchorRow,
                    endCol: endCol, endRow: endRow,
                    gap: CGFloat(settings.windowGap)
                )
                return
            }

            let dx = session.accumulatedDX
            let dy = session.accumulatedDY
            let dist = hypot(dx, dy)

            guard dist >= threshold else {
                if session.currentAction != nil {
                    session.currentAction = nil
                    PreviewOverlayController.shared.hide()
                }
                return
            }

            let angle = atan2(dy, dx) * 180.0 / .pi
            let nextAction = resolveDirectionalAction(angle: angle, dist: dist, window: win, settings: settings)

            if nextAction != session.currentAction {
                session.currentAction = nextAction
                triggerHapticIfNeeded()
                let previewScreen: NSScreen
                if case .throwToScreen(let dest) = nextAction {
                    previewScreen = dest
                } else {
                    previewScreen = win.screen
                }
                PreviewOverlayController.shared.showActionPreview(
                    action: nextAction,
                    targetScreen: previewScreen,
                    gap: CGFloat(settings.windowGap)
                )
            }
        }
    }

    private func resolveDirectionalAction(angle: Double, dist: CGFloat, window: WindowInfo, settings: Settings) -> TileAction {
        let gap = CGFloat(settings.windowGap)
        let superSwipeThreshold = CGFloat(settings.swipeSensitivity) * 4.5

        if settings.diagonalSwipesEnabled {
            if angle >= 22.5 && angle < 67.5 {
                return .topRight
            } else if angle >= 67.5 && angle < 112.5 {
                if settings.multiMonitorThrowEnabled && dist > superSwipeThreshold,
                   let upScreen = ScreenGeometry.adjacentScreen(from: window.screen, directionX: 0, directionY: 1) {
                    return .throwToScreen(upScreen)
                }
                return .maximize
            } else if angle >= 112.5 && angle < 157.5 {
                return .topLeft
            } else if angle >= -67.5 && angle < -22.5 {
                return .bottomRight
            } else if angle >= -112.5 && angle < -67.5 {
                if settings.multiMonitorThrowEnabled && dist > superSwipeThreshold,
                   let downScreen = ScreenGeometry.adjacentScreen(from: window.screen, directionX: 0, directionY: -1) {
                    return .throwToScreen(downScreen)
                }
                return downAction(for: window, gap: gap, settings: settings)
            } else if angle >= -157.5 && angle < -112.5 {
                return .bottomLeft
            } else if abs(angle) >= 157.5 {
                return leftAction(for: window, dist: dist, superSwipeThreshold: superSwipeThreshold, gap: gap, settings: settings)
            } else {
                return rightAction(for: window, dist: dist, superSwipeThreshold: superSwipeThreshold, gap: gap, settings: settings)
            }
        } else {
            if angle >= 45 && angle < 135 {
                return .maximize
            } else if angle >= -135 && angle < -45 {
                return downAction(for: window, gap: gap, settings: settings)
            } else if abs(angle) >= 135 {
                return leftAction(for: window, dist: dist, superSwipeThreshold: superSwipeThreshold, gap: gap, settings: settings)
            } else {
                return rightAction(for: window, dist: dist, superSwipeThreshold: superSwipeThreshold, gap: gap, settings: settings)
            }
        }
    }

    private func leftAction(for window: WindowInfo, dist: CGFloat, superSwipeThreshold: CGFloat, gap: CGFloat, settings: Settings) -> TileAction {
        if settings.multiMonitorThrowEnabled {
            let alreadyLeft = TileAction.leftHalf.targetCocoaFrame(on: window.screen, gap: gap).map {
                AccessibilityHelper.shared.isFrame(window.cocoaFrame, approximatelyEqualTo: $0)
            } ?? false
            if (alreadyLeft || dist > superSwipeThreshold),
               let adj = ScreenGeometry.adjacentScreen(from: window.screen, directionX: -1) {
                return .throwToScreen(adj)
            }
        }
        return .leftHalf
    }

    private func rightAction(for window: WindowInfo, dist: CGFloat, superSwipeThreshold: CGFloat, gap: CGFloat, settings: Settings) -> TileAction {
        if settings.multiMonitorThrowEnabled {
            let alreadyRight = TileAction.rightHalf.targetCocoaFrame(on: window.screen, gap: gap).map {
                AccessibilityHelper.shared.isFrame(window.cocoaFrame, approximatelyEqualTo: $0)
            } ?? false
            if (alreadyRight || dist > superSwipeThreshold),
               let adj = ScreenGeometry.adjacentScreen(from: window.screen, directionX: 1) {
                return .throwToScreen(adj)
            }
        }
        return .rightHalf
    }

    private func downAction(for window: WindowInfo, gap: CGFloat, settings: Settings) -> TileAction {
        if settings.restoreBeforeMinimize, AccessibilityHelper.shared.hasSavedFrame(for: window) {
            if let maxFrame = TileAction.maximize.targetCocoaFrame(on: window.screen, gap: gap),
               AccessibilityHelper.shared.isFrame(window.cocoaFrame, approximatelyEqualTo: maxFrame) {
                return .restore
            }
        }
        return .minimize
    }

    private func targetScreen(for target: HitTarget) -> NSScreen {
        switch target {
        case .window(let win, _): return win.screen
        case .menuBar(let screen): return screen
        case .dockItem: return ScreenGeometry.screen(containing: NSEvent.mouseLocation)
        }
    }

    private func triggerHapticIfNeeded() {
        guard Settings.shared.hapticFeedback else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

private final class GestureSession {
    let target: HitTarget
    let isPinch: Bool
    var accumulatedDX: CGFloat = 0
    var accumulatedDY: CGFloat = 0
    var accumulatedMagnification: CGFloat = 0
    var isGridMode: Bool = false
    var gridOriginDX: CGFloat = 0
    var gridOriginDY: CGFloat = 0
    var gridAnchorCol: Int = 0
    var gridAnchorRow: Int = 0
    var currentAction: TileAction? = nil

    init(target: HitTarget, isPinch: Bool) {
        self.target = target
        self.isPinch = isPinch
    }
}
