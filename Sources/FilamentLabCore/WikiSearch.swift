import Foundation

package struct WikiHit: Equatable, Identifiable, Sendable {
    package let id: String
    package let source: WikiSource
    package let fact: WikiFact
}

package struct WikiSearchResult: Equatable, Sendable {
    package let hits: [WikiHit]
    package let differingTopics: Set<WikiTopic>
    package let limited: Bool

    package var references: [WikiReference] {
        var seen = Set<WikiReference>()
        return hits.map { $0.source.reference }.filter { seen.insert($0).inserted }
    }
}

package enum WikiSearch {
    package static func search(_ question: String, wiki: TechnicalWiki, current: [UUID: WikiSource],
                               limits: WikiLimits) throws -> WikiSearchResult {
        let cleaned = try Fields.text(question, limit: limits.questionBytes)
        guard !cleaned.isEmpty else { throw ArchiveError.invalidEntry }
        let query = words(cleaned).subtracting(stopWords)
        let requested = Set(WikiTopic.allCases.filter { !query.isDisjoint(with: words($0.terms)) })
        let topics = Dictionary(uniqueKeysWithValues: requested.map { ($0, words($0.terms)) })
        let sources = wiki.sources.filter { WikiSourceStatus(source: $0, current: current[$0.record.attemptID]) == .current }
        var ranked: [(source: WikiSource, fact: WikiFact, score: Int)] = []
        for source in sources {
            for fact in source.record.facts where fact.basis != .unavailable {
                let topicScore = topics[fact.topic].map { $0.intersection(query).count } ?? 0
                let valueScore = words(fact.value).intersection(query).count
                let score = requested.isEmpty ? valueScore : topicScore * 4 + valueScore
                guard score > 0, requested.isEmpty || topicScore > 0 else { continue }
                ranked.append((source, fact, score))
            }
        }
        let differing = Dictionary(grouping: ranked.filter { $0.fact.basis != .note }, by: \.fact.topic).compactMap {
            topic, values -> WikiTopic? in
            let variants = Set(values.map { [$0.fact.value, $0.fact.unit, $0.fact.basis.rawValue,
                                             $0.fact.origin?.scope ?? ""] })
            return variants.count > 1 ? topic : nil
        }
        // Stable ties retain the order of the saved revisions and the fields within each attempt.
        let hits = ranked.sorted { $0.score > $1.score }.prefix(limits.candidateFacts).enumerated().map { index, item in
            WikiHit(id: "F\(index + 1)", source: item.source, fact: item.fact)
        }
        return .init(hits: hits, differingTopics: Set(differing), limited: ranked.count > hits.count)
    }

    private static let stopWords = words("""
    che cosa qual quale quali come perche quando dove un una il lo la i le gli di del della dei delle
    su con in per tra fra questo questa abbiamo stato stata ha hai nella nel nelle posso stampa stampe
    tentativo tentativi modello what which how why when where a an the is was were of in on for by with and to
    this that print prints attempt attempts model can me did do tell quanto quanta about
    """)

    private static func words(_ input: String) -> Set<String> {
        let folded = input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return Set(folded.split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 1 }.map(String.init))
    }
}
