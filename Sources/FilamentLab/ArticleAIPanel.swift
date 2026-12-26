import AppKit
import SwiftUI
import FilamentLabAI
import FilamentLabCore
import FilamentLabStorage

struct ArticleAIPanel: View {
    private enum Page {
        case configuration, review(PreparedDraft), suggestion(DraftSuggestion)
    }

    let entry: ArticleEntry
    let article: Article
    let photos: [PrintPhoto]
    let config: Configuration
    let text: InterfaceText
    let apply: (Article, DraftSuggestion) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var page: Page = .configuration
    @State private var provider: DraftProvider = .ollama
    @State private var model = ""
    @State private var portText = ""
    @State private var catalog: [String] = []
    @State private var keyInput = ""
    @State private var hasKey = false
    @State private var selected: Set<UUID> = []
    @State private var includeSources = false
    @State private var sourcesConfirmed = false
    @State private var vision = false
    @State private var errorText: String?
    @State private var operation: Task<Void, Never>?
    @State private var operationID: UUID?

    private var port: Int { Int(portText) ?? 0 }
    private var service: DraftService { DraftService(limits: config.aiLimits) }
    private var supportsKey: Bool { provider != .ollama }
    private var destination: String { provider.isRemote ? provider.destination : provider.destination + ":\(port)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(text(heading)).font(.headline)
                Spacer()
                Button(text(.close)) { cancel(); dismiss() }.keyboardShortcut(.cancelAction)
            }
            Divider()
            switch page {
            case .configuration: setup
            case let .review(request): review(request)
            case let .suggestion(suggestion): proposal(suggestion)
            }
            if operation != nil {
                HStack {
                    ProgressView(text(.aiWorking)).controlSize(.small)
                    Spacer()
                    Button(text(.cancel), action: cancel)
                }
            }
            if let errorText {
                Text(errorText).foregroundStyle(.red).accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(20)
        .frame(width: 650)
        .onAppear(perform: loadPreferences)
        .onChange(of: provider) { loadPreferences() }
        .onDisappear(perform: cancel)
    }

    private var heading: EditorialKey {
        switch page {
        case .configuration: .draftWithAI
        case .review: .reviewRequest
        case .suggestion: .chooseDraft
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(text(.provider), selection: $provider) {
                ForEach(DraftProvider.allCases) { candidate in
                    Text(candidate.name).tag(candidate)
                }
            }
            if !provider.isRemote {
                TextField(text(.localPort), text: $portText)
            }
            HStack {
                TextField(text(.aiModel), text: $model)
                Button(text(.loadCatalog), action: loadCatalog).disabled(provider.requiresKey && !hasKey)
                    .help(destination)
            }
            if !catalog.isEmpty {
                Menu(text(.selectModel)) {
                    ForEach(catalog, id: \.self) { value in Button(value) { model = value } }
                }
            }
            if supportsKey { credentials }
            if !photos.isEmpty { photoSelection }
            if !article.sources.isEmpty {
                Toggle(text(.includeSources), isOn: $includeSources)
            }
            HStack {
                Spacer()
                Button(text(.reviewRequest), action: prepare)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.disabled(operation != nil)
    }

    private var credentials: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(text(hasKey ? .keyStored : .noKey)).foregroundStyle(.secondary)
                Spacer()
                if hasKey {
                    Button(text(.forgetKey)) { updateKey(remove: true) }
                }
            }
            HStack {
                SecureField(text(.apiKey), text: $keyInput)
                Button(text(.saveKey)) { updateKey(remove: false) }.disabled(keyInput.isEmpty)
            }
        }
    }

    private var photoSelection: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(text(.selectDraftPhotos)).font(.subheadline)
            ScrollView(.horizontal) {
                HStack {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        VStack {
                            PhotoThumbnail(photo: photo, side: 65)
                            Toggle("\(index + 1)", isOn: Binding(get: { selected.contains(photo.id) }, set: { value in
                                if value, selected.count < config.imageLimits.maxPhotos { selected.insert(photo.id) }
                                if !value { selected.remove(photo.id) }
                            }))
                            .accessibilityLabel(text(.photo) + " \(index + 1)")
                            .disabled(!selected.contains(photo.id) && selected.count >= config.imageLimits.maxPhotos)
                        }
                    }
                }
            }
            if provider.supportsImages {
                Toggle(text(.useVision), isOn: $vision).disabled(selected.isEmpty)
            } else {
                Text(text(.textOnly)).foregroundStyle(.secondary)
            }
        }
    }

    private func review(_ request: PreparedDraft) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent(text(.aiDestination), value: destination)
            LabeledContent(text(.provider), value: request.provider.name)
            LabeledContent(text(.aiModel), value: request.model)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(request.instructions)
                    Text(request.input).font(.system(.caption, design: .monospaced))
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 250).textSelection(.enabled)
            if !request.images.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(request.images, id: \.id) { photo in
                            VStack {
                                if let image = NSImage(data: photo.jpeg) {
                                    Image(nsImage: image).resizable().scaledToFit().frame(width: 85, height: 75)
                                }
                                Text(photo.id).font(.caption)
                            }
                        }
                    }
                }
            }
            if request.hasSources { Toggle(text(.permitSources), isOn: $sourcesConfirmed) }
            HStack {
                Button(text(.cancel)) { page = .configuration; errorText = nil }
                Spacer()
                Button(text(.sendDraftRequest)) { send(request) }
                    .buttonStyle(.borderedProminent)
                    .disabled(request.hasSources && !sourcesConfirmed)
            }
        }.disabled(operation != nil)
    }

    private func proposal(_ suggestion: DraftSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    Text(suggestion.title).font(.title2.weight(.semibold))
                    ForEach(Array(suggestion.story.runs.enumerated()), id: \.offset) { _, run in
                        if case let .text(value, _) = run, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(value)
                        }
                        if case let .image(id) = run, let photo = photos.first(where: { $0.id == id }) {
                            HStack {
                                PhotoThumbnail(photo: photo, side: 70)
                                Text(suggestion.photos.first(where: { $0.id == id })?.caption ?? "")
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }.frame(height: 380)
            HStack {
                Button(text(.discard)) { page = .configuration; errorText = nil }
                Spacer()
                Button(text(.acceptDraft)) {
                    if apply(article, suggestion) { dismiss() }
                    else { errorText = text(.changedArticle) }
                }.buttonStyle(.borderedProminent)
            }
        }
    }

    private var preferencePrefix: String { "editorial.ai." + provider.rawValue }

    private func loadPreferences() {
        let settings = UserDefaults.standard
        model = settings.string(forKey: preferencePrefix + ".model") ?? ""
        portText = settings.string(forKey: preferencePrefix + ".port") ?? String(provider.defaultPort(config.aiLimits))
        keyInput = ""
        hasKey = supportsKey && ArticleAICredentials.exists(provider)
        catalog = []
        vision = false
        errorText = nil
    }

    private func updateKey(remove: Bool) {
        do {
            if remove { try ArticleAICredentials.forget(provider) }
            else { try ArticleAICredentials.save(keyInput, for: provider) }
            hasKey = !remove
            errorText = nil
        } catch { errorText = text(.keychainFailure) }
        keyInput = ""
    }

    private func loadCatalog() {
        run { token in
            let key = supportsKey ? try ArticleAICredentials.key(provider) : nil
            let models = try await service.models(provider: provider, port: port, key: key)
            guard operationID == token, !Task.isCancelled else { return }
            catalog = models
            if models.isEmpty { errorText = text(.noModelReturned) }
        }
    }

    private func prepare() {
        let selected = photos.filter { selected.contains($0.id) }.map { photo in
            StoryPhoto(id: photo.id, data: photo.bytes, caption: article.photos.first { $0.id == photo.id }?.caption ?? "")
        }
        let provider = provider
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = port
        let includeSources = includeSources
        let vision = vision && !selected.isEmpty
        let subject = entry.model
        let attempt = entry.attempt
        let article = article
        let locale = text.language.locale
        let config = config
        run { token in
            let work = Task.detached {
                try PreparedDraft.prepare(provider: provider, model: model, port: port, subject: subject,
                                          attempt: attempt, article: article, selectedPhotos: selected,
                                          includeSources: includeSources, vision: vision,
                                          locale: locale, limits: config.aiLimits, imageLimits: config.imageLimits)
            }
            let request = try await withTaskCancellationHandler(operation: { try await work.value },
                                                                onCancel: { work.cancel() })
            guard operationID == token, !Task.isCancelled else { return }
            UserDefaults.standard.set(model, forKey: preferencePrefix + ".model")
            if !provider.isRemote { UserDefaults.standard.set(String(port), forKey: preferencePrefix + ".port") }
            sourcesConfirmed = false
            page = .review(request)
        }
    }

    private func send(_ request: PreparedDraft) {
        run { token in
            let approved = try request.approved(sourcesConfirmed: sourcesConfirmed)
            let key = supportsKey ? try ArticleAICredentials.key(request.provider) : nil
            let suggestion = try await service.generate(approved, key: key)
            guard operationID == token, !Task.isCancelled else { return }
            page = .suggestion(suggestion)
        }
    }

    private func run(_ action: @escaping (UUID) async throws -> Void) {
        guard operation == nil else { return }
        let token = UUID()
        errorText = nil
        operationID = token
        operation = Task {
            defer {
                if operationID == token { operation = nil; operationID = nil }
            }
            do { try await action(token) }
            catch {
                if operationID == token, !Task.isCancelled { errorText = message(error) }
            }
        }
    }

    private func cancel() {
        operationID = nil
        operation?.cancel()
        operation = nil
    }

    private func message(_ error: Error) -> String {
        if error is ArticleAICredentials.Failure { return text(.keychainFailure) }
        if let local = error as? LocalAIError {
            switch local {
            case .credential, .inferenceKeyRequired: return text(.aiCredential)
            case .modelUnavailable: return text(.aiModelUnavailable)
            case .visionUnavailable: return text(.aiVisionUnavailable)
            case .timedOut: return text(.aiTimeout)
            case .contextExceeded: return text(.aiInputTooLarge)
            case .invalidResponse: return text(.aiInvalidResponse)
            default: return text(.aiFailed)
            }
        }
        if let remote = error as? RemoteAIError {
            switch remote {
            case .credential: return text(.aiCredential)
            case .model: return text(.aiModelUnavailable)
            case .timedOut: return text(.aiTimeout)
            case .invalidResponse: return text(.aiInvalidResponse)
            case .contextExceeded: return text(.aiInputTooLarge)
            default: return text(.aiFailed)
            }
        }
        if let draft = error as? DraftAIError {
            switch draft {
            case .invalidDraft: return text(.aiInvalidResponse)
            case .unsafeImage: return text(.invalidPhoto)
            case .requestTooLarge: return text(.aiInputTooLarge)
            case .staleDraft: return text(.changedArticle)
            default: return text(.aiFailed)
            }
        }
        return text(.aiFailed)
    }
}
