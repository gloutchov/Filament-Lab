import Foundation
import Testing
@testable import FilamentLabAI
import FilamentLabCore
import FilamentLabPublishing
import FilamentLabStorage

@MainActor
@Suite("Print memory and private tags")
struct MemoryTests {
    @Test func linkedTextImagesAndFormattingSurviveRemovingPrivateTags() throws {
        var bold = StoryStyle()
        bold.bold = true
        var link = StoryStyle()
        link.link = "https://example.org/#section"
        let image = UUID()
        let story = StoryDocument(runs: [
            .text("Primo #an", .init()), .text("còra", bold),
            .text(" seguito da #ANCÒRA e C#.", .init()),
            .text(" #section", link), .image(image), .text("#prova #3D", .init()),
        ], imagePlacements: [image: .left])
        #expect(story.manualTags == ["ancòra", "prova", "3D"])
        #expect(story.withoutTags.plainText == "Primo  seguito da  e C#. #section ")
        #expect(story.withoutTags.placement(of: image) == .left)
        #expect(story.withoutTags.runs.contains(.text(" #section", link)))
        #expect(ArticleTags.normalized(["#Prova", "prova", "due parole", "Pezzi-di-ricambio"]) ==
                ["Prova", "Pezzi-di-ricambio"])
    }

    @Test func archiveAndBackupIncludeArticleTagsAndImportedReadingsInLiveMemory() throws {
        let root = try ImportFixtures.temp()
        let target = try ImportFixtures.temp()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: target)
        }
        let store = try PrintStore(root: root, configuration: .defaults)
        var model = PrintModel()
        model.title = "Modello Alfa"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.material = "PETG"
        attempt.filamentMaker = "DemoMaker"
        attempt.durationMinutes = 42
        try store.save(model: model, attempt: attempt, photos: [])
        var article = Article(attemptID: attempt.id, title: "Giunzione")
        article.story = .init(runs: [.text("Ho scelto la giunzione per il fermo della guida.", .init())])
        let oldBytes = try PropertyListEncoder().encode(article)
        #expect(try PropertyListDecoder().decode(Article.self, from: oldBytes).tags.isEmpty)
        article.generatedTags = ["giunzione"]
        let saved = try store.saveArticle(article, previousRevision: nil)
        let before = try #require(store.memorySources().first)
        #expect(before.record.facts.contains { $0.topic == .tag && $0.value == "giunzione" })
        #expect(before.record.facts.contains { $0.topic == .article && $0.value.contains("fermo") })
        #expect(before.record.facts.contains { $0.topic == .maker && $0.value == "DemoMaker" })
        let reopened = try PrintStore(root: target, configuration: .defaults)
        try reopened.restore(reopened.prepareRestore(store.backup()))
        #expect(try reopened.memorySources() == [before])
        var edited = saved
        edited.story = .init(runs: [.text("Nuovo motivo. #riparazione", .init())])
        _ = try store.saveArticle(edited, previousRevision: saved.revision)
        let after = try #require(store.memorySources().first)
        #expect(after.revision != before.revision)
        #expect(after.record.facts.filter { $0.topic == .tag }.map(\.value) == ["riparazione"])

        var reading = MetadataObservation(.supportType, "tree", kind: .profile, scope: "Piatto 2", source: "demo")
        reading.correction = "organic"
        attempt.attachments = [.init(name: "demo.3mf", digest: String(repeating: "a", count: 64), byteCount: 1,
                                     report: .init(.threeMF, reader: "Fixture", observations: [reading]))]
        let imported = try WikiSource(model: model, attempt: attempt, comparison: nil, includeMemory: true)
        let fact = try #require(imported.record.facts.first { $0.fieldName == "supportType" })
        #expect(fact.value == "organic")
        #expect(fact.origin?.scope == "Piatto 2")
        #expect(fact.origin?.corrected == true)
    }

    @Test func mapFocusAndChatScopeShareCorrelations() throws {
        func source(_ title: String, _ tag: String, _ basis: RecordedQuantityBasis) throws -> WikiSource {
            var model = PrintModel()
            model.title = title
            var attempt = PrintAttempt(modelID: model.id)
            attempt.durationMinutes = 42
            attempt.durationBasis = basis
            var post = Article(attemptID: attempt.id, title: title)
            post.story = .init(runs: [.text("Numero di serie del reperto #\(tag).", .init())])
            return try WikiSource(model: model, attempt: attempt, comparison: nil, article: post, includeMemory: true)
        }
        let first = try source("Alfa", "Dima", .measured)
        let second = try source("Beta", "dima", .estimated)
        var model = PrintModel()
        model.title = "Gamma"
        let third = try WikiSource(model: model, attempt: PrintAttempt(modelID: model.id), comparison: nil)
        let full = MemoryGraph(sources: [first, second, third])
        let focused = MemoryGraph(sources: full.sources, modelID: first.record.modelID)
        #expect(full.points.filter { $0.kind == .model }.count == 3)
        #expect(focused.points.filter { $0.kind == .model }.count == 1)
        let shared = try #require(focused.points.first { $0.kind == .tag })
        #expect(shared.prints == [first, second])
        #expect(focused.points.contains { $0.kind == .term && $0.label == "reperto" })
        #expect(full.points.filter { $0.fact?.topic == .duration }.count == 2)
        #expect(full.filterRelated(to: [first.record.attemptID]) == [first, second])
    }

    @Test func memoryModelWritesAnAnswerAndRejectsUnknownCitationsAndRemoteProviders() async throws {
        var model = PrintModel()
        model.title = "Ripiano"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.durationMinutes = 42
        attempt.durationBasis = .measured
        let live = try WikiSource(model: model, attempt: attempt, comparison: nil, includeMemory: true)
        let result = try WikiSearch.search("Quanto ci ha messo?", sources: [live], limits: .defaults, memory: true)
        let request = try MemoryQuestion(question: "Quanto ci ha messo?", history: [], result: result,
                                         limits: .defaults, italian: true)
        let id = try #require(request.hits.first?.id)
        let reply = #"{"answer":"Il ripiano ha richiesto 42 minuti misurati.","sources":["\#(id)"]}"#
        let answer = try request.resolve(reply)
        #expect(answer.text.contains("42 minuti misurati"))
        #expect(answer.hits.map(\.source.reference) == [live.reference])
        #expect(throws: MemoryAIError.invalidResponse) {
            try request.resolve(#"{"answer":"Inventata","sources":["F99"]}"#)
        }
        #expect(try request.resolve(#"{"answer":"Inventata","sources":[]}"#).text.isEmpty)
        let service = DraftService(limits: .defaults, transport: .simulated { _ in
            Issue.record("A cloud request must never reach the transport")
            throw MemoryAIError.notLocal
        })
        await #expect(throws: MemoryAIError.notLocal) {
            try await service.answerMemory(request, provider: .openAI, port: 0, model: "test", key: nil)
        }
        let article = Article(attemptID: attempt.id, title: "Ripiano")
        let tags = try ArticleTagRequest(article: article, contextBytes: 8_000, italian: true)
        #expect(try tags.resolve(##"{"tags":["Dima","#dima","due parole","guida"]}"##) == ["Dima", "guida"])
        await #expect(throws: MemoryAIError.notLocal) {
            try await service.suggestTags(tags, provider: .openAI, port: 0, model: "test", key: nil)
        }
    }

    @Test func previousAttemptsAreLinkedFromTheNewestAndNeitherPagePublishesTags() async throws {
        let modelID = UUID()
        func post(_ title: String, _ time: TimeInterval, _ tag: String) -> BlogPost {
            var attempt = PrintAttempt(modelID: modelID)
            attempt.date = Date(timeIntervalSince1970: time)
            var article = Article(attemptID: attempt.id, title: title)
            article.story = .init(runs: [.text("Racconto pubblico. #\(tag)", .init())])
            article.generatedTags = ["interno"]
            return BlogPost(article: article, attempt: attempt)
        }
        let first = post("Tentativo vecchio", 10, "riservato")
        let latest = post("Tentativo più recente", 100, "privato")
        let prior = BlogInput(post: first, catalog: .init(attempt: first.attempt, locale: .current),
                              selection: .init(), showOnHome: false) { _ in throw BlogError.photo }
        let head = BlogInput(post: latest, catalog: .init(attempt: latest.attempt, locale: .current),
                             selection: .init(), previousAttempts: [first.id]) { _ in throw BlogError.photo }
        let edition = try await BlogRenderer.render([prior, head], italian: true, limits: Configuration.defaults.blogLimits)
        let homepage = try String(decoding: edition.contents(of: "index.html"), as: UTF8.self)
        let newest = try String(decoding: edition.contents(of: "post-1.html"), as: UTF8.self)
        let previous = try String(decoding: edition.contents(of: "post-2.html"), as: UTF8.self)
        #expect(!homepage.contains("Tentativo vecchio"))
        #expect(newest.contains(#"href="post-2.html">Tentativo vecchio"#))
        #expect(previous.contains("Racconto pubblico."))
        for page in [homepage, newest, previous] {
            #expect(!page.contains("#privato"))
            #expect(!page.contains("#riservato"))
            #expect(!page.contains("#interno"))
        }
    }
}
