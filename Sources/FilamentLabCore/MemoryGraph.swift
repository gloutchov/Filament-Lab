import Foundation

package struct MemoryGraph: Sendable {
    package struct Point: Identifiable, Sendable {
        package enum Kind: String, CaseIterable, Sendable { case print, tag, datum, article, term }
        package let id: String
        package let kind: Kind
        package let label: String
        package let fact: WikiFact?
        package var prints: [WikiSource]
    }

    package struct Link: Equatable, Hashable, Sendable {
        package let printID: String
        package let pointID: String
    }

    package let points: [Point]
    package let links: [Link]
    private let sources: [WikiSource]
    private let pointsByID: [String: Point]
    private let linksByPoint: [String: [Link]]

    package init(sources: [WikiSource]) {
        var points: [String: Point] = [:]
        func add(_ id: String, _ kind: Point.Kind, _ label: String, _ source: WikiSource, fact: WikiFact? = nil) {
            if points[id] == nil { points[id] = Point(id: id, kind: kind, label: label, fact: fact, prints: []) }
            if points[id]?.prints.last?.id != source.id { points[id]?.prints.append(source) }
        }
        for source in sources {
            let record = source.record
            let title = record.facts.first { $0.topic == .articleTitle }?.value ?? record.modelTitle
            add(Self.printID(record.attemptID), .print, title, source)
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
        let visible = points.values.filter { $0.kind != .term || $0.prints.count > 1 }
            .sorted { ($0.kind.rawValue, $0.id) < ($1.kind.rawValue, $1.id) }
        let links = visible.filter { $0.kind != .print }.flatMap { point in
            point.prints.map { Link(printID: Self.printID($0.record.attemptID), pointID: point.id) }
        }
        var adjacent: [String: [Link]] = [:]
        for link in links {
            adjacent[link.printID, default: []].append(link)
            adjacent[link.pointID, default: []].append(link)
        }
        self.sources = sources
        self.points = visible
        self.links = links
        pointsByID = Dictionary(uniqueKeysWithValues: visible.map { ($0.id, $0) })
        linksByPoint = adjacent
    }

    package static func printID(_ attemptID: UUID) -> String { "print:\(attemptID)" }

    package func point(_ id: String) -> Point? { pointsByID[id] }

    package func directLinks(to id: String) -> [Link] { linksByPoint[id] ?? [] }

    package func directTags(of point: Point) -> [Point] {
        if point.kind == .tag { return [point] }
        guard point.kind == .print else { return [] }
        return directLinks(to: point.id).compactMap { pointsByID[$0.pointID] }.filter { $0.kind == .tag }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    package func filterRelated(to seed: Set<UUID>) -> [WikiSource] {
        let ids = relatedAttempts(to: seed)
        return sources.filter { ids.contains($0.record.attemptID) }
    }

    package func relatedAttempts(to seed: Set<UUID>) -> Set<UUID> {
        let models = Set(sources.filter { seed.contains($0.record.attemptID) }.map(\.record.modelID))
        let sameModel = sources.filter { models.contains($0.record.modelID) }.map(\.record.attemptID)
        return points.reduce(into: seed.union(sameModel)) { ids, point in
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
