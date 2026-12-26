import XCTest
@testable import PlatformServices

class HeadlessWindowTestCase: XCTestCase {
    final class FakeWindow {}

    var previous: PlatformServicing!
    var windows: HeadlessWindows!
    let first = FakeWindow(), second = FakeWindow()

    override func setUp() {
        super.setUp()
        previous = Platform.current
        windows = HeadlessWindows()
        Platform.install(Platform.headless(windows: windows))
    }

    override func tearDown() {
        Platform.install(previous)
        super.tearDown()
    }
}

final class PlatformKeyWindowTests: HeadlessWindowTestCase {
    private var key: AnyObject? { Platform.current.application.keyWindow }

    func testNoWindowIsKeyUntilOneBecomesKey() {
        XCTAssertNil(key)
        windows.update(first) { $0.isVisible = true; $0.isOrderedIn = true }
        XCTAssertNil(key)
        windows.update(first) { $0.isKey = true }
        XCTAssertTrue(key === first)
    }

    func testTheKeyWindowFollowsFocusAndClosing() {
        windows.update(first) { $0.isKey = true }
        windows.update(first) { $0.isKey = false }
        windows.update(second) { $0.isKey = true }
        XCTAssertTrue(key === second)

        windows.close(second)
        XCTAssertNil(key)
    }

    private final class AppWindow: HeadlessWindow, PlatformTrackedWindow {
        var isVisible = true
        let ignoresMouseEvents = false
    }

    func testAWindowTheAppShowsIsOnScreenUntilTheAppIsHidden() {
        let application = Platform.current.application, window = AppWindow(CGRect(x: 0, y: 0, width: 100, height: 100))
        windows.updateApplication(isActive: true, isVisible: true)
        var events: [PlatformWindowEvent] = []
        let observation = application.observeWindow(window, PlatformWindowEvent.allCases) { events.append($0) }
        defer { observation.cancel() }
        application.track(window, .raised)
        XCTAssertEqual(application.windowState(window), PlatformWindowState(isKey: true, isVisible: true, isOrderedIn: true, canBecomeMain: true))
        XCTAssertTrue(key === window && application.windowHit(at: CGPoint(x: 50, y: 50))?.window === window)

        windows.updateApplication(isActive: false, isVisible: false)
        XCTAssertEqual(application.windowState(window), PlatformWindowState(isOrderedIn: true, canBecomeMain: true))
        XCTAssertEqual(events, [.focus, .occlusion])
        XCTAssertNil(key)
    }

    func testTheApplicationTellsWhenItIsActiveAndWhenItIsHidden() {
        let application = Platform.current.application
        var told: [PlatformApplicationEvent] = []
        let observers = PlatformApplicationEvent.allCases.map { event in
            NotificationCenter.default.addObserver(forName: application.notification(event), object: nil, queue: nil) { _ in told.append(event) }
        }
        defer { observers.forEach(NotificationCenter.default.removeObserver) }
        for (isActive, isVisible, events) in [
            (true, true, [.didBecomeActive]), (true, true, []), (false, true, [.willResignActive, .didResignActive]),
            (false, false, [.didHide]), (true, true, [.didUnhide, .didBecomeActive]),
        ] as [(Bool, Bool, [PlatformApplicationEvent])] {
            told = []
            windows.updateApplication(isActive: isActive, isVisible: isVisible)
            XCTAssertEqual([application.isRunning, application.isActive, application.isVisible, application.isHidden], [true, isActive, isVisible, !isVisible])
            XCTAssertEqual(told, events)
        }
    }

    func testAReleasedKeyWindowIsNotRetained() {
        weak var released: FakeWindow?
        autoreleasepool {
            let window = FakeWindow()
            released = window
            windows.update(window) { $0.isKey = true }
            XCTAssertTrue(key === window)
        }
        XCTAssertNil(released)
        XCTAssertNil(key)
    }
}
