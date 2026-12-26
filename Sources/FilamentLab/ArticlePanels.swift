import SwiftUI
import FilamentLabCore
import FilamentLabStorage

struct ArticlePhotoPanel: View {
    enum Action { case add, move, change }

    let photos: [PrintPhoto]
    let placed: [ArticlePhoto]
    let story: StoryDocument
    let text: InterfaceText
    let apply: (UUID, String, StoryImagePlacement, Action) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: UUID?
    @State private var caption = ""
    @State private var placement: StoryImagePlacement = .block

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(text(.photos)).font(.headline)
                Spacer()
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        Button {
                            selected = photo.id
                            caption = placed.first(where: { $0.id == photo.id })?.caption ?? ""
                            placement = story.placement(of: photo.id)
                        } label: {
                            VStack {
                                PhotoThumbnail(photo: photo, side: 90)
                                Text("\(index + 1)").font(.caption)
                            }.padding(4)
                        }.buttonStyle(.plain)
                            .accessibilityLabel(text(.photo) + " \(index + 1)")
                            .background(selected == photo.id ? Color.accentColor.opacity(0.2) : .clear,
                                        in: .rect(cornerRadius: 6))
                    }
                }
            }
            if let id = selected {
                let exists = placed.contains { $0.id == id }
                TextField(text(.caption), text: $caption, axis: .vertical)
                    .lineLimit(1...3)
                Picker(text(.placement), selection: $placement) {
                    ForEach(StoryImagePlacement.allCases, id: \.self) { value in
                        Text(text.placement(value)).tag(value)
                    }
                }
                HStack {
                    if exists {
                        Button(text(.moveToCaret)) { applyAndClose(id, .move) }
                    }
                    Spacer()
                    Button(text(exists ? .apply : .insertAtCaret)) { applyAndClose(id, exists ? .change : .add) }
                        .buttonStyle(.borderedProminent)
                }.disabled(caption.utf8.count > 1_000)
            }
        }.padding(20).frame(width: 570)
    }

    private func applyAndClose(_ id: UUID, _ action: Action) {
        apply(id, caption, placement, action)
        dismiss()
    }
}

struct ArticleSourcesPanel: View {
    @Binding var sources: [ArticleSource]
    let text: InterfaceText
    @Environment(\.dismiss) private var dismiss
    @State private var value = ArticleSource()
    @State private var editing: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(text(.articleSources)).font(.headline)
                Spacer()
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            List {
                ForEach(sources) { source in
                    HStack {
                        Button(source.title) {
                            editing = source.id
                            value = source
                        }.buttonStyle(.plain)
                        Spacer()
                        Button(text(.removeSource)) {
                            sources.removeAll { $0.id == source.id }
                            if editing == source.id { clear() }
                        }
                    }
                }
            }.frame(height: 130)
            TextField(text(.title), text: $value.title)
            TextField(text(.sourceExcerpt), text: $value.excerpt, axis: .vertical).lineLimit(3...5)
            TextField(text(.sourceLink), text: $value.link)
            HStack {
                Button(text(.clearSource)) { clear() }
                Spacer()
                Button(text(editing == nil ? .addSource : .apply)) {
                    if let index = sources.firstIndex(where: { $0.id == editing }) {
                        sources[index] = value
                    } else { sources.append(value) }
                    clear()
                }
                .buttonStyle(.borderedProminent)
                .disabled((try? value.validate()) == nil || (editing == nil && sources.count >= 12))
            }
        }.padding(20).frame(width: 560)
    }

    private func clear() {
        editing = nil
        value = ArticleSource()
    }
}
