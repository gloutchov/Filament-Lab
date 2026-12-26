import Foundation
import Observation
import FilamentLabAI
import FilamentLabCore

enum ArticleAIMode: String, CaseIterable, Identifiable {
    case local, cloud

    var id: Self { self }
    var defaultProvider: DraftProvider { self == .local ? .ollama : .openAI }
    var providers: [DraftProvider] { DraftProvider.allCases.filter { $0.isRemote == (self == .cloud) } }
    var title: EditorialKey { self == .local ? .localAI : .cloudAI }
}

struct ArticleAIProfile: Equatable {
    let provider: DraftProvider
    let model: String
    let port: Int
    let words: Int

    var destination: String { provider.isRemote ? provider.destination : provider.destination + ":\(port)" }
}

@MainActor @Observable
final class ArticleAIPreferences {
    private struct ProviderValues {
        var model: String
        var port: String
    }

    private let defaults: UserDefaults
    private let config: Configuration
    private var values: [DraftProvider: ProviderValues]
    private var enabled: [ArticleAIMode: Bool] = [:]
    private var providers: [ArticleAIMode: DraftProvider] = [:]
    private var wordCounts: [ArticleAIMode: Int] = [:]
    private var requestReview: [ArticleAIMode: Bool] = [:]
    private var keys: Set<DraftProvider> = []

    init(config: Configuration, defaults: UserDefaults = .standard) {
        self.config = config
        self.defaults = defaults
        values = Dictionary(uniqueKeysWithValues: DraftProvider.allCases.map { provider in
            let prefix = Self.providerKey(provider)
            return (provider, ProviderValues(model: defaults.string(forKey: prefix + ".model") ?? "",
                                             port: defaults.string(forKey: prefix + ".port")
                                                ?? String(provider.defaultPort(config.aiLimits))))
        })
        for mode in ArticleAIMode.allCases {
            let prefix = Self.modeKey(mode)
            enabled[mode] = defaults.bool(forKey: prefix + ".enabled")
            let provider = defaults.string(forKey: prefix + ".provider").flatMap(DraftProvider.init(rawValue:))
            providers[mode] = provider.flatMap { mode.providers.contains($0) ? $0 : nil } ?? mode.defaultProvider
            let words = defaults.object(forKey: prefix + ".words") as? Int ?? config.postLength.initial
            wordCounts[mode] = config.postLength.bounded(words)
            requestReview[mode] = defaults.object(forKey: prefix + ".reviewRequest") as? Bool ?? true
        }
    }

    var wordRange: ClosedRange<Int> { config.postLength.range }

    func isEnabled(_ mode: ArticleAIMode) -> Bool { enabled[mode] ?? false }
    func provider(_ mode: ArticleAIMode) -> DraftProvider { providers[mode] ?? mode.defaultProvider }
    func words(_ mode: ArticleAIMode) -> Int { wordCounts[mode] ?? config.postLength.initial }
    func reviewsRequests(_ mode: ArticleAIMode) -> Bool { requestReview[mode] ?? true }
    func model(_ provider: DraftProvider) -> String { values[provider]?.model ?? "" }
    func port(_ provider: DraftProvider) -> String { values[provider]?.port ?? "" }
    func hasKey(_ provider: DraftProvider) -> Bool { keys.contains(provider) }

    func refreshKey(_ provider: DraftProvider) {
        guard provider != .ollama else { return }
        if ArticleAICredentials.exists(provider) { keys.insert(provider) }
        else { keys.remove(provider) }
    }

    func setEnabled(_ value: Bool, for mode: ArticleAIMode) {
        enabled[mode] = value
        defaults.set(value, forKey: Self.modeKey(mode) + ".enabled")
    }

    func setProvider(_ provider: DraftProvider, for mode: ArticleAIMode) {
        guard mode.providers.contains(provider) else { return }
        providers[mode] = provider
        defaults.set(provider.rawValue, forKey: Self.modeKey(mode) + ".provider")
        refreshKey(provider)
    }

    func setWords(_ words: Int, for mode: ArticleAIMode) {
        let value = config.postLength.bounded(words)
        wordCounts[mode] = value
        defaults.set(value, forKey: Self.modeKey(mode) + ".words")
    }

    func setReviewsRequests(_ value: Bool, for mode: ArticleAIMode) {
        requestReview[mode] = value
        defaults.set(value, forKey: Self.modeKey(mode) + ".reviewRequest")
    }

    func setModel(_ model: String, for provider: DraftProvider) {
        values[provider]?.model = model
        defaults.set(model, forKey: Self.providerKey(provider) + ".model")
    }

    func setPort(_ port: String, for provider: DraftProvider) {
        values[provider]?.port = port
        defaults.set(port, forKey: Self.providerKey(provider) + ".port")
    }

    func activeProfile(_ mode: ArticleAIMode) -> ArticleAIProfile? {
        let provider = provider(mode)
        let model = model(provider).trimmingCharacters(in: .whitespacesAndNewlines)
        let port = Int(port(provider)) ?? 0
        guard isEnabled(mode), provider.valid(model, port: port),
              !provider.requiresKey || hasKey(provider) else { return nil }
        return ArticleAIProfile(provider: provider, model: model, port: port, words: words(mode))
    }

    private static func modeKey(_ mode: ArticleAIMode) -> String { "editorial.ai.profile." + mode.rawValue }
    // Preserve model, port and Keychain entries from the previous Review.
    private static func providerKey(_ provider: DraftProvider) -> String { "editorial.ai." + provider.rawValue }
}
