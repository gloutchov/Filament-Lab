import AppKit
import PDFKit
import Testing
import FilamentLabCore
import FilamentLabImport
import FilamentLabStorage
@testable import FilamentLabDocument

@MainActor
struct ArticleTests {
    @Test func articleAndPhotosSurviveReopenAndBackup() throws {
        let root = try ImportFixtures.temp()
        let other = try ImportFixtures.temp()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: other)
        }
        var model = PrintModel()
        model.title = "Synthetic fixture"
        let attempt = PrintAttempt(modelID: model.id)
        let photo = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: .defaults)
        let saved = try writeArticle(root: root, model: model, attempt: attempt, photo: photo)
        do {
            let reopened = try PrintStore(root: root, configuration: .defaults)
            #expect(try reopened.article(for: attempt.id) == saved)
            #expect(throws: ArticleError.staleRevision) {
                try reopened.saveArticle(saved, previousRevision: UUID())
            }
            #expect(throws: ArticleError.photoInArticle) {
                try reopened.save(model: model, attempt: attempt, photos: [])
            }
            let target = try PrintStore(root: other, configuration: .defaults)
            let preview = try target.prepareRestore(reopened.backup())
            try target.restore(preview)
            #expect(try target.article(for: attempt.id) == saved)
            #expect(try target.photos(for: attempt.id).first?.bytes == photo.bytes)
            let empty = Article(attemptID: attempt.id, title: "Different article")
            #expect(throws: ArticleError.staleRevision) {
                try target.saveArticle(empty, previousRevision: saved.revision)
            }
        }
    }

    private func writeArticle(root: URL, model: PrintModel, attempt: PrintAttempt, photo: PrintPhoto) throws -> Article {
        let store = try PrintStore(root: root, configuration: .defaults)
        try store.save(model: model, attempt: attempt, photos: [photo])
        var article = Article(attemptID: attempt.id, title: "Synthetic article")
        var style = StoryStyle()
        style.italic = true
        style.link = "https://example.org/reference"
        article.story = StoryDocument(runs: [.text("Test link\n", style), .image(photo.id)],
                                      imagePlacements: [photo.id: .right])
        article.photos = [ArticlePhoto(id: photo.id, caption: "Test caption")]
        return try store.saveArticle(article, previousRevision: nil)
    }

    @Test func nativeEditingRoundTripAndPDFContent() throws {
        _ = NSApplication.shared
        let photo = StoryPhoto(id: UUID(), data: try ImportFixtures.jpeg(), caption: "Synthetic caption")
        let locale = Locale(identifier: "en_US")
        var attempt = PrintAttempt(modelID: UUID())
        attempt.nozzleCelsius = 213
        var style = StoryStyle()
        style.bold = true
        style.link = "https://example.org/source"
        let story = StoryDocument(runs: [
            .text("Synthetic link", style),
            .text("\n" + String(repeating: "A synthetic paragraph for paginated export.\n", count: 72), StoryStyle()),
            .image(photo.id)
        ], imagePlacements: [photo.id: .right])
        let title = String(repeating: "Long synthetic title ", count: 18)
        let draft = ArticleCanvasDraft(title: title, date: nil, story: story, images: [photo],
                                       sheet: .make(from: attempt, locale: locale))
        let rich = StoryPresentation.render(draft, limits: .defaults)
        let roundTrip = StoryPresentation.read(rich)
        #expect(roundTrip.story == story)
        #expect(roundTrip.images.first?.caption == photo.caption)
        let controller = StoryTextController(limits: .defaults)
        let scroll = controller.makeView(draft: draft, editable: true, label: "Synthetic test")
        #expect(scroll.documentView is NSTextView)
        #expect(throws: ArticleError.invalidLink) {
            try controller.setLink("file:///tmp/private", in: NSRange(location: 0, length: 1))
        }
        let pdf = try StoryPrintDocument.pdf(for: draft, limits: .defaults, locale: locale)
        let rendered = try #require(PDFDocument(data: pdf))
        let string = try #require(rendered.string)
        #expect(rendered.pageCount >= 2)
        #expect(string.contains("Synthetic caption"))
        #expect(string.contains("Technical sheet"))
        #expect(string.contains("213 °C"))
        #expect(string.contains("Synthetic link"))
        #expect(rendered.page(at: 0)?.annotations.contains { $0.url?.host == "example.org" } == true)
        attempt.nozzleCelsius = 215
        let corrected = StorySheet.make(from: attempt, locale: locale)
        #expect(corrected.lines.contains { $0.label == "Nozzle" && $0.value.contains("215 °C") })
    }

    @Test func sheetUsesConfirmedReportsAndKeepsCorrectionsSeparate() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: .defaults)
        let fixture = try ImportFixtures.prepared(ImportFixtures.cura(), name: "private-name.gcode",
                                                  root: root, staging: store.importStaging)
        var draft = AttachmentDraft(fixture)
        draft.attachment.confirmed = true
        let observation = try #require(draft.attachment.report.observations.firstIndex {
            $0.field == .nozzle && $0.value == "195"
        })
        draft.attachment.report.observations[observation].correction = "198"
        var model = PrintModel()
        model.title = "Fixture"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.nozzleCelsius = 205
        try store.save(model: model, attempt: attempt, photos: [], attachments: [draft])
        let stored = try #require(store.contents().attempts.first)
        let sheet = StorySheet.make(from: stored, locale: Locale(identifier: "it_IT"))
        let nozzles = sheet.lines.filter { $0.label == "Ugello" }
        #expect(nozzles.contains { $0.value == "205 °C · inserito" })
        #expect(nozzles.contains { $0.value.contains("195") && $0.value.contains("correzione 198") })
        #expect(sheet.lines.contains { $0.label == "Durata" && $0.value.contains("stima") })
        #expect(sheet.lines.allSatisfy { !$0.value.contains("private-name") })
    }

    @Test func proofreadingPreservesFormattingPhotosAndUnselectedText() throws {
        _ = NSApplication.shared
        let photo = StoryPhoto(id: UUID(), data: try ImportFixtures.jpeg(), caption: "Protected caption")
        var bold = StoryStyle()
        bold.bold = true
        var link = StoryStyle()
        link.link = "https://example.org"
        let story = StoryDocument(runs: [
            .text("Prima frase sbagliate.", bold),
            .text(" Un link ", link),
            .image(photo.id),
            .text("\nSeconda frasi.", StoryStyle())
        ], imagePlacements: [photo.id: .right])
        let draft = ArticleCanvasDraft(title: "Test", date: nil, story: story, images: [photo], sheet: .empty)
        let controller = StoryTextController(limits: .defaults)
        let scroll = controller.makeView(draft: draft, editable: true, label: "Test")
        let view = try #require(scroll.documentView as? NSTextView)
        let all = try #require(controller.correction(selectedOnly: false))
        #expect(all.fragments == ["Prima frase sbagliate.", "Seconda frasi."])
        view.setSelectedRange((view.string as NSString).range(of: "frase sbagliate"))
        let selection = try #require(controller.correction(selectedOnly: true))
        #expect(selection.fragments == ["frase sbagliate"])
        try controller.applyCorrection(["frase sbagliata"], to: selection)
        #expect(throws: ArticleError.staleRevision) {
            try controller.applyCorrection(["Prima frase.", "Seconda frase."], to: all)
        }
        let current = try #require(controller.correction(selectedOnly: false))
        try controller.applyCorrection(["Prima frase sbagliata.", "Seconda frase."], to: current)
        let edited = StoryPresentation.read(try #require(view.textStorage))
        #expect(edited.story.runs == [
            .text("Prima frase sbagliata.", bold), .text(" Un link ", link),
            .image(photo.id), .text("\nSeconda frase.", StoryStyle())
        ])
        #expect(edited.story.placement(of: photo.id) == .right)
        #expect(edited.images.first?.caption == photo.caption)
    }

    @Test func generatingNewProseKeepsPlacedPhotos() {
        let photo = UUID()
        let original = StoryDocument(runs: [.text("Old", StoryStyle()), .image(photo)],
                                     imagePlacements: [photo: .left])
        let regenerated = original.replacingProse(with: StoryDocument(runs: [.text("New", StoryStyle())]))
        #expect(regenerated.runs == [.text("New", StoryStyle()), .text("\n\n", StoryStyle()), .image(photo)])
        #expect(regenerated.placement(of: photo) == .left)
    }

    @Test func invalidPhotoOwnershipAndLinkRejected() throws {
        var article = Article(attemptID: UUID(), title: "Synthetic article")
        let id = UUID()
        article.story = StoryDocument(runs: [.image(id)])
        article.photos = [ArticlePhoto(id: id)]
        #expect(throws: ArticleError.invalidStory) {
            try article.validate(attemptPhotoIDs: [], limits: .defaults)
        }
        var style = StoryStyle()
        style.link = "https://example.org@somewhere.invalid"
        article.story = StoryDocument(runs: [.text("Misleading", style)])
        article.photos = []
        #expect(throws: ArticleError.invalidLink) {
            try article.validate(attemptPhotoIDs: [], limits: .defaults)
        }
    }
}
