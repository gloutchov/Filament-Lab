import AppKit
import FilamentLabCore

@MainActor
package struct StoryCorrection {
    fileprivate struct Fragment {
        let range: NSRange
        let text: String
    }

    let revision: UUID
    let range: NSRange
    fileprivate let targets: [Fragment]

    package var fragments: [String] { targets.map(\.text) }

    init?(storage: NSAttributedString, range: NSRange, revision: UUID) {
        let source = storage.string as NSString
        guard range.length > 0, source.rangeOfComposedCharacterSequences(for: range) == range else { return nil }
        var targets: [Fragment] = []
        storage.enumerateAttributes(in: range) { attributes, span, _ in
            guard attributes[.storyItem] == nil, attributes[.attachment] == nil, attributes[.link] == nil,
                  source.rangeOfComposedCharacterSequences(for: span) == span else { return }
            let value = source.substring(with: span)
            value.enumerateSubstrings(in: value.startIndex..<value.endIndex, options: .byLines) { _, line, _, _ in
                guard let first = value[line].firstIndex(where: { !$0.isWhitespace }),
                      let last = value[line].lastIndex(where: { !$0.isWhitespace }) else { return }
                let body = first..<value.index(after: last)
                let offset = NSRange(body, in: value)
                targets.append(Fragment(range: NSRange(location: span.location + offset.location, length: offset.length),
                                        text: String(value[body])))
            }
        }
        guard !targets.isEmpty else { return nil }
        self.range = range
        self.revision = revision
        self.targets = targets
    }

    func replacement(in storage: NSAttributedString, corrections: [String]) throws -> NSAttributedString {
        guard targets.count == corrections.count else { throw ArticleError.invalidStory }
        let source = storage.string as NSString
        let replacement = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        for (target, corrected) in zip(targets, corrections).reversed() {
            guard source.substring(with: target.range) == target.text else { throw ArticleError.staleRevision }
            guard corrected.contains(where: { !$0.isWhitespace }), !corrected.contains(where: \.isNewline),
                  !corrected.contains("\u{fffc}"), !corrected.contains("\0") else { throw ArticleError.invalidStory }
            if corrected == target.text { continue }
            let attributes = storage.attributes(at: target.range.location, effectiveRange: nil)
            let local = NSRange(location: target.range.location - range.location, length: target.range.length)
            replacement.replaceCharacters(in: local, with: NSAttributedString(string: corrected, attributes: attributes))
        }
        return replacement
    }
}
