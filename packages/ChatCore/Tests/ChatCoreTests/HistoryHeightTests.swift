@testable import ChatCore
import ChatHistoryPosition
import HostedRows
import LoomCore
import LoomUI
import PlatformServices
import XCTest

final class HistoryHeightTests: XCTestCase {
    private final class Row: HostedRowItem {
        var id = 1, tall: CGFloat = 2000
        override var stableId: AnyHashable { id }
        override var height: CGFloat { tall }
    }

    private final class Surface: ChatLoomHistorySurface {
        let surfaceView = LoomView(document: Document(nodes: [Node(kind: .rect)]), frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let surfaceDocumentCoordinates: ChatHistoryDocumentCoordinates? = nil, surfaceHasLoomScroll = true
        var surfaceDistance: CGFloat? = 0, height: CGFloat = 800
        func surfaceLoomOffsets(scale: PixelScale, rowCount: Int) -> (model: Px, presented: Px)? {
            let offset = scale.px(Double(2000 - height - surfaceDistance!))
            return (offset, offset)
        }
        func surfaceLoomDistance(for target: Px, scale: PixelScale) -> CGFloat? { 2000 - height - scale.points(target) }
        func surfaceLayout(frame: CGRect, insets: PlatformEdgeInsets) { height = frame.height }
        func surfacePresent(_ items: [HostedRowItem], animated: Bool, hold: (item: HostedRowItem, rowTop: CGFloat)?, inserted: Set<AnyHashable>, morphing: Set<AnyHashable>) {}
        func surfaceShow(distance: CGFloat, position: ChatHistoryRowPosition?) { surfaceDistance = distance }
        func surfaceAnimate(distance: CGFloat, position: ChatHistoryRowPosition?, from start: CGFloat?, duration: Double, timing: PlatformCurve, completion: @escaping (Bool) -> Void) {}
        func surfaceBeginMotion(_ items: [HostedRowItem], range: NSRange, removing: Set<AnyHashable>, reshaping: Set<AnyHashable>) {}
        func surfaceEndMotion(_ motion: ChatLoomHistoryMotion, items: [HostedRowItem], range: NSRange) {}
        func surfaceReload(_ item: HostedRowItem) {}
        func surfaceDidChange() {}
        func surfaceDidMeasure(width: CGFloat) {}
        func surfaceIsRealized(_ item: HostedRowItem) -> Bool { true }
        func surfacePlayFocus(_ item: HostedRowItem, innerId: AnyHashable?, text: String?, range: NSRange?) -> Bool { false }
    }

    func testAScrolledChatKeepsItsPlaceWhenItsHeightChanges() {
        let model = ChatLoomHistoryModel(frame: CGRect(x: 0, y: 0, width: 400, height: 800)), surface = Surface()
        model.surface = surface
        model.merge(with: ChatHistoryTransition(deleted: [], inserted: [(0, Row(CGSize(width: 400, height: 800)))], updated: [], state: .down(false)))
        model.positionBridge.inputStep(.wheel, settleAfter: 1)
        for height: CGFloat in [500, 800] {
            model.container.frame.size.height = height
            XCTAssertEqual(surface.height, height)
            XCTAssertEqual(model.positionBridge.engine.offsetPx, model.positionBridge.engine.lines.scale.px(Double(2000 - height)))
        }
    }

    func testAChatBehindTheKeyboardShowsWhatAShorterOneShows() {
        let unread = TableScrollState.top(id: 40, innerId: nil, animated: false, focus: .init(focus: false), inset: 0)
        for (older, state) in [(20, TableScrollState.down(false)), (1, unread), (20, unread)] {
            let chats = (0 ..< 2).map { _ in ChatLoomHistoryModel(frame: CGRect(x: 0, y: 0, width: 400, height: 776)) }
            for chat in chats {
                let rows = (0 ... 40 + older).map { id in (id, { $0.id = id; $0.tall = id > 40 ? 34 : 100; return $0 }(Row(CGSize(width: 400, height: 800)))) }
                chat.contentInsets.top = 62
                chat.merge(with: ChatHistoryTransition(deleted: [], inserted: rows, updated: [], state: state))
            }
            for height: CGFloat in [776, 500, 776] {
                chats[0].container.frame.size.height = height
                chats[1].shownHeight = height
                for drawn: CGFloat in [1076, 800] {
                    chats[1].container.frame.size.height = drawn
                    XCTAssertEqual(chats[1].clipBounds, chats[0].clipBounds)
                    XCTAssertEqual(chats[1].visibleRows(), chats[0].visibleRows())
                }
            }
        }
    }
}
