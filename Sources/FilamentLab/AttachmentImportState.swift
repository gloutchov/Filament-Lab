import Foundation
import Observation
import FilamentLabCore
import FilamentLabImport

@MainActor @Observable
final class AttachmentImportState {
    var drafts: [AttachmentDraft]
    private(set) var progress: Double?
    private(set) var rejectedCount = 0
    private(set) var issue: Error?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(existing: [PrintAttachment]) {
        drafts = existing.map(AttachmentDraft.init(existing:))
    }

    var busy: Bool { progress != nil }
    var conflicts: Set<ObservationConflict> { ObservationConflict.find(in: drafts.map(\.attachment.report)) }
    var needsConfirmation: Bool { drafts.contains { !$0.attachment.confirmed } }

    func add(_ result: Result<[URL], Error>, staging: URL, limits: ImportLimits) {
        do {
            let urls = try result.get()
            guard !urls.isEmpty else { return }
            guard !busy, urls.count <= limits.files - drafts.count else { throw ArchiveError.tooLarge }
            let remaining = limits.batchBytes - drafts.reduce(0) { $0 + $1.attachment.byteCount }
            guard remaining > 0 else { throw ArchiveError.tooLarge }
            rejectPreviousErrors()
            progress = 0
            task = Task { [self] in
                defer { self.progress = nil; self.task = nil }
                do {
                    let report = try await withThrowingTaskGroup(of: Batch.self) { group in
                        group.addTask { [weak self] in
                            var remaining = remaining
                            var items: [PreparedOriginal] = []
                            var rejected = 0
                            for (index, url) in urls.enumerated() {
                                try Task.checkCancellation()
                                do {
                                    let prepared = try PreparedOriginal.prepare(url, staging: staging, limits: limits,
                                                                                remainingBytes: remaining)
                                    remaining -= prepared.attachment.byteCount
                                    items.append(prepared)
                                } catch is CancellationError {
                                    throw CancellationError()
                                } catch {
                                    rejected += 1
                                }
                                await self?.reportProgress(Double(index + 1) / Double(urls.count))
                            }
                            try Task.checkCancellation()
                            return Batch(items: items, rejected: rejected)
                        }
                        return try await group.next() ?? Batch(items: [], rejected: 0)
                    }
                    guard !Task.isCancelled else { return }
                    drafts.append(contentsOf: report.items.map(AttachmentDraft.init))
                    rejectedCount = report.rejected
                } catch is CancellationError {
                    return
                } catch { issue = error }
            }
        } catch { issue = error }
    }

    func cancel() { task?.cancel() }

    private func reportProgress(_ fraction: Double) { progress = fraction }

    private func rejectPreviousErrors() {
        issue = nil
        rejectedCount = 0
    }

    private struct Batch: Sendable {
        let items: [PreparedOriginal]
        let rejected: Int
    }
}
