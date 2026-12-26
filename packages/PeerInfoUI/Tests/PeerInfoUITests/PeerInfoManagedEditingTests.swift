import InputDataUI
import LoomUI
import Postbox
import SwiftSignalKit
import TelegramCore
import XCTest
@testable import PeerInfoUI

private final class ScreenTestContext: EntryTestContext, LoomUIContextProviding { let loomUI = testLightEnvironment() }

final class PeerInfoManagedEditingTests: XCTestCase {
    func testLeavingTheHistoryPageShowsThePageItWasOpenedFrom() {
        let edit = LoomScreenHost(), navigation = LoomNavigationHost(LoomScreenHost(), nil)
        edit.readyOnce()
        navigation.push(edit, false)
        let group = testGroupArgs(context: ScreenTestContext(), peerId: PeerId(namespace: Namespaces.Peer.CloudGroup, id: ._internalFromInt64Value(4)), navigation: navigation)
        for leave in [{ (navigation.controller as? LoomScreenController)?.finish(.null) ?? () }, { navigation.back() }] {
            group.preHistorySetup()
            XCTAssertEqual(navigation.stack.count, 3)
            leave()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
            XCTAssertEqual(navigation.stack.count, 2)
        }
    }

    func testGroupAndChannelEditsPublishTheSameStateAndAnalytics() {
        let peer = PeerId(namespace: Namespaces.Peer.CloudChannel, id: ._internalFromInt64Value(4))
        checkEditing(testGroupArgs(peerId: peer))
        checkEditing(testChannelArgs(peerId: peer))
    }

    private func checkEditing(_ arguments: PeerInfoManagedArguments<EntryTestContext>) {
        func current() -> (String?, String?, Bool) {
            let state = arguments.state as? PeerInfoManagedState
            return (state?.editingState?.editingName, state?.editingState?.editingDescriptionText, state?.savingData ?? false)
        }
        var recorded: [String] = []
        arguments.manageStep = { step in
            switch step {
            case .changeTitle: recorded.append("title")
            case .changeDescription: recorded.append("description")
            default: XCTFail("Unexpected edit event")
            }
        }
        defer { arguments.manageStep = nil }
        var states = 0
        let request = arguments.statePromise.start(next: { _ in states += 1 })
        defer { request.dispose() }
        arguments.updateEditingName("Ignored")
        XCTAssertNil(current().0)
        arguments.updateState { $0.editingState = .init(editingName: "Original", editingDescriptionText: "About") }
        let beforeQuiet = states
        arguments.updateEditingName("New title", refreshRows: false)
        XCTAssertEqual(current().0, "New title"); XCTAssertEqual(current().1, "About"); XCTAssertEqual(states, beforeQuiet)
        arguments.updateEditingDescriptionText("")
        XCTAssertEqual(current().0, "New title"); XCTAssertEqual(current().1, ""); XCTAssertEqual(states, beforeQuiet + 1)
        arguments.beginLoomEditSession()
        arguments.ownedLoomEditSession?.hasPendingLoomSubmission = true
        arguments.updateEditingName("Blocked")
        arguments.updateEditingDescriptionText("Blocked")
        XCTAssertEqual(current().0, "New title"); XCTAssertEqual(current().1, "")
        XCTAssertEqual(recorded, ["title", "title", "description"])
        arguments.clearSubmittedLoomDraft(session: arguments.loomEditSession)
        XCTAssertNil(current().0); XCTAssertNil(current().1); XCTAssertFalse(current().2)
    }
}
