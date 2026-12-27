import AppKit
import PDFKit
import Testing
import FilamentLabCore
import FilamentLabImport
@testable import FilamentLabStorage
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
        let created = try #require(saved.createdAt)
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
            var revision = saved
            revision.title = "Updated after creation"
            revision.createdAt = created.addingTimeInterval(100)
            let edited = try reopened.saveArticle(revision, previousRevision: saved.revision)
            #expect(edited.createdAt == created)
            #expect(try reopened.article(for: attempt.id)?.createdAt == created)
            let empty = Article(attemptID: attempt.id, title: "Different article")
            #expect(throws: ArticleError.staleRevision) {
                try target.saveArticle(empty, previousRevision: saved.revision)
            }
        }
    }

    @Test func legacyArticleKeepsUnknownCreationDateWhenEdited() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: .defaults)
        var model = PrintModel()
        model.title = "Legacy fixture"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.date = Date(timeIntervalSince1970: 1_700_000_000)
        try store.save(model: model, attempt: attempt, photos: [])
        let original = Article(attemptID: attempt.id, title: "Legacy article")
        let bytes = try PropertyListEncoder().encode(original)
        let decoded = try PropertyListDecoder().decode(Article.self, from: bytes)
        try store.restoreArticles([decoded])
        let restored = try store.article(for: attempt.id)
        var draft = try #require(restored)
        #expect(draft.createdAt == nil)
        draft.title = "Updated legacy article"
        #expect(try store.saveArticle(draft, previousRevision: decoded.revision).createdAt == nil)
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
        attempt.printer = "Synthetic private printer"
        attempt.date = Date(timeIntervalSince1970: 1_700_000_000)
        var style = StoryStyle()
        style.bold = true
        style.link = "https://example.org/source"
        let story = StoryDocument(runs: [
            .text("Synthetic link", style),
            .text("\n" + String(repeating: "A synthetic paragraph for paginated export.\n", count: 72), StoryStyle()),
            .image(photo.id)
        ], imagePlacements: [photo.id: .right])
        let title = String(repeating: "Long synthetic title ", count: 18)
        let draft = ArticleCanvasDraft(title: title, story: story, images: [photo])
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
        #expect(!string.contains("Technical sheet"))
        #expect(!string.contains("213 °C"))
        #expect(!string.contains("Synthetic private printer"))
        #expect(!string.contains("2023"))
        #expect(string.contains("Synthetic link"))
        #expect(rendered.page(at: 0)?.annotations.contains { $0.url?.host == "example.org" } == true)
        attempt.nozzleCelsius = 215
        let catalog = PrintDataCatalog(attempt: attempt, locale: locale)
        var selection = PrintDataSelection()
        selection.enabled = true
        #expect(catalog.sheet(for: selection) == nil)
        selection.selected = [.measurement(.nozzle)]
        let selected = try #require(catalog.sheet(for: selection))
        let explicit = try StoryPrintDocument.pdf(for: draft, sheet: selected, limits: .defaults, locale: locale)
        let explicitText = try #require(PDFDocument(data: explicit)?.string)
        #expect(explicitText.contains("Technical sheet") && explicitText.contains("215 °C"))
        #expect(explicitText.contains("Synthetic caption") && explicitText.contains("Synthetic link"))
        #expect(!explicitText.contains("Synthetic private printer"))
        #expect(!explicitText.contains("2023"))
        selection.enabled = false
        #expect(catalog.sheet(for: selection) == nil)
    }

    @Test(arguments: [StoryImagePlacement.left, .right])
    func pdfKeepsTextBesideFloatingPhotosAcrossPageBreaks(placement: StoryImagePlacement) throws {
        _ = NSApplication.shared
        let photo = StoryPhoto(id: UUID(), data: try ImportFixtures.jpeg(), caption: "Synthetic side caption")
        let adjacent = "Text beside the photograph."
        let story = StoryDocument(runs: [
            .text(String(repeating: "Paragraph before the photo.\n", count: 32), StoryStyle()),
            .image(photo.id),
            .text("\n" + adjacent + " " + String(repeating: "The story continues beside the image. ", count: 25), StoryStyle())
        ], imagePlacements: [photo.id: placement])
        let draft = ArticleCanvasDraft(title: "Floating photo", story: story, images: [photo])
        let pdf = try StoryPrintDocument.pdf(for: draft, limits: .defaults, locale: .init(identifier: "en_US"))
        let document = try #require(PDFDocument(data: pdf))
        #expect(document.pageCount >= 2)
        let caption = try #require(document.findString(photo.caption, withOptions: []).first)
        let body = try #require(document.findString(adjacent, withOptions: []).first)
        let page = try #require(caption.pages.first)
        #expect(body.pages.first == page)
        let captionBounds = caption.bounds(for: page)
        let bodyBounds = body.bounds(for: page)
        #expect(bodyBounds.minY > captionBounds.maxY)
        #expect(bodyBounds.minY - captionBounds.maxY < 200)
        switch placement {
        case .left: #expect(captionBounds.maxX < bodyBounds.minX)
        case .right: #expect(bodyBounds.maxX < captionBounds.minX)
        case .block: Issue.record("Expected floating placement")
        }
    }

    @Test func sheetUsesOnlyFormParametersAndLabelsImportedEstimates() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: .defaults)
        let fixture = try ImportFixtures.prepared(ImportFixtures.cura(), name: "private-name.gcode",
                                                  root: root, staging: store.importStaging)
        var draft = AttachmentDraft(fixture)
        draft.attachment.confirmed = true
        var model = PrintModel()
        model.title = "Fixture"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.nozzleCelsius = 205
        var parameters = PrintParameterDraft(attempt: attempt, locale: Locale(identifier: "it_IT"))
        parameters.updateAttachments(before: [], after: [draft.attachment])
        try parameters.save(into: &attempt)
        try store.save(model: model, attempt: attempt, photos: [], attachments: [draft])
        let stored = try #require(store.contents().attempts.first)
        let catalog = PrintDataCatalog(attempt: stored, locale: Locale(identifier: "it_IT"))
        var selection = PrintDataSelection()
        selection.enabled = true
        selection.selected = Set(catalog.visibleRows(for: selection).map(\.id))
        let sheet = try #require(catalog.sheet(for: selection))
        let nozzles = sheet.lines.filter { $0.label == "Ugello" }
        #expect(nozzles.map(\.value) == ["205 °C · inserito"])
        #expect(sheet.lines.contains { $0.label == "Durata" && $0.value.contains("2 min") && $0.value.contains("stima") })
        #expect(sheet.lines.allSatisfy { !$0.value.contains("private-name") })
        let backup = try store.prepareRestore(store.backup())
        #expect(backup.attempts == 1)
    }

    @Test func printDataFiltersEmptyFieldsAndNeverIncludesOtherAttemptMetadata() throws {
        var attempt = PrintAttempt(modelID: UUID())
        attempt.nozzleCelsius = 205
        attempt.printer = "Private name"
        attempt.material = "PLA"
        attempt.date = Date(timeIntervalSince1970: 1_700_000_000)
        let reading = MetadataObservation(.nozzle, "195", unit: "°C", kind: .setpoint, source: "fixture")
        var attachment = PrintAttachment(name: "synthetic.gcode", digest: String(repeating: "a", count: 64),
                                         byteCount: 1, report: ImportReport(.gcode, reader: "Fixture", observations: [reading]))
        attachment.confirmed = true
        attempt.attachments = [attachment]
        let catalog = PrintDataCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
        var selection = PrintDataSelection()
        selection.enabled = true
        selection.selected = [.measurement(.nozzle), .supports]
        #expect(catalog.visibleRows(for: selection).map(\.id) == [.measurement(.nozzle)])
        #expect(catalog.sheet(for: selection)?.lines.map(\.value) == ["205 °C · entered"])
        selection.includeEmpty = true
        #expect(catalog.visibleRows(for: selection).count == 9)
        let selected = try #require(catalog.sheet(for: selection))
        #expect(selected.lines.map(\.label) == ["Nozzle", "Supports"])
        #expect(selected.lines.map(\.value) == ["205 °C · entered", "—"])
        selection.selected = [.supports]
        selection.includeEmpty = false
        #expect(catalog.sheet(for: selection) == nil)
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
        let draft = ArticleCanvasDraft(title: "Test", story: story, images: [photo])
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
