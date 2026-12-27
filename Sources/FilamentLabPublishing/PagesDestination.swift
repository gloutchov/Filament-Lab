import Foundation

package struct PagesDestination: Codable, Equatable, Sendable {
    package let owner: String
    package let repository: String
    package let branch: String
    package let folder: Folder

    package enum Folder: String, CaseIterable, Identifiable, Codable, Sendable {
        case docs = "/docs"
        case root = "/"
        package var id: String { rawValue }
    }

    package init(owner: String, repository: String, branch: String, folder: Folder) throws {
        self.owner = owner.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.repository = repository.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.branch = branch.trimmingCharacters(in: .whitespacesAndNewlines)
        self.folder = folder
        guard isValid else { throw BlogError.invalidDestination }
    }

    var isValid: Bool {
        let segments = branch.split(separator: "/", omittingEmptySubsequences: false)
        return owner.range(of: #"^[a-z0-9](?:[a-z0-9-]{0,37}[a-z0-9])?$"#, options: .regularExpression) != nil
            && repository.range(of: #"^[a-z0-9_][a-z0-9._-]{0,99}$"#, options: .regularExpression) != nil
            && !repository.hasSuffix(".git") && branch.utf8.count <= 160 && !branch.contains("..")
            && segments.allSatisfy {
                $0.range(of: #"^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$"#, options: .regularExpression) != nil
                    && !$0.hasSuffix(".lock") && !$0.hasSuffix(".")
            }
    }

    var api: String { "/repos/\(owner)/\(repository)" }
    var branchRef: String { "refs/heads/\(branch)" }

    package var label: String { "\(owner)/\(repository) · \(branch):\(folder.rawValue)" }
}

package struct PagesPlan: Equatable, Sendable {
    package let destination: PagesDestination
    package let website: URL
    package let fingerprint: String
    let base: String
    let managedTree: String?
    let rootTree: String
}

package struct PagesReceipt: Codable, Identifiable, Equatable, Sendable {
    package enum Status: String, Codable, Sendable {
        case staged, submitted, published, failed, conflict
    }

    package var id: String { commit }
    package let destination: PagesDestination
    package let website: URL
    package let fingerprint: String
    package let commit: String
    package let date: Date
    package var status: Status
    let base: String
    let siteTree: String
}
