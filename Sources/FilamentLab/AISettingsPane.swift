import SwiftUI
import FilamentLabAI
import FilamentLabCore

struct AISettingsPane: View {
    let mode: ArticleAIMode
    let config: Configuration
    let text: InterfaceText
    @Environment(ArticleAIPreferences.self) private var preferences
    @State private var keyInput = ""
    @State private var catalog: [String] = []
    @State private var issue: String?
    @State private var loading: Task<Void, Never>?
    @State private var loadID: UUID?
    @State private var confirmForget = false

    private var provider: DraftProvider { preferences.provider(mode) }
    private var hasKey: Bool { preferences.hasKey(provider) }
    private var port: Int { Int(preferences.port(provider)) ?? 0 }
    private var enabled: Bool { preferences.isEnabled(mode) }

    var body: some View {
        Form {
            Toggle(text(mode == .local ? .enableLocalAI : .enableCloudAI), isOn: Binding(
                get: { enabled }, set: { preferences.setEnabled($0, for: mode) }
            ))
            Section {
                Picker(text(.provider), selection: Binding(
                    get: { provider }, set: { preferences.setProvider($0, for: mode) }
                )) {
                    ForEach(mode.providers) { Text($0.name).tag($0) }
                }
                if mode == .local {
                    TextField(text(.localPort), text: Binding(get: { preferences.port(provider) },
                                                            set: { preferences.setPort($0, for: provider) }))
                }
                if provider != .ollama { credentials }
                modelControls.disabled(provider.requiresKey && !hasKey)
                lengthControl
            } header: {
                Text(text(mode.title))
            }
            if let issue { Text(issue).foregroundStyle(.red).accessibilityAddTraits(.updatesFrequently) }
        }
        .formStyle(.grouped)
        .onAppear { preferences.refreshKey(provider) }
        .onChange(of: provider) { resetCatalog(); keyInput = ""; preferences.refreshKey(provider) }
        .onChange(of: port) { resetCatalog() }
        .onChange(of: enabled) { if !enabled { resetCatalog() } }
        .onDisappear { resetCatalog(); keyInput = "" }
        .confirmationDialog(text(.forgetKey), isPresented: $confirmForget) {
            Button(text(.forgetKey), role: .destructive) { updateKey(remove: true) }
            Button(text(.cancel), role: .cancel) {}
        }
    }

    private var credentials: some View {
        LabeledContent(text(.apiKey)) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    SecureField(text(.apiKey), text: $keyInput)
                        .accessibilityLabel(text(.apiKey))
                    Button(text(.saveKey)) { updateKey(remove: false) }.disabled(keyInput.isEmpty)
                }
                HStack {
                    Text(text(hasKey ? .keyStored : .noKey)).foregroundStyle(.secondary)
                    if hasKey { Button(text(.forgetKey)) { confirmForget = true } }
                }
            }
        }
    }

    private var modelControls: some View {
        LabeledContent(text(.aiModel)) {
            VStack(alignment: .leading, spacing: 6) {
                TextField(text(.aiModel), text: Binding(get: { preferences.model(provider) },
                                                       set: { preferences.setModel($0, for: provider) }))
                    .accessibilityLabel(text(.aiModel))
                HStack {
                    if loading == nil {
                        Button(text(.loadCatalog), action: loadCatalog)
                            .disabled(!enabled || (mode == .local && !LocalAILimits.validPort(port)))
                            .help(provider.destination)
                    } else {
                        ProgressView().controlSize(.small)
                        Button(text(.cancel), action: resetCatalog)
                    }
                    if !catalog.isEmpty {
                        Menu(text(.selectModel)) {
                            ForEach(catalog, id: \.self) { model in
                                Button(model) { preferences.setModel(model, for: provider) }
                            }
                        }
                    }
                }
            }
        }
    }

    private var lengthControl: some View {
        let words = Binding(get: { preferences.words(mode) }, set: { preferences.setWords($0, for: mode) })
        return LabeledContent(text(.postLength)) {
            HStack {
                TextField(text(.postLength), value: words, format: .number.grouping(.never))
                    .accessibilityLabel(text(.postLength))
                    .frame(width: 70)
                Stepper(text(.postLength), value: words, in: preferences.wordRange).labelsHidden()
            }
        }
    }

    private func updateKey(remove: Bool) {
        resetCatalog()
        do {
            if remove { try ArticleAICredentials.forget(provider) }
            else { try ArticleAICredentials.save(keyInput, for: provider) }
            preferences.refreshKey(provider)
        } catch { issue = text(.keychainFailure) }
        keyInput = ""
    }

    private func loadCatalog() {
        guard enabled, loading == nil else { return }
        let provider = provider
        let port = port
        let id = UUID()
        issue = nil
        loadID = id
        loading = Task {
            defer { if loadID == id { loading = nil; loadID = nil } }
            do {
                let key = provider == .ollama ? nil : try ArticleAICredentials.key(provider)
                let models = try await DraftService(limits: config.aiLimits).models(provider: provider, port: port, key: key)
                guard loadID == id, !Task.isCancelled else { return }
                catalog = models
                if models.isEmpty { issue = text(.noModelReturned) }
            } catch {
                if loadID == id, !Task.isCancelled { issue = text.aiError(error) }
            }
        }
    }

    private func resetCatalog() {
        loadID = nil
        loading?.cancel()
        loading = nil
        catalog = []
        issue = nil
    }
}
