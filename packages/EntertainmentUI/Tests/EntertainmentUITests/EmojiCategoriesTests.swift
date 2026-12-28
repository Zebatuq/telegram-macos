@testable import EntertainmentUI
import FontFixtures
import TelegramHelpers
import XCTest

final class EmojiCategoriesTests: XCTestCase {
    func testThePickerShowsTheCategoriesOfTheStore() throws {
        try useEmojiFont(with: Array(EmojiOrdering.bundled.categories.joined()))
        let store = EmojiPanelStore(directory: temporaryFolder("emoji-")), read = expectation(description: "categories")
        var shown: [Int: [String]] = [:]
        DispatchQueue.global().async {
            shown = emojiCategories(of: store)
            read.fulfill()
        }
        wait(for: [read], timeout: 60)
        XCTAssertFalse(shown.values.contains([]))
        XCTAssertEqual((1...8).map { shown[$0] ?? [] }, store.panel().categories)
        XCTAssertEqual(shown.count, EmojiCategory.allCases.count)
    }
}
