import Postbox
import TelegramContext
import TelegramCore
import XCTest
@testable import ChatUI

private let anna = makeChatTestUser(id: PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(20)), accessHash: .personal(5), firstName: "Anna")

extension ChatHistoryMediaModeTests {
    private func openUnread(_ lock: AppLockState) throws -> (chat: OpenChat, last: MessageId) {
        let chat = try makeChat()
        chat.seed([anna], (1 ... 3).map { message($0, in: anna) }, unread: 1)
        chat.context.lockState = lock
        chat.open(anna)
        return (chat, MessageId(peerId: anna.id, namespace: Namespaces.Message.Cloud, id: 3))
    }

    func testAnOpenChatIsReadOnlyAfterTheScreenIsUnlocked() throws {
        var lock = AppLockState()
        lock.isScreenLocked = true
        let (chat, last) = try openUnread(lock)
        XCTAssertEqual(chat.context.reads.count, 0)
        XCTAssertEqual(chat.chat.visibleMessageIdsForReading([last]), [])
        chat.context.lockState = AppLockState()
        XCTAssertTrue(chat.reach { chat.context.reads.last?.index.id == last })
        XCTAssertEqual(chat.chat.visibleMessageIdsForReading([last]), [last])
    }

    func testAPasscodeKeepsTheVisibleMessagesUnread() throws {
        let (chat, last) = try openUnread(AppLockState())
        XCTAssertTrue(chat.reach { chat.context.reads.last?.index.id == last })
        XCTAssertEqual(chat.chat.visibleMessageIdsForReading([last]), [last])
        chat.context.lockState.isPasscodeLocked = true
        XCTAssertEqual(chat.chat.visibleMessageIdsForReading([last]), [])
        XCTAssertFalse(chat.chat.canInteractiveRead())
    }
}
