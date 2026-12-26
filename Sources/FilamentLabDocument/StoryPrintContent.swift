// Adapted from Dream Atlas v0.23.0 under Apache-2.0. See NOTICE.

import AppKit
import FilamentLabCore

@MainActor
enum StoryPrintContent {
    static func mainText(_ draft: ArticleCanvasDraft, limits: StoryLimits, locale: Locale, width: CGFloat,
                         imageHeight: CGFloat) -> NSAttributedString {
        let output = NSMutableAttributedString()
        var title = StoryStyle()
        title.bold = true
        title.fontSize = 25
        var date = StoryStyle()
        date.fontSize = 10
        output.append(paper(draft.title + "\n", style: title, limits: limits))
        if let day = draft.date {
            output.append(paper(day.formatted(.dateTime.year().month().day().locale(locale)) + "\n", style: date,
                                limits: limits))
        }
        output.append(paper("\n", limits: limits))
        let images = Dictionary(draft.images.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var number = 0
        for run in draft.story.runs {
            switch run {
            case let .text(value, style):
                output.append(paper(value, style: style, limits: limits))
            case let .image(id):
                guard let image = images[id], let original = NSImage(data: image.data) else { continue }
                if !output.string.hasSuffix("\n") { output.append(paper("\n", limits: limits)) }
                var photoStyle = StoryStyle()
                let placement = draft.story.placement(of: id)
                if placement == .right { photoStyle.alignment = .right }
                let photoWidth = placement == .block ? width : width * 0.56
                original.size = StoryPresentation.imageSize(original.size, width: photoWidth, height: imageHeight)
                let attachment = NSTextAttachment()
                attachment.attachmentCell = NSTextAttachmentCell(imageCell: original)
                let graphic = NSMutableAttributedString(attributedString: NSAttributedString(attachment: attachment))
                graphic.addAttributes(StoryPresentation.attributes(photoStyle, limits: limits, paper: true),
                                      range: NSRange(location: 0, length: graphic.length))
                output.append(graphic)
                if !image.caption.isEmpty {
                    var caption = photoStyle
                    caption.fontSize = 11
                    caption.italic = true
                    output.append(paper("\n" + image.caption, style: caption, limits: limits))
                }
                output.append(paper("\n", limits: limits))
            case let .note(note):
                number += 1
                var style = StoryStyle()
                style.baseline = .superscript
                let marker = NSMutableAttributedString(attributedString: paper(String(number), style: style, limits: limits))
                marker.addAttribute(.storyNoteID, value: note.id as NSUUID, range: NSRange(location: 0, length: marker.length))
                output.append(marker)
            }
        }
        var heading = StoryStyle()
        heading.bold = true
        heading.fontSize = 17
        output.append(paper("\n\n" + draft.sheet.heading + "\n", style: heading, limits: limits))
        for row in draft.sheet.lines {
            output.append(paper(row.label + ": " + row.value + "\n", limits: limits))
        }
        return output
    }

    static func footnote(_ note: StoryNote, number: Int, limits: StoryLimits) -> NSAttributedString {
        var style = StoryStyle()
        style.fontSize = 10
        let body = NSMutableAttributedString(attributedString: paper(note.text, style: style, limits: limits))
        style.bold = true
        body.insert(paper(String(number) + ". ", style: style, limits: limits), at: 0)
        return body
    }

    static func continuation(number: Int, limits: StoryLimits, locale: Locale) -> NSAttributedString {
        var style = StoryStyle()
        style.fontSize = 10
        style.italic = true
        let label = locale.language.languageCode?.identifier == "it" ? " (continua)" : " (continued)"
        return paper(String(number) + "." + label, style: style, limits: limits)
    }

    private static func paper(_ text: String, style: StoryStyle = StoryStyle(), limits: StoryLimits) -> NSAttributedString {
        NSAttributedString(string: text, attributes: StoryPresentation.attributes(style, limits: limits, paper: true))
    }
}
