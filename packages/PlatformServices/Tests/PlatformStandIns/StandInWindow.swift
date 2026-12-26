import Foundation
import PlatformServices

open class StandInWindow: PlatformWindow {
    public let frame: CGRect, windowNumber: Int, backingScaleFactor: CGFloat, visibleScreenFrame: CGRect?
    public let isKeyWindow = true, canBecomeKey = true, isExposed = true, contentHost: PlatformHost? = nil, pointerLocation = CGPoint()

    public init(frame: CGRect = CGRect(), number: Int = 1, scale: CGFloat = 1, screen: CGRect? = nil) {
        (self.frame, windowNumber, backingScaleFactor, visibleScreenFrame) = (frame, number, scale, screen)
    }

    public func hasFocus(in host: PlatformHost) -> Bool { false }
    public func orderFrontRegardless() {}
    public func setCaptureExclusion(_ rect: CGRect?) -> Bool { true }
    public func convertToScreen(_ rect: CGRect) -> CGRect { rect }
    public func convertFromScreen(_ rect: CGRect) -> CGRect { rect }
    public func host(at point: CGPoint) -> PlatformHost? { nil }
}
