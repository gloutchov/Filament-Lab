import Foundation
import FilamentLabCore

package enum DraftProvider: String, CaseIterable, Identifiable, Sendable {
    case ollama, lmStudio, unsloth, colibri, strata, openAI, grok, gemini, claude

    package var id: String { rawValue }
    var local: LocalAIProvider? { LocalAIProvider(rawValue: rawValue) }
    var remote: RemoteAIProvider? { RemoteAIProvider(rawValue: rawValue) }

    package var isRemote: Bool { remote != nil }
    package var name: String { local?.name ?? remote?.name ?? rawValue }
    package var destination: String { remote?.host ?? "127.0.0.1" }
    package var requiresKey: Bool { isRemote || self == .unsloth }
    package func defaultPort(_ limits: LocalAILimits) -> Int { local.map(limits.port(for:)) ?? 0 }

    package func valid(_ model: String, port: Int) -> Bool {
        if let local { return LocalAILimits.validPort(port) && local.acceptsModelID(model) }
        return remote?.acceptsModelID(model) == true
    }
}

package struct DraftService: Sendable {
    enum Transport: Sendable {
        case system
        case simulated(@Sendable (URLRequest) async throws -> (Int, Data))
    }
    private let limits: LocalAILimits
    private let transport: Transport

    package init(limits: LocalAILimits) {
        self.init(limits: limits, transport: .system)
    }

    init(limits: LocalAILimits, transport: Transport) {
        self.limits = limits
        self.transport = transport
    }

    package func models(provider: DraftProvider, port: Int, key: String?) async throws -> [String] {
        if let local = provider.local { return try await localClient(local, port: port, key: key).localModels() }
        guard let remote = provider.remote, let key else { throw RemoteAIError.credential }
        return try await remoteClient(remote, key: key).availableModels()
    }

    package func generate(_ approved: ApprovedEditorialRequest, key: String?) async throws -> EditorialSuggestion {
        try Task.checkCancellation()
        let input = approved.request
        let client: any ArticleAIClient
        if let local = input.provider.local { client = localClient(local, port: input.port, key: key) }
        else if let remote = input.provider.remote, let key { client = remoteClient(remote, key: key) }
        else { throw RemoteAIError.credential }
        let output = try await client.complete(model: input.model, instructions: input.instructions, input: input.input,
                                               schema: input.responseSchema)
        try Task.checkCancellation()
        return try input.suggestion(from: output)
    }

    package func selectWikiEvidence(_ request: WikiAIRequest, provider: DraftProvider,
                                    port: Int, model: String, key: String?) async throws -> [WikiHit] {
        try Task.checkCancellation()
        guard let local = provider.local else { throw WikiAssistantError.notLocal }
        guard provider.valid(model, port: port) else { throw LocalAIError.modelUnavailable }
        let client = localClient(local, port: port, key: key)
        let output = try await client.complete(model: model, instructions: request.instructions,
                                               input: request.input, schema: request.schema)
        try Task.checkCancellation()
        return try request.resolve(output)
    }

    private func localClient(_ provider: LocalAIProvider, port: Int, key: String?) -> any LocalAIModelClient {
        switch transport {
        case .system:
            return LocalAIClient.make(provider: provider, port: port, limits: limits, credential: key)
        case let .simulated(send):
            let bridge: LocalAITransport.Sender = { request in
                let (code, data) = try await send(request)
                return LocalAIResponse(code: code, data: data)
            }
            if provider == .ollama { return OllamaClient(port: port, limits: limits, send: bridge) }
            return CompatibleAIClient(provider: provider, port: port, limits: limits, credential: key, send: bridge)
        }
    }

    private func remoteClient(_ provider: RemoteAIProvider, key: String) -> RemoteAIClient {
        switch transport {
        case .system: return RemoteAIClient(provider: provider, key: key, limits: limits)
        case let .simulated(send): return RemoteAIClient(provider: provider, key: key, limits: limits, send: send)
        }
    }
}
