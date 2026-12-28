import Foundation
import SwiftUI
import UniformTypeIdentifiers
import FilamentLabCore

enum WikiCategory: String, CaseIterable, Identifiable {
    case recipes, failures, comparisons
    var id: Self { self }

    func title(_ text: InterfaceText) -> String {
        switch self {
        case .recipes: text.wiki(.recipes)
        case .failures: text.wiki(.failures)
        case .comparisons: text.wiki(.openQuestions)
        }
    }

    func sources(in sources: [WikiSource]) -> [WikiSource] {
        switch self {
        case .recipes:
            return sources.filter { $0.record.facts.contains { $0.topic == .outcome && $0.value == "succeeded" } }
        case .failures:
            return sources.filter { source in
                source.record.facts.contains {
                    $0.topic == .outcome && ["failed", "partial", "interrupted"].contains($0.value)
                }
            }
        case .comparisons:
            let differing = Self.differingTopics(in: sources)
            return sources.filter { source in
                source.record.facts.contains { $0.topic == .comparison || differing.contains($0.topic) }
            }
        }
    }

    func overview(_ source: WikiSource) -> [WikiFact] {
        let topics: [WikiTopic] = switch self {
        case .recipes: [.material, .layer, .observation, .duration]
        case .failures: [.outcome, .observation, .duration]
        case .comparisons: [.speed, .duration, .grams, .comparison]
        }
        return topics.compactMap { topic in
            source.record.facts.first { $0.topic == topic && $0.basis != .unavailable }
        }
    }

    private static func differingTopics(in sources: [WikiSource]) -> Set<WikiTopic> {
        let facts = sources.flatMap(\.record.facts)
        return Set(Dictionary(grouping: facts.filter { $0.unit != "" && $0.basis != .unavailable }, by: \.topic)
            .filter { Set($0.value.map { [$0.value, $0.unit, $0.basis.rawValue, $0.origin?.scope ?? ""] }).count > 1 }.keys)
    }
}

struct TechnicalWikiFiles: FileDocument {
    static let readableContentTypes: [UTType] = [.folder]
    private let pages: [String: String]
    private let sourcePages: [String: String]
    private let notePages: [String: String]

    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        var wrappers = pages.mapValues(Self.file)
        wrappers["sources"] = FileWrapper(directoryWithFileWrappers: sourcePages.mapValues(Self.file))
        wrappers["notes"] = FileWrapper(directoryWithFileWrappers: notePages.mapValues(Self.file))
        return FileWrapper(directoryWithFileWrappers: wrappers)
    }

    init(model: PrintModel, wiki: TechnicalWiki, current: [UUID: WikiSource], text: InterfaceText) {
        let sources = Dictionary(uniqueKeysWithValues: wiki.sources.map { ($0.reference, $0) })
        let latest = wiki.sources.filter { WikiSourceStatus(source: $0, current: current[$0.record.attemptID]) == .current }
        var files: [String: String] = [:]
        var index = ["# " + Self.inline(model.title), "", "## " + text.wiki(.pages)]
        for category in WikiCategory.allCases {
            let name = category.rawValue + ".md"
            index.append("- [\(category.title(text))](\(name))")
            let rows = category.sources(in: latest).flatMap { source in
                [Self.link(source, prefix: "sources/", text: text)] + category.overview(source).map {
                    "  - " + Self.inline(text.wikiTopic($0.topic)) + " · " +
                        Self.inline(text.wikiValue($0)) + " · " + text.wikiBasis($0.basis)
                }
            }
            files[name] = (["# " + category.title(text), ""] + rows).joined(separator: "\n")
        }
        index += ["", "## " + text.wiki(.sources)] + wiki.sources.map {
            Self.link($0, prefix: "sources/", text: text) + " · " +
                text.wikiStatus(.init(source: $0, current: current[$0.record.attemptID]))
        }
        index += ["", "## " + text.wiki(.notes)] + wiki.notes.map {
            "- [\(Self.inline($0.title))](notes/\($0.id.uuidString.lowercased()).md)"
        }
        index += ["", "- [\(text.wiki(.log))](log.md)"]
        files["index.md"] = index.joined(separator: "\n")

        let log = wiki.events.map { event in
            let time = event.date.formatted(.iso8601)
            let links = event.sources.compactMap { sources[$0] }.map {
                Self.link($0, prefix: "sources/", text: text).dropFirst(2)
            }.joined(separator: " · ")
            return "- \(time) · \(text.wikiEvent(event.kind))" + (links.isEmpty ? "" : " · " + links)
        }
        files["log.md"] = (["# " + text.wiki(.log), ""] + log).joined(separator: "\n")
        sourcePages = Dictionary(uniqueKeysWithValues: wiki.sources.map { source in
            (source.filename, Self.sourcePage(source, status: .init(source: source, current: current[source.record.attemptID]), text: text))
        })
        notePages = Dictionary(uniqueKeysWithValues: wiki.notes.map { note in
            let links = note.sources.compactMap { sources[$0] }.map { Self.link($0, prefix: "../sources/", text: text) }
            let content = ["# " + Self.inline(note.title), "", note.body, "", "## " + text.wiki(.sources)] + links
            return (note.id.uuidString.lowercased() + ".md", content.joined(separator: "\n"))
        })
        pages = files
    }

    private static func sourcePage(_ source: WikiSource, status: WikiSourceStatus, text: InterfaceText) -> String {
        var lines = ["# " + inline(source.record.modelTitle), "",
                     "- \(text.wikiStatus(status))", "- \(text.printDate(source.record.date))",
                     "- \(text.wiki(.sources)) `\(source.record.attemptID)` / `\(source.revision)`"]
        if let scope = source.record.context {
            for (dimension, value) in [(ComparisonDimension.revision, scope.revision), (.part, scope.part),
                                       (.plate, scope.plate), (.profile, scope.profile)] where !value.isEmpty {
                lines.append("- \(text.comparisonDimension(dimension)) · " + inline(value))
            }
        }
        for fact in source.record.facts {
            lines += ["", "## " + text.wikiTopic(fact.topic), "", text.wikiBasis(fact.basis)]
            if let origin = fact.origin {
                lines += ["", "> " + inline([origin.format.rawValue, origin.scope,
                                             origin.attachmentID.uuidString, origin.observationID].joined(separator: " · "))]
                if origin.corrected { lines.append("> " + text.local("Lettura corretta", "Corrected reading")) }
            }
            lines += ["", text.wikiValue(fact).split(separator: "\n", omittingEmptySubsequences: false)
                .map { "    " + $0 }.joined(separator: "\n")]
        }
        return lines.joined(separator: "\n")
    }

    private static func link(_ source: WikiSource, prefix: String, text: InterfaceText) -> String {
        let summary = text.printDate(source.record.date) + " · " + String(source.revision.prefix(8))
        return "- [\(inline(summary))](\(prefix)\(source.filename))"
    }

    private static func inline(_ input: String) -> String {
        let punctuation = Set("\\`*_{}[]<>()!#|")
        return input.map { c in
            if c.isNewline { return " " }
            return punctuation.contains(c) ? "\\" + String(c) : String(c)
        }.joined()
    }

    private static func file(_ text: String) -> FileWrapper {
        FileWrapper(regularFileWithContents: Data((text + "\n").utf8))
    }
}
