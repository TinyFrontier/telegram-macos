#if canImport(AppKit)
import AppKit
#endif
import Colors
import PlatformServices
import LoomUI
import XCTest

final class ReactionsWindowContentViewTests: XCTestCase {
    func host(_ panel: LoomMenuPanel) -> LoomPlatformView {
        let root = LoomPlatformView(frame: panel.frame)
        root.addSubview(panel.view)
        return root
    }

    func testCollapsedPanelRoutesHitsToTheRegisteredDestinationOnlyInTheVisibleBody() {
        let content = LoomPlatformView(frame: .zero)
        let destination = LoomPlatformView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        #if canImport(AppKit)
        content.wantsLayer = true
        destination.registerForDraggedTypes([.string])
        #endif
        content.addSubview(destination)

        let panel = LoomMenuPanel(content: content, backdrop: .veil, dark: false, fill: PlatformColor.clear.cgColor)
        panel.clipsContentHitsToReveal = true
        panel.frame = CGRect(x: 0, y: 0, width: 360, height: 340)
        panel.bodyRect = CGRect(x: 20, y: 20, width: 320, height: 300)
        panel.backdropRect = CGRect(x: 28, y: 32, width: 100, height: 40)
        XCTAssertEqual(content.frame, panel.bodyRect)
        let root = host(panel)
        func hit(_ x: CGFloat, _ y: CGFloat) -> LoomPlatformView? {
            panel.view.hitTest(panel.view.convert(CGPoint(x: x, y: y), to: root))
        }

        XCTAssertIdentical(hit(44, 48), destination)
        XCTAssertIdentical(hit(150, 120), panel.view)
        XCTAssertIdentical(hit(8, 8), panel.view)

        panel.backdropRect = panel.bodyRect
        XCTAssertIdentical(hit(150, 120), destination)
    }
}
