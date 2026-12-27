import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Testing
import FilamentLabCore
import FilamentLabStorage
@testable import FilamentLabPublishing

@Suite("Public blog editions")
struct BlogTests {
    @Test func rendersSelectedContentWithDerivativesAndAStableManifest() throws {
        var attempt = PrintAttempt(modelID: UUID())
        attempt.nozzleCelsius = 205
        attempt.cost = 71
        attempt.notes = "PRIVATE-ATTEMPT-NOTES"
        let selected = UUID()
        let omitted = UUID()
        var article = Article(attemptID: attempt.id, title: "Test bracket & jig")
        var invalidLink = StoryStyle()
        invalidLink.link = "javascript:alert(123)"
        var validLink = StoryStyle()
        validLink.link = "https://example.com/printing?layer=1&mode=2"
        article.story = StoryDocument(runs: [
            .text("<script>alert(456)</script>", invalidLink),
            .text("Example", validLink),
            .note(.init(text: "PRIVATE-INLINE-NOTE")),
            .image(selected), .image(omitted)
        ], imagePlacements: [selected: .left])
        article.photos = [.init(id: selected, caption: "Retained caption"),
                          .init(id: omitted, caption: "PRIVATE-OMITTED-CAPTION")]
        var source = ArticleSource()
        source.title = "PRIVATE-SOURCE-TITLE"
        article.sources = [source]
        let bytes = try makePhoto()
        let catalog = BlogCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
        var selection = BlogSelection()
        selection.excludedPhotos.insert(omitted)
        selection.includePrintData = true
        let nozzle = try #require(catalog.visible(for: selection).first { $0.label == "Nozzle" })
        selection.fields.insert(nozzle.id)
        let input = BlogInput(article: article, images: [StoryPhoto(id: selected, data: bytes),
                                                         StoryPhoto(id: omitted, data: bytes)],
                              catalog: catalog, selection: selection)
        let limits = Configuration.defaults.blogLimits
        let edition = try BlogRenderer.render([input], italian: false, limits: limits)
        let repeated = try BlogRenderer.render([input], italian: false, limits: limits)
        #expect(edition.fingerprint == repeated.fingerprint)
        #expect(edition.files == repeated.files)
        #expect(Set(edition.files.keys) == [".nojekyll", "index.html", "edition.json", "theme.css", "photo-1-1.jpg"])
        let manifest = try #require(edition.files["edition.json"])
        #expect(BlogEdition.digest(manifest) == edition.fingerprint)
        for resource in try JSONDecoder().decode([BlogEdition.Resource].self, from: manifest) {
            let contents = try #require(edition.files[resource.path])
            #expect(BlogEdition.digest(contents) == resource.sha256)
            #expect(contents.count == resource.bytes)
        }
        let html = try #require(edition.files["index.html"]).asText
        #expect(html.contains("Test bracket &amp; jig"))
        #expect(html.contains("&lt;script&gt;"))
        #expect(html.contains("layer=1&amp;mode=2"))
        #expect(html.contains("Retained caption"))
        #expect(html.contains("photo-left"))
        #expect(html.contains("205 °C"))
        #expect(!html.contains("<script>"))
        #expect(!html.contains("javascript:"))
        #expect(!html.contains("71"))
        #expect(!html.contains("PRIVATE"))
        #expect(!manifest.asText.contains(article.id.uuidString))
        let derived = try #require(edition.files["photo-1-1.jpg"])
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

    @Test func rejectsLocalPathsAndServesOnlyAllowlistedPreviewFiles() throws {
        let attempt = PrintAttempt(modelID: UUID())
        let catalog = BlogCatalog(attempt: attempt, locale: Locale(identifier: "en_US"))
        var article = Article(attemptID: attempt.id, title: "Safe")
        article.story = StoryDocument(runs: [.text("At /Use", .init()), .text("rs/demo/private", .init())])
        let limits = Configuration.defaults.blogLimits
        #expect(throws: BlogError.privateText) {
            try BlogRenderer.render([BlogInput(article: article, images: [], catalog: catalog, selection: .init())],
                                    italian: false, limits: limits)
        }
        article.story = StoryDocument(runs: [.text("A safe paragraph", .init())])
        let edition = try BlogRenderer.render([BlogInput(article: article, images: [], catalog: catalog, selection: .init())],
                                             italian: false, limits: limits)
        for url in ["https://edition/index.html", "file:///index.html", "filament-preview://other/index.html",
                    "filament-preview://edition/%69ndex.html", "filament-preview://edition/../index.html",
                    "filament-preview://edition/index.html?key=1", "filament-preview://edition/edition.json"] {
            #expect(edition.resource(at: try #require(URL(string: url))) == nil)
        }
        let home = try #require(URL(string: "filament-preview://edition/index.html"))
        #expect(edition.resource(at: home)?.0 == edition.files["index.html"])
        #expect(edition.files["index.html"]?.asText.contains("Technical sheet") == false)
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
        #expect(catalog.sheet(for: selection) == nil)
    }

    private func makePhoto() throws -> Data {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = try #require(CGContext(data: nil, width: 16, height: 8, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: space,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.4, green: 0.65, blue: 0.52, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 8))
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
