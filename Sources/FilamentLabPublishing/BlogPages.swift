import Foundation

struct BlogPages {
    let italian: Bool
    let postCount: Int
    let hasOmissions: Bool
    let heading: String
    let authorURL: URL?

    func index() -> (start: String, end: String) {
        let page = layout(title: heading)
        let intro = """
        <main class="frame">
        <header class="journal-title"><img src="blog-logo.png" alt="" width="64" height="64">
        <h1 class="page-title">\(heading)</h1>\(authorHome)</header>
        <div class="feed">
        """
        return (page.start + "\n" + intro,
                "</div></main>\n" + page.end)
    }

    private var authorHome: String {
        guard let link = authorURL.flatMap({ try? BlogMarkup.copy($0.absoluteString) }) else { return "" }
        return """
        <a class="author-home" href="\(link)" aria-label="\(copy("Pagina dell’autore", "Author homepage"))" rel="noreferrer noopener"><span aria-hidden="true">⌂</span></a>
        """
    }

    func card(title: String, date: String, excerpt: String, cover: String, url: String, featured: Bool) -> String {
        let label = featured ? "<p class=\"eyebrow\">\(copy("Ultimo post", "Latest post"))</p>" : ""
        let intro = excerpt.isEmpty ? "" : "<p class=\"excerpt\">\(excerpt)</p>"
        let image = cover.isEmpty ? "" : "<a class=\"cover\" href=\"\(url)\" tabindex=\"-1\" aria-hidden=\"true\">\(cover)</a>"
        return """
        <article class="card\(featured ? " featured" : "")\(cover.isEmpty ? " no-cover" : "")">
        \(image)<div class="card-body">\(label)
        \(date)<h2><a href="\(url)">\(title)</a></h2>\(intro)
        </div></article>
        """
    }

    func post(title: String, date: String, body: String, sheet: String) -> String {
        document(title: title + " · " + heading, body: """
        <main class="frame reading">\(readingHeader)
        <article><header class="post-title">\(date)<h1>\(title)</h1></header>
        <div class="story">\(body)</div>\(sheet)</article></main>
        """)
    }

    func missed() -> (start: String, end: String) {
        let heading = copy("Cosa ti sei perso…", "What you missed…")
        let page = layout(title: heading + " · " + self.heading, showMissedLink: false)
        return (page.start + "\n" + """
        <main class="frame reading">\(readingHeader)
        <header class="post-title"><h1>\(heading)</h1></header><ul class="missed-list">
        """, "</ul></main>\n" + page.end)
    }

    private var readingHeader: String {
        """
        <header class="reading-header"><a class="back" href="index.html">\(copy("← Tutti i post", "← All posts"))</a>
        <p>\(heading)</p></header>
        """
    }

    func date(_ date: Date?, showUnknown: Bool = false) -> String {
        guard let date else {
            return showUnknown ? "<span class=\"date\">\(copy("Data non disponibile", "Date unavailable"))</span>" : ""
        }
        let human = DateFormatter()
        human.locale = Locale(identifier: italian ? "it_IT" : "en_US")
        human.calendar = Calendar(identifier: .gregorian)
        human.dateStyle = .medium
        let standard = ISO8601DateFormatter()
        standard.timeZone = .current
        standard.formatOptions = [.withFullDate]
        return "<time class=\"date\" datetime=\"\(standard.string(from: date))\">\(human.string(from: date))</time>"
    }

    private func document(title: String, body: String) -> String {
        let page = layout(title: title)
        return page.start + "\n" + body + "\n" + page.end
    }

    private func layout(title: String, showMissedLink: Bool = true) -> (start: String, end: String) {
        let missedLink = hasOmissions && showMissedLink ? "<a href=\"missed.html\">\(copy("Cosa ti sei perso…", "What you missed…"))</a>" : ""
        let number = postCount.formatted(.number.locale(Locale(identifier: italian ? "it_IT" : "en_US")))
        let count = postCount == 1 ? copy("post pubblicato", "published post") : copy("post pubblicati", "published posts")
        let start = """
        <!doctype html>
        <html lang="\(italian ? "it" : "en")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' filament-preview:; style-src 'self' filament-preview:; base-uri 'none'; form-action 'none'">
        <meta name="referrer" content="no-referrer">
        <title>\(title)</title>
        <link rel="icon" href="blog-logo.png" type="image/png">
        <link rel="stylesheet" href="theme.css">
        </head>
        <body>
        """
        let end = """
        <footer class="frame footer"><p>\(number) \(count)</p>\(missedLink)</footer>
        </body></html>
        """
        return (start, end)
    }

    private func copy(_ it: String, _ en: String) -> String { italian ? it : en }
}
