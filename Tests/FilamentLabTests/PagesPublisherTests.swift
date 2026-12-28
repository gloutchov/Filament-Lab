import Foundation
import CryptoKit
import FilamentLabCore
import Testing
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
        let receipt = try await publisher.publish(edition, plan: plan) { await log.insert($0) }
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

    private func makePublisher(_ fixture: GitHubFixture) throws -> PagesPublisher {
        let destination = try PagesDestination(owner: "synthetic-owner", repository: "sample-project",
                                               branch: "site/review", folder: .docs)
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
        return try BlogEdition(staging: staging, resources: resources, postCount: 1)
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
    private var current: String?
    private var managedFiles: [[String: Any]] = []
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
            return try json(["html_url": "https://sandbox.example.org/sample-project/",
                             "build_type": "legacy", "source": ["branch": "site/review", "path": "/docs"]])
        case ("GET", "/git/ref/heads/site/review"):
            return try reference(current ?? base)
        case ("GET", "/git/commits/" + base):
            return try json(["tree": ["sha": root]])
        case ("GET", "/git/commits/" + commit):
            return try json(["tree": ["sha": nextRoot]])
        case ("GET", "/git/trees/" + root):
            let entries = if unknownDocs { [entry("docs", id: unknownTree)] }
                else if !placeholders.isEmpty { [entry("docs", id: placeholderTree)] }
                else { [entry("other", id: base)] }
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
        case ("POST", "/git/blobs"):
            let object = try body(request)
            let encoded = try #require(object["content"] as? String)
            let data = try #require(Data(base64Encoded: encoded))
            uploads.append(data)
            return try json(["sha": gitID(data)], code: 201)
        case ("POST", "/git/trees"):
            let object = try body(request)
            if let parent = object["base_tree"] as? String {
                preservedRoot = parent == root
                return try json(["sha": nextRoot], code: 201)
            }
            managedFiles = try #require(object["tree"] as? [[String: Any]]).map { entry in
                var stored = entry
                stored["size"] = uploads.first { gitID($0) == entry["sha"] as? String }?.count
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
