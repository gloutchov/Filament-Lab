import Foundation
import FilamentLabCore

enum BlogMarkup {
    static func story(_ document: StoryDocument, captions: [UUID: String],
                              images: [UUID: BlogRenderer.Image]) throws -> String {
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
                html += "<figure class=\"photo-\(document.placement(of: id).rawValue)\">" + image.html(alt: caption, lazy: true)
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

    static func technicalSheet(_ sheet: StorySheet) throws -> String {
        var groups: [(String?, [StorySheet.Line])] = []
        for line in sheet.lines {
            if let last = groups.indices.last, groups[last].0 == line.group {
                groups[last].1.append(line)
            } else {
                groups.append((line.group, [line]))
            }
        }
        let content = try groups.map { heading, rows in
            let title = try heading.map { "<h3>\(try copy($0))</h3>" } ?? ""
            let lines = try rows.map { "<dt>\(try copy($0.label))</dt><dd>\(try copy($0.value))</dd>" }.joined()
            return "\(title)<dl>\(lines)</dl>"
        }.joined()
        return "<section class=\"sheet\"><h2>\(try copy(sheet.heading))</h2>\(content)</section>"
    }

    static func copy(_ value: String) throws -> String {
        let decoded = value.removingPercentEncoding ?? value
        let paths = #"(?i)(file\s*://|(?:^|[\s\"'(=])(?:/(?:Users|Volumes|private|var|tmp|home|mnt|media)/|[A-Z]:[\\/]|\\\\))"#
        guard decoded.range(of: paths, options: .regularExpression) == nil else { throw BlogError.privateText }
        return value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    static func excerpt(_ prose: String) throws -> String {
        let words = prose.split(whereSeparator: \.isWhitespace)
        let normalized = words.joined(separator: " ")
        let limit = 210
        let preview: String
        if normalized.count > limit {
            let prefix = normalized.prefix(limit)
            preview = prefix.lastIndex(of: " ").map { String(prefix[..<$0]) } ?? String(prefix)
        } else {
            preview = words.dropLast().joined(separator: " ")
        }
        guard !preview.isEmpty else { return "" }
        return try copy(preview + "…")
    }
}
