import AppKit
import XCTest
@testable import skillManger

@MainActor
final class NotchGeometryTests: XCTestCase {
    func testActivationFrameMatchesNotchInsteadOfExtendedDropTarget() {
        let screenFrame = NSRect(x: 0, y: 0, width: 1512, height: 982)
        let layout = NotchLayout(
            notchSize: NSSize(width: 210, height: 32),
            compactSize: NSSize(width: 204, height: 34),
            expandedSize: NSSize(width: 480, height: 408),
            compactTopOffset: 0,
            expandedTopOffset: 0
        )

        let activationFrame = NotchGeometry.activationFrame(for: layout, in: screenFrame)
        let dropFrame = NotchGeometry.fileDropFrame(for: layout, in: screenFrame)

        XCTAssertEqual(activationFrame.width, 210)
        XCTAssertEqual(activationFrame.height, 34)
        XCTAssertEqual(activationFrame.midX, screenFrame.midX)
        XCTAssertEqual(activationFrame.maxY, screenFrame.maxY)
        XCTAssertEqual(dropFrame.maxY, activationFrame.maxY)
        XCTAssertEqual(
            dropFrame.height - activationFrame.height,
            NotchGeometry.fileDropTargetExtension
        )
    }

    func testFractionalActivationBoundsEncloseBothNotchEdges() {
        let screen = NSRect(x: -1512.5, y: 0.25, width: 1512, height: 982)
        let layout = NotchLayout(
            notchSize: NSSize(width: 209.5, height: 32),
            compactSize: NSSize(width: 204, height: 34.5),
            expandedSize: NSSize(width: 760, height: 620),
            compactTopOffset: 0, expandedTopOffset: 6
        )
        let frame = NotchGeometry.activationFrame(for: layout, in: screen)
        XCTAssertEqual(frame.minX, floor(frame.minX))
        XCTAssertEqual(frame.minY, floor(frame.minY))
        XCTAssertEqual(frame.width, ceil(frame.width))
        XCTAssertEqual(frame.height, ceil(frame.height))
        XCTAssertLessThanOrEqual(frame.minX, screen.midX - layout.notchSize.width / 2)
        XCTAssertGreaterThanOrEqual(frame.maxX, screen.midX + layout.notchSize.width / 2)
        XCTAssertGreaterThanOrEqual(frame.maxY, screen.maxY)
    }

    func testExpandedSizeUsesSavedPreferenceWithinScreenBounds() {
        let screenFrame = NSRect(x: 0, y: 0, width: 1200, height: 800)

        XCTAssertEqual(
            NotchGeometry.clampedExpandedSize(NSSize(width: 900, height: 650), in: screenFrame),
            NSSize(width: 900, height: 650)
        )
        XCTAssertEqual(
            NotchGeometry.clampedExpandedSize(NSSize(width: 2000, height: 1200), in: screenFrame),
            NSSize(width: 1100, height: 684)
        )
        XCTAssertEqual(
            NotchGeometry.clampedExpandedSize(NSSize(width: 320, height: 260), in: screenFrame),
            NotchGeometry.minimumExpandedSize
        )
    }

    func testExpandedWindowFrameStaysCenteredAfterResize() {
        let screenFrame = NSRect(x: 0, y: 0, width: 1728, height: 1117)
        let contentSize = NSSize(width: 1180, height: 720)
        let windowSize = NSSize(
            width: contentSize.width + NotchGeometry.expandedShadowHorizontalPadding * 2,
            height: contentSize.height + NotchGeometry.expandedShadowBottomPadding
        )

        let frame = NotchGeometry.topCenteredFrame(
            for: windowSize,
            topY: screenFrame.maxY + 6,
            in: screenFrame
        )

        XCTAssertEqual(frame.midX, screenFrame.midX)
        XCTAssertEqual(frame.minX + NotchGeometry.expandedShadowHorizontalPadding, 274)
        XCTAssertEqual(
            screenFrame.maxX - (frame.maxX - NotchGeometry.expandedShadowHorizontalPadding),
            274
        )
    }

}
