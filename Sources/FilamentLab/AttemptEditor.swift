import SwiftUI
import UniformTypeIdentifiers
import FilamentLabCore
import FilamentLabStorage
import FilamentLabImport

struct EntrySheet: Identifiable {
    let id = UUID()
    let modelID: UUID?
    var model: PrintModel?
    var attempt: PrintAttempt?
    var photos: [PrintPhoto] = []
}

struct AttemptEditor: View {
    private let entry: EntrySheet
    private let models: [PrintModel]
    private let text: InterfaceText
    private let configuration: Configuration
    private let stage: URL
    private let save: (PrintModel, PrintAttempt, [PrintPhoto], [AttachmentDraft]) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedModel: UUID?
    @State private var draftModel = PrintModel()
    @State private var attempt: PrintAttempt
    @State private var parameters: PrintParameterDraft
    @State private var confirmingOverwrite = false
    @State private var chosenDate: Date
    @State private var photos: [PrintPhoto]
    @State private var importer: AttachmentImportState
    @State private var choosingPhotos = false
    @State private var loadingPhotos = false
    @State private var photoTask: Task<Void, Never>?
    @State private var issue: Error?

    init(entry: EntrySheet, models: [PrintModel], text: InterfaceText, configuration: Configuration,
         stage: URL, save: @escaping (PrintModel, PrintAttempt, [PrintPhoto], [AttachmentDraft]) throws -> Void) {
        self.entry = entry
        self.models = models
        self.text = text
        self.configuration = configuration
        self.stage = stage
        self.save = save
        let draft = entry.attempt ?? PrintAttempt(modelID: UUID())
        _attempt = State(initialValue: draft)
        _selectedModel = State(initialValue: entry.modelID)
        let today = Date.now
        _chosenDate = State(initialValue: draft.date ?? today)
        _photos = State(initialValue: entry.photos)
        _importer = State(initialValue: AttachmentImportState(existing: draft.attachments ?? []))
        _parameters = State(initialValue: PrintParameterDraft(attempt: draft, locale: text.language.locale,
                                                               defaultDate: entry.attempt == nil ? today : nil))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "square.and.pencil").foregroundStyle(Color.accentColor)
                Text(entry.attempt == nil ? text(.newPrint) :
                        text(.editAttempt)).font(.title2.bold())
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            Divider()
            Form {
                modelSection
                attemptSection
                settingsSection
                comparisonSection
                photoSection
                AttachmentEditor(state: importer, text: text, stage: stage, limits: configuration.imports)
                Section(text(.observations)) {
                    TextField(text(.attemptNotes), text: $attempt.notes, axis: .vertical)
                        .lineLimit(3...7)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if let issue {
                    Text(text.error(issue)).font(.caption).foregroundStyle(.red)
                        .accessibilityLabel(text.error(issue))
                }
                Spacer()
                Button(text(.cancel), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(text(.save), action: persist)
                    .keyboardShortcut(.defaultAction)
                    .disabled(loadingPhotos || importer.busy || importer.needsConfirmation || (selectedModel == nil && draftModel.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
            .padding(16)
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 470, idealHeight: 650)
        .fileImporter(isPresented: $choosingPhotos, allowedContentTypes: [.jpeg, .png, .heic, .heif, .tiff],
                      allowsMultipleSelection: true, onCompletion: importPhotos)
        .onChange(of: importer.drafts.map(\.attachment)) { before, after in
            parameters.updateAttachments(before: before, after: after)
            confirmingOverwrite = !parameters.overwrites.isEmpty
        }
        .alert(text(.overwritePrintParameters), isPresented: $confirmingOverwrite) {
            Button(text(.keepPrintParameters), role: .cancel) { parameters.discardOverwrites() }
            Button(text(.replacePrintParameters), role: .destructive) {
                parameters.confirmOverwrites(attachments: importer.drafts.map(\.attachment))
            }
        } message: {
            Text(parameters.overwrites.map { replacement in
                text.printParameter(replacement.field) + "  " + display(replacement.current) + " → " + display(replacement.proposed)
            }.joined(separator: "\n"))
        }
        .onDisappear { photoTask?.cancel(); importer.cancel() }
        .environment(\.locale, text.language.locale)
    }

    private var modelSection: some View {
        Section(text(.model)) {
            if let model = entry.model {
                LabeledContent(text(.model), value: model.title)
            } else {
                if !models.isEmpty {
                    Picker(text(.model), selection: $selectedModel) {
                        Text(text(.createAModel)).tag(nil as UUID?)
                        ForEach(models) { model in Text(model.title).tag(Optional(model.id)) }
                    }
                }
                if selectedModel == nil {
                    ModelFields(model: $draftModel, text: text)
                }
            }
        }
    }

    private var attemptSection: some View {
        Section(text(.printAttempt)) {
            Toggle(text(.knownDate), isOn: Binding(
                get: { parameters.date != nil },
                set: { known in
                    if let date = parameters.date { chosenDate = date }
                    parameters.setDate(known ? chosenDate : nil)
                }
            ))
            if parameters.date != nil {
                DatePicker(text(.date), selection: Binding(
                    get: { parameters.date ?? chosenDate },
                    set: { parameters.setDate($0) }
                ), displayedComponents: .date)
                importedLabel(.date)
            }
            attemptText(.printer)
            attemptText(.material)
            TextField(text(.filamentMaker), text: $attempt.filamentMaker)
            attemptText(.color)
            Picker(text(.outcome), selection: $attempt.outcome) {
                ForEach(PrintOutcome.allCases) { value in Text(text.outcome(value)).tag(value) }
            }
        }
    }

    @ViewBuilder private func attemptText(_ field: PrintAttemptTextField) -> some View {
        let parameter = PrintParameter.attemptText(field)
        TextField(text.printParameter(parameter), text: Binding(
            get: { parameters.text(field) },
            set: { parameters.setText($0, for: field) }
        ))
        importedLabel(parameter)
    }

    private var settingsSection: some View {
        Section(text(.manuallyEnteredSettings)) {
            ForEach(Measurement.allCases) { measurement in
                let field = PrintParameter.measurement(measurement)
                TextField(text(measurement.label), text: Binding(
                    get: { parameters.measurement(measurement) },
                    set: { parameters.setMeasurement($0, for: measurement) }
                ))
                importedLabel(field)
                if parameters.sources[field] == nil, !parameters.measurement(measurement).isEmpty {
                    if measurement == .duration { quantityPicker(.duration, basis: $attempt.durationBasis) }
                    if measurement == .grams { quantityPicker(.grams, basis: $attempt.filamentBasis) }
                }
            }
            TextField(text(.currency), text: $attempt.currency)
            Picker(text(.supports), selection: Binding(
                get: { parameters.supports },
                set: { parameters.setSupports($0) }
            )) {
                Text(text(.unknownSupports)).tag(nil as Bool?)
                Text(text(.yes)).tag(Optional(true))
                Text(text(.no)).tag(Optional(false))
            }
            importedLabel(.supports)
        }
    }

    private func quantityPicker(_ field: Measurement, basis: Binding<RecordedQuantityBasis?>) -> some View {
        Picker(text.quantityLabel(field), selection: basis) {
            Text(text.quantityBasis(nil)).tag(nil as RecordedQuantityBasis?)
            ForEach(RecordedQuantityBasis.allCases, id: \.self) { value in
                Text(text.quantityBasis(value)).tag(Optional(value))
            }
        }
    }

    private var comparisonSection: some View {
        Section(text.comparison(.context)) {
            TextField(text.comparisonDimension(.revision), text: contextField(\.revision))
            TextField(text.comparisonDimension(.part), text: contextField(\.part))
            TextField(text.comparisonDimension(.plate), text: contextField(\.plate))
            TextField(text.comparisonDimension(.profile), text: contextField(\.profile))
        }
    }

    private func contextField(_ field: WritableKeyPath<PrintComparisonContext, String>) -> Binding<String> {
        Binding {
            attempt.comparisonContext?[keyPath: field] ?? ""
        } set: { value in
            var context = attempt.comparisonContext ?? PrintComparisonContext()
            context[keyPath: field] = value
            attempt.comparisonContext = context
        }
    }

    @ViewBuilder private func importedLabel(_ field: PrintParameter) -> some View {
        if let source = parameters.sources[field] {
            Text(text.importedSetting(source)).font(.caption).foregroundStyle(.secondary)
                .accessibilityLabel(text.printParameter(field) + " · " + text.importedSetting(source))
        }
    }

    private func display(_ input: PrintParameterDraft.Input) -> String {
        switch input {
        case let .number(raw), let .text(raw): raw
        case let .support(value): value == true ? text(.yes) : text(.no)
        case let .date(value, _): text.printDate(value)
        }
    }

    private var photoSection: some View {
        Section(text(.photos)) {
            ForEach(photos) { photo in
                HStack {
                    PhotoThumbnail(photo: photo, side: 46)
                    Text(text(.photo) + " \((photos.firstIndex(where: { $0.id == photo.id }) ?? 0) + 1)")
                    Spacer()
                    Button(role: .destructive) { photos.removeAll { $0.id == photo.id } } label: {
                        Label(text(.removePhoto), systemImage: "minus.circle")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
            Button { choosingPhotos = true } label: {
                Label(text(.addPhotos), systemImage: "photo.badge.plus")
            }
            .disabled(loadingPhotos || photos.count >= configuration.photosPerAttempt)
            if loadingPhotos { ProgressView().controlSize(.small) }
        }
    }

    private func persist() {
        do {
            let model = entry.model ?? models.first(where: { $0.id == selectedModel }) ?? draftModel
            var value = attempt
            value.modelID = model.id
            try parameters.save(into: &value)
            try save(model, value, photos, importer.drafts)
            dismiss()
        } catch { issue = error }
    }

    private func importPhotos(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            guard urls.count <= configuration.photosPerAttempt - photos.count else { throw ArchiveError.tooLarge }
            let configuration = configuration
            loadingPhotos = true
            photoTask = Task {
                defer { loadingPhotos = false }
                do {
                    let loaded = try await withThrowingTaskGroup(of: [PrintPhoto].self) { group in
                        group.addTask {
                            try urls.map {
                                try Task.checkCancellation()
                                return try PrintPhoto.read($0, configuration: configuration)
                            }
                        }
                        return try await group.next() ?? []
                    }
                    if !Task.isCancelled {
                        photos.append(contentsOf: loaded)
                        issue = nil
                    }
                } catch {
                    if !Task.isCancelled { issue = error }
                }
            }
        } catch { issue = error }
    }
}
