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
    @State private var operation: Task<Void, Never>?
    @State private var activity: BlogKey = .checkingPages
    @State private var progress: (done: Int, total: Int)?
    @State private var receiptsLoaded = false
    @State private var issue: String?
    @State private var confirmingRetry = false
    @State private var retrying: PagesReceipt?

    private var destination: PagesDestination? { try? preferences.resolution.get() }
    private var busy: Bool { operation != nil }
    private var needsPagesSettings: Bool { destination == nil || keyPresence != .present }
    private var canContactPages: Bool { !needsPagesSettings && receiptsLoaded && aiPreferences.allowsOnline }

    private var latestSubmission: PagesReceipt? {
        guard let destination, let receipt = workspace.receipts.first(where: { $0.destination == destination })
        else { return nil }
        if let edition = workspace.edition, edition.fingerprint != receipt.fingerprint { return nil }
        return receipt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(text.blog(.publishToPages))
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            if let edition = workspace.edition {
                editionSummary(edition)
                Text(text.blog(.publishMessage))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(text.blog(.reviewBeforePages)).foregroundStyle(.secondary)
            }
            if let receipt = latestSubmission {
                submissionStatus(receipt)
            }
            prerequisites
            if busy { activityIndicator }
            Divider()
            HStack {
                Spacer()
                if busy {
                    Button(text(.cancel)) { operation?.cancel() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button(text(.close)) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                Button(text.blog(.publish)) {
                    if let edition = workspace.edition, let destination {
                        publish(edition, to: destination)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || !canContactPages || workspace.edition == nil)
            }
        }
        .padding(22)
        .frame(width: 525)
        .interactiveDismissDisabled(busy)
        .onAppear {
            keyPresence = PagesPreferences.credential.presence
            do {
                try workspace.loadReceipts()
                receiptsLoaded = true
            } catch { issue = text.blogError(error) }
        }
        .onDisappear { operation?.cancel() }
        .onChange(of: aiPreferences.allowsOnline) { _, allowed in
            if !allowed { cancelOperation() }
        }
        .onChange(of: destination) { cancelOperation() }
        .onChange(of: workspace.edition?.id) { cancelOperation() }
        .onReceive(NotificationCenter.default.publisher(for: PagesPreferences.credentialChanged)) { _ in
            cancelOperation()
            keyPresence = PagesPreferences.credential.presence
        }
        .confirmationDialog(text.blog(.confirmRetryBuild), isPresented: $confirmingRetry,
                            titleVisibility: .visible, presenting: retrying) { receipt in
            Button(text.blog(.retryBuild)) { retry(receipt) }
            Button(text(.cancel), role: .cancel) { retrying = nil }
        }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
    }

    private func editionSummary(_ edition: BlogEdition) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(edition.title).font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Text(text.pagesSummary(edition))
                .foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(edition.postTitles.indices, id: \.self) { index in
                        Text(edition.postTitles[index])
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(9)
                .textSelection(.enabled)
            }
            .frame(height: 152)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel(text.blog(.editionPosts))
        }
    }

    private func submissionStatus(_ receipt: PagesReceipt) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text.pagesStatus(receipt.status)).font(.callout.weight(.medium))
            if receipt.status != .published {
                HStack {
                    Button(text.blog(.checkStatus)) { refresh(receipt) }
                    if receipt.status == .failed {
                        Button(text.blog(.retryBuild)) {
                            retrying = receipt
                            confirmingRetry = true
                        }
                    }
                }
                .disabled(busy || !canContactPages)
            }
        }
    }

    @ViewBuilder private var prerequisites: some View {
        if needsPagesSettings {
            VStack(alignment: .leading, spacing: 6) {
                Text(destination == nil ? text.blog(.configurePages) : text.pagesCredentialStatus(keyPresence))
                    .foregroundStyle(.secondary)
                Button(text.blog(.openPagesSettings)) { showSettings(.pages) }
            }
            .disabled(busy)
        }
        if !aiPreferences.allowsOnline {
            VStack(alignment: .leading, spacing: 6) {
                Text(text.onlineDisabled).foregroundStyle(.secondary)
                Button(text(.cloudAI)) { showSettings(.cloudAI) }
            }
            .disabled(busy)
        }
    }

    @ViewBuilder private var activityIndicator: some View {
        if let progress {
            ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                Text(text.blog(.uploading))
            } currentValueLabel: {
                Text("\(progress.done) / \(progress.total)")
            }
        } else {
            HStack {
                ProgressView().controlSize(.small).accessibilityHidden(true)
                Text(text.blog(activity)).foregroundStyle(.secondary)
            }
        }
    }

    private func showSettings(_ section: SettingsSection) {
        settingsSection = section
        openSettings()
    }

    private func publish(_ edition: BlogEdition, to destination: PagesDestination) {
        perform(.checkingPages) {
            try requireReviewedEdition(edition.id, destination: destination)
            let publisher = try publisher(for: destination)
            let receipt = try await publisher.publishReviewed(
                edition, history: workspace.receipts,
                progress: { done, total in await MainActor.run { progress = (done, total) } },
                confirmCurrent: {
                    try await MainActor.run { try requireReviewedEdition(edition.id, destination: destination) }
                },
                record: { receipt in try await workspace.record(receipt) }
            )
            try Task.checkCancellation()
            progress = nil
            activity = .checkingBuild
            try workspace.record(try await publisher.refresh(receipt))
        }
    }

    private func requireReviewedEdition(_ id: UUID, destination: PagesDestination) throws {
        guard self.destination == destination else { throw BlogError.destinationChanged }
        guard try workspace.currentEdition(text: text, options: blogPreferences.editionOptions).id == id
        else { throw BlogError.stale }
    }

    private func refresh(_ receipt: PagesReceipt) {
        perform(.checkingBuild) {
            guard destination == receipt.destination else { throw BlogError.destinationChanged }
            try workspace.record(try await publisher(for: receipt.destination).refresh(receipt))
        }
    }

    private func retry(_ receipt: PagesReceipt) {
        retrying = nil
        perform(.checkingBuild) {
            guard latestSubmission == receipt else { throw BlogError.destinationChanged }
            try workspace.record(try await publisher(for: receipt.destination).retryBuild(receipt))
        }
    }

    private func publisher(for destination: PagesDestination) throws -> PagesPublisher {
        try aiPreferences.onlineAccess.check()
        guard let token = try PagesPreferences.credential.value() else { throw BlogError.authorization }
        return PagesPublisher(destination: destination, token: token, seconds: workspace.limits.networkSeconds,
                              online: aiPreferences.onlineAccess)
    }

    private func cancelOperation() {
        operation?.cancel()
        retrying = nil
        confirmingRetry = false
    }

    private func perform(_ phase: BlogKey, _ action: @escaping @MainActor () async throws -> Void) {
        guard !busy, canContactPages else { return }
        activity = phase
        progress = nil
        operation = Task {
            defer {
                progress = nil
                operation = nil
            }
            do { try await action() }
            catch is CancellationError {}
            catch { issue = text.blogError(error) }
        }
    }
}
