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
    package let hasActiveEvidence: Bool
    package let requestedTopics: Set<WikiTopic>

    package var references: [WikiReference] {
        var seen = Set<WikiReference>()
        return hits.map { $0.source.reference }.filter { seen.insert($0).inserted }
    }
}

package enum WikiSearch {
    package static func search(_ question: String, sources: [WikiSource],
                               limits: WikiLimits, memory: Bool = false) throws -> WikiSearchResult {
        let cleaned = try Fields.text(question, limit: limits.questionBytes)
        guard !cleaned.isEmpty else { throw ArchiveError.invalidEntry }
        let tokens = tokens(cleaned)
        let phrase = " " + tokens.joined(separator: " ") + " "
        let active = memory ? sources : sources.filter { !$0.record.archived }
        let scopes = [WikiTopic.printer, .material].compactMap { topic -> (WikiTopic, Set<String>)? in
            let values = Set(active.flatMap { $0.record.facts }.filter { $0.topic == topic && $0.basis != .unavailable }
                .map(\.value).filter { matches(phrase, [Self.tokens($0).joined(separator: " ")]) })
            return values.isEmpty ? nil : (topic, values)
        }
        let scopeWords = Set(scopes.flatMap { $0.1.flatMap(Self.tokens) })
        let query = Set(tokens.filter { $0.count > 1 }).subtracting(stopWords).subtracting(scopeWords)
        let candidates = active.filter { source in
            scopes.allSatisfy { topic, values in
                source.record.facts.contains { $0.topic == topic && values.contains($0.value) }
            }
        }
        let overview = !overviewWords.isDisjoint(with: query)
            || matches(phrase, overviewPhrases) || (!scopes.isEmpty && query.isEmpty)
        var requested = Set(WikiTopic.allCases.filter { !query.isDisjoint(with: topicWords[$0] ?? []) })
        if !scopes.isEmpty && requested.count > 1 { requested.subtract(scopes.map(\.0)) }
        if matches(phrase, durationPhrases) { requested.insert(.duration) }
        if matches(phrase, gramsPhrases) { requested.insert(.grams) }
        if matches(phrase, outcomePhrases) { requested.formUnion([.outcome, .observation]) }
        let asksMeasured = memory && !query.isDisjoint(with: ["misurati", "misurata", "misurato", "misurate", "measured"])
        let asksEstimated = memory && !query.isDisjoint(with: ["stimata", "stimato", "stimati", "stimate", "estimated"])
        // A broad comparison still works for prints that have no saved comparison note.
        let broad = overview && requested.subtracting([.comparison, .printer, .outcome]).isEmpty
        var ranked: [(source: WikiSource, fact: WikiFact, score: Int)] = []
        for source in candidates {
            let modelScore = memory ? Set(Self.tokens(source.record.modelTitle)).intersection(query).count : 0
            let facts = memory ? source.record.facts.filter { $0.basis != .unavailable } +
                [.init(topic: .articleTitle, value: source.record.modelTitle, basis: .recorded)] : source.record.facts
            for (index, fact) in facts.enumerated() where fact.basis != .unavailable {
                let isRequested = requested.contains(fact.topic)
                if memory, isRequested, [.duration, .grams].contains(fact.topic), asksMeasured != asksEstimated {
                    if asksMeasured && fact.basis != .measured { continue }
                    if asksEstimated && ![.estimate, .slicerEstimate].contains(fact.basis) { continue }
                }
                let valueScore = Set(Self.tokens(fact.value)).intersection(query).count
                let score: Int
                let fieldScore = memory ? Set(Self.tokens(fact.fieldName ?? "")).intersection(query).count : 0
                if broad { score = (overviewScore[fact.topic] ?? 1) + modelScore * 4 }
                else if requested.isEmpty { score = valueScore * 4 + fieldScore * 4 + modelScore * 2 }
                else if isRequested { score = 4 + (valueScore + modelScore) * 4 }
                else if memory && valueScore > 0 && [.article, .observation, .comparison].contains(fact.topic)
                            && !requested.isDisjoint(with: [.article, .observation, .comparison, .outcome]) {
                    score = valueScore * 2
                }
                else { continue }
                guard score > 0 || (memory && requested.isEmpty) else { continue }
                // Spread fallback across attempts before passing overlapping facts from one print.
                ranked.append((source, fact, score > 0 ? score : -(index + 1)))
            }
        }
        if memory, ranked.contains(where: { $0.score > 0 }) {
            ranked.removeAll { $0.score <= 0 }
        }
        let differing = Dictionary(grouping: ranked.filter { $0.fact.basis != .note }, by: \.fact.topic).compactMap {
            topic, values -> WikiTopic? in
            let variants = Set(values.map { [$0.fact.value, $0.fact.unit, $0.fact.basis.rawValue,
                                             $0.fact.origin?.scope ?? ""] })
            return variants.count > 1 ? topic : nil
        }
        // Stable ties retain the archive order and the field order within each attempt.
        let hits = ranked.sorted { $0.score > $1.score }.prefix(limits.candidateFacts).enumerated().map { index, item in
            WikiHit(id: "F\(index + 1)", source: item.source, fact: item.fact)
        }
        let hasEvidence = active.contains { $0.record.facts.contains { $0.basis != .unavailable } }
        return .init(hits: hits, differingTopics: Set(differing), limited: ranked.count > hits.count,
                     hasActiveEvidence: hasEvidence, requestedTopics: broad ? [] : requested)
    }

    private static let topicWords = Dictionary(uniqueKeysWithValues: WikiTopic.allCases.map { ($0, Set(tokens($0.terms))) })
    private static let overviewWords = Set(tokens("""
    riassunto riassumi riepilogo panoramica parametri impostazioni confronta differenze
    summary summarize overview settings parameters compare differences
    """))
    private static let overviewScore: [WikiTopic: Int] = [
        .outcome: 8, .observation: 7, .duration: 6, .material: 6, .nozzle: 5, .speed: 5, .comparison: 7,
    ]
    private static let overviewPhrases = ["che stampe ho fatto", "quali stampe ho fatto", "what did i print"]
    private static let durationPhrases = ["quanto ci ha messo", "quanto ha impiegato", "how long"]
    private static let gramsPhrases = ["quanto materiale", "quanto filamento", "quanta plastica", "how much filament"]
    private static let outcomePhrases = ["come e andata", "come e andato", "how did it go", "what happened"]
    private static let stopWords = Set(tokens("""
    che cosa qual quale quali come perche quando dove un una il lo la i le gli di del della dei delle
    su con in per tra fra questo questa abbiamo stato stata ha hai nella nel nelle posso stampa stampe
    tentativo tentativi modello what which how why when where a an the is was were of in on for by with and to
    this that print prints attempt attempts model can me did do tell quanto quanta about queste questi
    riportato riportati riportate registrato registrati registrate recorded these sono
    """))

    private static func matches(_ phrase: String, _ candidates: [String]) -> Bool {
        candidates.contains { !$0.isEmpty && phrase.contains(" " + $0 + " ") }
    }

    private static func tokens(_ input: String) -> [String] {
        let folded = input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}
