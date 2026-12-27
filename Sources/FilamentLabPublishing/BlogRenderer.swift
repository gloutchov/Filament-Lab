import Foundation
import FilamentLabCore

package enum BlogRenderer {
    package static func render(_ inputs: [BlogInput], italian: Bool, limits: BlogLimits) throws -> BlogEdition {
        guard !inputs.isEmpty else { throw BlogError.empty }
        guard inputs.count <= limits.articles else { throw BlogError.tooLarge }
        let label = italian ? "Diario di stampa" : "Print journal"
        var files: [String: Data] = [".nojekyll": Data(), "theme.css": Data(styles.utf8)]
        var sections: [String] = []
        var remaining = limits.editionBytes - files.values.reduce(0, { $0 + $1.count })
        for (index, input) in inputs.enumerated() {
            try Task.checkCancellation()
            var images: [UUID: String] = [:]
            let captions = Dictionary(uniqueKeysWithValues: input.article.photos.map { ($0.id, $0.caption) })
            for (position, image) in input.images.enumerated() {
                try Task.checkCancellation()
                guard files.count + 3 <= limits.assets else { throw BlogError.tooLarge }
                let filename = "photo-\(index + 1)-\(position + 1).jpg"
                let bytes = try BlogImage.jpeg(image.data, limits: limits)
                remaining -= bytes.count
                guard remaining >= 0 else { throw BlogError.tooLarge }
                files[filename] = bytes
                images[image.id] = filename
            }
            let body = try story(input.article.story, captions: captions, images: images)
            let sheet = try input.sheet.map(technicalSheet) ?? ""
            let section = "<article><h2>\(try copy(input.article.title))</h2><div class=\"story\">\(body)</div>\(sheet)</article>"
            remaining -= section.utf8.count
            guard remaining >= 0 else { throw BlogError.tooLarge }
            sections.append(section)
        }
        let html = """
        <!doctype html>
        <html lang="\(italian ? "it" : "en")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' filament-preview:; style-src 'self' filament-preview:; base-uri 'none'; form-action 'none'">
        <meta name="referrer" content="no-referrer">
        <title>\(label) · Filament Lab</title>
        <link rel="stylesheet" href="theme.css">
        </head>
        <body><header><p>Filament Lab</p><h1>\(label)</h1></header>
        <main>\(sections.joined(separator: "\n"))</main></body>
        </html>
        """
        files["index.html"] = Data(html.utf8)
        return try BlogEdition(files: files, limits: limits)
    }

    private static func story(_ document: StoryDocument, captions: [UUID: String],
                              images: [UUID: String]) throws -> String {
        // Check adjacent runs as well, since formatting can split a path across runs.
        _ = try copy(document.plainText)
        var html = ""
        var paragraph = ""
        var style = StoryStyle()

        func finishParagraph() {
            guard !paragraph.isEmpty else { return }
            let element = style.quote ? "blockquote" : "p"
            html += "<\(element) class=\"align-\(style.alignment.rawValue)\">\(paragraph)</\(element)>"
            paragraph = ""
        }

        for run in document.runs {
            switch run {
            case let .text(value, nextStyle):
                if paragraph.isEmpty { style = nextStyle }
                let lines = value.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
                for (index, line) in lines.enumerated() {
                    if index > 0 {
                        if paragraph.isEmpty { html += "<br>" }
                        finishParagraph()
                        style = nextStyle
                    }
                    if !line.isEmpty { paragraph += try inline(String(line), style: nextStyle) }
                }
            case let .image(id):
                guard let image = images[id] else { continue }
                finishParagraph()
                let caption = try copy(captions[id, default: ""])
                html += "<figure class=\"photo-\(document.placement(of: id).rawValue)\"><img src=\"\(image)\" alt=\"\(caption)\">"
                if !caption.isEmpty { html += "<figcaption>\(caption)</figcaption>" }
                html += "</figure>"
            case .note: continue
            }
        }
        finishParagraph()
        return html
    }

    private static func inline(_ value: String, style: StoryStyle) throws -> String {
        var html = try copy(value)
        if style.bold { html = "<strong>\(html)</strong>" }
        if style.italic { html = "<em>\(html)</em>" }
        if style.underline { html = "<span class=\"underline\">\(html)</span>" }
        if style.baseline == .superscript { html = "<sup>\(html)</sup>" }
        if style.baseline == .subscriptText { html = "<sub>\(html)</sub>" }
        if let size = style.fontSize, StoryStyle.fontSizes.contains(size) {
            html = "<span class=\"size-\(size)\">\(html)</span>"
        }
        if let link = style.link, let url = StoryWebLink.url(link), let host = url.host?.lowercased(),
           host.contains("."), !host.hasSuffix(".local"), !host.hasSuffix(".localhost"),
           host.contains(where: \.isLetter), !host.contains(":") {
            let href = try copy(url.absoluteString)
            html = "<a href=\"\(href)\" rel=\"noreferrer noopener\">\(html)</a>"
        }
        return html
    }

    private static func technicalSheet(_ sheet: StorySheet) throws -> String {
        let lines = try sheet.lines.map { "<dt>\(try copy($0.label))</dt><dd>\(try copy($0.value))</dd>" }.joined()
        return "<section class=\"sheet\"><h3>\(try copy(sheet.heading))</h3><dl>\(lines)</dl></section>"
    }

    private static func copy(_ value: String) throws -> String {
        let decoded = value.removingPercentEncoding ?? value
        let paths = #"(?i)(file\s*://|(?:^|[\s\"'(=])(?:/(?:Users|Volumes|private|var|tmp|home|mnt|media)/|[A-Z]:[\\/]|\\\\))"#
        guard decoded.range(of: paths, options: .regularExpression) == nil else { throw BlogError.privateText }
        return value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static let styles = """
    :root{color-scheme:light dark;--paper:#faf8f3;--ink:#212720;--muted:#465a4a;--line:#c8cec0;--accent:#245b46}
    @media(prefers-color-scheme:dark){:root{--paper:#171d19;--ink:#edf0e7;--muted:#bac9bb;--line:#49584d;--accent:#99d9b2}}
    *{box-sizing:border-box}body{margin:0;background:var(--paper);color:var(--ink);font:1.04rem/1.65 system-ui,sans-serif}
    header,main{max-width:52rem;margin:auto;padding-inline:clamp(1rem,5vw,3rem)}header{padding-top:clamp(2rem,8vw,5rem)}
    header p{color:var(--accent);font-weight:700;letter-spacing:.08em}h1,h2,h3{line-height:1.1;overflow-wrap:anywhere}
    h1,h2{font-family:Georgia,serif;font-weight:400}h1{font-size:clamp(2.6rem,9vw,5rem);margin:.1em 0 .65em}
    main{padding-bottom:4rem}article{border-top:1px solid var(--line);padding-block:1.6rem 2.5rem}
    h2{font-size:clamp(1.9rem,5vw,3rem);margin:.2em 0 .7em}.story{display:flow-root;overflow-wrap:anywhere}
    .story p{white-space:pre-wrap;margin:0 0 .68em}.align-left{text-align:left}.align-right{text-align:right}
    .align-center{text-align:center}.align-justified{text-align:justify}.underline{text-decoration:underline}
    blockquote{margin:.5rem 0 1rem;border-inline-start:3px solid var(--accent);padding-inline-start:1rem}
    a{color:var(--accent)}a:focus-visible{outline:2px solid currentColor;outline-offset:3px}
    figure{margin:.6rem 0 1.15rem}figure img{display:block;width:100%;height:auto;border-radius:.32rem}
    figcaption{font-size:.875rem;color:var(--muted);margin-top:.35rem}
    .photo-left,.photo-right{width:42%}.photo-left{float:left;margin-right:1rem}.photo-right{float:right;margin-left:1rem}
    .sheet{margin-top:1.5rem;border-top:1px solid var(--line)}dl{display:grid;grid-template-columns:1fr 1.4fr;gap:.45rem 1rem}
    dt,dd{margin:0;overflow-wrap:anywhere}dt{font-weight:600}dd{color:var(--muted)}
    @media(max-width:34rem){.photo-left,.photo-right{float:none;width:100%;margin-inline:0}}
    """ + StoryStyle.fontSizes.map { ".size-\($0){font-size:\(Double($0) / 15)em}" }.joined()
}
