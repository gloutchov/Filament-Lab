import SwiftUI
import FilamentLabPublishing

struct BlogPagesView: View {
    let workspace: BlogWorkspace
    let text: InterfaceText
    @Environment(\.dismiss) private var dismiss
    @AppStorage("blog.pages.owner") private var owner = ""
    @AppStorage("blog.pages.repository") private var repository = ""
    @AppStorage("blog.pages.branch") private var branch = ""
    @AppStorage("blog.pages.folder") private var folder = PagesDestination.Folder.docs
    @State private var key = ""
    @State private var hasKey = false
    @State private var busy = false
    @State private var historyAvailable = false
    @State private var issue: String?
    @State private var approval: PagesPlan?
    @State private var confirming = false
    @State private var retrying: PagesReceipt?
    @State private var confirmingRetry = false
    @State private var confirmingForget = false

    private let credential = LocalCredential(service: "blog-pages", account: "github.com")
    private var destination: PagesDestination? {
        try? PagesDestination(owner: owner, repository: repository, branch: branch, folder: folder)
    }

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
                    TextField(text.blog(.owner), text: $owner)
                    TextField(text.blog(.repository), text: $repository)
                    TextField(text.blog(.branch), text: $branch)
                    Picker(text.blog(.folder), selection: $folder) {
                        ForEach(PagesDestination.Folder.allCases) { choice in Text(choice.rawValue).tag(choice) }
                    }
                }
                Section(text.blog(.accessToken)) {
                    SecureField(text.blog(.accessToken), text: $key)
                    HStack {
                        Button(text.blog(.saveToken)) {
                            do {
                                try credential.save(key)
                                key = ""
                                hasKey = true
                            } catch { issue = text.blogError(error) }
                        }.disabled(key.isEmpty)
                        if hasKey {
                            Button(text.blog(.forgetToken)) { confirmingForget = true }
                        }
                    }
                    Text(text.blog(hasKey ? .tokenSaved : .tokenMissing)).foregroundStyle(.secondary)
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
                            }.disabled(!hasKey || !historyAvailable)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .disabled(busy)
            Divider()
            HStack {
                if busy { ProgressView().controlSize(.small).accessibilityLabel(text.blog(.checkingPages)) }
                if workspace.edition == nil {
                    Text(text.blog(.reviewBeforePages)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(text.blog(.checkDestination)) { prepare() }
                    .disabled(destination == nil || !hasKey || busy || workspace.edition == nil || !historyAvailable)
            }.padding()
        }
        .frame(width: 560, height: 610)
        .interactiveDismissDisabled(busy)
        .onAppear {
            hasKey = credential.exists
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
                 + "\n" + String(plan.fingerprint.prefix(16)) + "\n\n" + text.blog(.publishMessage))
        }
        .confirmationDialog(text.blog(.retryBuild), isPresented: $confirmingRetry, titleVisibility: .visible,
                            presenting: retrying) { receipt in
            Button(text.blog(.retryBuild)) { retry(receipt) }
            Button(text(.cancel), role: .cancel) { retrying = nil }
        } message: { receipt in
            Text(receipt.destination.label + "\n" + receipt.website.absoluteString + "\n" + receipt.commit)
        }
        .confirmationDialog(text.blog(.forgetToken), isPresented: $confirmingForget, titleVisibility: .visible) {
            Button(text.blog(.forgetToken), role: .destructive) {
                do {
                    try credential.forget()
                    hasKey = false
                } catch { issue = text.blogError(error) }
            }
            Button(text(.cancel), role: .cancel) {}
        }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
    }

    private func prepare() {
        perform {
            guard let destination else { throw BlogError.invalidDestination }
            let edition = try workspace.currentEdition(text: text)
            let publisher = try publisher(for: destination)
            approval = try await publisher.prepare(edition, history: workspace.receipts)
            confirming = true
        }
    }

    private func publish(_ plan: PagesPlan) {
        approval = nil
        perform {
            guard destination == plan.destination else { throw BlogError.destinationChanged }
            let edition = try workspace.currentEdition(text: text)
            let publisher = try publisher(for: plan.destination)
            let receipt = try await publisher.publish(edition, plan: plan) { receipt in
                try await workspace.record(receipt)
            }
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
        guard let token = try credential.value() else { throw BlogError.authorization }
        return PagesPublisher(destination: destination, token: token, seconds: workspace.limits.networkSeconds)
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        busy = true
        Task {
            defer { busy = false }
            do { try await action() }
            catch { issue = text.blogError(error) }
        }
    }
}
