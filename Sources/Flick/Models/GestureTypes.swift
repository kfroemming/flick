import AppKit
import Foundation

enum TileAction: Equatable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case maximize
    case restore
    case minimize
    case close
    case quitApp
    case fullscreen
    case throwToScreen(NSScreen)
    case gridRegion(startCol: Int, startRow: Int, endCol: Int, endRow: Int, cols: Int, rows: Int)
    case dockHide
    case dockShow
    case dockQuit
    case dockNextWindow
    case dockPrevWindow
    case missionControl
    case appExpose
    case showDesktop
    case spaceLeft
    case spaceRight

    var title: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeft: return "Top Left Quarter"
        case .topRight: return "Top Right Quarter"
        case .bottomLeft: return "Bottom Left Quarter"
        case .bottomRight: return "Bottom Right Quarter"
        case .maximize: return "Maximize"
        case .restore: return "Restore Size"
        case .minimize: return "Minimize"
        case .close: return "Close Window"
        case .quitApp: return "Quit App"
        case .fullscreen: return "Toggle Fullscreen"
        case .throwToScreen: return "Move to Display"
        case .gridRegion(let sc, let sr, let ec, let er, let cols, let rows):
            let minC = min(sc, ec), maxC = max(sc, ec)
            let minR = min(sr, er), maxR = max(sr, er)
            if minC == 0 && minR == 0 && maxC == cols - 1 && maxR == rows - 1 {
                return "Maximize"
            }
            return "Grid (\(maxC - minC + 1)×\(maxR - minR + 1))"
        case .dockHide: return "Hide App"
        case .dockShow: return "Show App"
        case .dockQuit: return "Quit App"
        case .dockNextWindow: return "Next App Window"
        case .dockPrevWindow: return "Previous App Window"
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .showDesktop: return "Show Desktop"
        case .spaceLeft: return "Previous Space"
        case .spaceRight: return "Next Space"
        }
    }

    var symbolName: String {
        switch self {
        case .leftHalf: return "rectangle.lefthalf.filled"
        case .rightHalf: return "rectangle.righthalf.filled"
        case .topHalf: return "rectangle.tophalf.filled"
        case .bottomHalf: return "rectangle.bottomhalf.filled"
        case .topLeft: return "rectangle.inset.topleft.filled"
        case .topRight: return "rectangle.inset.topright.filled"
        case .bottomLeft: return "rectangle.inset.bottomleft.filled"
        case .bottomRight: return "rectangle.inset.bottomright.filled"
        case .maximize: return "arrow.up.left.and.arrow.down.right"
        case .restore: return "arrow.down.right.and.arrow.up.left"
        case .minimize: return "minus.rectangle"
        case .close, .quitApp, .dockQuit: return "xmark.circle"
        case .fullscreen: return "arrow.up.backward.and.arrow.down.forward"
        case .throwToScreen: return "display.2"
        case .gridRegion: return "square.grid.2x2"
        case .dockHide: return "eye.slash"
        case .dockShow: return "eye"
        case .dockNextWindow: return "chevron.right.2"
        case .dockPrevWindow: return "chevron.left.2"
        case .missionControl: return "rectangle.3.group"
        case .appExpose: return "square.stack.3d.up"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spaceLeft: return "arrow.left.square"
        case .spaceRight: return "arrow.right.square"
        }
    }

    var isDestructive: Bool {
        switch self {
        case .close, .quitApp, .minimize, .dockHide, .dockQuit:
            return true
        default:
            return false
        }
    }

    static func == (lhs: TileAction, rhs: TileAction) -> Bool {
        switch (lhs, rhs) {
        case (.leftHalf, .leftHalf),
             (.rightHalf, .rightHalf),
             (.topHalf, .topHalf),
             (.bottomHalf, .bottomHalf),
             (.topLeft, .topLeft),
             (.topRight, .topRight),
             (.bottomLeft, .bottomLeft),
             (.bottomRight, .bottomRight),
             (.maximize, .maximize),
             (.restore, .restore),
             (.minimize, .minimize),
             (.close, .close),
             (.quitApp, .quitApp),
             (.fullscreen, .fullscreen),
             (.dockHide, .dockHide),
             (.dockShow, .dockShow),
             (.dockQuit, .dockQuit),
             (.dockNextWindow, .dockNextWindow),
             (.dockPrevWindow, .dockPrevWindow),
             (.missionControl, .missionControl),
             (.appExpose, .appExpose),
             (.showDesktop, .showDesktop),
             (.spaceLeft, .spaceLeft),
             (.spaceRight, .spaceRight):
            return true
        case (.throwToScreen(let s1), .throwToScreen(let s2)):
            return s1.frame == s2.frame
        case (.gridRegion(let sc1, let sr1, let ec1, let er1, let c1, let r1),
              .gridRegion(let sc2, let sr2, let ec2, let er2, let c2, let r2)):
            return sc1 == sc2 && sr1 == sr2 && ec1 == ec2 && er1 == er2 && c1 == c2 && r1 == r2
        default:
            return false
        }
    }

    /// Computes the target frame in Cocoa coordinates (origin bottom-left) for a given screen.
    func targetCocoaFrame(on screen: NSScreen, gap: CGFloat) -> NSRect? {
        let vf = screen.visibleFrame
        let halfW = (vf.width - gap * 3) / 2.0
        let halfH = (vf.height - gap * 3) / 2.0

        switch self {
        case .leftHalf:
            return NSRect(x: vf.minX + gap, y: vf.minY + gap, width: halfW, height: vf.height - gap * 2)
        case .rightHalf:
            return NSRect(x: vf.minX + gap * 2 + halfW, y: vf.minY + gap, width: halfW, height: vf.height - gap * 2)
        case .topHalf:
            return NSRect(x: vf.minX + gap, y: vf.minY + gap * 2 + halfH, width: vf.width - gap * 2, height: halfH)
        case .bottomHalf:
            return NSRect(x: vf.minX + gap, y: vf.minY + gap, width: vf.width - gap * 2, height: halfH)
        case .topLeft:
            return NSRect(x: vf.minX + gap, y: vf.minY + gap * 2 + halfH, width: halfW, height: halfH)
        case .topRight:
            return NSRect(x: vf.minX + gap * 2 + halfW, y: vf.minY + gap * 2 + halfH, width: halfW, height: halfH)
        case .bottomLeft:
            return NSRect(x: vf.minX + gap, y: vf.minY + gap, width: halfW, height: halfH)
        case .bottomRight:
            return NSRect(x: vf.minX + gap * 2 + halfW, y: vf.minY + gap, width: halfW, height: halfH)
        case .maximize:
            return NSRect(x: vf.minX + gap, y: vf.minY + gap, width: vf.width - gap * 2, height: vf.height - gap * 2)
        case .throwToScreen(let destScreen):
            let dvf = destScreen.visibleFrame
            return NSRect(x: dvf.minX + gap, y: dvf.minY + gap, width: dvf.width - gap * 2, height: dvf.height - gap * 2)
        case .gridRegion(let sc, let sr, let ec, let er, let cols, let rows):
            let minCol = min(sc, ec)
            let maxCol = max(sc, ec)
            let minRow = min(sr, er)
            let maxRow = max(sr, er)
            let cellW = (vf.width - gap * CGFloat(cols + 1)) / CGFloat(cols)
            let cellH = (vf.height - gap * CGFloat(rows + 1)) / CGFloat(rows)
            let x = vf.minX + gap + CGFloat(minCol) * (cellW + gap)
            let w = CGFloat(maxCol - minCol + 1) * cellW + CGFloat(maxCol - minCol) * gap
            let cocoaBottomRow = (rows - 1) - maxRow
            let y = vf.minY + gap + CGFloat(cocoaBottomRow) * (cellH + gap)
            let h = CGFloat(maxRow - minRow + 1) * cellH + CGFloat(maxRow - minRow) * gap
            return NSRect(x: x, y: y, width: w, height: h)
        default:
            return nil
        }
    }
}

enum ScreenGeometry {
    static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func cocoaToQuartz(point: NSPoint) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    static func quartzToCocoa(rect: CGRect) -> NSRect {
        NSRect(
            x: rect.origin.x,
            y: primaryScreenHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    static func cocoaToQuartz(rect: NSRect) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryScreenHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    static func screen(containing cocoaPoint: NSPoint) -> NSScreen {
        NSScreen.screens.first(where: { $0.frame.contains(cocoaPoint) }) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    static func screen(forWindowCocoaFrame frame: NSRect) -> NSScreen {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        return screen(containing: center)
    }

    static func isPointInMenuBar(_ cocoaPoint: NSPoint) -> NSScreen? {
        let screen = screen(containing: cocoaPoint)
        // Menu bar occupies the top strip above visibleFrame.maxY (or top 28pt if auto-hide menu bar)
        let menuBarBottom = min(screen.visibleFrame.maxY, screen.frame.maxY - 26)
        if cocoaPoint.y >= menuBarBottom && cocoaPoint.y <= screen.frame.maxY {
            return screen
        }
        return nil
    }

    /// Finds an adjacent screen in the given X/Y direction (-1, 0, +1).
    static func adjacentScreen(from current: NSScreen, directionX: Int, directionY: Int = 0) -> NSScreen? {
        let others = NSScreen.screens.filter { $0.frame != current.frame }
        guard !others.isEmpty else { return nil }
        if directionX < 0 {
            return others
                .filter { $0.frame.midX < current.frame.midX }
                .max(by: { $0.frame.midX < $1.frame.midX })
        } else if directionX > 0 {
            return others
                .filter { $0.frame.midX > current.frame.midX }
                .min(by: { $0.frame.midX < $1.frame.midX })
        } else if directionY > 0 {
            return others
                .filter { $0.frame.midY > current.frame.midY }
                .min(by: { $0.frame.midY < $1.frame.midY })
        } else if directionY < 0 {
            return others
                .filter { $0.frame.midY < current.frame.midY }
                .max(by: { $0.frame.midY < $1.frame.midY })
        }
        return nil
    }
}
