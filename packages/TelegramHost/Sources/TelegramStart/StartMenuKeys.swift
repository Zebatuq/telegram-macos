import LoomSignalBridge
import Strings

enum StartMenuKeys {
    static func install(_ keys: [KeyboardKey: () -> Void], in window: PortableWindow) {
        for (key, action) in keys {
            window.set(key, .command, with: window) { event in
                guard event.modifiers.isDisjoint(with: [.shift, .option, .control]) else { return .rejected }
                action()
                return .invoked
            }
        }
        window.set(.F11, nil, with: window) { [weak window] event in
            if !event.isARepeat { window?.toggleFullScreen(nil) }
            return .invoked
        }
    }
}
