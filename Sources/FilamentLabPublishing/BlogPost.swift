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

    package static func history(articles: [Article], attempts: [PrintAttempt]) -> [UUID: [Self]] {
        let byAttempt = Dictionary(uniqueKeysWithValues: attempts.map { ($0.id, $0) })
        let posts = articles.compactMap { article in byAttempt[article.attemptID].map { Self(article: article, attempt: $0) } }
        return Dictionary(grouping: posts, by: \.attempt.modelID).mapValues { posts in
            posts.sorted { ($0.datePrinted ?? .distantPast, $0.attempt.id.uuidString)
                > ($1.datePrinted ?? .distantPast, $1.attempt.id.uuidString) }
        }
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
