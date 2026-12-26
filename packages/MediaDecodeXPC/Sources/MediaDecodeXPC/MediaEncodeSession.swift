import Foundation
import PlatformServices

final class MediaEncodeSession {
    private static let timeLimit: TimeInterval = 20
    private let service: IsolatedService
    private let stream = Int64.random(in: 1 ... Int64.max)
    private let lock = NSLock()
    private var isLost = false
    private var lease: IsolatedLease?
    private(set) var header: Data?

    init?(_ format: MediaEncodeFormat, service: IsolatedService) {
        self.service = service
        lease = service.lease { [weak self] in self?.lose() }
        guard let packets = MediaDecodeWait.value({ $0(self.answer(.encode(stream: self.stream, format))) }) else { return nil }
        header = packets.first?.data
    }

    deinit {
        let command = MediaDecodeCommand.close(stream: stream)
        service.submit(command.kind.id, payload: command.data, timeout: Self.timeLimit) { _ in }
    }

    func write(_ bytes: Data, time: Int64 = 0) -> [MediaEncodePacket]? { ask(.write(stream: stream, time: time, bytes: bytes)) }

    func finish() -> [MediaEncodePacket]? { ask(.finish(stream: stream)) }

    private func lose() { lock.withLock { isLost = true } }

    private func ask(_ command: MediaDecodeCommand) -> [MediaEncodePacket]? {
        let packets = try? answer(command).get()
        if packets == nil { lose() }
        return packets
    }

    private func answer(_ command: MediaDecodeCommand) -> Result<[MediaEncodePacket], MediaDecodeError> {
        guard !lock.withLock({ isLost }), let data = try? service.submitAndWait(command.kind.id, payload: command.data, timeout: Self.timeLimit),
              let reply = MediaDecodeFrames(IsolatedMessage(data))?.reply else { return .failure(.unavailable) }
        return reply.packets.map { .success($0) } ?? .failure(reply.status == .busy ? .busy : .rejected)
    }
}
