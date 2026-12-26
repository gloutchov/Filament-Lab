import SwiftUI
import FilamentLabCore

struct ModelFields: View {
    @Binding var model: PrintModel
    let text: InterfaceText

    var body: some View {
        TextField(text(.title), text: $model.title)
        TextField(text(.subject), text: $model.subject)
        TextField(text(.creator), text: $model.creator)
        TextField(text(.source), text: $model.source)
        TextField(text(.license), text: $model.license)
        TextField(text(.tags), text: $model.tags)
        TextField(text(.description), text: $model.notes, axis: .vertical).lineLimit(2...5)
    }
}

struct ModelEditor: View {
    @State var model: PrintModel
    let text: InterfaceText
    let onSave: (PrintModel) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var issue: Error?

    var body: some View {
        VStack {
            Text(text(.editModel)).font(.title2.bold()).padding(.top)
            Form { ModelFields(model: $model, text: text) }.formStyle(.grouped)
            HStack {
                if let issue { Text(text.error(issue)).foregroundStyle(.red) }
                Spacer()
                Button(text(.cancel)) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(text(.save)) {
                    do { try onSave(model); dismiss() } catch { issue = error }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(15)
        }
        .frame(width: 520, height: 490)
    }
}
