import Foundation
import Testing
import FilamentLabCore
@testable import FilamentLabAI
@testable import FilamentLabStorage

@MainActor
struct TechnicalWikiTests {
    private let limits = Configuration.defaults.wikiLimits

    @Test func revisionsSearchAndBackupAreBoundToTheAttempt() throws {
        let root = try ImportFixtures.temp()
        let restoreRoot = try ImportFixtures.temp()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: restoreRoot)
        }
        let store = try PrintStore(root: root, configuration: .defaults)
        let (model, attempts) = Self.fixture()
        for attempt in attempts { try store.save(model: model, attempt: attempt, photos: []) }
        try store.saveComparisonNote(.init(modelID: model.id, attemptIDs: Array(attempts.prefix(2).map(\.id)),
                                           text: "Compare the measured and estimated durations."))
        let sources = try store.technicalSources(for: model.id)
        let initial = try store.ingestTechnicalSources(modelID: model.id, selected: Set(sources.map(\.reference)))
        #expect(initial.sources.count == 3 && initial.events.count == 1)
        let duplicate = try store.ingestTechnicalSources(modelID: model.id, selected: Set(sources.map(\.reference)))
        #expect(initial == duplicate)
        let current = Dictionary(uniqueKeysWithValues: sources.map { ($0.record.attemptID, $0) })
        let result = try WikiSearch.search("Quali durate sono riportate nei tentativi?", sources: sources, limits: limits)
        #expect(Set(result.hits.map(\.fact.basis)) == [.measured, .estimate])
        #expect(result.differingTopics == [.duration])
        #expect(result.hits.allSatisfy { $0.fact.unit == "min" })
        #expect(try WikiSearch.search("Humidity?", sources: sources, limits: limits).hits.isEmpty)
        let comparison = try WikiSearch.search("confronto", sources: sources, limits: limits)
        #expect(comparison.references.count == 2)

        var wiki = initial
        try wiki.save(.init(title: "Durata", body: "Controllare la stima.", sources: result.references))
        wiki.record(.query, sources: result.references)
        try store.saveTechnicalWiki(wiki, replacing: initial.events.last?.id)
        #expect(throws: ArchiveError.invalidEntry) {
            try store.saveTechnicalWiki(initial, replacing: initial.events.last?.id)
        }
        var revised = attempts[0]
        revised.durationMinutes = 44
        try store.save(model: model, attempt: revised, photos: [])
        let previous = try #require(current[revised.id])
        #expect(throws: ArchiveError.invalidEntry) {
            try store.ingestTechnicalSources(modelID: model.id, selected: [previous.reference])
        }
        let live = try store.technicalSources(for: model.id)
        let revisedSource = try #require(live.first { $0.record.attemptID == revised.id })
        #expect(WikiSourceStatus(source: previous, current: revisedSource) == .changed)
        #expect(previous.revision != revisedSource.revision)
        wiki = try store.ingestTechnicalSources(modelID: model.id, selected: [revisedSource.reference])
        #expect(wiki.sources.contains(previous) && wiki.sources.contains(revisedSource))
        #expect(wiki.notes.first?.sources.contains(previous.reference) == true)
        let revisedResult = try WikiSearch.search("duration", sources: live, limits: limits)
        #expect(!revisedResult.references.contains(previous.reference))
        #expect(revisedResult.references.contains(revisedSource.reference))

        try store.archive(attempts[1], archived: true)
        let archived = try store.technicalSources(for: model.id).first { $0.record.attemptID == attempts[1].id }
        let originalEstimate = try #require(current[attempts[1].id])
        #expect(WikiSourceStatus(source: originalEstimate, current: archived) == .archived)
        let deletion = try store.prepareAttemptDeletion(attempts[1].id)
        #expect(deletion.hasTechnicalSource)
        try store.deleteAttempt(deletion)
        #expect(try store.technicalSources(for: model.id).allSatisfy { $0.record.attemptID != attempts[1].id })
        #expect(try store.technicalWiki(for: model.id).sources.contains(originalEstimate))
        #expect(WikiSourceStatus(source: originalEstimate, current: nil) == .removed)

        let target = try PrintStore(root: restoreRoot, configuration: .defaults)
        #expect(try target.technicalWiki(for: model.id).sources.isEmpty)
        let preview = try target.prepareRestore(store.backup())
        #expect(preview.technicalWikis == 1)
        try target.restore(preview)
        #expect(try target.technicalWiki(for: model.id) == wiki)
        let modelDeletion = try target.prepareModelDeletion(model.id)
        #expect(modelDeletion.hasTechnicalWiki)
        try target.deleteModel(modelDeletion)
        #expect(try target.technicalWiki(for: model.id).sources.isEmpty)
    }

    @Test func chatSearchesExistingAttemptsBeforeAnySourcesAreIntegrated() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: .defaults)
        let (model, attempts) = Self.fixture()
        for attempt in attempts { try store.save(model: model, attempt: attempt, photos: []) }
        #expect(try store.technicalWiki(for: model.id).sources.isEmpty)
        let active = try store.technicalSources(for: model.id)
        let duration = try WikiSearch.search("Quanto ci ha messo?", sources: active, limits: limits)
        #expect(duration.hasActiveEvidence)
        #expect(Set(duration.hits.map(\.fact.basis)) == [.measured, .estimate])
        #expect(duration.requestedTopics == [.duration])
        let specific = try WikiSearch.search("How long did Printer B take?", sources: active, limits: limits)
        #expect(specific.references.map(\.attemptID) == [attempts[1].id])
        #expect(specific.hits.map(\.fact.value) == ["30.0"])
        let overview = try WikiSearch.search("Riassumi i tentativi", sources: active, limits: limits)
        #expect(Set(overview.hits.map { $0.source.record.attemptID }) == Set(attempts.map(\.id)))
        #expect(overview.hits.contains { $0.fact.topic == .observation })
        let outcomes = try WikiSearch.search("Come è andata?", sources: active, limits: limits)
        #expect(outcomes.hits.contains { $0.fact.topic == .outcome })
        let missing = try WikiSearch.search("Humidity on Printer B?", sources: active, limits: limits)
        #expect(missing.hasActiveEvidence && missing.hits.isEmpty)
        let empty = try WikiSearch.search("Duration?", sources: [], limits: limits)
        #expect(!empty.hasActiveEvidence && empty.hits.isEmpty)

        try store.archive(attempts[1], archived: true)
        let afterArchive = try store.technicalSources(for: model.id)
        let filtered = try WikiSearch.search("Quanto ci ha messo?", sources: afterArchive, limits: limits)
        #expect(filtered.references.map(\.attemptID) == [attempts[0].id])
        #expect(try store.technicalWiki(for: model.id).sources.isEmpty)
    }

    @Test func invalidLinksAndContextLimitsAreEnforced() throws {
        let (model, attempts) = Self.fixture()
        let first = try WikiSource(model: model, attempt: attempts[0], comparison: nil)
        let second = try WikiSource(model: model, attempt: attempts[1], comparison: nil)
        var journal = TechnicalWiki(modelID: model.id)
        journal.ingest([first])
        try journal.save(.init(title: "A note", body: "External reference", sources: [second.reference]))
        #expect(throws: ArchiveError.invalidEntry) { try journal.validate(limits: limits) }

        let limit = try JSONDecoder().decode(WikiLimits.self, from: Data("""
        {"revisions":10,"factsPerSource":100,"notes":10,"events":100,"questionBytes":120,
         "contextBytes":1000,"candidateFacts":3,"journalBytes":1000000}
        """.utf8))
        var attempt = attempts[0]
        attempt.notes = String(repeating: "bridging ", count: 800)
        let long = try WikiSource(model: model, attempt: attempt, comparison: nil)
        #expect(throws: ArchiveError.invalidEntry) {
            _ = try WikiSearch.search(String(repeating: "a", count: 121), sources: [long], limits: limit)
        }
        let found = try WikiSearch.search("bridging", sources: [long], limits: limit)
        #expect(found.hits.count == 1)
        #expect(throws: WikiAssistantError.emptyEvidence) {
            _ = try WikiAIRequest(question: "bridging", result: found, limits: limit, italian: false)
        }
    }

    @Test func loopbackChatAcceptsOnlyKnownCitationsAndHonorsCancellation() async throws {
        let (model, attempts) = Self.fixture()
        let sources = try attempts.map { try WikiSource(model: model, attempt: $0, comparison: nil) }
        let result = try WikiSearch.search("duration", sources: sources, limits: limits)
        let request = try WikiAIRequest(question: "duration", result: result, limits: limits, italian: false)
        #expect(request.input.contains(#""requestedFields":["duration"]"#))
        #expect(!request.input.contains(attempts[0].id.uuidString))
        #expect(throws: WikiAssistantError.invalidSelection) { _ = try request.resolve(#"{"sources":["invented"]}"#) }
        #expect(throws: WikiAssistantError.invalidSelection) { _ = try request.resolve(#"{"sources":["F1","F1"]}"#) }
        #expect(throws: WikiAssistantError.invalidSelection) { _ = try request.resolve(#"{"sources":["F1"],"claim":"invented"}"#) }
        #expect(try request.resolve(#"{"sources":[]}"#).isEmpty)
        let service = DraftService(limits: .defaults, transport: .simulated { request in
            #expect(request.url?.host == "127.0.0.1")
            let response = switch request.url?.path {
            case "/api/status": #"{"cloud":{"disabled":true}}"#
            case "/api/tags": #"{"models":[{"name":"local:fixture"}]}"#
            case "/api/show": #"{"capabilities":["completion"]}"#
            case "/api/chat": #"{"model":"local:fixture","done":true,"done_reason":"stop","message":{"role":"assistant","content":"{\"sources\":[\"F1\"]}"}}"#
            default: ""
            }
            return (200, Data(response.utf8))
        })
        let found = try await service.selectWikiEvidence(request, provider: .ollama, port: 11434,
                                                         model: "local:fixture", key: nil)
        #expect(found == Array(request.hits.prefix(1)))
        await #expect(throws: WikiAssistantError.notLocal) {
            _ = try await service.selectWikiEvidence(request, provider: .openAI, port: 11434, model: "synthetic", key: nil)
        }
        let unavailable = DraftService(limits: .defaults, transport: .simulated { _ in
            throw URLError(.cannotConnectToHost)
        })
        await #expect(throws: LocalAIError.unavailable) {
            _ = try await unavailable.selectWikiEvidence(request, provider: .ollama, port: 11434, model: "local:fixture", key: nil)
        }
        let canceled = Task {
            try await Task.sleep(for: .seconds(10))
            return try await service.selectWikiEvidence(request, provider: .ollama, port: 11434, model: "local:fixture", key: nil)
        }
        canceled.cancel()
        await #expect(throws: CancellationError.self) { _ = try await canceled.value }
    }

    static func fixture() -> (PrintModel, [PrintAttempt]) {
        var model = PrintModel()
        model.title = "Supporto da banco"
        var measured = PrintAttempt(modelID: model.id)
        measured.printer = "Printer A"
        measured.material = "PLA"
        measured.outcome = .succeeded
        measured.date = Date(timeIntervalSince1970: 1_798_300_000)
        measured.durationMinutes = 42
        measured.durationBasis = .measured
        measured.notes = "La stampa è riuscita con il piatto pulito."
        var estimated = PrintAttempt(modelID: model.id)
        estimated.printer = "Printer B"
        estimated.material = "PLA"
        estimated.date = Date(timeIntervalSince1970: 1_798_201_000)
        estimated.outcome = .failed
        estimated.durationMinutes = 30
        estimated.durationBasis = .estimated
        estimated.notes = "Il bordo si è sollevato durante la prova."
        var incomplete = PrintAttempt(modelID: model.id)
        incomplete.printer = "Printer C"
        incomplete.outcome = .partial
        return (model, [measured, estimated, incomplete])
    }
}
