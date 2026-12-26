// Adapted from Dream Atlas v0.23.0 under Apache-2.0. See NOTICE.

import AppKit

@MainActor
final class StoryPrintTextLayout {
    struct Line {
        let range: NSRange?
        let top: CGFloat
        let bottom: CGFloat
        let noteIDs: [UUID]
        var picture: StoryImageLayout.Picture?
    }

    private let storage: NSTextStorage
    private let layout = NSLayoutManager()
    private let container: StoryTextContainer
    let lines: [Line]

    init(_ text: NSAttributedString, width: CGFloat) {
        storage = NSTextStorage(attributedString: text)
        container = StoryTextContainer(size: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        var anchors: [StoryImageLayout.Anchor] = []
        text.enumerateAttribute(.storyPrintFloat, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard let floating = value as? StoryImageLayout.FloatingPhoto else { return }
            anchors.append(StoryImageLayout.Anchor(range: range, content: floating))
        }
        let photos = StoryImageLayout()
        photos.place(anchors, storage: storage, layout: layout, container: container)
        layout.ensureLayout(for: container)
        let layout = self.layout
        let storage = self.storage
        var result: [Line] = []
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { rect, used, _, glyphRange, _ in
            let chars = layout.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
            var notes: [UUID] = []
            storage.enumerateAttribute(.storyNoteID, in: chars) { value, _, _ in
                if let id = value as? UUID { notes.append(id) }
            }
            result.append(Line(range: glyphRange, top: rect.minY, bottom: max(rect.maxY, used.maxY), noteIDs: notes))
        }
        lines = Self.group(result, with: photos.pictures)
    }

    private static func group(_ textLines: [Line], with pictures: [StoryImageLayout.Picture]) -> [Line] {
        guard !pictures.isEmpty else { return textLines }
        var result: [Line] = []
        var index = 0
        for picture in pictures {
            while index < textLines.count, textLines[index].top < picture.frame.minY {
                result.append(textLines[index])
                index += 1
            }
            let start = index
            let exclusionBottom = picture.frame.maxY + StoryImageLayout.gap
            while index < textLines.count, textLines[index].top < exclusionBottom { index += 1 }
            let wrapped = textLines[start..<index]
            // Pagination moves the picture and the text beside it as a unit.
            result.append(Line(range: glyphRange(in: wrapped), top: picture.frame.minY,
                               bottom: max(picture.frame.maxY, wrapped.last?.bottom ?? 0),
                               noteIDs: wrapped.flatMap(\.noteIDs), picture: picture))
        }
        result.append(contentsOf: textLines[index...])
        return result
    }

    func height(of range: Range<Int>) -> CGFloat {
        guard let last = range.last else { return 0 }
        return lines[last].bottom - lines[range.lowerBound].top
    }

    func draw(_ range: Range<Int>, at point: CGPoint) {
        guard !range.isEmpty else { return }
        let origin = CGPoint(x: point.x, y: point.y - lines[range.lowerBound].top)
        if let glyphs = Self.glyphRange(in: lines[range]) {
            layout.drawBackground(forGlyphRange: glyphs, at: origin)
            layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
        }
        for line in lines[range] {
            guard let picture = line.picture else { continue }
            picture.photo.draw(at: CGPoint(x: origin.x + picture.frame.minX, y: origin.y + picture.frame.minY))
        }
    }

    func links(in range: Range<Int>, at point: CGPoint) -> [(URL, CGRect)] {
        guard let glyphs = Self.glyphRange(in: lines[range]) else { return [] }
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let top = lines[range.lowerBound].top
        var links: [(URL, CGRect)] = []
        storage.enumerateAttribute(.link, in: characters) { value, range, _ in
            guard let url = value as? URL else { return }
            let link = NSIntersectionRange(layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil), glyphs)
            layout.enumerateEnclosingRects(forGlyphRange: link, withinSelectedGlyphRange: link, in: container) { rect, _ in
                links.append((url, rect.offsetBy(dx: point.x, dy: point.y - top)))
            }
        }
        return links
    }

    private static func glyphRange(in lines: ArraySlice<Line>) -> NSRange? {
        guard let first = lines.first(where: { $0.range != nil })?.range,
              let last = lines.last(where: { $0.range != nil })?.range else { return nil }
        return NSUnionRange(first, last)
    }
}
