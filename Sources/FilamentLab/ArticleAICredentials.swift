import FilamentLabAI

enum ArticleAICredentials {
    private static func item(_ provider: DraftProvider) -> LocalCredential {
        LocalCredential(service: "editorial-ai", account: provider.rawValue)
    }

    static func exists(_ provider: DraftProvider) -> Bool { item(provider).exists }
    static func key(_ provider: DraftProvider) throws -> String? { try item(provider).value() }
    static func save(_ raw: String, for provider: DraftProvider) throws { try item(provider).save(raw) }
    static func forget(_ provider: DraftProvider) throws { try item(provider).forget() }
}
