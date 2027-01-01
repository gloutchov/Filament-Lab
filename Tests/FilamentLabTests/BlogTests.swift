import Foundation
import CoreGraphics
import Darwin
import ImageIO
import UniformTypeIdentifiers
import Testing
import FilamentLabCore
import FilamentLabStorage
@testable import FilamentLabPublishing

@Suite("Public blog editions")
struct BlogTests {
    @Test func rendersSelectedContentWithDerivativesAndAStableManifest() async throws {
        var attempt = PrintAttempt(modelID: UUID())
        attempt.nozzleCelsius = 205
        attempt.cost = 71
        attempt.notes = "PRIVATE-ATTEMPT-NOTES"
        let selected = UUID()
        let second = UUID()
        var article = Article(attemptID: attempt.id, title: "Test bracket & jig")
        var invalidLink = StoryStyle()
        invalidLink.link = "javascript:alert(123)"
        var validLink = StoryStyle()
        validLink.link = "https://example.com/printing?layer=1&mode=2"
        article.story = StoryDocument(runs: [
            .text("<script>alert(456)</script>", invalidLink),
            .text("Example", validLink),
            .note(.init(text: "PRIVATE-INLINE-NOTE")),
            .image(selected), .image(second)
        ], imagePlacements: [selected: .left])
        article.photos = [.init(id: selected, caption: "Retained caption"),
                          .init(id: second, caption: "Second included caption")]
        var source = ArticleSource()
        source.title = "PRIVATE-SOURCE-TITLE"
        article.sources = [source]
        let bytes = try makePhoto()
        let catalog = BlogCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
        var selection = BlogSelection()
        selection.includePrintData = true
        let nozzle = try #require(catalog.visible(for: selection).first { $0.label == "Nozzle" })
        selection.omittedFields = Set(catalog.visible(for: selection).map(\.id)).subtracting([nozzle.id])
        let input = BlogInput(post: BlogPost(article: article, attempt: attempt), images: [StoryPhoto(id: selected, data: bytes),
                                                         StoryPhoto(id: second, data: bytes)],
                              catalog: catalog, selection: selection)
        let limits = Configuration.defaults.blogLimits
        let edition = try await BlogRenderer.render([input], italian: false, limits: limits)
        let repeated = try await BlogRenderer.render([input], italian: false, limits: limits)
        #expect(edition.fingerprint == repeated.fingerprint)
        #expect(edition.files == repeated.files)
        #expect(Set(edition.files.map(\.path)) == [".nojekyll", "index.html", "edition.json", "theme.css", "blog-logo.png",
                                           "post-1.html", "photo-1-1.jpg", "photo-1-2.jpg"])
        let manifest = try edition.contents(of: "edition.json")
        #expect(BlogEdition.digest(manifest) == edition.fingerprint)
        for resource in try JSONDecoder().decode([BlogEdition.Resource].self, from: manifest) {
            let contents = try edition.contents(of: resource.path)
            #expect(BlogEdition.digest(contents) == resource.sha256)
            #expect(contents.count == resource.bytes)
        }
        let html = try edition.contents(of: "post-1.html").asText
        #expect(html.contains("Test bracket &amp; jig"))
        #expect(html.contains("&lt;script&gt;"))
        #expect(html.contains("layer=1&amp;mode=2"))
        #expect(html.contains("Retained caption"))
        #expect(html.contains("Second included caption"))
        #expect(html.contains("photo-left"))
        #expect(html.contains("205 °C"))
        #expect(!html.contains("<script>"))
        #expect(!html.contains("javascript:"))
        #expect(!html.contains("71"))
        #expect(!html.contains("PRIVATE"))
        #expect(!manifest.asText.contains(article.id.uuidString))
        let derived = try edition.contents(of: "photo-1-1.jpg")
        #expect(derived != bytes)
        #expect(!derived.asText.contains("PRIVATE"))
        let image = try #require(CGImageSourceCreateWithData(derived as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect(properties[kCGImagePropertyExifDictionary] == nil)
        #expect(properties[kCGImagePropertyIPTCDictionary] == nil)
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 8)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 16)
    }

    @Test func rejectsLocalPathsAndServesOnlyAllowlistedPreviewFiles() async throws {
        let attempt = PrintAttempt(modelID: UUID())
        let catalog = BlogCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
        var article = Article(attemptID: attempt.id, title: "Safe")
        article.story = StoryDocument(runs: [.text("At /Use", .init()), .text("rs/demo/private", .init())])
        let limits = Configuration.defaults.blogLimits
        await #expect(throws: BlogError.privateText) {
            try await BlogRenderer.render([BlogInput(post: BlogPost(article: article, attempt: attempt), images: [], catalog: catalog, selection: .init())],
                                    italian: false, limits: limits)
        }
        article.story = StoryDocument(runs: [.text("A safe paragraph", .init())])
        let edition = try await BlogRenderer.render([BlogInput(post: BlogPost(article: article, attempt: attempt), images: [], catalog: catalog, selection: .init())],
                                             italian: false, limits: limits)
        for url in ["https://edition/index.html", "file:///index.html", "filament-preview://other/index.html",
                    "filament-preview://edition/%69ndex.html", "filament-preview://edition/../index.html",
                    "filament-preview://edition/index.html?key=1", "filament-preview://edition/edition.json"] {
            #expect(edition.resource(at: try #require(URL(string: url))) == nil)
        }
        let home = try #require(URL(string: "filament-preview://edition/index.html"))
        #expect(edition.resource(at: home)?.0 == (try edition.contents(of: "index.html")))
        #expect((try edition.contents(of: "index.html")).asText.contains("Technical sheet") == false)
    }

    @Test func readingsKeepProvenanceAndDeduplicateEquivalentValues() throws {
        var attempt = PrintAttempt(modelID: UUID())
        attempt.nozzleCelsius = 210
        var attachment = PrintAttachment(name: "PRIVATE-BASENAME.gcode", digest: String(repeating: "a", count: 64),
                                          byteCount: 1, report: ImportReport(.gcode, reader: "test", observations: [
            .init(.nozzle, "200", unit: "°C", kind: .setpoint, scope: "first layer", source: "PRIVATE-LINE-1"),
            .init(.nozzle, "200.0", unit: "°C", kind: .setpoint, scope: "first layer", source: "PRIVATE-LINE-2"),
            .init(.nozzle, "205", unit: "°C", kind: .setpoint, scope: "print", source: "PRIVATE-LINE-3")
        ]))
        attachment.confirmed = true
        attempt.attachments = [attachment]
        let catalog = BlogCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
        var selection = BlogSelection()
        #expect(catalog.visible(for: selection).count == 1)
        selection.showReadings = true
        let visible = catalog.visible(for: selection)
        #expect(visible.count == 3)
        #expect(visible.contains { $0.value.contains("first layer") && $0.value.contains("200") })
        #expect(visible.contains { $0.value.contains("print") && $0.value.contains("205") })
        #expect(visible.allSatisfy { !$0.value.contains("PRIVATE") })
        selection.includePrintData = true
        #expect(catalog.sheet(for: selection)?.lines.count == 3)
        selection.omittedFields.insert(visible[0].id)
        #expect(catalog.sheet(for: selection)?.lines.count == 2)
        selection.includeEmpty = true
        #expect(catalog.sheet(for: selection)?.lines.count == 16)
        selection.includePrintData = false
        #expect(catalog.sheet(for: selection) == nil)
    }

    @Test func batchPrintDataIsIndependentOfFirstSelectionAndPreservesOverrides() throws {
        let empty = UUID(), filled = UUID(), otherYear = UUID()
        for first in [empty, filled] {
            var choices = BlogSelection.selecting([first], include: true, printData: false, in: [:])
            choices = BlogSelection.applyingPrintData(true, to: choices)
            choices = BlogSelection.selecting([empty, filled], include: true, printData: true, in: choices)
            #expect(choices.values.allSatisfy { $0.includePrintData })
            choices[filled]?.omittedFields.insert("attempt-printer")
            choices[filled]?.showReadings = true
            choices = BlogSelection.selecting([filled, otherYear], include: true, printData: true, in: choices)
            #expect(choices[filled]?.omittedFields == ["attempt-printer"])
            #expect(choices[filled]?.showReadings == true)
            #expect(choices[otherYear]?.includePrintData == true)
            choices = BlogSelection.selecting([empty], include: false, printData: true, in: choices)
            #expect(choices[empty] == nil)
            #expect(choices.count == 2)
            choices = BlogSelection.applyingPrintData(false, to: choices)
            #expect(choices.values.allSatisfy { !$0.includePrintData })
            #expect(choices[filled]?.omittedFields == ["attempt-printer"])
        }
        let optedOut = BlogSelection.selecting([empty, filled], include: true, printData: false, in: [:])
        #expect(optedOut.values.allSatisfy { !$0.includePrintData })
        let enabledAfterSelectAll = BlogSelection.applyingPrintData(true, to: optedOut)
        #expect(enabledAfterSelectAll.values.allSatisfy { $0.includePrintData })
    }

    @Test func mixedPostsRenderBothCategoriesWithoutLeakingOrBorrowingData() async throws {
        let locale = Locale(identifier: "it_IT")
        var empty = PrintAttempt(modelID: UUID())
        empty.notes = "PRIVATE-NOTES-EMPTY"
        var filled = PrintAttempt(modelID: UUID())
        filled.date = Date(timeIntervalSince1970: 1_798_281_600)
        filled.printer = "Synthetic printer"
        filled.material = "PLA"
        filled.filamentMaker = "Synthetic maker"
        filled.filamentColor = "White"
        filled.outcome = .succeeded
        filled.nozzleCelsius = 205
        filled.supports = false
        filled.notes = "PRIVATE-NOTES-FILLED"
        let posts = [BlogPost(article: Article(attemptID: empty.id, title: "Empty post"), attempt: empty),
                     BlogPost(article: Article(attemptID: filled.id, title: "Filled post"), attempt: filled)]
        for order in [posts, Array(posts.reversed())] {
            let first = try #require(order.first)
            var choices = BlogSelection.selecting([first.id], include: true, printData: false, in: [:])
            choices = BlogSelection.applyingPrintData(true, to: choices)
            choices = BlogSelection.selecting(order.map(\.id), include: true, printData: true, in: choices)
            let inputs = try order.map { post in
                BlogInput(post: post, images: [], catalog: BlogCatalog(attempt: post.attempt, locale: locale),
                          selection: try #require(choices[post.id]))
            }
            let edition = try await BlogRenderer.render(inputs, italian: true, limits: Configuration.defaults.blogLimits)
            let html = try edition.contents(of: "post-1.html").asText
            let blank = try edition.contents(of: "post-2.html").asText
            #expect(html.contains("Filled post"))
            #expect(html.contains("<h3>Tentativo di stampa</h3>"))
            #expect(html.contains("<h3>Parametri inseriti a mano</h3>"))
            for value in ["Synthetic printer", "PLA", "Synthetic maker", "White", "Riuscito", "205 °C", "Supporti"] {
                #expect(html.contains(value))
            }
            #expect(!html.contains("PRIVATE"))
            #expect(blank.contains("Empty post"))
            #expect(!blank.contains("Scheda tecnica"))
            #expect(!blank.contains("Synthetic printer"))
            #expect(!blank.contains("PRIVATE"))

            // Verify that the exact public preview bytes survive static export and
            // the simulated Pages publication, with no request to a real repository.
            let root = try makeStagingParent()
            defer { try? FileManager.default.removeItem(at: root) }
            let output = root.appendingPathComponent("Export")
            try await edition.export(to: output, reserve: 0)
            for name in ["post-1.html", "post-2.html"] {
                let url = try #require(URL(string: "filament-preview://edition/" + name))
                let preview = try #require(edition.resource(at: url)?.0)
                #expect(try Data(contentsOf: output.appendingPathComponent(name)) == preview)
            }
            let fixture = GitHubFixture()
            let destination = try PagesDestination(owner: "synthetic-owner", repository: "sample-project",
                                                   branch: "site/review", folder: .docs)
            let publisher = PagesPublisher(destination: destination, token: "fixture-token", seconds: 5,
                                           transport: { try await fixture.send($0) })
            let plan = try await publisher.prepare(edition, history: [])
            let receipt = try await publisher.publish(edition, plan: plan) { _ in }
            #expect(receipt.fingerprint == edition.fingerprint)
            #expect(await fixture.treeBlobIDs == plan.blobs)

            let catalog = BlogCatalog(attempt: filled, locale: locale)
            var onlySettings = try #require(choices[posts[1].id])
            onlySettings.omittedFields = Set(catalog.visible(for: onlySettings).filter { $0.group == .attempt }.map(\.id))
            let sheet = try #require(catalog.sheet(for: onlySettings))
            #expect(sheet.lines.allSatisfy { $0.group == "Parametri inseriti a mano" })
            #expect(!sheet.lines.contains { $0.value.contains("Synthetic printer") })
        }
        let catalog = BlogCatalog(attempt: filled, locale: Locale(identifier: "en_US"))
        var selection = BlogSelection()
        selection.includePrintData = true
        #expect(catalog.sheet(for: selection)?.lines.contains { $0.group == "Print attempt" && $0.value == "Succeeded" } == true)
        #expect(catalog.sheet(for: selection)?.lines.contains { $0.group == "Manually entered settings" && $0.label == "Nozzle" } == true)
        let emptyCatalog = BlogCatalog(attempt: empty, locale: locale)
        #expect(emptyCatalog.sheet(for: selection) == nil)
        selection.includeEmpty = true
        #expect(emptyCatalog.sheet(for: selection)?.lines.count == 15)
        #expect(emptyCatalog.sheet(for: selection)?.lines.allSatisfy { $0.value == "—" } == true)
    }

    @Test func earlierAttemptUsesItsOwnMetadataAndFieldExclusions() async throws {
        let locale = Locale(identifier: "en_US")
        var earlier = PrintAttempt(modelID: UUID())
        earlier.date = Date(timeIntervalSince1970: 1_700_000_000)
        earlier.printer = "Earlier printer"
        earlier.material = "PETG"
        earlier.nozzleCelsius = 235
        earlier.outcome = .failed
        var latest = PrintAttempt(modelID: earlier.modelID)
        latest.date = Date(timeIntervalSince1970: 1_800_000_000)
        latest.printer = "Latest printer"
        latest.material = "PLA"
        latest.nozzleCelsius = 205
        latest.outcome = .succeeded
        let post = BlogPost(article: Article(attemptID: latest.id, title: "Current print"), attempt: latest)
        let history = BlogPost(article: Article(attemptID: earlier.id, title: "Previous print"), attempt: earlier)
        var selection = BlogSelection()
        selection.includePrintData = true
        selection.omittedFields.insert("attempt-printer")
        let edition = try await BlogRenderer.render([
            BlogInput(post: post, catalog: BlogCatalog(attempt: latest, locale: locale), selection: selection,
                      previousAttempts: [history.id]) { _ in throw BlogError.photo },
            BlogInput(post: history, catalog: BlogCatalog(attempt: earlier, locale: locale), selection: selection,
                      showOnHome: false) { _ in throw BlogError.photo }
        ], italian: false, limits: Configuration.defaults.blogLimits)
        let current = try edition.contents(of: "post-1.html").asText
        let previous = try edition.contents(of: "post-2.html").asText
        #expect(current.contains("205 °C") && current.contains("PLA"))
        #expect(previous.contains("235 °C") && previous.contains("PETG") && previous.contains("Failed"))
        #expect(!previous.contains("205 °C") && !previous.contains("Earlier printer"))
        #expect(!current.contains("Latest printer"))
    }

    @Test func indexHighlightsLatestPrintAndTheOptionalListOnlyExposesTitlesAndDates() async throws {
        let limits = Configuration.defaults.blogLimits
        let now = Date(timeIntervalSince1970: 1_798_281_600)
        let old = now.addingTimeInterval(-8_640_000)
        let publicURL = try #require(BlogAuthorLink.url("https://author.example.org/home"))
        #expect(BlogAuthorLink.url("file:///private/blog") == nil)
        #expect(BlogAuthorLink.url("https://user:pass@author.example.org") == nil)
        #expect(BlogAuthorLink.url("http://author.example.org/") == nil)

        func input(_ title: String, _ date: Date) -> BlogInput {
            var attempt = PrintAttempt(modelID: UUID())
            attempt.date = date
            var article = Article(attemptID: attempt.id, title: title)
            article.createdAt = date == now ? old : now
            article.story = StoryDocument(runs: [
                .text("A few words for the homepage. " + String(repeating: "Material test. ", count: 40) + "FULL-ARTICLE-END", .init())
            ])
            let catalog = BlogCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
            return BlogInput(post: BlogPost(article: article, attempt: attempt), images: [], catalog: catalog, selection: .init())
        }
        let inputs = [input("Earlier post", old), input("Newest post", now)]
        let defaults = try await BlogRenderer.render(inputs, italian: false, limits: limits)
        #expect(!defaults.files.contains { $0.path == "missed.html" })
        #expect(try !defaults.contents(of: "index.html").asText.contains("What you missed"))
        #expect(try defaults.contents(of: "index.html").asText.contains("<h1 class=\"page-title\">Print journal</h1>"))
        #expect(try !defaults.contents(of: "index.html").asText.contains("class=\"author-home\""))
        await #expect(throws: BlogError.privateText) {
            try await BlogRenderer.render(inputs, title: "My files at /Users/demo/Documents", italian: false, limits: limits)
        }
        let edition = try await BlogRenderer.render(inputs, omissions: [.init(title: "One omitted post", datePrinted: old),
                                                                  .init(title: "<Older unavailable>", datePrinted: nil)],
                                              authorURL: publicURL, title: " Print & <journal> ", italian: false, limits: limits)
        #expect(edition.fingerprint != defaults.fingerprint)
        #expect(edition.title == "Print & <journal>")
        #expect(edition.postTitles == ["Newest post", "Earlier post"])
        let home = try edition.contents(of: "index.html").asText
        #expect(home.contains("<title>Print &amp; &lt;journal&gt;</title>"))
        #expect(home.contains("<header class=\"journal-title\"><img src=\"blog-logo.png\""))
        #expect(home.contains("<h1 class=\"page-title\">Print &amp; &lt;journal&gt;</h1><a class=\"author-home\""))
        #expect(!home.contains("<header class=\"bar\""))
        #expect(home.contains(#"class="card featured"#))
        #expect(home.contains(#"href="post-1.html">Newest post"#))
        #expect(home.contains(#"href="post-2.html">Earlier post"#))
        #expect(home.contains(#"href="https://author.example.org/home""#))
        #expect(home.contains("2 published posts"))
        #expect(home.contains("missed.html"))
        #expect(!home.contains("FULL-ARTICLE-END"))
        #expect(!home.contains("One omitted post"))
        let post = try edition.contents(of: "post-1.html").asText
        #expect(post.contains("FULL-ARTICLE-END"))
        #expect(post.contains("index.html"))
        #expect(post.contains("<header class=\"reading-header\">"))
        let missed = try edition.contents(of: "missed.html").asText
        #expect(missed.contains("One omitted post"))
        #expect(missed.contains("&lt;Older unavailable&gt;"))
        #expect(missed.contains("<time "))
        #expect(missed.contains("Date unavailable"))
        #expect(!missed.contains("FULL-ARTICLE-END"))
        #expect(!missed.contains("post-1.html"))
        #expect(!missed.contains("href=\"missed.html\""))
        for path in ["index.html", "post-1.html", "missed.html"] {
            let url = try #require(URL(string: "filament-preview://edition/" + path))
            #expect(edition.allowsNavigation(to: url))
            #expect(edition.resource(at: url)?.1 == "text/html")
        }
        #expect(!edition.allowsNavigation(to: publicURL))
    }

    @Test func blogUsesTheLatestSuccessfulAttemptForEachModel() async throws {
        let modelID = UUID()
        let early = Date(timeIntervalSince1970: 1_718_452_800)
        let successDate = Date(timeIntervalSince1970: 1_750_075_200)
        let later = Date(timeIntervalSince1970: 1_781_611_200)

        func attempt(_ outcome: PrintOutcome, date: Date?) -> PrintAttempt {
            var attempt = PrintAttempt(modelID: modelID)
            attempt.date = date
            attempt.outcome = outcome
            return attempt
        }

        let first = attempt(.succeeded, date: early)
        var success = attempt(.succeeded, date: successDate)
        success.nozzleCelsius = 205
        let failed = attempt(.failed, date: later)
        let undated = attempt(.succeeded, date: nil)
        let withoutArticle = attempt(.succeeded, date: later)
        let articles = [
            Article(attemptID: first.id, title: "Older successful print"),
            Article(attemptID: success.id, title: "Successful print"),
            Article(attemptID: failed.id, title: "Newer failure"),
            Article(attemptID: undated.id, title: "Undated success")
        ]
        let posts = BlogPost.candidates(articles: articles, attempts: [first, success, failed, undated, withoutArticle])
        #expect(posts.count == 1)
        let selected = try #require(posts.first)
        #expect(selected.attempt == success)
        #expect(selected.datePrinted == successDate)
        #expect(selected.year == 2025)
        let catalog = BlogCatalog(attempt: selected.attempt, locale: Locale(identifier: "en_US"))
        var selection = BlogSelection()
        selection.includePrintData = true
        let input = BlogInput(post: selected, images: [], catalog: catalog, selection: selection)
        let edition = try await BlogRenderer.render([input], italian: false, limits: Configuration.defaults.blogLimits)
        let post = try edition.contents(of: "post-1.html").asText
        #expect(post.contains("Successful print"))
        #expect(post.contains("205 °C"))
        #expect(post.contains("2025-"))
        #expect(!post.contains("Newer failure"))
    }

    @Test func blogRetainsAnArticleWhenNoAttemptSucceededAndKeepsUnknownDates() throws {
        let existing = UUID()
        var failed = PrintAttempt(modelID: existing)
        failed.outcome = .failed
        failed.date = Date(timeIntervalSince1970: 1_718_452_800)
        var partial = PrintAttempt(modelID: existing)
        partial.outcome = .partial
        partial.date = Date(timeIntervalSince1970: 1_750_075_200)
        var later = PrintAttempt(modelID: existing)
        later.date = Date(timeIntervalSince1970: 1_781_611_200)
        var successWithoutStory = PrintAttempt(modelID: existing)
        successWithoutStory.outcome = .succeeded
        let separate = PrintAttempt(modelID: UUID())
        let posts = [
            Article(attemptID: failed.id, title: "Previous attempt"),
            Article(attemptID: partial.id, title: "Latest article"),
            Article(attemptID: separate.id, title: "Story without date")
        ]
        let projected = BlogPost.candidates(articles: posts, attempts: [failed, partial, later, separate])
        #expect(projected.map(\.attempt.id) == [partial.id, separate.id])
        #expect(projected.last?.year == nil)
        let afterSuccess = BlogPost.candidates(articles: posts, attempts: [failed, partial, later, separate, successWithoutStory])
        #expect(afterSuccess.map(\.attempt.id) == [separate.id])
    }

    @Test func articleAndCoverImagesHaveSeparatePixelAndByteBudgets() async throws {
        let original = try makePhoto(width: 1580, height: 980, noisy: true)
        let attempt = PrintAttempt(modelID: UUID())
        var article = Article(attemptID: attempt.id, title: "Textured fixture")
        let photo = UUID()
        article.photos = [.init(id: photo, caption: "Test texture")]
        article.story = StoryDocument(runs: [.image(photo)])
        let input = BlogInput(post: BlogPost(article: article, attempt: attempt), images: [.init(id: photo, data: original)],
                              catalog: BlogCatalog(attempt: attempt, locale: .current), selection: .init())
        let limits = Configuration.defaults.blogLimits
        let edition = try await BlogRenderer.render([input], italian: true, limits: limits)
        let post = try edition.contents(of: "photo-1-1.jpg")
        let cover = try edition.contents(of: "cover-1.jpg")
        #expect(post.count <= limits.imageBytes)
        #expect(cover.count <= limits.coverBytes)
        #expect(cover.count < post.count)
        let (width, height) = try dimensions(cover)
        #expect(max(width, height) <= limits.coverSide)
        let (detailWidth, detailHeight) = try dimensions(post)
        #expect(max(detailWidth, detailHeight) <= limits.imageSide)
        #expect((try edition.contents(of: "index.html")).asText.contains("cover-1.jpg") == true)
        #expect((try edition.contents(of: "index.html")).asText.contains("photo-1-1.jpg") == false)
        #expect((try edition.contents(of: "post-1.html")).asText.contains("photo-1-1.jpg") == true)
    }

    @Test func largeBlogKeepsOneEditionAcrossPreviewAndExport() async throws {
        let count = Int(ProcessInfo.processInfo.environment["FILAMENT_BLOG_TEST_POSTS"] ?? "") ?? 72
        let photoCount = 7
        let root = try makeStagingParent()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("synthetic-original.jpg")
        let bytes = try makePhoto(width: 1580, height: 980, noisy: true)
        try bytes.write(to: source)
        let input = (1...count).map { number in
            var attempt = PrintAttempt(modelID: UUID())
            attempt.date = Date(timeIntervalSince1970: 1_798_281_600 - Double(number) * 86_400)
            var article = Article(attemptID: attempt.id, title: "Synthetic print \(number)")
            let photos = (1...photoCount).map { _ in UUID() }
            article.photos = photos.map { .init(id: $0, caption: "Synthetic photo") }
            article.story = StoryDocument(runs: [.text("A synthetic entry recorded for the capacity test.", .init())]
                                          + photos.map { .image($0) })
            return BlogInput(post: BlogPost(article: article, attempt: attempt),
                             catalog: BlogCatalog(attempt: attempt, locale: .current), selection: .init()) { _ in
                try Data(contentsOf: source)
            }
        }
        let limits = Configuration.defaults.blogLimits
        let clock = ContinuousClock()
        let started = clock.now
        let edition = try await BlogRenderer.render(input, italian: true, limits: limits, parent: root)
        let generated = started.duration(to: clock.now)
        var usage = rusage()
        #expect(getrusage(RUSAGE_SELF, &usage) == 0)
        let renderRSS = usage.ru_maxrss
        #expect(edition.postCount == count)
        #expect(edition.files.count == count * (photoCount + 2) + 5)
        if count >= 72 {
            #expect(edition.postCount > 30)
            #expect(edition.files.count > 260)
            #expect(edition.byteCount > 64 * 1024 * 1024)
        }
        let directory = root.appendingPathComponent("Export")
        let index = try #require(URL(string: "filament-preview://edition/index.html"))
        let home = try #require(edition.resource(at: index)?.0)
        #expect(home.asText.contains("Synthetic print \(count)"))
        let exportStarted = clock.now
        try await edition.export(to: directory, reserve: limits.diskReserveBytes)
        let exportTime = exportStarted.duration(to: clock.now)
        #expect(try Data(contentsOf: directory.appendingPathComponent("index.html")) == home)
        #expect(try Data(contentsOf: source) == bytes)
        var allocated = 0
        for file in edition.files {
            try autoreleasepool {
                let url = directory.appendingPathComponent(file.path)
                let exported = try Data(contentsOf: url)
                #expect(exported.count == file.bytes)
                #expect(BlogEdition.digest(exported) == file.sha256)
                allocated += try url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize ?? file.bytes
            }
        }
        let fixture = GitHubFixture()
        let destination = try PagesDestination(owner: "synthetic-owner", repository: "sample-project",
                                               branch: "site/review", folder: .docs)
        let publisher = PagesPublisher(destination: destination, token: "fixture-token", seconds: 5,
                                       transport: { try await fixture.send($0) })
        let uploadStarted = clock.now
        let plan = try await publisher.prepare(edition, history: [])
        let receipt = try await publisher.publish(edition, plan: plan) { _ in }
        let uploadTime = uploadStarted.duration(to: clock.now)
        #expect(receipt.fingerprint == edition.fingerprint)
        #expect(await fixture.treeBlobIDs == plan.blobs)
        #expect(try edition.files.allSatisfy { try edition.gitBlobID(for: $0) == plan.blobs[$0.path] })
        #expect(await fixture.uploads.reduce(0) { $0 + $1.count } == plan.uploadBytes)
        #expect(getrusage(RUSAGE_SELF, &usage) == 0)
        print("Blog capacity fixture: \(count) articles, \(edition.files.count) files, \(edition.byteCount) bytes, generation \(generated), export \(exportTime)")
        print("Blog resource measurement: \(allocated) allocated export bytes, render peak RSS \(renderRSS), total peak RSS \(usage.ru_maxrss)")
        print("Blog Pages fixture: preflight and mock upload \(uploadTime), \(plan.uploadBytes) distinct bytes")
    }

    @Test func cancellationAndDiskErrorsPreserveEarlierExportsAndRecoverOnlyStaging() async throws {
        let root = try makeStagingParent()
        defer { try? FileManager.default.removeItem(at: root) }
        let marker = root.appendingPathComponent("original.txt")
        #expect(try BlogEdition.exportDestination(in: root, named: " Édition locale ").lastPathComponent == "Édition locale")
        #expect(throws: BlogError.invalidExportName) { try BlogEdition.exportDestination(in: root, named: "../elsewhere") }
        try Data("keep".utf8).write(to: marker)
        let output = root.appendingPathComponent("Previous")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        try Data("previous".utf8).write(to: output.appendingPathComponent("index.html"))
        let attempt = PrintAttempt(modelID: UUID())
        let post = BlogPost(article: Article(attemptID: attempt.id, title: "Synthetic"), attempt: attempt)
        let input = BlogInput(post: post, images: [], catalog: BlogCatalog(attempt: attempt, locale: .current),
                              selection: .init())
        let cancelled = Task {
            try await BlogRenderer.render([input, input], italian: true, limits: Configuration.defaults.blogLimits,
                                          parent: root) { _, _ in
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: root.path)) == ["original.txt", "Previous"])

        let edition = try await BlogRenderer.render([input], italian: true, limits: Configuration.defaults.blogLimits,
                                                    parent: root)
        await #expect(throws: BlogError.diskSpace) {
            try await edition.export(to: root.appendingPathComponent("No space"), reserve: .max)
        }
        await #expect(throws: BlogError.exportExists) { try await edition.export(to: output, reserve: 0) }
        let incomplete = root.appendingPathComponent("Cancelled")
        let interrupted = Task {
            try await edition.export(to: incomplete, reserve: 0) { _, _ in
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await #expect(throws: CancellationError.self) { try await interrupted.value }
        #expect(!FileManager.default.fileExists(atPath: incomplete.path))
        #expect(try Data(contentsOf: output.appendingPathComponent("index.html")).asText == "previous")
        #expect(try Data(contentsOf: marker).asText == "keep")
        let orphan = root.appendingPathComponent("orphan-archive")
        try FileManager.default.createDirectory(at: orphan, withIntermediateDirectories: false)
        let abandoned = try BlogStaging(parent: orphan, reserve: 0)
        let linked = orphan.appendingPathComponent(".filament-blog-" + UUID().uuidString)
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: output)
        try BlogEdition.recover(in: orphan)
        #expect(!FileManager.default.fileExists(atPath: abandoned.directory.path))
        #expect(FileManager.default.fileExists(atPath: linked.path))
        #expect(FileManager.default.fileExists(atPath: output.path))
    }

    private func makeStagingParent() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("BlogTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private func dimensions(_ bytes: Data) throws -> (Int, Int) {
        let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return (width, height)
    }

    private func makePhoto(width: Int = 16, height: Int = 8, noisy: Bool = false) throws -> Data {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: space,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.4, green: 0.65, blue: 0.52, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if noisy {
            let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
            var state: UInt32 = 1
            for y in 0..<height {
                for x in 0..<width {
                    state = 1_664_525 &* state &+ 1_013_904_223
                    let pixel = y * context.bytesPerRow + x * 4
                    pixels[pixel] = UInt8(truncatingIfNeeded: state >> 24)
                    pixels[pixel + 1] = UInt8(truncatingIfNeeded: state >> 16)
                    pixels[pixel + 2] = UInt8(truncatingIfNeeded: state >> 8)
                }
            }
        }
        let output = NSMutableData()
        let jpeg = try #require(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(jpeg, try #require(context.makeImage()), [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "PRIVATE-EXIF-FIXTURE"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 32, kCGImagePropertyGPSLatitudeRef: "N",
                                            kCGImagePropertyGPSLongitude: 120, kCGImagePropertyGPSLongitudeRef: "E"],
            kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCCaptionAbstract: "PRIVATE-IPTC"]
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(jpeg))
        return output as Data
    }
}

private extension Data {
    var asText: String { String(decoding: self, as: UTF8.self) }
}

private extension BlogInput {
    init(post: BlogPost, images: [StoryPhoto], catalog: BlogCatalog, selection: BlogSelection) {
        let photoByID = Dictionary(uniqueKeysWithValues: images.map { ($0.id, $0.data) })
        self.init(post: post, catalog: catalog, selection: selection) { id in
            guard let data = photoByID[id] else { throw BlogError.photo }
            return data
        }
    }
}
