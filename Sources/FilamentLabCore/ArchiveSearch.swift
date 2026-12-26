import Foundation

public enum ArchiveScope: String, CaseIterable, Identifiable, Sendable {
    case active, archived, all
    public var id: String { rawValue }

    func includes(_ archived: Bool) -> Bool {
        self == .all || archived == (self == .archived)
    }
}

public struct ArchiveFilter: Equatable, Sendable {
    public var query = ""
    public var printer = ""
    public var material = ""
    public var outcome: PrintOutcome?
    public var scope = ArchiveScope.active

    public init() {}

    public func matches(_ model: PrintModel, attempts: [PrintAttempt]) -> Bool {
        guard scope.includes(model.archived) || attempts.contains(where: {
            scope.includes(model.archived || $0.archived)
        }) else { return false }

        let modelMatches = matchesQuery(model)
        if printer.isEmpty, material.isEmpty, outcome == nil, modelMatches, scope.includes(model.archived) {
            return true
        }
        return attempts.contains { attempt in
            matchesAttempt(attempt, model: model, modelMatches: modelMatches)
        }
    }

    public func visible(_ attempts: [PrintAttempt], for model: PrintModel) -> [PrintAttempt] {
        let modelMatches = matchesQuery(model)
        return attempts.filter { matchesAttempt($0, model: model, modelMatches: modelMatches) }
    }

    private func matchesQuery(_ model: PrintModel) -> Bool {
        let text = [model.title, model.subject, model.tags, model.creator, model.notes].joined(separator: " ")
        return contains(text, query)
    }

    private func matchesAttempt(_ attempt: PrintAttempt, model: PrintModel, modelMatches: Bool) -> Bool {
        guard scope.includes(model.archived || attempt.archived),
              contains(attempt.printer, printer), contains(attempt.material, material),
              outcome == nil || attempt.outcome == outcome else { return false }
        let text = [attempt.printer, attempt.material, attempt.filamentMaker,
                    attempt.filamentColor, attempt.notes].joined(separator: " ")
        return modelMatches || contains(text, query)
    }

    private func contains(_ text: String, _ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}
