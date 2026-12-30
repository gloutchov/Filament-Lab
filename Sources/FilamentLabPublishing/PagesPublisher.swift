import Foundation
import FilamentLabCore

package struct PagesPublisher: Sendable {
    private let api: GitHubPagesAPI
    private let limits: PagesEditionLimits

    package init(destination: PagesDestination, token: String, seconds: Int, online: OnlineAccess) {
        self.init(destination: destination, token: token, seconds: seconds, online: online,
                  transport: GitHubPagesAPI.send)
    }

    init(destination: PagesDestination, token: String, seconds: Int, limits: PagesEditionLimits = .github,
         online: OnlineAccess = OnlineAccess { true }, transport: @escaping GitHubPagesAPI.Transport) {
        api = GitHubPagesAPI(destination: destination, token: token, seconds: seconds, online: online, transport: transport)
        self.limits = limits
    }

    package func prepare(_ edition: BlogEdition, history: [PagesReceipt]) async throws -> PagesPlan {
        try limits.validate(edition)
        let site = try await api.site()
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
        let domainFile = try await checkedDomainFile(in: existing, configured: site.customDomain)
        let files = existing.filter { $0.path != "CNAME" }
        try await checkManagedFiles(files, treeID: managed, history: history)
        if let domainFile { try limits.validate(edition, domainFile: domainFile) }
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
        return PagesPlan(destination: api.destination, site: site, domainFile: domainFile, fingerprint: edition.fingerprint,
                         base: head, articleCount: edition.postCount,
                         resourceCount: edition.files.count + (domainFile == nil ? 0 : 1),
                         byteCount: edition.byteCount + (domainFile?.size ?? 0), uploadBytes: uploadBytes, blobs: blobs,
                         reusable: reusable, rootTree: root)
    }

    private func checkedDomainFile(in entries: [GitHubPagesAPI.Entry],
                                   configured domain: String?) async throws -> GitHubPagesAPI.Entry? {
        let matches = entries.filter { $0.path.lowercased() == "cname" }
        if matches.isEmpty && domain == nil { return nil }
        guard matches.count == 1, let file = matches.first, file.path == "CNAME",
              file.type == "blob", file.mode == "100644", let size = file.size, (1...255).contains(size),
              let domain, Self.validDomain(domain), try await api.customDomainFile(file) == domain
        else { throw BlogError.customDomainFile }
        return file
    }

    private static func validDomain(_ domain: String) -> Bool {
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        return domain.utf8.count <= 253 && labels.count > 1 && labels.allSatisfy {
            $0.range(of: #"\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z"#, options: .regularExpression) != nil
        }
    }

    private func checkManagedFiles(_ files: [GitHubPagesAPI.Entry], treeID: String?,
                                   history: [PagesReceipt]) async throws {
        let receipts = history.filter { $0.destination == api.destination && $0.status != .conflict }
        if receipts.contains(where: { $0.siteTree == treeID }) { return }
        if files.allSatisfy({ [".gitkeep", ".nojekyll"].contains($0.path)
            && $0.type == "blob" && $0.mode == "100644" && $0.size == 0 }) { return }

        // A Pages settings change may add, replace, or remove CNAME and change the
        // public URL. Use the last submitted tree to verify every other entry.
        guard let receipt = receipts.first(where: { $0.status != .staged }) else { throw BlogError.unmanagedFiles }
        let previous = try await api.tree(receipt.siteTree).filter { $0.path != "CNAME" }
        guard previous.count == files.count, Set(previous) == Set(files) else { throw BlogError.unmanagedFiles }
    }

    package func publishReviewed(_ edition: BlogEdition, history: [PagesReceipt],
                                 progress: @Sendable (Int, Int) async -> Void = { _, _ in },
                                 confirmCurrent: @Sendable () async throws -> Void,
                                 record: @Sendable (PagesReceipt) async throws -> Void) async throws -> PagesReceipt {
        let plan = try await prepare(edition, history: history)
        return try await publish(edition, plan: plan, progress: progress,
                                 confirmCurrent: confirmCurrent, record: record)
    }

    package func publish(_ edition: BlogEdition, plan: PagesPlan,
                         progress: @Sendable (Int, Int) async -> Void = { _, _ in },
                         confirmCurrent: @Sendable () async throws -> Void = {},
                         record: @Sendable (PagesReceipt) async throws -> Void) async throws -> PagesReceipt {
        guard edition.fingerprint == plan.fingerprint, api.destination == plan.destination else { throw BlogError.stale }
        try limits.validate(edition, domainFile: plan.domainFile)
        try await requireCurrent(plan)
        try await confirmCurrent()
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
        if let domainFile = plan.domainFile {
            entries.append(.init(path: domainFile.path, mode: domainFile.mode, type: domainFile.type, sha: domainFile.sha))
        }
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
        guard receipt.destination == api.destination, try await api.site().website == receipt.website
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
              try await api.site().website == receipt.website, try await api.head() == receipt.commit
        else { throw BlogError.destinationChanged }
        try await api.requestBuild()
        var queued = receipt
        queued.status = .submitted
        return queued
    }

    private func requireCurrent(_ plan: PagesPlan) async throws {
        guard try await api.site() == plan.site, try await api.head() == plan.base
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

    func validate(_ edition: BlogEdition, domainFile: GitHubPagesAPI.Entry? = nil) throws {
        let domainBytes = domainFile?.size ?? 0
        guard edition.byteCount + domainBytes <= siteBytes else { throw BlogError.pagesLimit(.site) }
        guard domainBytes <= fileBytes, edition.files.allSatisfy({ $0.bytes <= fileBytes })
        else { throw BlogError.pagesLimit(.file) }
        guard edition.files.count + (domainFile == nil ? 0 : 1) <= treeEntries else { throw BlogError.pagesLimit(.tree) }
        // Include response metadata and the GitHub URL for each generated flat path.
        let domainEntryBytes = domainFile.map { 512 + 2 * $0.path.utf8.count } ?? 0
        let estimatedBytes = edition.files.reduce(4096 + domainEntryBytes) {
            $0 + 512 + 2 * $1.path.utf8.count
        }
        guard estimatedBytes <= treeBytes else { throw BlogError.pagesLimit(.tree) }
    }
}
