import SwiftUI
import UniformTypeIdentifiers
import FilamentLabCore
import FilamentLabImport
import FilamentLabStorage

struct AttachmentEditor: View {
    @Bindable var state: AttachmentImportState
    let text: InterfaceText
    let stage: URL
    let limits: ImportLimits
    @State private var choosing = false

    var body: some View {
        Section(text(.attachments)) {
            ForEach($state.drafts) { $draft in
                DisclosureGroup {
                    DiagnosticLabels(report: draft.attachment.report, text: text)
                    ForEach($draft.attachment.report.observations) { $observation in
                        VStack(alignment: .leading, spacing: 5) {
                            ObservationLabel(observation: observation,
                                             conflict: state.conflicts.contains(ObservationConflict(observation)),
                                             text: text)
                            TextField(text(.manualCorrection), text: Binding(
                                get: { observation.correction ?? "" },
                                set: { value in
                                    observation.correction = value.isEmpty ? nil : value
                                }
                            ))
                            .accessibilityLabel(Text(text.metadata(observation.field) + " · " + text(.manualCorrection)))
                        }
                    }
                } label: {
                    AttachmentLabel(attachment: draft.attachment, text: text)
                }
                Toggle(draft.attachment.report.requiresOpaqueConfirmation ?
                        text(.keepOpaque) : text(.confirmMetadata), isOn: $draft.attachment.confirmed)
                Button(role: .destructive) {
                    let id = draft.id
                    state.drafts.removeAll { $0.id == id }
                } label: {
                    Label(text(.removeAttachment), systemImage: "minus.circle")
                }
                .buttonStyle(.borderless)
            }
            Button { choosing = true } label: {
                Label(text(.addAttachment), systemImage: "doc.badge.plus")
            }
            .disabled(state.busy || state.drafts.count >= limits.files)
            if let progress = state.progress {
                ProgressView(value: progress) { Text(text(.readingAttachments)) }
                Button(text(.cancelImport)) { state.cancel() }
            }
            if state.rejectedCount > 0 {
                Text(text(.filesNotImported) + " " + state.rejectedCount.formatted())
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let issue = state.issue {
                Text(text.error(issue)).font(.caption).foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.data], allowsMultipleSelection: true) {
            state.add($0, staging: stage, limits: limits)
        }
    }
}

struct AttachmentDetails: View {
    let attachments: [PrintAttachment]
    let attemptID: UUID
    let store: PrintStore?
    let text: InterfaceText
    @State private var geometry: PrintAttachment?

    var body: some View {
        if !attachments.isEmpty {
            let conflicts = ObservationConflict.find(in: attachments.map(\.report))
            VStack(alignment: .leading, spacing: 8) {
                Text(text(.attachments)).font(.subheadline.weight(.semibold))
                ForEach(attachments) { attachment in
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 8) {
                            if let store {
                                HStack {
                                    if attachment.report.format.canPreviewGeometry {
                                        Button { geometry = attachment } label: {
                                            Label(text.local("Anteprima 3D", "3D preview"), systemImage: "cube")
                                        }
                                    }
                                    OriginalDownloadButton(original: .attachment(attachment.id),
                                                           attemptID: attemptID, store: store, text: text)
                                }
                            }
                            DiagnosticLabels(report: attachment.report, text: text)
                            ForEach(attachment.report.observations) { observation in
                                ObservationLabel(observation: observation,
                                                 conflict: conflicts.contains(ObservationConflict(observation)), text: text)
                                if let correction = observation.correction {
                                    LabeledContent(text(.manualCorrection), value: correction)
                                }
                            }
                        }
                        .padding(.vertical, 7)
                    } label: { AttachmentLabel(attachment: attachment, text: text) }
                }
            }
            .padding(.top, 5)
            .sheet(item: $geometry) { attachment in
                if let store {
                    GeometryPreviewSheet(attachment: attachment, attemptID: attemptID, store: store, text: text)
                }
            }
        }
    }
}

private struct AttachmentLabel: View {
    let attachment: PrintAttachment
    let text: InterfaceText

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(attachment.name).lineLimit(1).truncationMode(.middle)
            Text(text.format(attachment.report.format) + " · " + text.role(attachment.role))
                .font(.caption).foregroundStyle(.secondary)
            if let date = attachment.fileModifiedAt {
                Text(text.kind(.fileModification) + " · " + text.printDate(date))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct DiagnosticLabels: View {
    let report: ImportReport
    let text: InterfaceText

    var body: some View {
        ForEach(report.warnings, id: \.self) { warning in
            Label(text.warning(warning), systemImage: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct ObservationLabel: View {
    let observation: MetadataObservation
    let conflict: Bool
    let text: InterfaceText

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            LabeledContent(text.metadata(observation.field), value: displayedValue)
            let details = [text.kind(observation.kind), text.scopeName(observation.scope), observation.source]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            Text(details).font(.caption).foregroundStyle(.secondary)
            if conflict {
                Label(text(.inconsistentValues), systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .textSelection(.enabled)
    }

    private var displayedValue: String {
        if observation.field == .support {
            return observation.value == "true" ? text(.yes) : text(.no)
        }
        return [observation.value, observation.unit ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
