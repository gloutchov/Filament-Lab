import Foundation
import FilamentLabCore

package struct BlogPost: Identifiable, Equatable, Sendable {
    package let article: Article
    package let attempt: PrintAttempt

    package init(article: Article, attempt: PrintAttempt) {
        self.article = article
        self.attempt = attempt
    }

    package var id: UUID { article.id }
    package var datePrinted: Date? { attempt.date }
    package var year: Int? {
        datePrinted.map { Calendar(identifier: .gregorian).component(.year, from: $0) }
    }

    package static func candidates(articles: [Article], attempts: [PrintAttempt]) -> [Self] {
        let articlesByAttempt = Dictionary(uniqueKeysWithValues: articles.map { ($0.attemptID, $0) })
        let modelAttempts = Dictionary(grouping: attempts, by: \.modelID)
        return modelAttempts.values.compactMap { attempts -> Self? in
            let successful = attempts.filter { $0.outcome == .succeeded }
            let eligible = successful.isEmpty ? attempts : successful
            return eligible.compactMap { attempt in
                articlesByAttempt[attempt.id].map { Self(article: $0, attempt: attempt) }
            }.max { lhs, rhs in
                (lhs.datePrinted ?? .distantPast, lhs.attempt.id.uuidString)
                    < (rhs.datePrinted ?? .distantPast, rhs.attempt.id.uuidString)
            }
        }.sorted { lhs, rhs in
            let left = lhs.datePrinted ?? .distantPast
            let right = rhs.datePrinted ?? .distantPast
            if left != right { return left > right }
            let order = lhs.article.title.localizedStandardCompare(rhs.article.title)
            return order == .orderedSame ? lhs.id.uuidString < rhs.id.uuidString : order == .orderedAscending
        }
    }
}
