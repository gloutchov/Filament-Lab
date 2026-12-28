import SwiftUI
import FilamentLabCore
import FilamentLabStorage
import FilamentLabAI

@MainActor @Observable
final class MemoryChats {
    struct Message: Identifiable {
        let id = UUID()
        let question: String
        var answering = true
        var answer: MemoryAnswer?
        var issue: String?
    }

    struct Thread: Identifiable {
        let id = UUID()
        var messages: [Message] = []
        var anchor: Set<UUID> = []
        var title: String { String(messages.first?.question.prefix(50) ?? "") }
    }

    var threads: [Thread] = []
    var currentID: UUID?
    var question = ""
    var issue: String?
    private var tasks: [UUID: Task<Void, Never>] = [:]

    var current: Thread? { threads.first { $0.id == currentID } }
    var busy: Bool { currentID.map { tasks[$0] != nil } ?? false }

    func select(_ id: UUID?) {
        currentID = id
        question = ""
        issue = nil
    }

    func stop() {
        if let currentID { tasks[currentID]?.cancel() }
    }

    func reset() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        threads.removeAll()
        select(nil)
    }

    func send(store: PrintStore, config: Configuration, profile: ArticleAIProfile, text: InterfaceText) {
        let prompt = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !busy else { return }
        guard prompt.utf8.count <= config.wikiLimits.questionBytes else {
            issue = text.local("Accorcia la domanda e riprova.", "Shorten the question and try again.")
            return
        }
        issue = nil
        question = ""
        if current == nil {
            let thread = Thread()
            threads.insert(thread, at: 0)
            currentID = thread.id
        }
        guard let thread = current, let index = threads.firstIndex(where: { $0.id == thread.id }) else { return }
        let message = Message(question: prompt)
        threads[index].messages.append(message)
        tasks[thread.id] = Task {
            defer { tasks[thread.id] = nil }
            do {
                let sources = try store.memorySources()
                let result = try await Task.detached(priority: .userInitiated) {
                    let allowed = thread.anchor.isEmpty ? sources :
                        MemoryGraph(sources: sources).filterRelated(to: thread.anchor)
                    return try WikiSearch.search(prompt, sources: allowed, limits: config.wikiLimits, memory: true)
                }.value
                try Task.checkCancellation()
                let turns = thread.messages.compactMap { turn in
                    turn.answer.flatMap { $0.text.isEmpty ? nil : MemoryQuestion.Turn(question: turn.question, answer: $0.text) }
                }
                let request = try MemoryQuestion(question: prompt, history: turns, result: result,
                                                 limits: config.wikiLimits, italian: text.language.usesItalian)
                guard !request.hits.isEmpty else {
                    complete(thread.id, message.id, answer: .init(text: "", hits: []))
                    return
                }
                let key = try ArticleAICredentials.key(profile.provider)
                let answer = try await DraftService(limits: config.aiLimits).answerMemory(
                    request, provider: profile.provider, port: profile.port, model: profile.model, key: key
                )
                if !answer.hits.isEmpty {
                    let current = Set(try store.memorySources().map(\.reference))
                    guard answer.hits.allSatisfy({ current.contains($0.source.reference) }) else {
                        complete(thread.id, message.id,
                                 issue: text.local("L’archivio è cambiato. Ripeti la domanda.",
                                                   "The archive changed. Ask the question again."))
                        return
                    }
                }
                complete(thread.id, message.id, answer: answer)
            } catch {
                let explanation = Task.isCancelled ? text.local("Risposta interrotta.", "Answer stopped.") : text.memoryError(error)
                complete(thread.id, message.id, issue: explanation)
            }
        }
    }

    private func complete(_ threadID: UUID, _ messageID: UUID, answer: MemoryAnswer? = nil, issue: String? = nil) {
        guard let thread = threads.firstIndex(where: { $0.id == threadID }),
              let message = threads[thread].messages.firstIndex(where: { $0.id == messageID }) else { return }
        threads[thread].messages[message].answering = false
        threads[thread].messages[message].answer = answer
        threads[thread].messages[message].issue = issue
        if let answer, threads[thread].anchor.isEmpty {
            threads[thread].anchor = Set(answer.hits.map(\.source.record.attemptID))
        }
    }
}

struct MemoryChat: View {
    @Bindable var chats: MemoryChats
    let store: PrintStore
    let config: Configuration
    let text: InterfaceText
    let open: (WikiSource) -> Void
    let close: () -> Void
    @Environment(ArticleAIPreferences.self) private var preferences

    private var profile: ArticleAIProfile? { preferences.activeProfile(.local) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(12)
            Divider()
            conversation
            Divider()
            composer.padding(12)
        }
        .frame(minWidth: 270, idealWidth: 320, maxWidth: 380)
        .background(.bar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(text.local("Chat AI", "AI chat"), systemImage: "bubble.left.and.bubble.right")
                    .font(.headline)
                Spacer()
                Button { chats.select(nil) } label: { Image(systemName: "square.and.pencil") }
                    .help(text.local("Nuova chat", "New chat"))
                    .accessibilityLabel(text.local("Nuova chat", "New chat"))
                Button(action: close) { Image(systemName: "xmark") }
                    .help(text(.close)).accessibilityLabel(text(.close))
            }
            .buttonStyle(.borderless)
            if !chats.threads.isEmpty {
                Picker(text.local("Conversazioni", "Conversations"), selection: Binding(
                    get: { chats.currentID }, set: { chats.select($0) }
                )) {
                    Text(text.local("Nuova chat", "New chat")).tag(nil as UUID?)
                    ForEach(chats.threads) { thread in Text(thread.title).tag(Optional(thread.id)) }
                }
                .labelsHidden()
            }
            Text(chats.current?.anchor.isEmpty == false
                 ? text.local("Stampe correlate a questa chat", "Prints related to this chat")
                 : text.local("Tutto l’archivio", "Entire archive"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var conversation: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if chats.current?.messages.isEmpty != false {
                        Text(text.local("Fai una domanda sulle tue stampe.", "Ask a question about your prints."))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(chats.current?.messages ?? []) { message in
                        messageView(message)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: chats.current?.messages.count) { reader.scrollTo("end", anchor: .bottom) }
            .onChange(of: chats.busy) { reader.scrollTo("end", anchor: .bottom) }
        }
    }

    private func messageView(_ message: MemoryChats.Message) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: message.question).textSelection(.enabled).padding(8)
                .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                .frame(maxWidth: .infinity, alignment: .trailing)
            if message.answering { ProgressView().controlSize(.small) }
            if let issue = message.issue {
                Text(issue).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if let answer = message.answer {
                Text(verbatim: answer.text.isEmpty
                     ? text.local("Non ho trovato dati sufficienti nella wiki per rispondere.",
                                  "I couldn’t find enough information in the wiki to answer.")
                     : answer.text)
                    .textSelection(.enabled)
                ForEach(uniqueSources(answer.hits)) { source in
                    Button { open(source) } label: {
                        Label(text.memoryPrint(source), systemImage: "link").font(.caption)
                    }.buttonStyle(.link)
                }
            }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let profile {
                Text(profile.provider.name + " · " + profile.model)
                    .lineLimit(1).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(text.local("Abilita e configura un modello in Impostazioni → AI locale.",
                                "Enable and configure a model in Settings → Local AI."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let issue = chats.issue { Text(issue).font(.caption).foregroundStyle(.red) }
            HStack(alignment: .bottom) {
                TextField(text.local("Scrivi una domanda", "Write a question"), text: $chats.question)
                    .onSubmit(send).disabled(profile == nil || chats.busy)
                if chats.busy {
                    Button(action: chats.stop) { Image(systemName: "stop.fill") }
                        .help(text.local("Interrompi risposta", "Stop answer"))
                } else {
                    Button(action: send) { Image(systemName: "arrow.up") }
                        .help(text.local("Invia domanda", "Send question"))
                        .disabled(profile == nil || chats.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func send() {
        guard let profile else { return }
        chats.send(store: store, config: config, profile: profile, text: text)
    }

    private func uniqueSources(_ hits: [WikiHit]) -> [WikiSource] {
        var seen = Set<UUID>()
        return hits.map(\.source).filter { seen.insert($0.record.attemptID).inserted }
    }
}

extension InterfaceText {
    func memoryPrint(_ source: WikiSource) -> String {
        let printer = source.record.facts.first { $0.topic == .printer && $0.basis != .unavailable }?.value
        return [source.record.modelTitle, printDate(source.record.date), printer,
                source.record.archived ? self(.archived) : nil].compactMap { $0 }.joined(separator: " · ")
    }
}
