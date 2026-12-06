import AppKit
import SwiftUI

final class PreviewOverlayController {
    static let shared = PreviewOverlayController()

    private var overlayWindow: NSWindow?
    private var hostingView: NSHostingView<OverlayContentView>?
    private let state = OverlayState()

    private init() {}

    func showActionPreview(action: TileAction, targetScreen: NSScreen, gap: CGFloat) {
        DispatchQueue.main.async {
            self.ensureWindow(for: targetScreen)
            self.state.isGridMode = false
            self.state.actionTitle = action.title
            self.state.symbolName = action.symbolName
            self.state.isDestructive = action.isDestructive

            if let cocoaRect = action.targetCocoaFrame(on: targetScreen, gap: gap) {
                // Convert global cocoaRect to overlayWindow local coordinates
                let localRect = NSRect(
                    x: cocoaRect.origin.x - targetScreen.frame.origin.x,
                    y: cocoaRect.origin.y - targetScreen.frame.origin.y,
                    width: cocoaRect.width,
                    height: cocoaRect.height
                )
                // SwiftUI uses top-left origin inside the window
                let swiftUIRect = CGRect(
                    x: localRect.origin.x,
                    y: targetScreen.frame.height - localRect.origin.y - localRect.height,
                    width: localRect.width,
                    height: localRect.height
                )
                self.state.previewRect = swiftUIRect
            } else {
                // Center pill only (for Close, Minimize, Fullscreen, Dock)
                self.state.previewRect = nil
            }

            self.overlayWindow?.orderFrontRegardless()
        }
    }

    func showGridOverlay(
        on screen: NSScreen,
        cols: Int,
        rows: Int,
        startCol: Int,
        startRow: Int,
        endCol: Int,
        endRow: Int,
        gap: CGFloat
    ) {
        DispatchQueue.main.async {
            self.ensureWindow(for: screen)
            self.state.isGridMode = true
            self.state.gridCols = cols
            self.state.gridRows = rows
            self.state.startCol = startCol
            self.state.startRow = startRow
            self.state.endCol = endCol
            self.state.endRow = endRow
            self.state.gridGap = gap
            self.state.isDestructive = false

            let vf = screen.visibleFrame
            self.state.visibleFrameInWindow = CGRect(
                x: vf.minX - screen.frame.minX,
                y: screen.frame.maxY - vf.maxY,
                width: vf.width,
                height: vf.height
            )

            let action = TileAction.gridRegion(
                startCol: startCol, startRow: startRow,
                endCol: endCol, endRow: endRow,
                cols: cols, rows: rows
            )
            self.state.actionTitle = action.title
            self.state.symbolName = action.symbolName

            if let cocoaRect = action.targetCocoaFrame(on: screen, gap: gap) {
                self.state.previewRect = CGRect(
                    x: cocoaRect.origin.x - screen.frame.origin.x,
                    y: screen.frame.maxY - cocoaRect.maxY,
                    width: cocoaRect.width,
                    height: cocoaRect.height
                )
            }
            self.overlayWindow?.orderFrontRegardless()
        }
    }

    func hide() {
        DispatchQueue.main.async {
            self.overlayWindow?.orderOut(nil)
            self.state.previewRect = nil
            self.state.isGridMode = false
        }
    }

    private func ensureWindow(for screen: NSScreen) {
        if let win = overlayWindow {
            if win.frame != screen.frame {
                win.setFrame(screen.frame, display: true)
                hostingView?.frame = NSRect(origin: .zero, size: screen.frame.size)
            }
            return
        }

        let win = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.level = .floating
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let view = OverlayContentView(state: state)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
        win.contentView = hosting

        self.overlayWindow = win
        self.hostingView = hosting
    }
}

final class OverlayState: ObservableObject {
    @Published var previewRect: CGRect? = nil
    @Published var actionTitle: String = ""
    @Published var symbolName: String = "rectangle"
    @Published var isDestructive: Bool = false

    @Published var isGridMode: Bool = false
    @Published var gridCols: Int = 2
    @Published var gridRows: Int = 2
    @Published var startCol: Int = 0
    @Published var startRow: Int = 0
    @Published var endCol: Int = 0
    @Published var endRow: Int = 0
    @Published var gridGap: CGFloat = 8
    @Published var visibleFrameInWindow: CGRect = .zero
}

struct OverlayContentView: View {
    @ObservedObject var state: OverlayState

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if state.isGridMode {
                    gridOverlayView
                }

                if let rect = state.previewRect {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 2.5)
                        )
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .animation(.spring(response: 0.2, dampingFraction: 0.85), value: rect)
                }

                // Floating HUD Badge
                hudBadge
                    .position(
                        x: state.previewRect?.midX ?? geo.size.width / 2,
                        y: state.previewRect?.midY ?? geo.size.height / 2
                    )
                    .animation(.spring(response: 0.2, dampingFraction: 0.85), value: state.previewRect)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }

    private var gridOverlayView: some View {
        let vf = state.visibleFrameInWindow
        let cols = max(1, state.gridCols)
        let rows = max(1, state.gridRows)
        let gap = state.gridGap
        let cellW = (vf.width - gap * CGFloat(cols + 1)) / CGFloat(cols)
        let cellH = (vf.height - gap * CGFloat(rows + 1)) / CGFloat(rows)
        let minC = min(state.startCol, state.endCol)
        let maxC = max(state.startCol, state.endCol)
        let minR = min(state.startRow, state.endRow)
        let maxR = max(state.startRow, state.endRow)

        return ZStack(alignment: .topLeading) {
            ForEach(0..<rows, id: \.self) { r in
                ForEach(0..<cols, id: \.self) { c in
                    let isSelected = (c >= minC && c <= maxC && r >= minR && r <= maxR)
                    let x = vf.minX + gap + CGFloat(c) * (cellW + gap)
                    let y = vf.minY + gap + CGFloat(r) * (cellH + gap)
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.accentColor : Color.white.opacity(0.25),
                                    lineWidth: isSelected ? 2 : 1
                                )
                        )
                        .frame(width: max(0, cellW), height: max(0, cellH))
                        .offset(x: x, y: y)
                }
            }
        }
    }

    private var hudBadge: some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbolName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(state.isDestructive ? Color.red : Color.accentColor)
            Text(state.actionTitle)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThickMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 4)
    }
}
