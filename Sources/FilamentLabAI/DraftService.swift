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
    private let online: OnlineAccess

    package init(limits: LocalAILimits, online: OnlineAccess = .disabled) {
        self.init(limits: limits, online: online, transport: .system)
    }

    init(limits: LocalAILimits, online: OnlineAccess = OnlineAccess { true }, transport: Transport) {
        self.limits = limits
        self.transport = transport
        self.online = online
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

    package func answerMemory(_ request: MemoryQuestion, provider: DraftProvider,
                              port: Int, model: String, key: String?) async throws -> MemoryAnswer {
        let output = try await completeMemory(provider: provider, port: port, model: model, key: key,
                                              instructions: request.instructions, input: request.input, schema: request.schema)
        return try request.resolve(output)
    }

    package func suggestTags(_ request: ArticleTagRequest, provider: DraftProvider,
                             port: Int, model: String, key: String?) async throws -> [String] {
        let output = try await completeMemory(provider: provider, port: port, model: model, key: key,
                                              instructions: request.instructions, input: request.input, schema: request.schema)
        return try request.resolve(output)
    }

    package func suggestOnlineTags(_ approved: ApprovedArticleTagRequest, key: String?) async throws -> [String] {
        try Task.checkCancellation()
        try online.check()
        guard let provider = approved.provider.remote, let key else { throw RemoteAIError.credential }
        let request = approved.request
        let output = try await remoteClient(provider, key: key).complete(
            model: approved.model, instructions: request.instructions, input: request.input, schema: request.schema
        )
        try Task.checkCancellation()
        return try request.resolve(output)
    }

    private func completeMemory(provider: DraftProvider, port: Int, model: String, key: String?,
                                instructions: String, input: String, schema: AIResponseSchema) async throws -> String {
        try Task.checkCancellation()
        guard let local = provider.local else { throw MemoryAIError.notLocal }
        guard provider.valid(model, port: port) else { throw LocalAIError.modelUnavailable }
        let response = try await localClient(local, port: port, key: key)
            .complete(model: model, instructions: instructions, input: input, schema: schema)
        try Task.checkCancellation()
        return response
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
        case .system: return RemoteAIClient(provider: provider, key: key, limits: limits, online: online)
        case let .simulated(send): return RemoteAIClient(provider: provider, key: key, limits: limits, online: online, send: send)
        }
    }
}
