import Foundation

package struct PagesPublisher: Sendable {
    private let api: GitHubPagesAPI
    private let limits: PagesEditionLimits

    package init(destination: PagesDestination, token: String, seconds: Int) {
        self.init(destination: destination, token: token, seconds: seconds, transport: GitHubPagesAPI.send)
    }

    init(destination: PagesDestination, token: String, seconds: Int, limits: PagesEditionLimits = .github,
         transport: @escaping GitHubPagesAPI.Transport) {
        api = GitHubPagesAPI(destination: destination, token: token, seconds: seconds, transport: transport)
        self.limits = limits
    }

    package func prepare(_ edition: BlogEdition, history: [PagesReceipt]) async throws -> PagesPlan {
        try limits.validate(edition)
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
        let existing: [GitHubPagesAPI.Entry]
        switch api.destination.folder {
        case .root: existing = rootEntries
        case .docs: existing = if let managed { try await api.tree(managed) } else { [] }
        }
        if let managed, !history.contains(where: {
            $0.destination == api.destination && $0.website == website && $0.siteTree == managed
        }) {
            guard existing.allSatisfy({ entry in
                [".gitkeep", ".nojekyll"].contains(entry.path)
                    && entry.type == "blob" && entry.mode == "100644" && entry.size == 0
            }) else { throw BlogError.unmanagedFiles }
        }
        var remote: [String: Int] = [:]
        for entry in existing where entry.type == "blob" && entry.mode == "100644" {
            if let bytes = entry.size { remote[entry.sha] = bytes }
        }
        var blobs: [String: String] = [:]
        var reusable = Set<String>()
        var uniqueNew = Set<String>()
        var uploadBytes = 0
        for file in edition.files {
            try Task.checkCancellation()
            let sha = try edition.gitBlobID(for: file)
            blobs[file.path] = sha
            if remote[sha] == file.bytes {
                reusable.insert(sha)
            } else if uniqueNew.insert(sha).inserted {
                uploadBytes += file.bytes
            }
        }
        return PagesPlan(destination: api.destination, website: website, fingerprint: edition.fingerprint,
                         base: head, articleCount: edition.postCount, resourceCount: edition.files.count,
                         byteCount: edition.byteCount, uploadBytes: uploadBytes, blobs: blobs,
                         reusable: reusable, rootTree: root)
    }

    package func publish(_ edition: BlogEdition, plan: PagesPlan,
                         progress: @Sendable (Int, Int) async -> Void = { _, _ in },
                         confirmCurrent: @Sendable () async throws -> Void = {},
                         record: @Sendable (PagesReceipt) async throws -> Void) async throws -> PagesReceipt {
        guard edition.fingerprint == plan.fingerprint, api.destination == plan.destination else { throw BlogError.stale }
        try limits.validate(edition)
        try await requireCurrent(plan)
        var entries: [GitHubPagesAPI.Entry] = []
        var uploaded = plan.reusable
        for (index, file) in edition.files.enumerated() {
            try Task.checkCancellation()
            guard let sha = plan.blobs[file.path] else { throw BlogError.stale }
            if uploaded.insert(sha).inserted {
                let data = try edition.contents(of: file.path)
                guard try await api.blob(data) == sha else { throw BlogError.service }
            } else {
                // Check the staged bytes even when no upload is needed.
                guard try edition.gitBlobID(for: file) == sha else { throw BlogError.stale }
            }
            entries.append(.init(path: file.path, mode: "100644", type: "blob", sha: sha))
            await progress(index + 1, edition.files.count)
        }
        try Task.checkCancellation()
        let site = try await api.tree(entries: entries)
        let tree = switch plan.destination.folder {
        case .root: site
        case .docs: try await api.tree(entries: [.init(path: "docs", mode: "040000", type: "tree", sha: site)],
                                       basedOn: plan.rootTree)
        }
        let commit = try await api.commit(tree: tree, parent: plan.base, edition: edition.fingerprint)
        try await requireCurrent(plan)
        try await confirmCurrent()
        try Task.checkCancellation()
        var receipt = PagesReceipt(destination: plan.destination, website: plan.website,
                                   fingerprint: edition.fingerprint, commit: commit, date: .now, status: .staged,
                                   base: plan.base, siteTree: site)
        try await record(receipt)
        try Task.checkCancellation()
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

package enum PagesSizeLimit: Equatable, Sendable { case site, file, tree }

struct PagesEditionLimits: Sendable {
    let siteBytes: Int
    let fileBytes: Int
    let treeEntries: Int
    let treeBytes: Int

    // GitHub Pages site size, GitHub blob size, and documented Git Trees response limits.
    static let github = Self(siteBytes: 1_000_000_000, fileBytes: 100 * 1024 * 1024,
                             treeEntries: 100_000, treeBytes: GitHubPagesAPI.treeResponseBytes)

    func validate(_ edition: BlogEdition) throws {
        guard edition.byteCount <= siteBytes else { throw BlogError.pagesLimit(.site) }
        guard edition.files.allSatisfy({ $0.bytes <= fileBytes }) else { throw BlogError.pagesLimit(.file) }
        guard edition.files.count <= treeEntries else { throw BlogError.pagesLimit(.tree) }
        // Include response metadata and the GitHub URL for each generated flat path.
        let estimatedBytes = edition.files.reduce(4096) { $0 + 512 + 2 * $1.path.utf8.count }
        guard estimatedBytes <= treeBytes else { throw BlogError.pagesLimit(.tree) }
    }
}
