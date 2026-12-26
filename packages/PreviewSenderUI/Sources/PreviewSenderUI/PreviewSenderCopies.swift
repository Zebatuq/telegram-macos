import Foundation
import FoundationUtils
import PlatformServices
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramMediaImages
import TelegramMediaResources

final class PreviewSenderCopies {
    static let queue = DispatchQueue(label: "PreviewSender.loom.copies", qos: .utility)
    private let state = Atomic<(files: Set<String>, kept: Set<String>?)>(value: ([], nil))

    func add(_ files: Set<String>) {
        if let kept = state.modify({ ($0.files.union(files), $0.kept) }).kept { remove(files.subtracting(kept)) }
    }

    func add(_ media: Media) { add(Set([media].compactMap(file))) }

    func close(keeping sent: [Media]) {
        let paths = sent.compactMap(file), kept = Set(paths + paths.compactMap { PendingVideoRenders.shared.info(for: $0)?.source })
        remove(state.modify { ($0.files, kept) }.files.subtracting(kept))
    }

    private func remove(_ files: Set<String>) { prepareQueue.async { Self.queue.async { files.forEach(PlatformFiles.removeTemporary) } } }

    private func file(_ media: Media) -> String? {
        let resource = (media as? TelegramMediaImage)?.representations.last?.resource ?? (media as? TelegramMediaFile)?.resource
        return (resource as? LocalFileReferenceMediaResource)?.localFilePath ?? (resource as? LocalFileGifMediaResource)?.path
            ?? (resource as? LocalFileVideoMediaResource)?.path ?? (resource as? LocalFileArchiveMediaResource)?.path
    }
}
