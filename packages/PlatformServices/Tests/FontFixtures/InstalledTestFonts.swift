import PlatformServices
import PlatformTestSupport
import XCTest

public extension XCTestCase {
    func useFonts(_ fonts: [TestFont]) throws {
        let folder = temporaryFolder("fonts-"), platform = Platform.current
        for font in fonts { try Data(font.bytes()).write(to: folder.appendingPathComponent(font.family + ".ttf")) }
        Platform.install(Platform.headless(fonts: InstalledFonts(directories: [folder.path], emoji: ["Faces"], text: [], emojiFallbacks: ["Flags"])))
        addTeardownBlock { Platform.install(platform) }
    }

    func useEmojiFont(with pictures: [String]) throws {
        guard Platform.current.fonts.typeface(named: "AppleColorEmoji", size: 20).glyphCount == 0 else { return }
        try useFonts([TestFont(family: "Faces", pictures: pictures)])
    }
}
