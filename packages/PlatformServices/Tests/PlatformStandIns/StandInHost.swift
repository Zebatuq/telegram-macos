import Foundation
import PlatformServices

open class StandInHost: PlatformHost {
    public var frame: CGRect { didSet { changed?() } }
    public var isHidden = false, alphaValue: CGFloat = 1, exposed: CGRect?
    public let isFlipped: Bool, parentHost: PlatformHost?, subhosts: [PlatformHost] = []
    private var window: PlatformWindow?, changed: (() -> Void)?

    public init(frame: CGRect = CGRect(), isFlipped: Bool = true, in parent: PlatformHost? = nil, window: PlatformWindow? = nil) {
        (self.frame, self.isFlipped, parentHost, self.window) = (frame, isFlipped, parent, window)
    }

    public var hostWindow: PlatformWindow? {
        get { window ?? parentHost?.hostWindow }
        set { window = newValue }
    }

    public var bounds: CGRect { CGRect(origin: CGPoint(), size: frame.size) }
    public var exposedBounds: CGRect { exposed ?? bounds }
    public var isConcealed: Bool { isHidden || parentHost?.isConcealed == true }
    public func isWithin(_ ancestor: PlatformHost) -> Bool { self === ancestor || parentHost?.isWithin(ancestor) == true }
    public func point(_ point: CGPoint, toHost target: PlatformHost?) -> CGPoint { point }
    public func point(_ point: CGPoint, fromHost source: PlatformHost?) -> CGPoint { point }
    public func rect(_ rect: CGRect, toHost target: PlatformHost?) -> CGRect { rect }
    public func rect(_ rect: CGRect, fromHost source: PlatformHost?) -> CGRect { rect }
    public func attachSlot(_ slot: PlatformHost, below sibling: PlatformHost?) {}
    public func removeFromSuperview() {}
    public func deliver(_ event: PlatformInputEvent) {}

    public func observeLayout(_ changed: @escaping () -> Void) -> PlatformObservation {
        self.changed = changed
        return PlatformBlockObservation { [weak self] in self?.changed = nil }
    }
}
