import Foundation
import SwiftData
import FilamentLabCore

extension PrintStore {
    private typealias Record = EditorialArchiveSchema.ArticleRecord

    public func article(for attemptID: UUID) throws -> Article? {
        try record(for: attemptID).map { try PropertyListDecoder().decode(Article.self, from: $0.payload) }
    }

    public func saveArticle(_ draft: Article, previousRevision: UUID?) throws -> Article {
        let current = try article(for: draft.attemptID)
        guard current?.revision == previousRevision, current == nil || current?.id == draft.id else {
            throw ArticleError.staleRevision
        }
        guard try contents().attempts.contains(where: { $0.id == draft.attemptID }) else {
            throw ArchiveError.invalidEntry
        }
        var saved = draft
        saved.revision = UUID()
        // Archives created before this field existed cannot supply an original date.
        saved.createdAt = current == nil ? .now : current?.createdAt
        try saved.validate(attemptPhotoIDs: Set(photos(for: draft.attemptID).map(\.id)), limits: configuration.editorial)
        try transaction {
            try putArticle(saved)
            try validateBackupReferences()
        }
        return saved
    }

    public func articles() throws -> [Article] {
        let decoder = PropertyListDecoder()
        return try context.fetch(FetchDescriptor<Record>()).map { try decoder.decode(Article.self, from: $0.payload) }
    }

    func articleSizes() throws -> [Int] {
        try context.fetch(FetchDescriptor<Record>()).map { $0.payload.count }
    }

    func restoreArticles(_ articles: [Article]) throws {
        let retained = Set(articles.map(\.attemptID))
        for row in try context.fetch(FetchDescriptor<Record>()) where !retained.contains(row.attemptID) {
            context.delete(row)
        }
        for article in articles { try putArticle(article) }
    }

    func deleteArticle(for attemptID: UUID) throws {
        if let row = try record(for: attemptID) { context.delete(row) }
    }

    private func record(for attemptID: UUID) throws -> Record? {
        try context.fetch(FetchDescriptor<Record>(predicate: #Predicate { $0.attemptID == attemptID })).first
    }

    private func putArticle(_ article: Article) throws {
        let payload = try PropertyListEncoder().encode(article)
        if let row = try record(for: article.attemptID) {
            row.payload = payload
        } else {
            context.insert(Record(attemptID: article.attemptID, payload: payload))
        }
    }
}
