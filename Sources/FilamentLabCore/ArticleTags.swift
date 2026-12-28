import Foundation

package enum ArticleTags {
    private static let pattern = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{M}\p{N}_#/])#([\p{L}\p{N}][\p{L}\p{M}\p{N}_-]{0,47})(?![\p{L}\p{M}\p{N}_-])"#
    )
    package static let generatedLimit = 8

    package static func normalized(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { raw in
            var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
            if !value.hasPrefix("#") { value = "#" + value }
            let range = NSRange(value.startIndex..<value.endIndex, in: value)
            guard let match = pattern.firstMatch(in: value, range: range), match.range == range,
                  let tagRange = Range(match.range(at: 1), in: value) else { return nil }
            let name = String(value[tagRange])
            return seen.insert(key(name)).inserted ? name : nil
        }
    }

    package static func key(_ value: String) -> String {
        value.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .precomposedStringWithCanonicalMapping
    }

    static func scan(_ document: StoryDocument) -> (tags: [String], prose: StoryDocument) {
        var group: [(String, StoryStyle)] = []
        var runs: [StoryRun] = []
        var tags: [String] = []
        func flush() {
            let text = group.map(\.0).joined()
            let matches = pattern.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text))
            let originalText = text as NSString
            tags.append(contentsOf: matches.map { originalText.substring(with: $0.range(at: 1)) })
            let removals = matches.map(\.range)
            var offset = 0
            var first = 0
            for (fragment, style) in group {
                let original = fragment as NSString
                let end = offset + original.length
                while first < removals.count, NSMaxRange(removals[first]) <= offset { first += 1 }
                var retained = ""
                var cursor = offset
                var index = first
                while index < removals.count, removals[index].location < end {
                    let removal = removals[index]
                    if cursor < removal.location {
                        retained += original.substring(with: NSRange(location: cursor - offset, length: removal.location - cursor))
                    }
                    cursor = min(end, NSMaxRange(removal))
                    index += 1
                }
                if cursor < end { retained += original.substring(from: cursor - offset) }
                if !retained.isEmpty { runs.append(.text(retained, style)) }
                offset = end
            }
            group.removeAll(keepingCapacity: true)
        }
        for run in document.runs {
            switch run {
            case let .text(value, style):
                if style.link == nil { group.append((value, style)) }
                else { flush(); runs.append(run) }
            case .image, .note:
                flush()
                runs.append(run)
            }
        }
        flush()
        return (normalized(tags), document.replacingRuns(runs))
    }
}

extension StoryDocument {
    package var manualTags: [String] { ArticleTags.scan(self).tags }
    package var withoutTags: Self { ArticleTags.scan(self).prose }
}
