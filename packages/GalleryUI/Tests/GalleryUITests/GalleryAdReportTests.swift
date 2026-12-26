import AccountTestSupport
import FeatureNavigation
import InputDataUI
import LoomUI
import PlatformServices
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore
import UITestSupport
import XCTest
@testable import GalleryUI

final class GalleryAdReportTests: XCTestCase {
    private final class Context: TestAccountContext {
        lazy var offline = try! OfflineAccount.open(at: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path).account
        override var account: Account { offline }
    }

    func testTheAdGoesOnlyWithAnAcceptedReportAndEndsAWaitingOne() throws {
        let playback = GalleryVideoPlayback(context: Context()), window = HeadlessWindow()
        let view = LoomView(document: try LoomScreenSource.bundled(id: "gallery.video", bundle: .module).bundledDocument(), frame: CGRect(x: 0, y: 0, width: 640, height: 360), trust: .app)
        playback.windowProvider = { window }
        playback.attach(view)
        var accepted: [() -> Void] = [], finished: [() -> Void] = [], ended = 0, removed: [Message] = []
        AppActions.register(.featureReportAd) { _, report in
            XCTAssertTrue(report.0 === window)
            XCTAssertEqual(report.1, Data([5]))
            accepted.append(report.2)
            return Signal { subscriber in
                finished.append(subscriber.putCompletion)
                return ActionDisposable { ended += 1 }
            }
        }
        defer { AppActions.unregister(.featureReportAd) }
        let attribute = AdMessageAttribute(opaqueId: Data([5]), messageType: .sponsored, url: "", buttonText: "", sponsorInfo: nil, additionalInfo: nil, canReport: true, hasContentMedia: false, minDisplayDuration: nil, maxDisplayDuration: nil)
        let ad = Message(stableId: 1, stableVersion: 0, id: MessageId(peerId: OfflineAccount.ownId, namespace: Namespaces.Message.Local, id: 1), globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: 1, flags: [], tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: nil, text: "Ad", attributes: [attribute], media: [], peers: .init(), associatedMessages: .init(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
        playback.setAd(message: ad, arguments: SVideoAdsArguments(removeAd: { message, _, _ in removed.append(message) }, maybeNext: { _ in }, markAsSeen: { _ in }, invoke: { _ in }))
        playback.perform(["reportAd"])
        XCTAssertEqual(view.runtime.value(of: "reportingAd"), true)
        finished[0]()
        XCTAssertEqual(view.runtime.value(of: "reportingAd"), false)
        XCTAssertTrue(removed.isEmpty)
        accepted[0]()
        XCTAssertEqual(removed, [ad])
        playback.perform(["reportAd"])
        XCTAssertEqual(ended, 1)
        playback.setAd(message: nil, arguments: nil)
        XCTAssertEqual(ended, 2)
        XCTAssertEqual(view.runtime.value(of: "reportingAd"), false)
    }
}
