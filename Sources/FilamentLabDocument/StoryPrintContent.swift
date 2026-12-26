// Adapted from Dream Atlas v0.23.0 under Apache-2.0. See NOTICE.

import AppKit
import FilamentLabCore

@MainActor
enum StoryPrintContent {
    static func mainText(_ draft: ArticleCanvasDraft, sheet: StorySheet?, limits: StoryLimits, width: CGFloat,
                         pageHeight: CGFloat) -> NSAttributedString {
        let output = NSMutableAttributedString()
        var title = StoryStyle()
        title.bold = true
        title.fontSize = 25
        output.append(paper(draft.title + "\n", style: title, limits: limits))
        output.append(paper("\n", limits: limits))
        let images = Dictionary(draft.images.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var number = 0
        for run in draft.story.runs {
            switch run {
            case let .text(value, style):
                output.append(paper(value, style: style, limits: limits))
            case let .image(id):
                guard let image = images[id], let original = NSImage(data: image.data) else { continue }
                let placement = draft.story.placement(of: id)
                if placement != .block {
                    let photo = StoryPresentation.CaptionedPhoto(original, caption: image.caption,
                                                                width: StoryImageLayout.photoWidth(width),
                                                                height: min(245, pageHeight * 0.27), paper: true)
                    // Long captions can continue across pages in the block layout.
                    if photo.size.height <= pageHeight * 0.33 {
                        let placeholder = StoryPresentation.floatingPlaceholder()
                        let floating = graphic(placeholder, style: StoryStyle(), limits: limits)
                        floating.addAttribute(.storyPrintFloat,
                                              value: StoryImageLayout.FloatingPhoto(photo: photo, placement: placement),
                                              range: NSRange(location: 0, length: floating.length))
                        output.append(floating)
                        continue
                    }
                }
                if !output.string.hasSuffix("\n") { output.append(paper("\n", limits: limits)) }
                var photoStyle = StoryStyle()
                if placement == .right { photoStyle.alignment = .right }
                let photoWidth = placement == .block ? width : width * 0.56
                original.size = StoryPresentation.imageSize(original.size, width: photoWidth, height: pageHeight * 0.45)
                output.append(graphic(original, style: photoStyle, limits: limits))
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
        guard let sheet, !sheet.lines.isEmpty else { return output }
        var heading = StoryStyle()
        heading.bold = true
        heading.fontSize = 17
        output.append(paper("\n\n" + sheet.heading + "\n", style: heading, limits: limits))
        for row in sheet.lines {
            output.append(paper(row.label + ": " + row.value + "\n", limits: limits))
        }
        return output
    }

    private static func graphic(_ image: NSImage, style: StoryStyle, limits: StoryLimits) -> NSMutableAttributedString {
        let attachment = NSTextAttachment()
        attachment.attachmentCell = NSTextAttachmentCell(imageCell: image)
        let result = NSMutableAttributedString(attachment: attachment)
        result.addAttributes(StoryPresentation.attributes(style, limits: limits, paper: true),
                             range: NSRange(location: 0, length: result.length))
        return result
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
