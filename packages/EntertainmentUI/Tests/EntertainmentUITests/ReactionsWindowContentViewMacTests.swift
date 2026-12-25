import AppKit
import Colors
import LoomUI
import XCTest

private final class PresentedMask: CALayer {
    override func presentation() -> Self? { self }
}

extension ReactionsWindowContentViewTests {
    func testRevealMaskUsesThePickersOwnCoordinatesRatherThanTheWindowCoordinates() {
        let content = NSView()
        content.wantsLayer = true
        let panel = LoomMenuPanel(content: content, backdrop: .veil, dark: true, fill: PlatformColor.clear.cgColor)
        panel.clipsContentHitsToReveal = true
        panel.frame = CGRect(x: 0, y: 0, width: 360, height: 340)
        panel.bodyRect = CGRect(x: 20, y: 20, width: 320, height: 300)
        panel.backdropRect = panel.bodyRect

        let root = host(panel)
        let visible = CGPoint(x: 25, y: 28)
        let covered = CGPoint(x: 25, y: 130)
        let mask = PresentedMask()
        mask.frame = CGRect(x: 16, y: 22, width: 140, height: 95)
        content.layer?.mask = mask

        XCTAssertIdentical(panel.view.hitTest(content.convert(visible, to: root)), content)
        XCTAssertFalse(panel.view.hitTest(content.convert(covered, to: root)) === content)
        content.layer?.mask = nil
        XCTAssertIdentical(panel.view.hitTest(content.convert(covered, to: root)), content)
    }
}
