import AppKit
import XCTest
@testable import FlickCore

final class FlickTests: XCTestCase {
    private var testScreen: NSScreen {
        NSScreen.screens.first ?? NSScreen.main!
    }

    func testHalvesCoverVisibleFrameWithGap() {
        let screen = testScreen
        let gap: CGFloat = 10
        let left = TileAction.leftHalf.targetCocoaFrame(on: screen, gap: gap)!
        let right = TileAction.rightHalf.targetCocoaFrame(on: screen, gap: gap)!

        XCTAssertEqual(left.minX, screen.visibleFrame.minX + gap, accuracy: 0.5)
        XCTAssertEqual(right.maxX, screen.visibleFrame.maxX - gap, accuracy: 0.5)
        XCTAssertEqual(right.minX - left.maxX, gap, accuracy: 0.5)
        XCTAssertEqual(left.width, right.width, accuracy: 0.5)
        XCTAssertEqual(left.height, screen.visibleFrame.height - gap * 2, accuracy: 0.5)
    }

    func testQuartersDoNotOverlapAndRespectGap() {
        let screen = testScreen
        let gap: CGFloat = 8
        let tl = TileAction.topLeft.targetCocoaFrame(on: screen, gap: gap)!
        let tr = TileAction.topRight.targetCocoaFrame(on: screen, gap: gap)!
        let bl = TileAction.bottomLeft.targetCocoaFrame(on: screen, gap: gap)!
        let br = TileAction.bottomRight.targetCocoaFrame(on: screen, gap: gap)!

        XCTAssertFalse(tl.intersects(tr))
        XCTAssertFalse(tl.intersects(bl))
        XCTAssertFalse(tr.intersects(br))
        XCTAssertFalse(bl.intersects(br))

        XCTAssertEqual(tl.minY - bl.maxY, gap, accuracy: 0.5)
        XCTAssertEqual(tr.minX - tl.maxX, gap, accuracy: 0.5)
        XCTAssertEqual(tl.maxY, screen.visibleFrame.maxY - gap, accuracy: 0.5)
        XCTAssertEqual(bl.minY, screen.visibleFrame.minY + gap, accuracy: 0.5)
    }

    func testGridRegionMultiCellSpanAndReverseOrder() {
        let screen = testScreen
        let gap: CGFloat = 8

        let forward = TileAction.gridRegion(startCol: 0, startRow: 0, endCol: 1, endRow: 0, cols: 3, rows: 2)
            .targetCocoaFrame(on: screen, gap: gap)!
        let reversed = TileAction.gridRegion(startCol: 1, startRow: 0, endCol: 0, endRow: 0, cols: 3, rows: 2)
            .targetCocoaFrame(on: screen, gap: gap)!

        XCTAssertEqual(forward, reversed)

        let fullGrid = TileAction.gridRegion(startCol: 0, startRow: 0, endCol: 2, endRow: 2, cols: 3, rows: 3)
        let maxFrame = TileAction.maximize.targetCocoaFrame(on: screen, gap: gap)!
        let gridMaxFrame = fullGrid.targetCocoaFrame(on: screen, gap: gap)!

        XCTAssertEqual(gridMaxFrame.minX, maxFrame.minX, accuracy: 0.5)
        XCTAssertEqual(gridMaxFrame.minY, maxFrame.minY, accuracy: 0.5)
        XCTAssertEqual(gridMaxFrame.width, maxFrame.width, accuracy: 0.5)
        XCTAssertEqual(gridMaxFrame.height, maxFrame.height, accuracy: 0.5)
        XCTAssertEqual(fullGrid.title, "Maximize")
    }

    func testCocoaQuartzRoundTrip() {
        let original = NSRect(x: 120, y: 240, width: 640, height: 480)
        let quartz = ScreenGeometry.cocoaToQuartz(rect: original)
        let roundTrip = ScreenGeometry.quartzToCocoa(rect: quartz)

        XCTAssertEqual(roundTrip.origin.x, original.origin.x, accuracy: 0.01)
        XCTAssertEqual(roundTrip.origin.y, original.origin.y, accuracy: 0.01)
        XCTAssertEqual(roundTrip.width, original.width, accuracy: 0.01)
        XCTAssertEqual(roundTrip.height, original.height, accuracy: 0.01)
    }

    func testDestructiveActionsFlagged() {
        XCTAssertTrue(TileAction.close.isDestructive)
        XCTAssertTrue(TileAction.quitApp.isDestructive)
        XCTAssertTrue(TileAction.dockQuit.isDestructive)
        XCTAssertTrue(TileAction.dockHide.isDestructive)
        XCTAssertTrue(TileAction.minimize.isDestructive)
        XCTAssertFalse(TileAction.leftHalf.isDestructive)
        XCTAssertFalse(TileAction.maximize.isDestructive)
        XCTAssertFalse(TileAction.missionControl.isDestructive)
    }

    func testSettingsExclusionAndModifiers() {
        let settings = Settings.shared
        let testBundle = "com.example.qa-test-app"
        if settings.isAppExcluded(testBundle) {
            settings.toggleExclusion(bundleID: testBundle)
        }
        XCTAssertFalse(settings.isAppExcluded(testBundle))
        settings.toggleExclusion(bundleID: testBundle)
        XCTAssertTrue(settings.isAppExcluded(testBundle))
        settings.toggleExclusion(bundleID: testBundle)
        XCTAssertFalse(settings.isAppExcluded(testBundle))

        XCTAssertTrue(ModifierKeyOption.option.isPressed(in: .option))
        XCTAssertFalse(ModifierKeyOption.option.isPressed(in: .command))
        XCTAssertFalse(ModifierKeyOption.none.isPressed(in: [.option, .command, .control, .shift]))
    }
}
