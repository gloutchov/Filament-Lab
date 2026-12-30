import Foundation
import FilamentLabCore

package enum BlogRenderer {
    struct Image {
        let path: String
        let width: Int
        let height: Int

        init(path: String, asset: BlogImage.Asset) {
            self.path = path
            self.width = asset.width
            self.height = asset.height
        }

        func html(alt: String, lazy: Bool) -> String {
            let loading = lazy ? " loading=\"lazy\"" : ""
            return "<img src=\"\(path)\" width=\"\(width)\" height=\"\(height)\" alt=\"\(alt)\"\(loading)>"
        }
    }

    package static func render(_ inputs: [BlogInput], omissions: [BlogOmission] = [], authorURL: URL? = nil,
                               title: String = "",
                               italian: Bool, limits: BlogLimits,
                               parent: URL = FileManager.default.temporaryDirectory,
                               progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws -> BlogEdition {
        guard !inputs.isEmpty else { throw BlogError.empty }
        let chosenTitle = try BlogTitle.normalized(title)
        let editionTitle = chosenTitle.isEmpty ? BlogTitle.defaultName(italian: italian) : chosenTitle
        let heading = try BlogMarkup.copy(editionTitle)
        let pages = BlogPages(italian: italian, postCount: inputs.count(where: \.showOnHome), hasOmissions: !omissions.isEmpty,
                              heading: heading, authorURL: authorURL.flatMap { BlogAuthorLink.url($0.absoluteString) })
        let staging = try BlogStaging(parent: parent, reserve: limits.diskReserveBytes)
        var resources: [BlogEdition.Resource] = []

        func store(_ name: String, _ bytes: Data) throws {
            let writer = try staging.writer(name)
            try writer.append(bytes)
            resources.append(try writer.finish())
        }
        try store(".nojekyll", Data())
        try store("theme.css", BlogAssets.data("theme", type: "css"))
        try store("blog-logo.png", BlogAssets.data("blog-logo", type: "png"))
        let home = try staging.writer("index.html")
        let homePage = pages.index()
        try home.append(homePage.start)
        let hasHistory = inputs.contains { !$0.previousAttempts.isEmpty }
        let ordered = inputs.sorted {
            let lhs = $0.post.datePrinted ?? .distantPast
            let rhs = $1.post.datePrinted ?? .distantPast
            if lhs != rhs { return lhs > rhs }
            return hasHistory && $0.post.attempt.id.uuidString > $1.post.attempt.id.uuidString
        }
        let destinations = Dictionary(grouping: ordered.enumerated(), by: { $0.element.post.id })
        var homeCount = 0
        for (index, input) in ordered.enumerated() {
            try Task.checkCancellation()
            let number = index + 1
            let filename = "post-\(number).html"
            let article = input.post.article
            let captions = Dictionary(uniqueKeysWithValues: article.photos.map { ($0.id, $0.caption) })
            let positions = article.story.runs.compactMap { run -> UUID? in
                if case let .image(id) = run { return id }
                return nil
            }
            guard Set(positions) == Set(captions.keys) else { throw BlogError.photo }
            var images: [UUID: Image] = [:]
            var cover = ""
            for (position, id) in positions.enumerated() {
                try Task.checkCancellation()
                let original = try await input.readPhoto(id)
                let path = "photo-\(number)-\(position + 1).jpg"
                let asset = try autoreleasepool {
                    try BlogImage.jpeg(original, side: limits.imageSide, quality: limits.imageQuality, budget: limits.imageBytes)
                }
                try store(path, asset.bytes)
                let image = Image(path: path, asset: asset)
                images[id] = image
                if position == 0 {
                    var thumbnail = image
                    if max(asset.width, asset.height) > limits.coverSide || asset.bytes.count > limits.coverBytes {
                        let small = try autoreleasepool {
                            try BlogImage.jpeg(original, side: limits.coverSide, quality: limits.imageQuality,
                                               budget: limits.coverBytes)
                        }
                        let coverPath = "cover-\(number).jpg"
                        try store(coverPath, small.bytes)
                        thumbnail = Image(path: coverPath, asset: small)
                    }
                    cover = thumbnail.html(alt: try BlogMarkup.copy(captions[id, default: ""]), lazy: index > 0)
                }
            }

            let title = try BlogMarkup.copy(article.title)
            let publicStory = article.story.withoutTags
            let body = try BlogMarkup.story(publicStory, captions: captions, images: images)
            let previousAttempts = try input.previousAttempts.map { id in
                guard let matches = destinations[id], matches.count == 1, let destination = matches.first,
                      destination.element.post.attempt.modelID == input.post.attempt.modelID,
                      destination.offset > index else { throw BlogError.stale }
                let title = try BlogMarkup.copy(destination.element.post.article.title)
                let date = pages.date(destination.element.post.datePrinted)
                return "<li><a href=\"post-\(destination.offset + 1).html\">\(title)</a>\(date)</li>"
            }
            let heading = italian ? "Tentativi precedenti" : "Previous attempts"
            let history = previousAttempts.isEmpty ? "" :
                "<section class=\"history\"><h2>\(heading)</h2><ul>\(previousAttempts.joined())</ul></section>"
            let sheet = try input.sheet.map(BlogMarkup.technicalSheet) ?? ""
            let date = pages.date(input.post.datePrinted)
            try store(filename, Data(pages.post(title: title, date: date, body: body, sheet: sheet + history).utf8))
            if input.showOnHome {
                let excerpt = try BlogMarkup.excerpt(publicStory.plainText)
                if homeCount > 0 { try home.append("\n") }
                try home.append(pages.card(title: title, date: date, excerpt: excerpt, cover: cover,
                                           url: filename, featured: homeCount == 0))
                homeCount += 1
            }
            await progress(number, ordered.count)
        }
        try home.append(homePage.end)
        resources.append(try home.finish())
        if !omissions.isEmpty {
            let page = pages.missed()
            let writer = try staging.writer("missed.html")
            try writer.append(page.start)
            let ordered = omissions.sorted { ($0.datePrinted ?? .distantPast) > ($1.datePrinted ?? .distantPast) }
            for (index, entry) in ordered.enumerated() {
                if index > 0 { try writer.append("\n") }
                let title = try BlogMarkup.copy(entry.title)
                let date = pages.date(entry.datePrinted, showUnknown: true)
                try writer.append("<li><span>\(title)</span>\(date)</li>")
            }
            try writer.append(page.end)
            resources.append(try writer.finish())
        }
        return try BlogEdition(staging: staging, resources: resources, title: editionTitle,
                               postTitles: ordered.map(\.post.article.title))
    }
}
