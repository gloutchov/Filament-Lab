import Foundation

package struct PagesPublisher: Sendable {
    private let api: GitHubPagesAPI

    package init(destination: PagesDestination, token: String, seconds: Int) {
        self.init(destination: destination, token: token, seconds: seconds, transport: GitHubPagesAPI.send)
    }

    init(destination: PagesDestination, token: String, seconds: Int, transport: @escaping GitHubPagesAPI.Transport) {
        api = GitHubPagesAPI(destination: destination, token: token, seconds: seconds, transport: transport)
    }

    package func prepare(_ edition: BlogEdition, history: [PagesReceipt]) async throws -> PagesPlan {
        let website = try await api.site()
        let head = try await api.head()
        let root = try await api.root(at: head)
        let rootEntries = try await api.tree(root)
        let managed: String?
        switch api.destination.folder {
        case .docs:
            let docs = rootEntries.filter { $0.path.lowercased() == "docs" }
            guard docs.count <= 1, docs.allSatisfy({ $0.path == "docs" && $0.type == "tree" && $0.mode == "040000" })
            else { throw BlogError.unmanagedFiles }
            managed = docs.first?.sha
        case .root:
            managed = rootEntries.isEmpty ? nil : root
        }
        if let managed, !history.contains(where: {
            $0.destination == api.destination && $0.website == website && $0.siteTree == managed
        }) {
            let entries = switch api.destination.folder {
            case .root: rootEntries
            case .docs: try await api.tree(managed)
            }
            guard entries.allSatisfy({ entry in
                [".gitkeep", ".nojekyll"].contains(entry.path)
                    && entry.type == "blob" && entry.mode == "100644" && entry.size == 0
            }) else { throw BlogError.unmanagedFiles }
        }
        return PagesPlan(destination: api.destination, website: website, fingerprint: edition.fingerprint,
                         base: head, managedTree: managed, rootTree: root)
    }

    package func publish(_ edition: BlogEdition, plan: PagesPlan,
                         record: @Sendable (PagesReceipt) async throws -> Void) async throws -> PagesReceipt {
        guard edition.fingerprint == plan.fingerprint, api.destination == plan.destination else { throw BlogError.stale }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(300))
        try await requireCurrent(plan)
        var entries: [GitHubPagesAPI.Entry] = []
        for path in edition.files.keys.sorted() {
            try Task.checkCancellation()
            guard clock.now < deadline else { throw BlogError.network }
            guard let data = edition.files[path] else { throw BlogError.stale }
            let sha = try await api.blob(data)
            entries.append(.init(path: path, mode: "100644", type: "blob", sha: sha))
        }
        let site = try await api.tree(entries: entries)
        let tree = switch plan.destination.folder {
        case .root: site
        case .docs: try await api.tree(entries: [.init(path: "docs", mode: "040000", type: "tree", sha: site)],
                                       basedOn: plan.rootTree)
        }
        let commit = try await api.commit(tree: tree, parent: plan.base, edition: edition.fingerprint)
        try await requireCurrent(plan)
        guard clock.now < deadline else { throw BlogError.network }
        var receipt = PagesReceipt(destination: plan.destination, website: plan.website,
                                   fingerprint: edition.fingerprint, commit: commit, date: .now, status: .staged,
                                   base: plan.base, siteTree: site)
        try await record(receipt)
        try await api.update(to: commit)
        receipt.status = .submitted
        try await record(receipt)
        return receipt
    }

    package func refresh(_ receipt: PagesReceipt) async throws -> PagesReceipt {
        guard receipt.destination == api.destination, try await api.site() == receipt.website
        else { throw BlogError.destinationChanged }
        var updated = receipt
        if let build = try await api.recentBuilds().first(where: { $0.commit == receipt.commit }) {
            updated.status = switch build.status {
            case "built": .published
            case "errored", "failed", "cancelled": .failed
            default: .submitted
            }
        } else if receipt.status == .staged {
            let head = try await api.head()
            if head == receipt.commit { updated.status = .submitted }
            else if head != receipt.base { updated.status = .conflict }
        }
        return updated
    }

    package func retryBuild(_ receipt: PagesReceipt) async throws -> PagesReceipt {
        guard receipt.status == .failed, receipt.destination == api.destination,
              try await api.site() == receipt.website, try await api.head() == receipt.commit
        else { throw BlogError.destinationChanged }
        try await api.requestBuild()
        var queued = receipt
        queued.status = .submitted
        return queued
    }

    private func requireCurrent(_ plan: PagesPlan) async throws {
        guard try await api.site() == plan.website, try await api.head() == plan.base
        else { throw BlogError.destinationChanged }
    }
}
