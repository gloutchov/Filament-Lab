import SwiftUI
import FilamentLabAI
import FilamentLabCore
import FilamentLabStorage

struct ArticleTagReview: View {
    let article: Article
    let store: PrintStore
    let config: Configuration
    let text: InterfaceText
    var onSave = false
    var skipAll: (() -> Void)? = nil
    let finish: (Article?) -> Void

    @Environment(ArticleAIPreferences.self) private var preferences
    @State private var task: Task<Void, Never>?
    @State private var suggestions: [String]?
    @State private var selected = Set<String>()
    @State private var issue: String?
    @State private var reviewed: ArticleTagRequest?
    @State private var reviewedProfile: ArticleAIProfile?

    private var profile: ArticleAIProfile? { preferences.taggingProfile }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(text.local("Tag dell’articolo", "Article tags")).font(.headline)
            Text(article.title).font(.title3)
            if let suggestions, !suggestions.isEmpty {
                Text(text.local("Scegli quali tag salvare.", "Choose which tags to save."))
                ScrollView {
                    VStack(alignment: .leading) {
                        ForEach(suggestions, id: \.self) { tag in
                            Toggle("#" + tag, isOn: Binding(
                                get: { selected.contains(tag) },
                                set: { if $0 { selected.insert(tag) } else { selected.remove(tag) } }
                            ))
                            .toggleStyle(.checkbox)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 180)
            } else if let profile, let reviewed, reviewedProfile == profile {
                Text(text.local("Controlla i dati che saranno inviati a \(profile.destination).",
                                "Review the data that will be sent to \(profile.destination)."))
                ScrollView {
                    Text(verbatim: reviewed.input).font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .frame(height: 145)
            } else if let profile {
                Text(text.local(
                    "Vuoi chiedere a \(profile.model) di suggerire dei tag usando il titolo e il testo dell’articolo?",
                    "Ask \(profile.model) to suggest tags from the article title and text?"
                ))
                Text(profile.provider.name + " · " + profile.destination).font(.caption).foregroundStyle(.secondary)
            } else if preferences.generatesTags(.cloud), !preferences.allowsOnline {
                Text(text.onlineDisabled)
            } else {
                Text(text.local(
                    "Per generare i tag, abilita un modello e la generazione automatica in Impostazioni → AI locale o AI remota.",
                    "Enable a model and automatic tags under Settings → Local AI or Remote AI to generate tags."
                ))
            }
            if let issue { Text(issue).foregroundStyle(.red) }
            if task != nil { ProgressView().controlSize(.small) }
            HStack {
                if let skipAll {
                    Button(text.local("Salta i rimanenti", "Skip remaining"), action: skipAll)
                }
                Spacer()
                Button(text.local("Salta", "Skip")) { finish(nil) }.keyboardShortcut(.cancelAction)
                if let suggestions, !suggestions.isEmpty {
                    Button(text.local("Salva tag", "Save tags"), action: save)
                        .keyboardShortcut(.defaultAction).disabled(selected.isEmpty)
                } else if let profile, let reviewed, reviewedProfile == profile {
                    Button(text.local("Autorizza e invia", "Approve and send")) {
                        generate(reviewed, profile: profile, online: true)
                    }
                    .keyboardShortcut(.defaultAction).disabled(task != nil)
                } else {
                    Button(profile?.provider.isRemote == true
                           ? text.local("Rivedi l’invio", "Review sending")
                           : text.local("Genera tag", "Generate tags"), action: prepare)
                        .keyboardShortcut(.defaultAction).disabled(profile == nil || task != nil)
                }
            }
        }
        .padding(22)
        .frame(width: 440)
        .interactiveDismissDisabled()
        .task {
            if onSave, profile?.provider.isRemote == false { prepare() }
        }
        .onChange(of: profile) {
            reviewed = nil
            reviewedProfile = nil
            task?.cancel()
        }
        .onDisappear { task?.cancel() }
    }

    private func prepare() {
        guard let profile else { return }
        do {
            let request = try ArticleTagRequest(article: article, contextBytes: config.wikiLimits.contextBytes,
                                                italian: text.language.usesItalian)
            if profile.provider.isRemote {
                reviewed = request
                reviewedProfile = profile
            } else {
                generate(request, profile: profile, online: false)
            }
        } catch { issue = text.memoryError(error) }
    }

    private func generate(_ request: ArticleTagRequest, profile: ArticleAIProfile, online: Bool) {
        guard self.profile == profile else { return }
        issue = nil
        task = Task {
            defer { task = nil }
            do {
                guard let current = try store.article(for: article.attemptID),
                      current.revision == article.revision, current.tags.isEmpty else { throw ArticleError.staleRevision }
                let key = try ArticleAICredentials.key(profile.provider)
                let service = DraftService(limits: config.aiLimits, online: preferences.onlineAccess)
                let output: [String]
                if online {
                    output = try await service.suggestOnlineTags(
                        request.approved(for: profile.provider, model: profile.model), key: key
                    )
                } else {
                    output = try await service.suggestTags(
                        request, provider: profile.provider, port: profile.port, model: profile.model, key: key
                    )
                }
                try Task.checkCancellation()
                suggestions = output
                if output.isEmpty {
                    issue = text.local("Il modello non ha proposto tag validi.", "The model returned no valid tags.")
                }
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { issue = text.memoryError(error) }
            }
        }
    }

    private func save() {
        var changed = article
        changed.generatedTags = suggestions?.filter { selected.contains($0) }
        do { finish(try store.saveArticle(changed, previousRevision: article.revision)) }
        catch { issue = text.memoryError(error) }
    }
}

extension InterfaceText {
    func memoryError(_ issue: Error) -> String {
        if issue is MemoryAIError {
            return local("Il modello ha restituito una risposta non utilizzabile. Riprova.",
                         "The model returned an unusable response. Try again.")
        }
        return aiError(issue)
    }
}
