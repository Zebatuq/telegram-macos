import DocumentXPC
import ImageDecodeXPC
import InputDataUI
import LoomCore
import LoomTelegram
import LoomUI
import SwiftSignalKit
import XCTest
@testable import ImageCanvasUI

final class EditImageCutoutTests: XCTestCase {
    func testCutoutLandsInItsPlaceOnAClearCanvas() throws {
        let subject = try XCTUnwrap(PlatformImage(width: 2, height: 1, pixels: PlatformPixels(premultipliedRGBA: Data(1 ... 8))))
        let canvas = try XCTUnwrap(editImageCanvasCutoutImage(subject, in: CGRect(x: 1 / 3.0, y: 0.5, width: 2 / 3.0, height: 0.5)))
        XCTAssertEqual([canvas.width, canvas.height], [3, 2])
        XCTAssertEqual(canvas.pixels?.premultipliedRGBA, Data(count: 4) + Data(1 ... 8) + Data(count: 12))
        let clipped = try XCTUnwrap(editImageCanvasCutoutImage(subject, in: CGRect(x: 0.6, y: 0.5, width: 2 / 3.0, height: 0.5)))
        XCTAssertEqual(clipped.pixels?.premultipliedRGBA, Data(count: 8) + Data(1 ... 4) + Data(count: 12))
        XCTAssertNil(editImageCanvasCutoutImage(subject, in: CGRect(x: .nan, y: 0.5, width: 2 / 3.0, height: 0.5)))
        XCTAssertNil(editImageCanvasCutoutImage(subject, in: CGRect(x: 0, y: 0, width: 1, height: 1e-9)))
    }
}

@available(macOS 14.0, *)
final class EditImageCutoutScreenTests: XCTestCase {
    #if os(macOS)
    private lazy var window: Window = {
        _ = NSApplication.shared
        return Window(contentRect: CGRect(x: 0, y: 0, width: 800, height: 700), styleMask: .borderless, backing: .buffered, defer: true)
    }()
    #else
    private lazy var window = PortableWindow(size: CGSize(width: 800, height: 700))
    #endif
    private let mouse = Mouse(), helpers = HeadlessIsolatedHelpers(), points = Atomic<[CGPoint?]>(value: []), found = Atomic<CGRect?>(value: nil)
    private var toasts: [String] = [], restore: [() -> Void] = [], modal: LoomDocumentModal?

    override func setUpWithError() throws {
        try super.setUpWithError()
        let platform = Platform.current, toast = LoomToast.presentProvider, decoder = ImageDecodeClient.shared
        restore = [{ Platform.install(platform) }, { LoomToast.presentProvider = toast }, { ImageDecodeClient.install(decoder) }]
        ImageDecodeClient.install(ImageDecodeClient())
        Platform.install(Platform.headless(isolatedHelpers: helpers, input: DesktopInput(host: mouse)))
        LoomToast.presentProvider = { [unowned self] request, _ in toasts.append(request.text); return nil }
        helpers.handle(IsolatedHelper.documentRecognition.name) { [points, found] request, answer in
            guard let sent = DocumentRequest(request.message, as: request.operation), case let .liftSubject(point) = sent.kind else { return answer(.reply(Data())) }
            _ = points.modify { $0 + [point] }
            answer(found.with { $0 }.flatMap(Self.cut).map { .message($0) } ?? .reply(Data()))
        }
    }

    override func tearDown() {
        modal?.dismiss(.noneDelayed(duration: 0))
        restore.forEach { $0() }
        super.tearDown()
    }

    private static func cut(_ rect: CGRect) -> IsolatedMessage? {
        #if os(macOS)
        let surface = DocumentLimits.makeSurface(width: 8, height: 4)
        #else
        let surface = DocumentSurface(width: 8, height: 4, bytesPerRow: 32, pixelFormat: DocumentSurface.rgbaFormat, pixels: Data(repeating: 255, count: 128))
        #endif
        guard let surface, let metadata = try? JSONEncoder().encode(DocumentSubject(width: 8, height: 4, rect: rect)) else { return nil }
        return DocumentReply.picture(metadata, surface: surface)
    }

    private let environment = LoomUIEnvironment { LoomUIContext(theme: .light, localize: { $0 }) }

    private func open(_ completion: @escaping (URL, CGSize) -> Void = { _, _ in }) throws -> LoomView {
        try open("imagecanvas.cutout", ImageCutout(canvasBitmap(80, 40), window: window, completion: completion))
    }

    private func open(_ id: String, _ host: LoomScreenLibrary) throws -> LoomView {
        let source = try XCTUnwrap(LoomScreenRegistry.entry(id)?.source)
        let libraries = LoomTelegramLibraries.registry()
        LoomInterfaceActions.install(libraries, host: LoomInterfaceHost(window: { [window] _ in window }, account: { _ in nil }, menu: { [environment] _ in (environment.context, nil) }))
        var config = LoomScreenConfiguration(environment: environment)
        host.bind(&config)
        let controller = try XCTUnwrap(LoomScreens.make(source, environment: config.environment ?? environment, account: nil,
                                                       state: config.state, libraries: config.libraries.map(libraries.merged) ?? libraries, media: config.media, images: config.images,
                                                       onResult: host.finish, onClose: host.close) as? LoomScreenModal)
        host.attach(controller.screen)
        let modal = LoomDocumentModal(controller: controller, for: window, animated: false, isOverlay: false, animationType: .bottomToCenter)
        modal.show()
        self.modal = modal
        let view = try XCTUnwrap(controller.screen.loomView)
        view.updateNow()
        return view
    }

    private func press(_ view: LoomView, x: CGFloat = 0.5, y: CGFloat = 0.5, _ kind: PlatformEventKind = .mouseUp) throws {
        let photo = view.rect(of: try XCTUnwrap(view.element(id: "photo")))
        let point = view.convert(CGPoint(x: photo.minX + photo.width * x, y: photo.minY + photo.height * y), to: nil)
        mouse.currentEvent = DesktopInputEvent(typeMask: kind.mask, kind: kind, hostWindow: window, location: point)
        _ = view.runtime.handle("photo", [])
    }

    private func wait(_ what: String, line: UInt = #line, until done: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: 10)
        while !done(), deadline > Date() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
        XCTAssertTrue(done(), what, line: line)
    }

    func testAPressCutsTheObjectUnderItAndDoneMakesAStickerOfIt() throws {
        _ = found.swap(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25))
        var sticker: (url: URL, size: CGSize)?
        let view = try open { sticker = ($0, $1) }
        try press(view, x: 0.25, y: 0.75)
        XCTAssertEqual(view.runtime.value(of: "processing"), .bool(true))
        wait("cut") { view.runtime.value(of: "subject") != .null }
        let point = try XCTUnwrap(points.with { $0 }.first ?? nil)
        XCTAssertEqual(point.x, 0.25, accuracy: 0.02)
        XCTAssertEqual(point.y, 0.25, accuracy: 0.02)
        view.updateNow()
        XCTAssertNil(view.element(id: "photo"))
        XCTAssertNotNil(view.element(id: "subject"))
        _ = view.runtime.handle("done", [])
        wait("saved") { sticker != nil }
        let file = try XCTUnwrap(sticker)
        defer { try? FileManager.default.removeItem(at: file.url) }
        XCTAssertEqual(file.size, CGSize(width: 512, height: 256))
        XCTAssertEqual(try Data(contentsOf: file.url).dropFirst(8).prefix(4), Data("WEBP".utf8))
    }

    func testAPhotoWithoutAnObjectSaysSoAndCanBePressedAgain() throws {
        let view = try open()
        for count in 1 ... 2 {
            try press(view)
            wait("answered") { self.toasts.count == count }
            XCTAssertEqual(view.runtime.value(of: "processing"), .bool(false))
            XCTAssertEqual(view.runtime.value(of: "subject"), .null)
        }
        XCTAssertEqual(points.with { $0.count }, 2)
    }

    func testPastedPicturesAndFilesLieOnThePhoto() throws {
        let decoded = Atomic<[Data]>(value: []), board = Platform.current.pasteboard
        helpers.handle(IsolatedHelper.imageDecode.name) { request, answer in
            guard let picture = ImageDecodeRequest(request.message)?.source else { return answer(.reply(Data())) }
            _ = decoded.modify { $0 + [picture] }
            answer(.message(ImageDecodeReply(width: 2, height: 1).withPixels(Data(count: 8), width: 2, height: 1, preserveSourceColorSpace: true).message))
        }
        let files = ["png", "txt", "jpg"].map { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + $0) }
        defer { files.forEach { try? FileManager.default.removeItem(at: $0) } }
        try files.forEach { try Data($0.pathExtension.utf8).write(to: $0) }
        let host = try XCTUnwrap(ImageCanvasHost(environment, account: nil, image: canvasBitmap(80, 40), data: EditedImageData(originalUrl: files[0])))
        _ = try open("avatar.editimage", host)
        wait("shown") { window.pastehandler != nil }
        func paste(_ what: String, _ count: Int) {
            XCTAssertEqual(window.pastehandler?(), true)
            wait(what) { host.view.runtime.value(of: "items")?.asList?.count == count }
        }
        board.setString("text", forType: .string)
        paste("text", 0)
        board.setData(Data("picture".utf8), forType: .png)
        paste("picture", 1)
        board.writeFileURLs(files)
        paste("files", 3)
        XCTAssertEqual(decoded.with { $0 }, ["picture", "png", "jpg"].map { Data($0.utf8) })
        host.surface.handle("canvasCommand", ["undo"])
        XCTAssertEqual(host.view.runtime.value(of: "items")?.asList?.count, 1)
    }

    func testOnlyAReleasedPressInsideThePhotoAsksTheHelper() throws {
        let view = try open()
        try press(view, .mouseDown)
        try press(view, x: 1.2)
        mouse.currentEvent = nil
        _ = view.runtime.handle("photo", [])
        XCTAssertEqual(view.runtime.value(of: "processing"), .bool(false))
        XCTAssertEqual(points.with { $0.count }, 0)
        XCTAssertEqual(toasts, [])
    }
}

private final class Mouse: DesktopInputHost {
    var currentEvent: DesktopInputEvent?
    let mouseLocation = CGPoint.zero, pressedMouseButtons = 0, keyboardLanguages: [String] = [], keyboardLanguage: String? = nil, idleTime: TimeInterval = 0
    let keyboardSelectionDidChange = Notification.Name("test.keyboard")
    func postEvent(_ event: DesktopInputEvent, atStart: Bool) {}
}
