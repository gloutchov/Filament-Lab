import SwiftUI
import FilamentLabCore

struct PDFContentOptions: View {
    let catalog: PrintDataCatalog
    let text: InterfaceText
    @Binding var selection: PrintDataSelection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(text(.includePrintData), isOn: $selection.enabled)
            if selection.enabled {
                let rows = catalog.visibleRows(for: selection)
                Toggle(text(.includeEmptyFields), isOn: $selection.includeEmpty)
                Divider()
                if rows.isEmpty {
                    Text(text(.noPrintData)).foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 9) {
                            ForEach(rows) { row in
                                Toggle(isOn: selected(row.id)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.label)
                                        Text(row.value).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxHeight: 300)
                }
                HStack {
                    Button(text(.selectPDFRows)) { selection.selected.formUnion(rows.map(\.id)) }
                        .disabled(rows.allSatisfy { selection.selected.contains($0.id) })
                    Button(text(.clearPDFRows)) { selection.selected.removeAll() }
                        .disabled(selection.selected.isEmpty)
                }
            }
            HStack {
                Spacer()
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 455)
        .toggleStyle(.checkbox)
    }

    private func selected(_ id: PrintParameter) -> Binding<Bool> {
        Binding(get: { selection.selected.contains(id) }, set: { include in
            if include { selection.selected.insert(id) }
            else { selection.selected.remove(id) }
        })
    }
}
