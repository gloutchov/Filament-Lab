import Foundation

package struct MemoryGraph: Sendable {
    package struct Point: Identifiable, Sendable {
        package enum Kind: String, Sendable { case model, tag, datum, article, term }
        package let id: String
        package let kind: Kind
        package let label: String
        package let fact: WikiFact?
        package var prints: [WikiSource]
    }

    package let points: [Point]
    package let sources: [WikiSource]

    package init(sources: [WikiSource], modelID: UUID? = nil) {
        var points: [String: Point] = [:]
        func add(_ id: String, _ kind: Point.Kind, _ label: String, _ source: WikiSource, fact: WikiFact? = nil) {
            if points[id] == nil { points[id] = Point(id: id, kind: kind, label: label, fact: fact, prints: []) }
            if points[id]?.prints.last?.id != source.id { points[id]?.prints.append(source) }
        }
        for source in sources {
            let record = source.record
            add("model:\(record.modelID)", .model, record.modelTitle, source)
            for fact in record.facts where fact.basis != .unavailable {
                let kind: Point.Kind = switch fact.topic {
                case .tag: .tag
                case .article, .articleTitle: .article
                default: .datum
                }
                let key = [fact.topic.rawValue, fact.fieldName ?? "", ArticleTags.key(fact.value),
                           fact.unit, fact.basis.rawValue, fact.origin?.scope ?? ""]
                    .map { "\($0.utf8.count):\($0)" }.joined()
                add(key, kind, fact.value, source, fact: fact)
                if fact.topic == .article || fact.topic == .articleTitle || fact.topic == .observation {
                    for term in Self.terms(in: fact.value) { add("term:\(term)", .term, term, source) }
                }
            }
        }
        self.sources = sources
        self.points = points.values.filter { point in
            (point.kind != .term || point.prints.count > 1)
                && (modelID.map { id in point.prints.contains { $0.record.modelID == id } } ?? true)
        }.sorted { ($0.kind.rawValue, $0.id) < ($1.kind.rawValue, $1.id) }
    }

    package func filterRelated(to seed: Set<UUID>) -> [WikiSource] {
        let ids = relatedAttempts(to: seed)
        return sources.filter { ids.contains($0.record.attemptID) }
    }

    package func relatedAttempts(to seed: Set<UUID>) -> Set<UUID> {
        points.reduce(into: seed) { ids, point in
            // Generic outcomes, units and binary settings alone create noisy chat scopes.
            guard point.kind != .article, ![.outcome, .supports].contains(point.fact?.topic),
                  point.prints.contains(where: { seed.contains($0.record.attemptID) }) else { return }
            ids.formUnion(point.prints.map(\.record.attemptID))
        }
    }

    private static func terms(in text: String) -> Set<String> {
        Set(ArticleTags.key(text).split { !$0.isLetter }.filter { $0.count >= 5 }
            .map(String.init).filter { !ignored.contains($0) })
    }

    private static let ignored: Set<String> = [
        "abbiamo", "ancora", "avere", "della", "delle", "dello", "essere", "nella", "nelle",
        "perché", "potuto", "quella", "quello", "questa", "questo", "quindi", "sulla", "sulle",
        "about", "after", "another", "because", "before", "could", "found", "their",
        "there", "these", "those", "using", "which", "would",
    ]
}
