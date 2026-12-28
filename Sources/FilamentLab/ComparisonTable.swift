import SwiftUI
import FilamentLabCore
import FilamentLabStorage

struct ComparisonTable: View {
    let columns: [ComparisonColumn]
    let attemptNumbers: [UUID: Int]
    let store: PrintStore
    let text: InterfaceText

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                row(text(.printAttempt)) { column in
                    VStack(alignment: .leading, spacing: 4) {
                        let printer = column.attempt.printer
                        let rank = attemptNumbers[column.id] ?? 0
                        let title = "#\(rank) · " + (printer.isEmpty ? text(.unknownPrinter) : printer)
                        Text(title).font(.headline).lineLimit(2).help(title)
                        Text(text.printDate(column.attempt.date)).foregroundStyle(.secondary)
                        if column.id == columns.first?.id {
                            Label(text.comparison(.reference), systemImage: "pin").foregroundStyle(Color.accentColor)
                        }
                        if column.attempt.archived { Label(text(.archived), systemImage: "archivebox") }
                    }
                    .accessibilityAddTraits(.isHeader)
                }
                row(text(.outcome)) { column in
                    if column.attempt.outcome == .unknown { missing } else { Text(text.outcome(column.attempt.outcome)) }
                }
                row(text(.photos)) { ComparisonPhotoCell(attemptID: $0.id, store: store, text: text) }
                ForEach(ComparisonDimension.allCases) { dimension in
                    row(text.comparisonDimension(dimension)) { value(dimension.value(in: $0.attempt)) }
                }
                row(text(.material)) { field(.attemptText(.material), of: $0) }
                row(text(.filamentMaker)) { value($0.attempt.filamentMaker) }
                row(text(.color)) { field(.attemptText(.color), of: $0) }
                ForEach(Measurement.allCases) { measurement in
                    row(text(measurement.label)) { field(.measurement(measurement), of: $0) }
                }
                row(text(.supports)) { field(.supports, of: $0) }
                row(text.comparison(.estimates)) { column in
                    if column.estimates.isEmpty { missing }
                    else { ComparisonEstimateList(column: column, text: text) }
                }
            }
            .padding(12)
        }
        .defaultScrollAnchor(.topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func row<Cell: View>(_ title: String,
                                             @ViewBuilder cell: @escaping (ComparisonColumn) -> Cell) -> some View {
        GridRow(alignment: .top) {
            Text(title).font(.callout.weight(.semibold))
                .frame(width: 128, alignment: .leading)
                .padding(9)
                .accessibilityAddTraits(.isHeader)
            ForEach(columns) { column in
                cell(column)
                    .frame(width: 192, alignment: .leading)
                    .padding(9)
            }
        }
        Divider().gridCellUnsizedAxes(.horizontal)
    }

    private var missing: some View {
        Text("—").foregroundStyle(.secondary).accessibilityLabel(text(.unknown))
    }

    @ViewBuilder private func value(_ raw: String) -> some View {
        if raw.isEmpty { missing }
        else { Text(raw).lineLimit(3).help(raw).textSelection(.enabled) }
    }

    @ViewBuilder private func field(_ field: PrintParameter, of column: ComparisonColumn) -> some View {
        if let evidence = column.fields[field] {
            let sourceLabel = text.comparisonEvidence(evidence)
            let origin = evidence.source.flatMap { text.comparisonSource($0, attempt: column.attempt) }
            VStack(alignment: .leading, spacing: 3) {
                switch evidence.value {
                case let .number(number):
                    if case let .measurement(measurement) = field {
                        Text(text.comparisonNumber(number, for: measurement, currency: column.attempt.currency))
                            .monospacedDigit().textSelection(.enabled)
                        if measurement == .cost, column.attempt.currency.isEmpty {
                            Text(text.comparison(.unknownCurrency)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                case let .flag(flag): Text(text(flag ? .yes : .no))
                case let .text(raw): value(raw)
                case let .date(date): Text(text.printDate(date))
                }
                Text(sourceLabel).font(.caption).foregroundStyle(.secondary)
                    .help([sourceLabel, origin].compactMap { $0 }.joined(separator: "\n"))
                if case let .measurement(measurement) = field, let reference = columns.first,
                   let difference = column.difference(measurement, from: reference) {
                    Text(text.comparisonDifference(difference, field: measurement, currency: column.attempt.currency))
                        .font(.caption.weight(.medium)).monospacedDigit()
                }
            }
        } else {
            missing
        }
    }
}

private struct ComparisonEstimateList: View {
    let column: ComparisonColumn
    let text: InterfaceText
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(text.comparison(.estimates) + " (\(column.estimates.count))", systemImage: "doc.text")
                .lineLimit(2)
        }
        .popover(isPresented: $showing) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(column.estimates.enumerated()), id: \.offset) { _, reading in
                        if case let .measurement(field) = reading.field, case let .number(number) = reading.value {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(text(field.label) + " · " + text.comparisonNumber(number, for: field, currency: ""))
                                    .font(.callout.bold())
                                Text(text.importedSetting(reading.source))
                                if let origin = text.comparisonSource(reading.source, attempt: column.attempt) {
                                    Text(origin).foregroundStyle(.secondary)
                                }
                            }
                            Divider()
                        }
                    }
                }
                .padding()
                .textSelection(.enabled)
            }
            .frame(width: 340, height: 220)
        }
    }
}

private struct ComparisonPhotoCell: View {
    let attemptID: UUID
    let store: PrintStore
    let text: InterfaceText
    @State private var ids: [UUID] = []
    @State private var position = 0
    @State private var thumbnail: CGImage?
    @State private var failed = false
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let thumbnail {
                Image(thumbnail, scale: 1, label: Text(text(.photo) + " \(position + 1)"))
                    .resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 116)
            } else if failed {
                Text(text.comparison(.photoUnavailable)).foregroundStyle(.secondary)
            } else if loaded {
                Text(text.comparison(.noPhoto)).foregroundStyle(.secondary)
            }
            if ids.count > 1 {
                HStack {
                    photoButton(.previousPhoto, icon: "chevron.left", step: -1).disabled(position == 0)
                    Text("\(position + 1) / \(ids.count)").font(.caption).monospacedDigit()
                    photoButton(.nextPhoto, icon: "chevron.right", step: 1).disabled(position == ids.count - 1)
                }
                .controlSize(.small)
            }
        }
        .task {
            do {
                ids = try store.comparisonPhotoIDs(for: attemptID)
                loadPhoto()
            } catch { failed = true }
            loaded = true
        }
    }

    private func photoButton(_ label: ComparisonKey, icon: String, step: Int) -> some View {
        Button {
            position += step
            loadPhoto()
        } label: {
            Label(text.comparison(label), systemImage: icon).labelStyle(.iconOnly)
        }
        .help(text.comparison(label))
    }

    private func loadPhoto() {
        guard ids.indices.contains(position) else { return }
        thumbnail = try? store.comparisonPhoto(id: ids[position], attemptID: attemptID)?.thumbnail(maxSize: 384)
        failed = thumbnail == nil
    }
}
