import Foundation
import InAppSettings
import Postbox
import PlatformServices

public func copyToClipboard(_ input: ChatTextInputState) {
    let pb = Platform.current.pasteboard
    pb.clearContents()
    pb.declareTypes([PlatformPasteboardType("TelegramTextPboardType"), .string])
    if let data = try? AdaptedPostboxEncoder().encode(input) {
        pb.setData(data, forType: PlatformPasteboardType("TelegramTextPboardType"))
    }
    pb.setString(input.inputText, forType: .string)
}

public func copyRichTextToClipboard(_ input: ChatTextInputState) -> Bool {
    let whole = ChatTextInputState(inputText: input.inputText, selectionRange: 0 ..< input.inputText.utf16.count, attributes: input.attributes)
    return copyToClipboard(whole, rtf: chatTextInputCopyText(chatInputStateText(input.inputText, attributes: input.attributes)))
}

public func copyToClipboard(_ input: ChatTextInputState, rtf text: NSAttributedString) -> Bool {
    guard !text.string.isEmpty else { return false }
    guard FastSettings.enableRTF else {
        copyToClipboard(input)
        return true
    }
    let pb = Platform.current.pasteboard
    pb.clearContents()
    #if canImport(Darwin)
    let rtf = try? text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    pb.declareTypes([.rtf, PlatformPasteboardType("TelegramTextPboardType")])
    if let data = try? AdaptedPostboxEncoder().encode(input) {
        pb.setData(data, forType: PlatformPasteboardType("TelegramTextPboardType"))
    }
    guard let rtf else { return false }
    pb.setData(rtf, forType: .rtf)
    pb.setString(text.string, forType: .string)
    #else
    RichTextCopy(text.string, styles: input.attributes.compactMap(\.copiedStyle)).write(to: pb, telegram: try? AdaptedPostboxEncoder().encode(input))
    #endif
    return true
}

#if !canImport(Darwin)
private extension ChatTextInputAttribute {
    var copiedStyle: (range: Range<Int>, style: RichTextCopy.Style)? {
        switch self {
        case .bold: return (range, .bold)
        case .italic: return (range, .italic)
        case .underline: return (range, .underline)
        case .strikethrough: return (range, .strikethrough)
        case .code: return (range, .code)
        case .pre: return (range, .pre)
        case .quote: return (range, .quote)
        case let .url(_, url): return (range, .link(url))
        case .spoiler, .uid, .animated, .date, .analyticsExcluded: return nil
        }
    }
}
#endif
