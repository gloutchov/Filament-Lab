import SwiftUI
import FilamentLabAI
import FilamentLabCore

struct ArticleAIPanel: View {
    enum Job {
        case draft(ArticleEntry, Article)
        case correction([String], selectedOnly: Bool)

        var isCorrection: Bool {
            if case .correction = self { return true }
            return false
        }
    }

    private enum Page {
        case options
        case review(PreparedEditorialRequest, ArticleAIProfile)
        case suggestion(EditorialSuggestion)
    }

    let job: Job
    let config: Configuration
    let text: InterfaceText
    let apply: (EditorialSuggestion) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(ArticleAIPreferences.self) private var preferences
    @State private var page: Page = .options
    @State private var mode: ArticleAIMode = .local
    @State private var context = ""
    @State private var includeSources = false
    @State private var sourcesConfirmed = false
    @State private var errorText: String?
    @State private var operation: Task<Void, Never>?
    @State private var operationID: UUID?

    private var enabledModes: [ArticleAIMode] {
        ArticleAIMode.allCases.filter { preferences.activeProfile($0) != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(text(heading)).font(.headline)
                Spacer()
                Button(text(.close)) { cancel(); dismiss() }.keyboardShortcut(.cancelAction)
            }
            Divider()
            switch page {
            case .options: options
            case let .review(request, profile): review(request, profile: profile)
            case let .suggestion(suggestion): proposal(suggestion)
            }
            if operation != nil {
                HStack {
                    ProgressView(text(.aiWorking)).controlSize(.small)
                    Spacer()
                    Button(text(.cancel), action: cancel)
                }
            }
            if let errorText { Text(errorText).foregroundStyle(.red).accessibilityAddTraits(.updatesFrequently) }
        }
        .padding(20)
        .frame(width: 650)
        .onAppear {
            for mode in ArticleAIMode.allCases where preferences.isEnabled(mode) {
                preferences.refreshKey(preferences.provider(mode))
            }
            mode = enabledModes.first ?? .local
        }
        .onChange(of: enabledModes) { _, available in
            if !available.contains(mode), let first = available.first { mode = first }
        }
        .onDisappear(perform: cancel)
    }

    private var heading: EditorialKey {
        switch page {
        case .options: job.isCorrection ? .proofread : .draftWithAI
        case .review: .reviewRequest
        case .suggestion: job.isCorrection ? .reviewCorrection : .chooseDraft
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            if enabledModes.isEmpty {
                Text(text(.configureAI))
                SettingsLink { Text(text(.openSettings)) }
            } else {
                Picker(text(.provider), selection: $mode) {
                    ForEach(enabledModes) { option in
                        if let profile = preferences.activeProfile(option) {
                            Text(text(option.title) + " · " + profile.provider.name).tag(option)
                        }
                    }
                }
                if let profile = preferences.activeProfile(mode) {
                    LabeledContent(text(.aiModel), value: profile.model)
                    if !job.isCorrection { LabeledContent(text(.postLength), value: profile.words.formatted()) }
                }
                switch job {
                case let .draft(_, article):
                    TextField(text(.draftContext), text: $context, axis: .vertical).lineLimit(3...5)
                    if !article.sources.isEmpty { Toggle(text(.includeSources), isOn: $includeSources) }
                case let .correction(_, selectedOnly):
                    Text(text(selectedOnly ? .proofreadSelection : .proofreadAll))
                }
                HStack {
                    Spacer()
                    Button(text(.reviewRequest), action: prepare).buttonStyle(.borderedProminent)
                        .disabled(preferences.activeProfile(mode) == nil)
                }
            }
        }
    }

    private func prepare() {
        guard let profile = preferences.activeProfile(mode) else { return }
        do {
            let request: PreparedEditorialRequest
            switch job {
            case let .draft(entry, article):
                request = try .draft(provider: profile.provider, model: profile.model, port: profile.port,
                                     subject: entry.model, attempt: entry.attempt, article: article,
                                     context: context, includeSources: includeSources, locale: text.language.locale,
                                     minimumWords: profile.words, limits: config.aiLimits, length: config.postLength)
            case let .correction(fragments, _):
                request = try .correction(provider: profile.provider, model: profile.model, port: profile.port,
                                          fragments: fragments, limits: config.aiLimits)
            }
            errorText = nil
            sourcesConfirmed = false
            page = .review(request, profile)
        } catch { errorText = text.aiError(error) }
    }

    private func review(_ request: PreparedEditorialRequest, profile: ArticleAIProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent(text(.aiDestination), value: profile.destination)
            LabeledContent(text(.aiModel), value: profile.provider.name + " · " + profile.model)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(request.instructions)
                    Text(request.input).font(.system(.caption, design: .monospaced))
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 250).textSelection(.enabled)
            if request.hasSources { Toggle(text(.permitSources), isOn: $sourcesConfirmed) }
            HStack {
                Button(text(.cancel)) { page = .options; errorText = nil }
                Spacer()
                Button(text(job.isCorrection ? .sendCorrection : .sendDraftRequest)) { send(request, profile: profile) }
                    .buttonStyle(.borderedProminent)
                    .disabled(request.hasSources && !sourcesConfirmed)
            }
        }.disabled(operation != nil)
    }

    private func proposal(_ suggestion: EditorialSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if case let .draft(draft) = suggestion {
                LabeledContent(text(.draftWords), value: draft.words.formatted() + " / " + draft.minimumWords.formatted())
                if draft.words < draft.minimumWords {
                    Text(text(.draftTooShort)).foregroundStyle(.secondary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch suggestion {
                    case let .draft(draft):
                        Text(draft.title).font(.title2.weight(.semibold))
                        Text(draft.story.plainText)
                    case let .correction(revised):
                        if case let .correction(original, _) = job {
                            let changes = zip(original, revised).filter { $0 != $1 }
                            if changes.isEmpty { Text(text(.noCorrections)) }
                            ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(change.0).strikethrough().foregroundStyle(.secondary)
                                    Text(change.1)
                                }
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }.frame(height: 350)
            HStack {
                Button(text(.discard)) { page = .options; errorText = nil }
                Spacer()
                Button(text(job.isCorrection ? .applyCorrection : .acceptDraft)) {
                    do { try apply(suggestion); dismiss() }
                    catch { errorText = text.aiError(error) }
                }.buttonStyle(.borderedProminent)
            }
        }
    }

    private func send(_ request: PreparedEditorialRequest, profile: ArticleAIProfile) {
        guard operation == nil else { return }
        guard preferences.activeProfile(mode) == profile else {
            page = .options
            errorText = text(.changedAISettings)
            return
        }
        let id = UUID()
        operationID = id
        errorText = nil
        operation = Task {
            defer { if operationID == id { operation = nil; operationID = nil } }
            do {
                try Task.checkCancellation()
                let approved = try request.approved(sourcesConfirmed: sourcesConfirmed)
                let key = profile.provider == .ollama ? nil : try ArticleAICredentials.key(profile.provider)
                let suggestion = try await DraftService(limits: config.aiLimits).generate(approved, key: key)
                guard operationID == id, !Task.isCancelled else { return }
                page = .suggestion(suggestion)
            } catch {
                if operationID == id, !Task.isCancelled { errorText = text.aiError(error) }
            }
        }
    }

    private func cancel() {
        operationID = nil
        operation?.cancel()
        operation = nil
    }
}
