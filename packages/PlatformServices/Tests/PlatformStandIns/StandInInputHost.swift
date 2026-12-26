import Foundation
import PlatformServices

open class StandInInputHost: DesktopInputHost {
    public var currentEvent: DesktopInputEvent?, mouseLocation = CGPoint(), pressedMouseButtons = 0, idleTime: TimeInterval = 0
    public var keyboardLanguages: [String] = [], keyboardLanguage: String?
    public let keyboardSelectionDidChange = Notification.Name("StandInInputHost.keyboardSelectionDidChange")
    public private(set) var posted: [(event: DesktopInputEvent, atStart: Bool)] = []

    public init() {}

    public func postEvent(_ event: DesktopInputEvent, atStart: Bool) { posted.append((event, atStart)) }
}
