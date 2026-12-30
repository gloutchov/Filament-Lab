import Foundation
import CryptoKit
import FilamentLabCore
import Testing
import os
@testable import FilamentLabPublishing

@Suite("GitHub Pages publishing without network")
struct PagesPublisherTests {
    @Test(arguments: [
        "sample-project", "Synthetic-Owner/Sample-Project", "https://github.com/Synthetic-Owner/Sample-Project/",
        "https://github.com/synthetic-owner/sample-project.git"
    ])
    func acceptsRepositorySettingsWithoutChangingTheTarget(_ input: String) throws {
        let destination = try PagesDestination.resolve(owner: "synthetic-owner", repository: input,
                                                       branch: "site/review", folder: .docs)
        #expect(destination.owner == "synthetic-owner")
        #expect(destination.repository == "sample-project")
        #expect(destination.branch == "site/review")
        #expect(destination.folder == .docs)
    }

    @Test func reportsTheSettingThatNeedsCorrection() throws {
        let inferred = try PagesDestination.resolve(owner: "", repository: "synthetic-owner/.github",
                                                    branch: "main", folder: .root)
        #expect(inferred.owner == "synthetic-owner")
        #expect(inferred.repository == ".github")
        #expect(throws: PagesDestination.SettingsIssue.ownerMismatch) {
            try PagesDestination.resolve(owner: "different-owner", repository: "synthetic-owner/sample-project",
                                         branch: "main", folder: .docs)
        }
        #expect(throws: PagesDestination.SettingsIssue.ownerMissing) {
            try PagesDestination.resolve(owner: "", repository: "sample-project", branch: "main", folder: .docs)
        }
        #expect(throws: PagesDestination.SettingsIssue.branchMissing) {
            try PagesDestination.resolve(owner: "synthetic-owner", repository: "sample-project", branch: "", folder: .docs)
        }
        for invalid in ["https://example.org/org/repo", "https://github.com@other.example.org/org/repo",
                        "https://github.com/org/repo/tree/main", "https://github.com/org/repo?note=1", "org/../repo"] {
            #expect(throws: PagesDestination.SettingsIssue.repositoryInvalid) {
                try PagesDestination.resolve(owner: "synthetic-owner", repository: invalid, branch: "main", folder: .docs)
            }
        }
    }

    @Test func savedOwnerAndQualifiedRepositoryReachTheNormalPagesPreflight() async throws {
        let fixture = GitHubFixture()
        let destination = try PagesDestination.resolve(owner: "synthetic-owner",
                                                       repository: "synthetic-owner/sample-project",
                                                       branch: "site/review", folder: .docs)
        let publisher = PagesPublisher(destination: destination, token: "fixture-token", seconds: 5,
                                       transport: { try await fixture.send($0) })
        let plan = try await publisher.prepare(makeEdition(), history: [])
        #expect(plan.destination == destination)
        #expect(plan.website.absoluteString == "https://sandbox.example.org/sample-project/")
        #expect(await fixture.writes.isEmpty)
    }

    @Test func preflightDoesNotUploadAndExactBuildControlsPublishedStatus() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        let plan = try await publisher.prepare(edition, history: [])
        #expect(plan.website.absoluteString == "https://sandbox.example.org/sample-project/")
        #expect(await fixture.writes.isEmpty)
        let log = Receipts()
        let receipt = try await publisher.publishReviewed(edition, history: [], confirmCurrent: {}) {
            await log.insert($0)
        }
        #expect(await log.states == [.staged, .submitted])
        #expect(receipt.status == .submitted)
        #expect(await fixture.uploads.count == edition.files.count)
        #expect(Set(await fixture.uploads) == Set(try edition.files.map { try edition.contents(of: $0.path) }))
        #expect(await fixture.preservedRoot)
        #expect(await fixture.nonForce)
        await fixture.setBuild(commit: String(repeating: "a", count: 40), status: "built")
        #expect(try await publisher.refresh(receipt).status == .submitted)
        await fixture.setBuild(commit: receipt.commit, status: "errored")
        let failed = try await publisher.refresh(receipt)
        #expect(failed.status == .failed)
        #expect(try await publisher.retryBuild(failed).status == .submitted)
        await fixture.setBuild(commit: receipt.commit, status: "built")
        #expect(try await publisher.refresh(receipt).status == .published)
    }

    @Test func stopsAChangedReviewedEditionBeforeWritingToGitHub() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        await #expect(throws: BlogError.stale) {
            try await publisher.publishReviewed(edition, history: [], confirmCurrent: { throw BlogError.stale }) { _ in
                Issue.record("A changed edition cannot create a receipt")
            }
        }
        #expect(await fixture.writes.isEmpty)
    }

    @Test func rejectsUnknownTreesAndEditionChangesWithoutUploads() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        await fixture.setUnknownDocs(true)
        await #expect(throws: BlogError.unmanagedFiles) {
            try await publisher.prepare(edition, history: [])
        }
        await fixture.setUnknownDocs(false)
        await fixture.setPlaceholders([".gitkeep"])
        let plan = try await publisher.prepare(edition, history: [])
        let different = try makeEdition(title: "Changed")
        await #expect(throws: BlogError.stale) {
            try await publisher.publish(different, plan: plan) { _ in }
        }
        #expect(await fixture.writes.isEmpty)
    }

    @Test(arguments: [[".nojekyll"], [".gitkeep", ".nojekyll"]])
    func permitsAnEmptyNoJekyllInAnUnmanagedSource(_ names: [String]) async throws {
        let fixture = GitHubFixture()
        await fixture.setPlaceholders(names)
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition(files: [".nojekyll": Data(), "index.html": Data("Approved".utf8)])
        let plan = try await publisher.prepare(edition, history: [])
        #expect(await fixture.writes.isEmpty)
        let receipt = try await publisher.publish(edition, plan: plan) { _ in }
        #expect(receipt.status == .submitted)
        #expect(!((await fixture.uploads).contains(Data())))
        #expect(plan.reusable.contains(gitID(Data())))
        #expect(plan.resourceCount == edition.files.count)
    }

    @Test func rejectsNonemptyOrNonregularNoJekyllAndOtherUnmanagedFiles() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()

        await fixture.setPlaceholders([".nojekyll"], size: 12)
        await #expect(throws: BlogError.unmanagedFiles) {
            try await publisher.prepare(edition, history: [])
        }
        await fixture.setPlaceholders([".nojekyll"], mode: "120000")
        await #expect(throws: BlogError.unmanagedFiles) {
            try await publisher.prepare(edition, history: [])
        }
        await fixture.setPlaceholders([".nojekyll", "index.html"])
        await #expect(throws: BlogError.unmanagedFiles) {
            try await publisher.prepare(edition, history: [])
        }
        #expect(await fixture.writes.isEmpty)
    }

    @Test(arguments: [PagesDestination.Folder.docs, .root])
    func replacesAnEditionAfterGitHubAddsCustomDomain(_ folder: PagesDestination.Folder) async throws {
        let fixture = GitHubFixture(folder: folder)
        let publisher = try makePublisher(fixture, folder: folder)
        let original = try makeEdition(files: ["index.html": Data("Test article".utf8),
                                               "post-001.html": Data("Old article".utf8)])
        let first = try await publisher.prepare(original, history: [])
        var prior = try await publisher.publish(original, plan: first) { _ in }
        prior.status = .published
        let domain = Data("Blog.Example.org\r\n".utf8)
        await fixture.editPagesSource(domain: "blog.example.org", cname: domain)
        let replacement = try makeEdition(files: ["index.html": Data("New edition".utf8),
                                                  "post-002.html": Data("New article".utf8)])
        let before = await fixture.writes
        let plan = try await publisher.prepare(replacement, history: [prior])
        #expect(prior.website != plan.website && plan.website.absoluteString == "https://blog.example.org/")
        #expect(await fixture.writes == before)
        #expect(plan.preservesCustomDomain)
        #expect(plan.resourceCount == replacement.files.count + 1)
        #expect(plan.byteCount == replacement.byteCount + domain.count)
        #expect(plan.uploadBytes == replacement.byteCount)
        let submitted = try await publisher.publish(replacement, plan: plan) { _ in }
        #expect(submitted.status == .submitted)
        let remote = await fixture.treeBlobIDs
        #expect(remote["CNAME"] == gitID(domain))
        #expect(remote["post-001.html"] == nil)
        #expect(remote["post-002.html"] == gitID(Data("New article".utf8)))
        #expect(!(await fixture.uploads).contains(domain))
        #expect(await fixture.nonForce)
        if folder == .docs { #expect(await fixture.preservedRoot) }
    }

    @Test func preservesOnlyTheVerifiedDomainAndStillRejectsOtherEdits() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        let initial = try await publisher.prepare(edition, history: [])
        let receipt = try await publisher.publish(edition, plan: initial) { _ in }
        let before = await fixture.writes
        let good = Data("blog.example.org\n".utf8)

        await fixture.editPagesSource(domain: "blog.example.org", cname: good, extra: "unrelated.txt")
        await #expect(throws: BlogError.unmanagedFiles) { try await publisher.prepare(edition, history: [receipt]) }
        await fixture.editPagesSource(domain: "blog.example.org", cname: good, extra: "index.html")
        await #expect(throws: BlogError.unmanagedFiles) { try await publisher.prepare(edition, history: [receipt]) }
        await fixture.editPagesSource(domain: "blog.example.org", cname: good)
        await #expect(throws: BlogError.unmanagedFiles) { try await publisher.prepare(edition, history: []) }
        #expect(await fixture.writes == before)
    }

    @Test func rejectsAnUnverifiedOrMissingCustomDomainFile() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        let good = Data("blog.example.org\n".utf8)

        await fixture.editPagesSource(domain: "blog.example.org", cname: nil)
        await #expect(throws: BlogError.customDomainFile) { try await publisher.prepare(edition, history: []) }
        await fixture.editPagesSource(domain: nil, cname: good)
        await #expect(throws: BlogError.customDomainFile) { try await publisher.prepare(edition, history: []) }
        await fixture.editPagesSource(domain: "other.example.org", cname: good)
        await #expect(throws: BlogError.customDomainFile) { try await publisher.prepare(edition, history: []) }
        await fixture.editPagesSource(domain: "blog.example.org", cname: good, cnameMode: "120000")
        await #expect(throws: BlogError.customDomainFile) { try await publisher.prepare(edition, history: []) }
        await fixture.editPagesSource(domain: "blog.example.org", cname: Data("blog.example.org\n\n".utf8))
        await #expect(throws: BlogError.customDomainFile) { try await publisher.prepare(edition, history: []) }
        #expect(await fixture.writes.isEmpty)
    }

    @Test func permitsFirstEditionWithConfiguredDomainAndRechecksSettingsBeforeUpload() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        await fixture.editPagesSource(domain: "blog.example.org", cname: Data("blog.example.org".utf8))
        let plan = try await publisher.prepare(edition, history: [])
        #expect(plan.preservesCustomDomain)
        await fixture.changeConfiguredDomain("different.example.org")
        await #expect(throws: BlogError.destinationChanged) {
            try await publisher.publish(edition, plan: plan) { _ in }
        }
        #expect(await fixture.writes.isEmpty)
    }

    @Test func permitsADomainRemovalWithNoOtherTreeChanges() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        await fixture.editPagesSource(domain: "blog.example.org", cname: Data("blog.example.org\n".utf8))
        let first = try await publisher.prepare(edition, history: [])
        let receipt = try await publisher.publish(edition, plan: first) { _ in }
        await fixture.editPagesSource(domain: nil, cname: nil)
        let second = try await publisher.prepare(edition, history: [receipt])
        #expect(!second.preservesCustomDomain && second.website != receipt.website)
        #expect(second.uploadBytes == 0)
    }

    @Test func branchMovementAndAuthorizationFailuresPreserveRemoteState() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        await fixture.rejectAccess(method: "GET", path: "/pages", status: 403)
        await #expect(throws: BlogError.pagesAccess(.readSite, status: 403)) {
            try await publisher.prepare(edition, history: [])
        }
        await fixture.allowAccess()
        let plan = try await publisher.prepare(edition, history: [])
        await fixture.moveOnCommit()
        await #expect(throws: BlogError.destinationChanged) {
            try await publisher.publish(edition, plan: plan) { _ in }
        }
        #expect(await fixture.writes.contains("POST /git/commits"))
        #expect(await !fixture.writes.contains("PATCH /git/refs/heads/site/review"))
    }

    @Test func distinguishesATokenRejectionFromAMissingBranch() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        await fixture.rejectAccess(method: "GET", path: "/pages", status: 401)
        await #expect(throws: BlogError.pagesAccess(.readSite, status: 401)) {
            try await publisher.prepare(edition, history: [])
        }
        await fixture.rejectAccess(method: "GET", path: "/git/ref/heads/site/review", status: 404)
        await #expect(throws: BlogError.pagesAccess(.readBranch, status: 404)) {
            try await publisher.prepare(edition, history: [])
        }
        #expect(await fixture.writes.isEmpty)
    }

    @Test func distinguishesDeniedUploadFromDeniedBuildStatusAfterSubmission() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        let plan = try await publisher.prepare(edition, history: [])
        let log = Receipts()
        await fixture.rejectAccess(method: "POST", path: "/git/blobs", status: 403)
        await #expect(throws: BlogError.pagesAccess(.uploadEdition, status: 403)) {
            try await publisher.publish(edition, plan: plan) { await log.insert($0) }
        }
        #expect(await log.states.isEmpty)
        await fixture.allowAccess()
        let receipt = try await publisher.publish(edition, plan: plan) { await log.insert($0) }
        await fixture.rejectAccess(method: "GET", path: "/pages/builds", status: 404)
        await #expect(throws: BlogError.pagesAccess(.readBuilds, status: 404)) {
            try await publisher.refresh(receipt)
        }
        #expect(await log.states == [.staged, .submitted])
    }

    @Test func interruptedRefUpdateKeepsReceiptAndRecoversOnStatusCheck() async throws {
        let fixture = GitHubFixture()
        let publisher = try makePublisher(fixture)
        let edition = try makeEdition()
        let plan = try await publisher.prepare(edition, history: [])
        let log = Receipts()
        await fixture.loseRefResponse()
        await #expect(throws: BlogError.network) {
            try await publisher.publish(edition, plan: plan) { await log.insert($0) }
        }
        let receipt = try #require(await log.last)
        #expect(receipt.status == .staged)
        let recovered = try await publisher.refresh(receipt)
        #expect(recovered.status == .submitted)
        _ = try await publisher.prepare(edition, history: [recovered])
    }

    @Test func rejectsRemoteSizeLimitsBeforeWritesAndAllowsCancellationDuringUpload() async throws {
        let fixture = GitHubFixture()
        let destination = try PagesDestination(owner: "synthetic-owner", repository: "sample-project",
                                               branch: "site/review", folder: .docs)
        let small = PagesPublisher(destination: destination, token: "fixture-token", seconds: 5,
                                   limits: .init(siteBytes: 1, fileBytes: 1, treeEntries: 1, treeBytes: 1),
                                   transport: { try await fixture.send($0) })
        let edition = try makeEdition()
        await #expect(throws: BlogError.pagesLimit(.site)) { try await small.prepare(edition, history: []) }
        #expect(await fixture.writes.isEmpty)
        let publisher = try makePublisher(fixture)
        let plan = try await publisher.prepare(edition, history: [])
        let log = Receipts()
        let operation = Task {
            try await publisher.publish(edition, plan: plan, progress: { _, _ in
                withUnsafeCurrentTask { $0?.cancel() }
            }, record: { await log.insert($0) })
        }
        await #expect(throws: CancellationError.self) { try await operation.value }
        #expect(await fixture.writes == ["POST /git/blobs"])
        #expect(await log.states.isEmpty)
    }

    @Test func revokingOnlineAccessBlocksPublishAndStatusRequestsAfterPreparation() async throws {
        let fixture = GitHubFixture()
        let access = OSAllocatedUnfairLock(initialState: true)
        let destination = try PagesDestination(owner: "synthetic-owner", repository: "sample-project",
                                               branch: "site/review", folder: .docs)
        let publisher = PagesPublisher(destination: destination, token: "fixture-token", seconds: 4,
                                       online: OnlineAccess { access.withLock { $0 } }, transport: { try await fixture.send($0) })
        let edition = try makeEdition()
        let plan = try await publisher.prepare(edition, history: [])
        access.withLock { $0 = false }
        await #expect(throws: OnlineAccessError.disabled) {
            try await publisher.publish(edition, plan: plan) { _ in
                Issue.record("A disabled publication must not write a receipt")
            }
        }
        let receipt = PagesReceipt(destination: destination, website: plan.website,
                                   fingerprint: plan.fingerprint, commit: plan.base, date: .now, status: .failed,
                                   base: plan.base, siteTree: "")
        await #expect(throws: OnlineAccessError.disabled) { try await publisher.refresh(receipt) }
        await #expect(throws: OnlineAccessError.disabled) { try await publisher.retryBuild(receipt) }
        await #expect(throws: OnlineAccessError.disabled) { try await publisher.prepare(edition, history: []) }
        #expect(await fixture.writes.isEmpty)
    }

    private func makePublisher(_ fixture: GitHubFixture, folder: PagesDestination.Folder = .docs) throws -> PagesPublisher {
        let destination = try PagesDestination(owner: "synthetic-owner", repository: "sample-project",
                                               branch: "site/review", folder: folder)
        return PagesPublisher(destination: destination, token: "fixture-token", seconds: 5, transport: { try await fixture.send($0) })
    }

    private func makeEdition(title: String = "Approved") throws -> BlogEdition {
        try makeEdition(files: ["index.html": Data(title.utf8), "theme.css": Data()])
    }

    private func makeEdition(files: [String: Data]) throws -> BlogEdition {
        let staging = try BlogStaging(parent: FileManager.default.temporaryDirectory, reserve: 0)
        let resources = try files.map { path, data in
            let writer = try staging.writer(path)
            try writer.append(data)
            return try writer.finish()
        }
        return try BlogEdition(staging: staging, resources: resources, title: "Synthetic blog", postTitles: ["Synthetic post"])
    }
}

private actor Receipts {
    var entries: [PagesReceipt] = []
    var states: [PagesReceipt.Status] { entries.map(\.status) }
    var last: PagesReceipt? { entries.last }
    func insert(_ receipt: PagesReceipt) { entries.append(receipt) }
}

actor GitHubFixture {
    private let base = String(repeating: "1", count: 40)
    private let root = String(repeating: "2", count: 40)
    private let nextRoot = String(repeating: "3", count: 40)
    private let site = String(repeating: "4", count: 40)
    private let commit = String(repeating: "5", count: 40)
    private let placeholderTree = String(repeating: "6", count: 40)
    private let unknownTree = String(repeating: "7", count: 40)
    private let editedTree = String(repeating: "8", count: 40)
    private let editedCommit = String(repeating: "9", count: 40)
    private let editedRoot = String(repeating: "a", count: 40)
    private let folder: PagesDestination.Folder
    private var current: String?
    private var managedFiles: [[String: Any]] = []
    private var editedFiles: [[String: Any]] = []
    private var configuredDomain: String?
    private var domainBytes: Data?
    private var website = "https://sandbox.example.org/sample-project/"
    var treeBlobIDs: [String: String] {
        Dictionary(uniqueKeysWithValues: managedFiles.compactMap { file in
            guard let path = file["path"] as? String, let sha = file["sha"] as? String else { return nil }
            return (path, sha)
        })
    }
    private var unknownDocs = false
    private var placeholders: [String] = []
    private var placeholderSize = 0
    private var placeholderMode = "100644"
    private var denied: (method: String, path: String, status: Int)?
    private var concurrent = false
    private var lost = false
    private var build: [String: String]?
    private(set) var writes: [String] = []
    private(set) var uploads: [Data] = []
    private(set) var nonForce = false
    private(set) var preservedRoot = false

    init(folder: PagesDestination.Folder = .docs) {
        self.folder = folder
    }

    func editPagesSource(domain: String?, cname: Data?, cnameMode: String = "100644", extra: String? = nil) {
        configuredDomain = domain
        website = domain.map { "https://\($0)/" } ?? "https://sandbox.example.org/sample-project/"
        domainBytes = cname
        editedFiles = managedFiles.filter { $0["path"] as? String != "CNAME" }
        if let cname {
            editedFiles.append(file("CNAME", bytes: cname, mode: cnameMode))
        }
        if let extra {
            editedFiles.removeAll { $0["path"] as? String == extra }
            editedFiles.append(file(extra, bytes: Data("External edit".utf8)))
        }
        current = editedCommit
    }

    func changeConfiguredDomain(_ domain: String) { configuredDomain = domain }

    func setUnknownDocs(_ enabled: Bool) { unknownDocs = enabled }
    func setPlaceholders(_ names: [String], size: Int = 0, mode: String = "100644") {
        placeholders = names
        placeholderSize = size
        placeholderMode = mode
    }
    func rejectAccess(method: String, path: String, status: Int) { denied = (method, path, status) }
    func allowAccess() { denied = nil }
    func moveOnCommit() { concurrent = true }
    func loseRefResponse() { lost = true }
    func setBuild(commit: String, status: String) { build = ["commit": commit, "status": status] }

    func send(_ request: URLRequest) throws -> (Int, Data) {
        let url = try #require(request.url)
        #expect(url.host == "api.github.com")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token")
        let path = String(url.path.dropFirst("/repos/synthetic-owner/sample-project".count))
        let method = request.httpMethod ?? ""
        if method != "GET" { writes.append(method + " " + path) }
        if let denied, denied.method == method, denied.path == path { return (denied.status, Data()) }
        switch (method, path) {
        case ("GET", "/pages"):
            var pages: [String: Any] = ["html_url": website, "build_type": "legacy",
                                        "source": ["branch": "site/review", "path": folder.rawValue]]
            pages["cname"] = configuredDomain
            return try json(pages)
        case ("GET", "/git/ref/heads/site/review"):
            return try reference(current ?? base)
        case ("GET", "/git/commits/" + base):
            return try json(["tree": ["sha": root]])
        case ("GET", "/git/commits/" + commit):
            return try json(["tree": ["sha": folder == .docs ? nextRoot : site]])
        case ("GET", "/git/commits/" + editedCommit):
            return try json(["tree": ["sha": folder == .docs ? editedRoot : editedTree]])
        case ("GET", "/git/trees/" + root):
            let entries = if unknownDocs { [entry("docs", id: unknownTree)] }
                else if !placeholders.isEmpty { [entry("docs", id: placeholderTree)] }
                else if folder == .docs { [entry("other", id: base)] }
                else { [] }
            return try json(["tree": entries, "truncated": false])
        case ("GET", "/git/trees/" + unknownTree):
            return try json(["tree": [entry("outside", id: base)], "truncated": false])
        case ("GET", "/git/trees/" + placeholderTree):
            let files: [[String: Any]] = placeholders.map { name in
                ["path": name, "sha": gitID(Data()), "mode": placeholderMode, "type": "blob", "size": placeholderSize]
            }
            return try json(["tree": files, "truncated": false])
        case ("GET", "/git/trees/" + nextRoot):
            return try json(["tree": [entry("docs", id: site)], "truncated": false])
        case ("GET", "/git/trees/" + site):
            return try json(["tree": managedFiles, "truncated": false])
        case ("GET", "/git/trees/" + editedRoot):
            return try json(["tree": [entry("docs", id: editedTree), entry("other", id: base)], "truncated": false])
        case ("GET", "/git/trees/" + editedTree):
            return try json(["tree": editedFiles, "truncated": false])
        case ("GET", let blobPath) where blobPath.hasPrefix("/git/blobs/"):
            let bytes = try #require(domainBytes)
            let sha = gitID(bytes)
            #expect(blobPath == "/git/blobs/" + sha)
            return try json(["sha": sha, "size": bytes.count, "encoding": "base64",
                             "content": bytes.base64EncodedString() + "\n"])
        case ("POST", "/git/blobs"):
            let object = try body(request)
            let encoded = try #require(object["content"] as? String)
            let data = try #require(Data(base64Encoded: encoded))
            uploads.append(data)
            return try json(["sha": gitID(data)], code: 201)
        case ("POST", "/git/trees"):
            let object = try body(request)
            if let parent = object["base_tree"] as? String {
                preservedRoot = parent == (current == editedCommit ? editedRoot : root)
                return try json(["sha": nextRoot], code: 201)
            }
            managedFiles = try #require(object["tree"] as? [[String: Any]]).map { entry in
                var stored = entry
                let sha = entry["sha"] as? String
                let candidates = uploads + [domainBytes].compactMap { $0 }
                stored["size"] = candidates.first { gitID($0) == sha }?.count
                return stored
            }
            return try json(["sha": site], code: 201)
        case ("POST", "/git/commits"):
            if concurrent { current = nextRoot }
            return try json(["sha": commit], code: 201)
        case ("PATCH", "/git/refs/heads/site/review"):
            let object = try body(request)
            nonForce = (object["force"] as? Bool) == false
            current = commit
            if lost { throw URLError(.networkConnectionLost) }
            return try reference(commit)
        case ("GET", "/pages/builds"):
            return try json(build.map { [$0] } ?? [])
        case ("POST", "/pages/builds"):
            return try json(["status": "queued"], code: 201)
        default:
            Issue.record("Unexpected route \(method) \(path)")
            return (500, Data())
        }
    }

    private func reference(_ sha: String) throws -> (Int, Data) {
        try json(["ref": "refs/heads/site/review", "object": ["sha": sha, "type": "commit"]])
    }

    private func entry(_ path: String, id: String) -> [String: String] {
        ["path": path, "sha": id, "type": "tree", "mode": "040000"]
    }

    private func file(_ path: String, bytes: Data, mode: String = "100644") -> [String: Any] {
        ["path": path, "sha": gitID(bytes), "type": "blob", "mode": mode, "size": bytes.count]
    }

    private func json(_ data: Any, code: Int = 200) throws -> (Int, Data) {
        (code, try JSONSerialization.data(withJSONObject: data))
    }

    private func body(_ request: URLRequest) throws -> [String: Any] {
        let bytes = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }
}

private func gitID(_ data: Data) -> String {
    let gitBlob = Data("blob \(data.count)\0".utf8) + data
    return Insecure.SHA1.hash(data: gitBlob).map { String(format: "%02x", $0) }.joined()
}
