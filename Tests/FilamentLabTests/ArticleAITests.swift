import Foundation
import ImageIO
import Testing
import FilamentLabCore
@testable import FilamentLabAI

struct ArticleAITests {
    @Test func textOnlyOmitsOriginalsAndPreservesSelectedPhotoID() async throws {
        let photo = StoryPhoto(id: UUID(), data: Data("private-picture.png".utf8), caption: "Original caption")
        let prepared = try makeRequest(.ollama, photos: [photo])
        #expect(prepared.images.isEmpty)
        #expect(prepared.input.contains("P1") && prepared.input.contains("Original caption"))
        #expect(!prepared.input.contains("private-picture.png"))
        #expect(!prepared.input.contains("/Users/") && !prepared.input.contains("private-part.stl"))
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            let path = request.url?.path
            switch path {
            case "/api/status": return reply(#"{"cloud":{"disabled":true}}"#)
            case "/api/tags": return reply(#"{"models":[{"name":"synthetic"}]}"#)
            case "/api/show": return reply(#"{"capabilities":["completion"]}"#)
            case "/api/chat":
                return try response(.ollama, result: #"{"title":"Test","blocks":[{"kind":"paragraph","text":"Synthetic text","photo":"","sources":[]},{"kind":"photo","text":"Unverified caption","photo":"P1","sources":[]}]}"#)
            default: throw URLError(.badURL)
            }
        })
        let result = try await service.generate(prepared.approved(sourcesConfirmed: false), key: nil)
        #expect(result.photos == [ArticlePhoto(id: photo.id, caption: "Original caption")])
        let paths = await recorder.requests.compactMap { $0.url?.path }
        #expect(paths == ["/api/status", "/api/tags", "/api/show", "/api/status", "/api/chat"])
        let body = try #require(await recorder.requests.last?.httpBody)
        let wire = String(decoding: body, as: UTF8.self)
        #expect(!wire.contains(#""images""#) && !wire.contains("private-picture.png"))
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
        #expect(suggested.title == "Valid synthetic draft")
        let body = try #require(await recorder.requests.last?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        if provider == .lmStudio { #expect(json["response_format"] != nil) }
        if provider == .unsloth { #expect(json["enable_tools"] as? Bool == false) }
        if provider == .strata { #expect(json["strata_mcp"] as? Bool == false) }
    }

    @Test(arguments: [DraftProvider.openAI, .grok, .gemini, .claude])
    func remoteContractsWithExplicitConsent(provider: DraftProvider) async throws {
        let vision = provider != .grok
        let photo = StoryPhoto(id: UUID(), data: try metadataPhoto(), caption: "Source caption")
        let prepared = try makeRequest(provider, photos: [photo], sources: true, vision: vision)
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
        let body = try #require(wire.httpBody)
        let bodyText = String(decoding: body, as: UTF8.self)
        #expect(!bodyText.contains("synthetic-key"))
        #expect(!bodyText.contains("private-part.stl") && !bodyText.contains("private-metadata"))
        if vision {
            let derived = try #require(prepared.images.first)
            let expected = derived.jpeg.base64EncodedString()
            let json = try JSONSerialization.jsonObject(with: body)
            #expect(sentImageData(json).contains(expected))
            #expect(!sentImageData(json).contains(photo.data.base64EncodedString()))
        } else {
            #expect(prepared.images.isEmpty)
            #expect(!bodyText.contains("image/jpeg"))
        }
    }

    @Test func localhostVisionUsesSameSanitizedDerivative() async throws {
        let original = try metadataPhoto()
        let prepared = try makeRequest(.ollama, photos: [StoryPhoto(id: UUID(), data: original)], vision: true)
        let derived = try #require(prepared.images.first)
        let recorder = Recorder()
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            await recorder.add(request)
            switch request.url?.path {
            case "/api/status": return reply(#"{"cloud":{"disabled":true}}"#)
            case "/api/tags": return reply(#"{"models":[{"name":"synthetic"}]}"#)
            case "/api/show": return reply(#"{"capabilities":["completion","vision"]}"#)
            case "/api/chat": return try response(.ollama)
            default: throw URLError(.badURL)
            }
        })
        let suggestion = try await service.generate(prepared.approved(sourcesConfirmed: false), key: nil)
        #expect(suggestion.photos.count == 1)
        let body = try #require(await recorder.requests.last?.httpBody)
        let fields = try JSONSerialization.jsonObject(with: body)
        #expect(sentImageData(fields).contains(derived.jpeg.base64EncodedString()))
        #expect(!sentImageData(fields).contains(original.base64EncodedString()))
    }

    @Test func imageReencodingRemovesMetadataAndAppliesOrientation() throws {
        let original = try metadataPhoto()
        let image = try SafeDraftImage.derive(id: "P1", original: original, limits: .defaults)
        #expect(original != image.jpeg)
        #expect(!String(decoding: image.jpeg, as: UTF8.self).contains("private-metadata"))
        let source = try #require(CGImageSourceCreateWithData(image.jpeg as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        #expect(properties[kCGImagePropertyPixelWidth as String] as? Int == 7)
        #expect(properties[kCGImagePropertyPixelHeight as String] as? Int == 9)
        for key in [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary] {
            #expect(properties[key as String] == nil)
        }
        #expect(throws: DraftAIError.unsafeImage) {
            try SafeDraftImage.derive(id: "P1", original: Data("bad image".utf8), limits: .defaults)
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
            try prepared.suggestion(from: #"{"title":"T","blocks":[{"kind":"paragraph","text":"Source claim","photo":"","sources":["S99"]}]}"#)
        }
        #expect(throws: DraftAIError.invalidDraft) {
            try prepared.suggestion(from: #"{"title":"T","blocks":[{"kind":"paragraph","text":"https://example.org","photo":"","sources":[]}]}"#)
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

private func makeRequest(_ provider: DraftProvider, photos: [StoryPhoto] = [], sources: Bool = false,
                         vision: Bool = false) throws -> PreparedDraft {
    var model = PrintModel()
    model.title = "Synthetic test"
    model.notes = "Draft notes at /Users/fixture/private-part.stl"
    let attempt = PrintAttempt(modelID: model.id)
    var article = Article(attemptID: attempt.id, title: model.title)
    if sources {
        var source = ArticleSource()
        source.title = "Test source"
        source.excerpt = "Private synthetic excerpt"
        article.sources = [source]
    }
    return try PreparedDraft.prepare(provider: provider, model: "synthetic", port: 11434,
                                     subject: model, attempt: attempt, article: article,
                                     selectedPhotos: photos, includeSources: sources, vision: vision,
                                     locale: Locale(identifier: "en_US"), limits: .defaults, imageLimits: .defaults)
}

private func metadataPhoto() throws -> Data {
    let source = try ImportFixtures.jpeg()
    func segment(_ type: UInt8, _ body: String) -> Data {
        let bytes = Data(body.utf8)
        return Data([0xff, type, 0, UInt8(bytes.count + 2)]) + bytes
    }
    let exif = segment(0xe1, "Exif\0\0private-metadata-exif")
    let xmp = segment(0xe1, "http://ns.adobe.com/xap/1.0/\0private-metadata-xmp")
    let iptc = segment(0xed, "Photoshop 3.0\0private-metadata-iptc")
    return Data(source.prefix(2)) + xmp + iptc + Data(source.dropFirst(2).dropLast(2)) + exif + Data(source.suffix(2))
}

private func sentImageData(_ value: Any) -> [String] {
    if let object = value as? [String: Any] { return object.values.flatMap(sentImageData) }
    if let array = value as? [Any] { return array.flatMap(sentImageData) }
    if let string = value as? String {
        return [string.replacingOccurrences(of: "data:image/jpeg;base64,", with: "")]
    }
    return []
}

private func reply(_ text: String) -> (Int, Data) { (200, Data(text.utf8)) }

private func response(_ provider: DraftProvider,
                      result: String = #"{"title":"Valid synthetic draft","blocks":[{"kind":"paragraph","text":"Synthetic article.","photo":"","sources":[]}]}"#) throws -> (Int, Data) {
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
