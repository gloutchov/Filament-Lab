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
    @State private var revisedInstructions = ""
    @State private var revisedInput = ""
    @State private var errorText: String?
    @State private var operation: Task<Void, Never>?
    @State private var operationID: UUID?

    private var enabledModes: [ArticleAIMode] {
        ArticleAIMode.allCases.filter { preferences.activeProfile($0) != nil }
    }

    private var sendLabel: EditorialKey { job.isCorrection ? .sendCorrection : .sendDraftRequest }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(text(heading)).font(.headline)
                Spacer()
                Button(text(.close)) { cancel(); dismiss() }.keyboardShortcut(.cancelAction)
            }
            Divider()
            if operation != nil {
                HStack {
                    ProgressView(text(job.isCorrection ? .proofreadingWorking : .aiWorking))
                        .controlSize(.small)
                    Spacer()
                    Button(text(.cancel), action: cancel)
                }
            }
            if let errorText {
                Text(errorText).foregroundStyle(.red).accessibilityAddTraits(.updatesFrequently)
            }
            switch page {
            case .options: options
            case let .review(request, profile): review(request, profile: profile)
            case let .suggestion(suggestion): proposal(suggestion)
            }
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
        .onChange(of: preferences.allowsOnline) {
            if !preferences.allowsOnline, case let .review(_, profile) = page, profile.provider.isRemote {
                cancel()
                page = .options
                errorText = text.onlineDisabled
            }
        }
        .onChange(of: mode) { sourcesConfirmed = false }
        .onChange(of: includeSources) { sourcesConfirmed = false }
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
                let reviewEnabled = preferences.reviewsRequests(mode)
                if let profile = preferences.activeProfile(mode) {
                    LabeledContent(text(.aiModel), value: profile.model)
                    if !reviewEnabled {
                        LabeledContent(text(.aiDestination), value: profile.destination)
                        if profile.provider.isRemote {
                            Text(text(job.isCorrection ? .sendCorrectionCloud : .sendDraftCloud))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    if !job.isCorrection { LabeledContent(text(.postLength), value: profile.words.formatted()) }
                }
                switch job {
                case let .draft(_, article):
                    TextField(text(.draftContext), text: $context, axis: .vertical).lineLimit(3...5)
                    if !article.sources.isEmpty {
                        Toggle(text(.includeSources), isOn: $includeSources)
                        if includeSources && !reviewEnabled {
                            Toggle(text(.permitIncludedSources), isOn: $sourcesConfirmed)
                        }
                    }
                case let .correction(fragments, selectedOnly):
                    Text(text(selectedOnly ? .proofreadSelection : .proofreadAll)).font(.subheadline.weight(.medium))
                    ScrollView {
                        Text(verbatim: fragments.joined(separator: "\n"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 110)
                }
                HStack {
                    Spacer()
                    Button(text(reviewEnabled ? .reviewRequest : sendLabel), action: prepare)
                        .buttonStyle(.borderedProminent)
                        .disabled(preferences.activeProfile(mode) == nil ||
                            (!reviewEnabled && includeSources && !sourcesConfirmed))
                }
            }
        }.disabled(operation != nil)
    }

    private func prepare() {
        guard operation == nil, let profile = preferences.activeProfile(mode) else { return }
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
            if preferences.reviewsRequests(mode) {
                sourcesConfirmed = false
                revisedInstructions = request.instructions
                revisedInput = request.input
                page = .review(request, profile)
            } else {
                send(request, profile: profile)
            }
        } catch { errorText = text.aiError(error) }
    }

    private func review(_ request: PreparedEditorialRequest, profile: ArticleAIProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent(text(.aiDestination), value: profile.destination)
            LabeledContent(text(.aiModel), value: profile.provider.name + " · " + profile.model)
            requestEditor(.requestInstructions, content: $revisedInstructions, height: 110)
            requestEditor(.requestInput, content: $revisedInput, height: 145)
            if request.hasSources { Toggle(text(.permitSources), isOn: $sourcesConfirmed) }
            HStack {
                Button(text(.cancel)) { page = .options; errorText = nil }
                Spacer()
                Button(text(sendLabel)) {
                    do {
                        let revised = try request.revising(instructions: revisedInstructions, input: revisedInput,
                                                           limits: config.aiLimits)
                        send(revised, profile: profile)
                    } catch { errorText = text.aiError(error) }
                }
                    .buttonStyle(.borderedProminent)
                    .disabled(request.hasSources && !sourcesConfirmed)
            }
        }.disabled(operation != nil)
    }

    private func requestEditor(_ label: EditorialKey, content: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text(label)).font(.subheadline.weight(.medium))
            TextEditor(text: content)
                .font(.system(.body, design: .monospaced))
                .frame(height: height)
                .border(.secondary.opacity(0.35))
                .accessibilityLabel(text(label))
        }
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
        let agreedToShareSources = sourcesConfirmed
        operationID = id
        errorText = nil
        operation = Task {
            defer { if operationID == id { operation = nil; operationID = nil } }
            do {
                try Task.checkCancellation()
                let approved = try request.approved(sourcesConfirmed: agreedToShareSources)
                let key = profile.provider == .ollama ? nil : try ArticleAICredentials.key(profile.provider)
                let suggestion = try await DraftService(limits: config.aiLimits, online: preferences.onlineAccess).generate(approved, key: key)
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
