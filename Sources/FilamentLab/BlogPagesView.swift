import SwiftUI
import FilamentLabPublishing

struct BlogPagesView: View {
    let workspace: BlogWorkspace
    let text: InterfaceText
    @Environment(ArticleAIPreferences.self) private var aiPreferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @AppStorage("settings.selectedSection") private var settingsSection = SettingsSection.general
    private var preferences = PagesPreferences()
    private var blogPreferences = BlogPreferences()
    @State private var keyPresence: LocalCredential.Presence = .missing
    @State private var busy = false
    @State private var operation: Task<Void, Never>?
    @State private var progress: (done: Int, total: Int)?
    @State private var historyAvailable = false
    @State private var issue: String?
    @State private var approval: PagesPlan?
    @State private var confirming = false
    @State private var retrying: PagesReceipt?
    @State private var confirmingRetry = false
    private var destination: PagesDestination? { try? preferences.resolution.get() }
    private var hasKey: Bool { keyPresence == .present }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(text.blog(.pages)).font(.title2.bold())
                Spacer()
                Button(text(.close)) { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
            }.padding()
            Divider()
            Form {
                Section(text.blog(.destination)) {
                    switch preferences.resolution {
                    case let .success(destination): Text(destination.label).textSelection(.enabled)
                    case let .failure(issue): Text(text.pagesSettingsIssue(issue)).foregroundStyle(.secondary)
                    }
                    Text(text.pagesCredentialStatus(keyPresence)).foregroundStyle(.secondary)
                    if destination == nil || !hasKey {
                        Button(text.blog(.openPagesSettings)) {
                            settingsSection = .pages
                            openSettings()
                        }
                    }
                }
                if !aiPreferences.allowsOnline {
                    Section {
                        Text(text.onlineDisabled).foregroundStyle(.secondary)
                        Button(text(.cloudAI)) {
                            settingsSection = .cloudAI
                            openSettings()
                        }
                    }
                }
                Section(text.blog(.history)) {
                    if workspace.receipts.isEmpty { Text(text.blog(.noHistory)).foregroundStyle(.secondary) }
                    ForEach(workspace.receipts) { receipt in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(receipt.destination.label).font(.headline)
                            Text(receipt.website.absoluteString).textSelection(.enabled)
                            Text(receipt.date.formatted() + " · " + String(receipt.commit.prefix(12)))
                                .font(.caption.monospaced()).foregroundStyle(.secondary)
                            Text(text.pagesStatus(receipt.status))
                            HStack {
                                Button(text.blog(.checkStatus)) { refresh(receipt) }
                                if receipt.status == .failed {
                                    Button(text.blog(.retryBuild)) {
                                        retrying = receipt
                                        confirmingRetry = true
                                    }
                                }
                            }.disabled(!hasKey || !historyAvailable || !aiPreferences.allowsOnline)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .disabled(busy)
            Divider()
            HStack {
                if busy {
                    if let progress {
                        ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                            Text(text.blog(.uploading))
                        } currentValueLabel: {
                            Text("\(progress.done) / \(progress.total)")
                        }
                    } else {
                        ProgressView().controlSize(.small).accessibilityLabel(text.blog(.checkingPages))
                    }
                    Button(text(.cancel)) { operation?.cancel() }
                }
                if workspace.edition == nil {
                    Text(text.blog(.reviewBeforePages)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(text.blog(.checkDestination)) { prepare() }
                    .disabled(destination == nil || !hasKey || busy || workspace.edition == nil
                              || !historyAvailable || !aiPreferences.allowsOnline)
            }.padding()
        }
        .frame(width: 560, height: 610)
        .interactiveDismissDisabled(busy)
        .onAppear {
            keyPresence = PagesPreferences.credential.presence
            do {
                try workspace.loadReceipts()
                historyAvailable = true
            } catch { issue = text.blogError(error) }
        }
        .confirmationDialog(text.blog(.confirmPublish), isPresented: $confirming, titleVisibility: .visible,
                            presenting: approval) { plan in
            Button(text.blog(.publish)) { publish(plan) }
            Button(text(.cancel), role: .cancel) { approval = nil }
        } message: { plan in
            Text(plan.destination.label + "\n" + plan.website.absoluteString
                 + "\n" + String(plan.fingerprint.prefix(16)) + "\n\n" + text.pagesSummary(plan)
                 + "\n\n" + text.blog(.publishMessage))
        }
        .confirmationDialog(text.blog(.retryBuild), isPresented: $confirmingRetry, titleVisibility: .visible,
                            presenting: retrying) { receipt in
            Button(text.blog(.retryBuild)) { retry(receipt) }
            Button(text(.cancel), role: .cancel) { retrying = nil }
        } message: { receipt in
            Text(receipt.destination.label + "\n" + receipt.website.absoluteString + "\n" + receipt.commit)
        }
        .onDisappear { operation?.cancel() }
        .onChange(of: aiPreferences.allowsOnline) {
            if !aiPreferences.allowsOnline {
                operation?.cancel()
                approval = nil
                confirming = false
                retrying = nil
                confirmingRetry = false
            }
        }
        .onChange(of: destination) { _, _ in
            operation?.cancel()
            approval = nil
            confirming = false
            keyPresence = PagesPreferences.credential.presence
        }
        .onChange(of: workspace.edition?.id) { _, _ in
            operation?.cancel()
            approval = nil
            confirming = false
        }
        .onReceive(NotificationCenter.default.publisher(for: PagesPreferences.credentialChanged)) { _ in
            keyPresence = PagesPreferences.credential.presence
        }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
    }

    private func prepare() {
        perform {
            guard let destination else { throw BlogError.invalidDestination }
            let edition = try workspace.currentEdition(text: text, options: blogPreferences.editionOptions)
            let publisher = try publisher(for: destination)
            let plan = try await publisher.prepare(edition, history: workspace.receipts)
            try Task.checkCancellation()
            guard destination == plan.destination,
                  try workspace.currentEdition(text: text, options: blogPreferences.editionOptions).fingerprint == plan.fingerprint
            else { throw BlogError.stale }
            approval = plan
            confirming = true
        }
    }

    private func publish(_ plan: PagesPlan) {
        approval = nil
        perform {
            guard destination == plan.destination else { throw BlogError.destinationChanged }
            let edition = try workspace.currentEdition(text: text, options: blogPreferences.editionOptions)
            let publisher = try publisher(for: plan.destination)
            let receipt = try await publisher.publish(
                edition, plan: plan,
                progress: { done, total in await MainActor.run { progress = (done, total) } },
                confirmCurrent: {
                    try await MainActor.run {
                        guard destination == plan.destination else { throw BlogError.destinationChanged }
                        guard try workspace.currentEdition(text: text, options: blogPreferences.editionOptions).fingerprint
                                == plan.fingerprint else { throw BlogError.stale }
                    }
                },
                record: { receipt in try await workspace.record(receipt) }
            )
            try workspace.record(try await publisher.refresh(receipt))
        }
    }

    private func refresh(_ receipt: PagesReceipt) {
        perform {
            try workspace.record(try await publisher(for: receipt.destination).refresh(receipt))
        }
    }

    private func retry(_ receipt: PagesReceipt) {
        retrying = nil
        perform {
            try workspace.record(try await publisher(for: receipt.destination).retryBuild(receipt))
        }
    }

    private func publisher(for destination: PagesDestination) throws -> PagesPublisher {
        try aiPreferences.onlineAccess.check()
        guard let token = try PagesPreferences.credential.value() else { throw BlogError.authorization }
        return PagesPublisher(destination: destination, token: token, seconds: workspace.limits.networkSeconds,
                              online: aiPreferences.onlineAccess)
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        busy = true
        progress = nil
        operation = Task {
            defer {
                busy = false
                progress = nil
                operation = nil
            }
            do { try await action() }
            catch is CancellationError {}
            catch { issue = text.blogError(error) }
        }
    }
}
