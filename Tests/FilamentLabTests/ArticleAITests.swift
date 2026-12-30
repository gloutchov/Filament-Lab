import Foundation
import Testing
import FilamentLabCore
@testable import FilamentLabAI

struct ArticleAITests {
    @Test func revisedRequestUsesEditedTextAndKeepsSourceConsent() async throws {
        let prepared = try makeRequest(.openAI, sources: true)
        let instructions = prepared.instructions + "\nUse a conversational tone."
        let input = prepared.input.replacingOccurrences(of: "Ambiguous title", with: "Edited synthetic title")
        let revised = try prepared.revising(instructions: instructions, input: input, limits: .defaults)
        #expect(throws: DraftAIError.consentRequired) { try revised.approved(sourcesConfirmed: false) }
        #expect(throws: DraftAIError.privateText) {
            try prepared.revising(instructions: instructions, input: "/Users/synthetic/private", limits: .defaults)
        }
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            let body = try #require(request.httpBody)
            let json = String(decoding: body, as: UTF8.self)
            #expect(json.contains("Use a conversational tone."))
            #expect(json.contains("Edited synthetic title") && !json.contains("Ambiguous title"))
            return try response(.openAI)
        })
        _ = try await service.generate(revised.approved(sourcesConfirmed: true), key: "synthetic-key")
    }

    @Test func revisingCorrectionPreservesTheFragmentContract() throws {
        let prepared = try PreparedEditorialRequest.correction(provider: .ollama, model: "synthetic", port: 11434,
                                                                 fragments: ["Una frase."], limits: .defaults)
        let edited = #"{"fragments":[{"id":"T1","text":"Una frase nuova."}]}"#
        let revised = try prepared.revising(instructions: prepared.instructions, input: edited, limits: .defaults)
        #expect(revised.input == edited)
        #expect(throws: DraftAIError.invalidRequestEdit) {
            try prepared.revising(instructions: prepared.instructions, input: edited.replacingOccurrences(of: "T1", with: "T2"),
                                  limits: .defaults)
        }
        #expect(throws: DraftAIError.invalidDraft) {
            try revised.suggestion(from: #"{"fragments":[{"id":"T2","text":"Test."}]}"#)
        }
    }

    @Test(arguments: ["it_IT", "en_US"])
    func ollamaDraftUsesLocalizedSubjectPromptAndAdvisoryTarget(locale: String) async throws {
        let prepared = try makeRequest(.ollama, words: 175, locale: locale)
        #expect(prepared.instructions.contains(locale == "it_IT" ? "circa 175 parole" : "about 175 words"))
        #expect(prepared.input.contains("Ambiguous title"))
        #expect(prepared.input.contains("a wall-mounted 3D print"))
        #expect(prepared.input.contains("Existing article"))
        #expect(!prepared.input.contains("Private model notes"))
        #expect(!prepared.input.contains("/Users/") && !prepared.input.contains("private-part.stl"))
        #expect(prepared.input.contains("[local path omitted]") && !prepared.input.contains("context-private.stl"))
        let payload = try #require(JSONSerialization.jsonObject(with: Data(prepared.input.utf8)) as? [String: Any])
        #expect(Set(payload.keys) == ["articleTitle", "modelTitle", "subject", "context", "existingDraft", "sources", "writingTask"])
        #expect((payload["writingTask"] as? String)?.contains(locale == "it_IT" ? "soggetto raffigurato" : "depicted subject") == true)
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            return try ollama(request, result: fixtureDraft)
        })
        let result = try await service.generate(prepared.approved(sourcesConfirmed: false), key: nil)
        guard case let .draft(draft) = result else { Issue.record("Expected draft"); return }
        #expect(draft.targetWords == 175 && draft.words == 2)
        let paths = await recorder.requests.compactMap { $0.url?.path }
        #expect(paths == ["/api/status", "/api/tags", "/api/show", "/api/status", "/api/chat"])
        let body = try #require(await recorder.requests.last?.httpBody)
        try expectTextOnly(body)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages.first(where: { $0["role"] == "system" })?["content"] == prepared.instructions)
        #expect(messages.first(where: { $0["role"] == "user" })?["content"] == prepared.input)
    }

    @Test(arguments: [DraftProvider.lmStudio, .unsloth, .colibri, .strata])
    func compatibleLocalContracts(provider: DraftProvider) async throws {
        let catalog: String
        switch provider {
        case .lmStudio: catalog = #"{"models":[{"type":"llm","format":"gguf","loaded_instances":[{"id":"synthetic"}]}]}"#
        case .unsloth: catalog = #"{"data":[{"id":"synthetic","object":"model","owned_by":"unsloth-studio","loaded":true,"quant":"q4"}]}"#
        case .colibri: catalog = #"{"data":[{"id":"synthetic","object":"model","capabilities":["chat"]}]}"#
        case .strata: catalog = #"{"object":"list","data":[{"id":"synthetic","object":"model","owned_by":"strata","status":{"value":"loaded"},"architecture":{"input_modalities":["text"],"output_modalities":["text"]}}]}"#
        default: throw URLError(.badURL)
        }
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            #expect(request.url?.host == "127.0.0.1")
            switch request.url?.path {
            case "/api/v1/models", "/v1/models": return reply(catalog)
            case "/api/auth/api-keys":
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-key")
                return (403, Data(#"{"detail":"This API key is inference only: synthetic"}"#.utf8))
            case "/v1/chat/completions": return try response(provider)
            default: throw URLError(.badURL)
            }
        })
        let request = try makeRequest(provider)
        let suggested = try await service.generate(request.approved(sourcesConfirmed: false), key: "synthetic-key")
        guard case let .draft(draft) = suggested else { Issue.record("Expected draft"); return }
        #expect(draft.title == "Valid synthetic draft")
        let body = try #require(await recorder.requests.last?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        if provider == .lmStudio { #expect(json["response_format"] != nil) }
        if provider == .unsloth { #expect(json["enable_tools"] as? Bool == false) }
        if provider == .strata { #expect(json["strata_mcp"] as? Bool == false) }
    }

    @Test func theGlobalPermissionGuardsRemoteCatalogEditorialAndTagRequests() async throws {
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, online: .disabled, transport: .simulated { request in
            await recorder.add(request)
            return reply("{}")
        })
        let prepared = try makeRequest(.openAI, sources: false)
        let approved = try prepared.approved(sourcesConfirmed: false)
        var article = Article(attemptID: UUID(), title: "Test sintetico")
        article.story = .init(runs: [.text("File di prova /Users/synthetic/Documents/original.stl", .init())])
        let preview = try ArticleTagRequest(article: article, contextBytes: 8_000, italian: true)
        #expect(!preview.input.contains("original.stl"))
        let tags = preview.approved(for: .openAI, model: prepared.model)
        await #expect(throws: OnlineAccessError.disabled) {
            try await service.models(provider: .openAI, port: 0, key: "synthetic-key")
        }
        await #expect(throws: OnlineAccessError.disabled) {
            try await service.generate(approved, key: "synthetic-key")
        }
        await #expect(throws: OnlineAccessError.disabled) {
            try await service.suggestOnlineTags(tags, key: "synthetic-key")
        }
        #expect(await recorder.requests.isEmpty)

        let allowed = DraftService(limits: .defaults, online: OnlineAccess { true }, transport: .simulated { request in
            await recorder.add(request)
            return try response(.openAI, result: #"{"tags":["supporto","ricambio"]}"#)
        })
        #expect(try await allowed.suggestOnlineTags(tags, key: "synthetic-key") == ["supporto", "ricambio"])
        #expect(await recorder.requests.count == 1)
    }

    @Test(arguments: [DraftProvider.openAI, .grok, .gemini, .claude], ["it_IT", "en_US"])
    func remoteContractsWithExplicitConsent(provider: DraftProvider, locale: String) async throws {
        let prepared = try makeRequest(provider, sources: true, locale: locale)
        #expect(prepared.instructions.contains(locale == "it_IT" ? "un amico" : "a friend"))
        let recorder = Recorder()
        let transport = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            switch provider {
            case .gemini: #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "synthetic-key")
            case .claude: #expect(request.value(forHTTPHeaderField: "x-api-key") == "synthetic-key")
            default: #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-key")
            }
            return try response(provider)
        })
        #expect(throws: DraftAIError.consentRequired) { try prepared.approved(sourcesConfirmed: false) }
        #expect(await recorder.requests.isEmpty)
        let approval = try prepared.approved(sourcesConfirmed: true)
        await #expect(throws: RemoteAIError.credential) { try await transport.generate(approval, key: nil) }
        #expect(await recorder.requests.isEmpty)
        _ = try await transport.generate(approval, key: "synthetic-key")
        let wire = try #require(await recorder.requests.first)
        #expect(wire.url?.scheme == "https" && wire.url?.host == provider.destination)
        #expect(wire.httpMethod == "POST")
        try expectTextOnly(wire.httpBody)
        let body = try #require(wire.httpBody)
        let bodyText = String(decoding: body, as: UTF8.self)
        #expect(!bodyText.contains("synthetic-key"))
        #expect(!bodyText.contains("private-part.stl"))
        #expect(!bodyText.contains("Private model notes"))
        #expect(bodyText.contains("Private synthetic excerpt"))
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let instructions: String?
        switch provider {
        case .openAI, .grok: instructions = json["instructions"] as? String
        case .claude: instructions = json["system"] as? String
        case .gemini:
            let system = json["systemInstruction"] as? [String: [[String: String]]]
            instructions = system?["parts"]?.first?["text"]
        default: instructions = nil
        }
        #expect(instructions == prepared.instructions)
        if provider == .openAI {
            let text = try #require(json["text"] as? [String: Any])
            let format = try #require(text["format"] as? [String: Any])
            #expect(format["type"] as? String == "json_schema")
            #expect(format["strict"] as? Bool == true)
            #expect(json["store"] as? Bool == false)
        }
    }

    @Test func ignoresAmbiguityAsAReasonToReturnEditorialNotes() throws {
        let prepared = try makeRequest(.openAI)
        #expect(prepared.instructions.contains("If the name is ambiguous"))
        #expect(prepared.instructions.contains("leave the identity open"))
        #expect(prepared.instructions.contains("End early when details are sparse"))
        #expect(prepared.instructions.contains("include well-established facts you know confidently"))
        #expect(prepared.instructions.contains("Exclude the printing process"))
        #expect(!prepared.input.contains("Private synthetic excerpt"))
        #expect(throws: DraftAIError.invalidDraft) {
            try prepared.suggestion(from: #"{"title":"Titolo","paragraphs":[{"text":"Da verificare se il titolo si riferisce al libro, al film, o al gruppo di personaggi"}]}"#)
        }
    }

    @Test(arguments: [DraftProvider.ollama, .openAI])
    func correctionReturnsOnlyExactRequestedFragments(provider: DraftProvider) async throws {
        let prepared = try PreparedEditorialRequest.correction(provider: provider, model: "synthetic", port: 11434,
                                                                 fragments: ["La stampa sono pronta.", "È un test."],
                                                                 limits: .defaults)
        let result = #"{"fragments":[{"id":"T2","text":"È un test."},{"id":"T1","text":"La stampa è pronta."}]}"#
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            if provider == .ollama { return try ollama(request, result: result) }
            return try response(provider, result: result)
        })
        #expect(!prepared.hasSources)
        #expect(!prepared.input.contains("Ambiguous title"))
        let suggestion = try await service.generate(prepared.approved(sourcesConfirmed: false),
                                                    key: provider.isRemote ? "synthetic-key" : nil)
        guard case let .correction(text) = suggestion else { Issue.record("Expected correction"); return }
        #expect(text == ["La stampa è pronta.", "È un test."])
        try expectTextOnly(await recorder.requests.last?.httpBody)
        #expect(throws: DraftAIError.invalidDraft) {
            try prepared.suggestion(from: #"{"fragments":[{"id":"T1","text":"First"},{"id":"T1","text":"Duplicate"}]}"#)
        }
        #expect(throws: DraftAIError.invalidDraft) {
            try prepared.suggestion(from: #"{"fragments":[{"id":"T1","text":"First"},{"id":"T2","text":"New\nparagraph"}]}"#)
        }
        #expect(throws: DraftAIError.privateText) {
            try PreparedEditorialRequest.correction(provider: provider, model: "synthetic", port: 11434,
                                                     fragments: ["See /Users/fake/notes.md"], limits: .defaults)
        }
    }

    @Test func cancelledInvalidAndLateResponsesAreRejected() async throws {
        let prepared = try makeRequest(.openAI)
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            return try response(.openAI)
        })
        let approval = try prepared.approved(sourcesConfirmed: false)
        let cancelBefore = Task {
            try await Task.sleep(for: .seconds(5))
            return try await service.generate(approval, key: "synthetic-key")
        }
        cancelBefore.cancel()
        await #expect(throws: CancellationError.self) { try await cancelBefore.value }
        #expect(await recorder.requests.isEmpty)
        let cancelledInFlight = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            try? await Task.sleep(for: .seconds(5))
            return try response(.openAI)
        })
        let inFlight = Task { try await cancelledInFlight.generate(approval, key: "synthetic-key") }
        await recorder.waitForSend()
        inFlight.cancel()
        await #expect(throws: CancellationError.self) { try await inFlight.value }
        let timedOut = DraftService(limits: .defaults, transport: .simulated { _ in throw URLError(.timedOut) })
        await #expect(throws: RemoteAIError.timedOut) { try await timedOut.generate(approval, key: "synthetic-key") }
        let declined = DraftService(limits: .defaults, transport: .simulated { _ in (429, Data()) })
        await #expect(throws: RemoteAIError.rateLimited) { try await declined.generate(approval, key: "synthetic-key") }
        #expect(throws: DraftAIError.invalidDraft) {
            try prepared.suggestion(from: #"{"title":"T","paragraphs":[{"text":"Source claim","sources":["S99"]}]}"#)
        }
        #expect(throws: DraftAIError.invalidDraft) {
            try prepared.suggestion(from: #"{"title":"T","paragraphs":[{"text":"https://example.org"}]}"#)
        }
    }
}

private actor Recorder {
    private(set) var requests: [URLRequest] = []
    private var next: CheckedContinuation<Void, Never>?

    func add(_ request: URLRequest) {
        requests.append(request)
        next?.resume()
        next = nil
    }

    func waitForSend() async {
        if requests.isEmpty {
            await withCheckedContinuation { next = $0 }
        }
    }
}

private func makeRequest(_ provider: DraftProvider, sources: Bool = false,
                         words: Int = 100, locale: String = "en_US") throws -> PreparedEditorialRequest {
    var model = PrintModel()
    model.title = "Ambiguous title"
    model.notes = "Private model notes at /Users/fixture/private-part.stl"
    let attempt = PrintAttempt(modelID: model.id)
    var article = Article(attemptID: attempt.id, title: model.title)
    let id = UUID()
    article.story = StoryDocument(runs: [.text("Existing article", StoryStyle()), .image(id)])
    article.photos = [ArticlePhoto(id: id, caption: "private-photo-caption")]
    var source = ArticleSource()
    source.title = "Test source"
    source.excerpt = "Private synthetic excerpt"
    article.sources = [source]
    return try .draft(provider: provider, model: "synthetic", port: 11434, subject: model,
                      article: article, context: "a wall-mounted 3D print with visible layer lines. /Users/fixture/context-private.stl",
                      includeSources: sources, locale: Locale(identifier: locale),
                      targetWords: words, limits: .defaults, length: .defaults)
}

private func expectTextOnly(_ body: Data?) throws {
    let wire = String(decoding: try #require(body), as: UTF8.self)
    for token in ["private-photo-caption", "input_image", "image/jpeg", "inline_data", #""images""#, #""photo""#] {
        #expect(!wire.contains(token))
    }
}

private func ollama(_ request: URLRequest, result: String) throws -> (Int, Data) {
    switch request.url?.path {
    case "/api/status": return reply(#"{"cloud":{"disabled":true}}"#)
    case "/api/tags": return reply(#"{"models":[{"name":"synthetic"}]}"#)
    case "/api/show": return reply(#"{"capabilities":["completion"]}"#)
    case "/api/chat": return try response(.ollama, result: result)
    default: throw URLError(.badURL)
    }
}

private let fixtureDraft = #"{"title":"Valid synthetic draft","paragraphs":[{"text":"Synthetic article."}]}"#

private func reply(_ text: String) -> (Int, Data) { (200, Data(text.utf8)) }

private func response(_ provider: DraftProvider,
                      result: String = fixtureDraft) throws -> (Int, Data) {
    let fields: [String: Any]
    switch provider {
    case .ollama:
        fields = ["model": "synthetic", "done": true, "done_reason": "stop",
                  "message": ["role": "assistant", "content": result]]
    case .openAI, .grok:
        fields = ["status": "completed", "output": [
            ["type": "message", "role": "assistant", "content": [["type": "output_text", "text": result]]]
        ]]
    case .gemini:
        fields = ["candidates": [["finishReason": "STOP", "content": ["parts": [["text": result]]]]]]
    case .claude:
        fields = ["role": "assistant", "stop_reason": "end_turn", "content": [["type": "text", "text": result]]]
    default:
        fields = ["model": "synthetic", "choices": [["finish_reason": "stop",
                                                    "message": ["role": "assistant", "content": result]]]]
    }
    return (200, try JSONSerialization.data(withJSONObject: fields))
}
