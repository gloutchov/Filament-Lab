import Foundation
import FilamentLabCore

package enum BlogRenderer {
    struct Image {
        let path: String
        let pixels: BlogImage.Asset

        func html(alt: String, lazy: Bool) -> String {
            let loading = lazy ? " loading=\"lazy\"" : ""
            return "<img src=\"\(path)\" width=\"\(pixels.width)\" height=\"\(pixels.height)\" alt=\"\(alt)\"\(loading)>"
        }
    }

    package static func render(_ inputs: [BlogInput], omissions: [BlogOmission] = [], authorURL: URL? = nil,
                               italian: Bool, limits: BlogLimits) throws -> BlogEdition {
        guard !inputs.isEmpty else { throw BlogError.empty }
        guard inputs.count <= limits.articles else { throw BlogError.tooLarge }
        let pages = BlogPages(italian: italian, postCount: inputs.count, hasOmissions: !omissions.isEmpty,
                              authorURL: authorURL.flatMap { BlogAuthorLink.url($0.absoluteString) })
        var files: [String: Data] = [
            ".nojekyll": Data(),
            "theme.css": try BlogAssets.data("theme", type: "css"),
            "blog-logo.png": try BlogAssets.data("blog-logo", type: "png")
        ]
        let ordered = inputs.sorted {
            ($0.post.datePrinted ?? .distantPast) > ($1.post.datePrinted ?? .distantPast)
        }
        var remaining = limits.editionBytes - files.values.reduce(0, { $0 + $1.count })
        var cards: [String] = []

        func store(_ name: String, _ bytes: Data) throws {
            remaining -= bytes.count
            guard remaining >= 0, files.count + 2 <= limits.assets else { throw BlogError.tooLarge }
            files[name] = bytes
        }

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
            let originals = Dictionary(uniqueKeysWithValues: input.images.map { ($0.id, $0.data) })
            guard Set(positions) == Set(originals.keys) else { throw BlogError.photo }
            var images: [UUID: Image] = [:]
            var cover = ""
            for (position, id) in positions.enumerated() {
                guard let original = originals[id] else { throw BlogError.photo }
                let path = "photo-\(number)-\(position + 1).jpg"
                let asset = try BlogImage.jpeg(original, side: limits.imageSide,
                                               quality: limits.imageQuality, budget: limits.imageBytes)
                try store(path, asset.bytes)
                let image = Image(path: path, pixels: asset)
                images[id] = image
                if position == 0 {
                    let alt = try BlogMarkup.copy(captions[id, default: ""])
                    var thumbnail = image
                    if max(asset.width, asset.height) > limits.coverSide || asset.bytes.count > limits.coverBytes {
                        let small = try BlogImage.jpeg(original, side: limits.coverSide,
                                                       quality: limits.imageQuality, budget: limits.coverBytes)
                        let coverPath = "cover-\(number).jpg"
                        try store(coverPath, small.bytes)
                        thumbnail = Image(path: coverPath, pixels: small)
                    }
                    cover = thumbnail.html(alt: alt, lazy: index > 0)
                }
            }

            let title = try BlogMarkup.copy(article.title)
            let body = try BlogMarkup.story(article.story, captions: captions, images: images)
            let sheet = try input.sheet.map(BlogMarkup.technicalSheet) ?? ""
            let date = pages.date(input.post.datePrinted)
            try store(filename, Data(pages.post(title: title, date: date, body: body, sheet: sheet).utf8))
            let excerpt = try BlogMarkup.excerpt(article.story.plainText)
            cards.append(pages.card(title: title, date: date, excerpt: excerpt, cover: cover,
                                    url: filename, featured: index == 0))
        }
        try store("index.html", Data(pages.index(cards: cards).utf8))
        if !omissions.isEmpty {
            let ordered = omissions.sorted { ($0.datePrinted ?? .distantPast) > ($1.datePrinted ?? .distantPast) }
            let entries = try ordered.map {
                (title: try BlogMarkup.copy($0.title), date: pages.date($0.datePrinted, showUnknown: true))
            }
            try store("missed.html", Data(pages.missed(entries).utf8))
        }
        return try BlogEdition(files: files, limits: limits)
    }
}
