import Foundation
import TelegramRust

public final class InstalledFonts: PlatformFonts {
    struct Face {
        let file: PlatformFontFile
        let names: (family: [String], style: [String], postScript: [String])
        let hasOutlines: Bool
    }

    private static let emojiName = "AppleColorEmoji"
    private let directories: [String]
    private let emojiFamilies: [String]
    private let textFamilies: [String]
    private let emojiFallbacks: [String]
    private let fallbackFamilies: [String]
    private let lock = NSLock()
    private var catalog: (handle: OpenTypeHandle, emojiPlaces: [UInt64])?
    private var listed: [Face] = []
    private var fonts: [PlatformFontFile: OpenTypeFont?] = [:]

    public init(directories: [String], emoji: [String], text: [String], emojiFallbacks: [String] = [], fallbacks: [String] = []) {
        (self.directories, emojiFamilies, textFamilies, self.emojiFallbacks, fallbackFamilies) = (directories, emoji, text, emojiFallbacks, fallbacks)
    }

    public func typeface(named name: String?, size: CGFloat) -> PlatformTypeface {
        let isEmoji = name == Self.emojiName
        let (text, emoji) = lock.withLock { () -> (Typeface.Source?, [Typeface.Source]) in
            installed()
            let first = source(emojiFamilies)?.font ?? (catalog?.emojiPlaces ?? []).lazy.compactMap { self.font(at: self.listed[Int($0)].file) }.first
            return (source((isEmoji ? [] : [name].compactMap { $0 }) + textFamilies), pictures([first] + emojiFallbacks.map { source([$0])?.font }))
        }
        guard !emoji.isEmpty || !isEmoji && text != nil else { return Platform.headless().fonts.typeface(named: name, size: size) }
        let fallbacks = fallbackFamilies.lazy.compactMap { [self] family in lock.withLock { source([family]) } }
        return Typeface(isEmoji: isEmoji, text: text, emoji: emoji, fallbacks: AnySequence(fallbacks), size: size)
    }

    func installedFaces() -> [Face] {
        lock.withLock {
            installed()
            return listed
        }
    }

    private func source(_ names: [String]) -> Typeface.Source? {
        guard let catalog else { return nil }
        return names.lazy.compactMap { [self] name -> Typeface.Source? in
            let input = Array(name.decomposedStringWithCanonicalMapping.utf8); var index: UInt64 = .max
            guard telegram_installed_fonts_named(catalog.handle.id, input, input.count, &index, 8) == TELEGRAM_RUST_DONE, index < UInt64(listed.count) else { return nil }
            return font(at: listed[Int(index)].file).map { (name, $0, 0) }
        }.first
    }

    private func pictures(_ fonts: [OpenTypeFont?]) -> [Typeface.Source] {
        fonts.compactMap { $0 }.reduce(into: []) { pictures, font in
            let first = Typeface.glyphCount(pictures)
            if first == 0 || first + font.glyphNames.count < 1 << 16 { pictures.append((Self.emojiName, font, UInt16(first))) }
        }
    }

    private func font(at place: PlatformFontFile) -> OpenTypeFont? {
        if let font = fonts[place] { return font }
        let faces = Self.faces(place.path), font = faces.indices.contains(place.face) ? OpenTypeFont(faces[place.face]) : nil
        fonts[place] = .some(font)
        return font
    }

    private func installed() {
        guard catalog == nil else { return }
        var all: [Face] = []
        for directory in directories {
            for file in ((try? FileManager.default.subpathsOfDirectory(atPath: directory)) ?? []).sorted() where ["ttf", "otf", "ttc", "otc"].contains((file as NSString).pathExtension.lowercased()) {
                for (index, face) in Self.faces(directory + "/" + file).enumerated() {
                    all.append(Face(file: PlatformFontFile(path: directory + "/" + file, face: index), names: face.names, hasOutlines: face.has("glyf")))
                }
            }
        }
        func wire(_ values: [String]) -> [UInt8] { OpenTypeCodec.u32(UInt32(values.count)) + values.flatMap { value in let bytes = Array(value.decomposedStringWithCanonicalMapping.utf8); return OpenTypeCodec.u32(UInt32(bytes.count)) + bytes } }
        let order = Set(all.flatMap { $0.names.family + $0.names.postScript }).filter { $0.lowercased().contains("emoji") }.sorted()
        let input = OpenTypeCodec.u32(UInt32(all.count)) + all.flatMap { wire($0.names.family) + OpenTypeCodec.u32($0.names.style.contains { style in ["Bold", "Italic", "Oblique"].contains { style.contains($0) } } ? 1 : 0) + wire($0.names.postScript) } + wire(order)
        let answer = telegram_installed_fonts_open(0, input, input.count)
        listed = all
        guard answer.state == TELEGRAM_RUST_DONE else { return }
        let handle = OpenTypeHandle(answer.id); var indices = [UInt64](repeating: 0, count: answer.length)
        if telegram_installed_fonts_emoji(answer.id, [], 0, &indices, indices.count * 8) == TELEGRAM_RUST_DONE { catalog = (handle, indices.filter { $0 < UInt64(all.count) }) }
    }

    static func faces(_ path: String, files: PlatformRegularFiles = PlatformRegularFiles()) -> [OpenTypeFace] {
        let maximumBytes: Int64 = 1 << 28
        #if os(Windows)
        return OpenTypeFace.faces { offset, count in
            let start = UInt64(offset), bytes = files.readFile(path, followLinks: true) { $0 <= maximumBytes ? start..<start + UInt64(count) : 0..<0 }?.bytes
            return bytes?.count == count ? bytes : nil
        }
        #else
        guard let file = files.openReadOnly(path, maximumBytes: maximumBytes, followLinks: true) else { return [] }
        return OpenTypeFace.faces { offset, count in
            var bytes = [UInt8](repeating: 0, count: count)
            return files.readChunk(file, at: Int64(offset), count: count, into: &bytes) == count ? bytes : nil
        }
        #endif
    }

    private final class Typeface: PlatformTypeface {
        typealias Source = (name: String, font: OpenTypeFont, first: UInt16)

        private let isEmoji: Bool
        private let text: Source?
        private let emoji: [Source]
        private let fallbacks: AnySequence<Source>
        private let size: CGFloat

        init(isEmoji: Bool, text: Source?, emoji: [Source], fallbacks: AnySequence<Source>, size: CGFloat) {
            (self.isEmoji, self.text, self.emoji, self.fallbacks, self.size) = (isEmoji, text, emoji, fallbacks, size)
        }

        static func glyphCount(_ sources: [Source]) -> Int { sources.reduce(0) { $0 + $1.font.glyphNames.count } }

        private var named: [Source] { isEmoji ? emoji : text.map { [$0] } ?? emoji }
        var glyphCount: Int { Self.glyphCount(named) }

        func glyphName(_ glyph: UInt16) -> String? {
            guard let source = named.last(where: { $0.first <= glyph }) else { return nil }
            let names = source.font.glyphNames, index = Int(glyph - source.first)
            return index < names.count && !names[index].isEmpty ? names[index] : nil
        }

        func runs(in text: String) -> [(font: String, glyphs: [UInt16])] {
            text.reduce(into: []) { runs, character in
                let run = shape(character)
                if let last = runs.last, last.font == run.font { runs[runs.count - 1].glyphs += run.glyphs } else if !run.glyphs.isEmpty { runs.append((run.font, run.glyphs)) }
            }
        }

        func width(of text: String) -> CGFloat { text.reduce(0) { $0 + shape($1).width } * size }

        private func shape(_ character: Character) -> (font: String, glyphs: [UInt16], width: CGFloat) {
            let scalars = character.unicodeScalars
            let isPicture = isEmoji || !scalars.contains("\u{FE0E}") && scalars.contains { $0.properties.isEmojiPresentation || ["\u{200D}", "\u{20E3}", "\u{FE0F}"].contains($0) }
            for source in [AnySequence(isPicture ? emoji + [text].compactMap { $0 } : [text].compactMap { $0 } + emoji), fallbacks].joined() {
                if let (glyphs, width) = source.font.shape(character) { return (source.name, glyphs.map { $0 &+ source.first }, width) }
            }
            let missing = scalars.filter { !$0.properties.isDefaultIgnorableCodePoint }.count
            return ("LastResort", [UInt16](repeating: 1, count: missing), CGFloat(missing))
        }
    }
}
