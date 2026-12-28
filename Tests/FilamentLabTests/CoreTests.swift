import Foundation
import Testing
import FilamentLabCore

@Test func searchCombinesScopeAndAttemptFilters() {
    var model = PrintModel()
    model.title = "Vaso blu"
    model.tags = "Décor"
    var attempt = PrintAttempt(modelID: model.id)
    attempt.material = "PETG"
    attempt.printer = "First"
    attempt.outcome = .failed
    var other = PrintAttempt(modelID: model.id)
    other.material = "PLA"
    other.printer = "Second"
    var filter = ArchiveFilter()
    filter.query = "decor"
    filter.material = "petg"
    filter.outcome = .failed
    #expect(filter.matches(model, attempts: [attempt, other]))
    #expect(filter.visible([attempt, other], for: model) == [attempt])
    filter.printer = "second"
    #expect(!filter.matches(model, attempts: [attempt, other]))
    filter.printer = ""
    attempt.archived = true
    #expect(!filter.matches(model, attempts: [attempt, other]))
    filter.scope = .archived
    #expect(filter.matches(model, attempts: [attempt, other]))
    filter = ArchiveFilter()
    filter.scope = .all
    filter.query = "Second"
    #expect(filter.matches(model, attempts: [attempt, other]))
    #expect(filter.visible([attempt, other], for: model) == [other])
}

@Test func sidebarUsesTheNewestVisibleAttemptDate() {
    func model(_ title: String) -> PrintModel {
        var value = PrintModel()
        value.title = title
        return value
    }

    func attempt(for model: PrintModel, on day: Double?, material: String = "PLA",
                 archived: Bool = false) -> PrintAttempt {
        var value = PrintAttempt(modelID: model.id)
        value.date = day.map { Date(timeIntervalSinceReferenceDate: $0 * 86_400) }
        value.material = material
        value.archived = archived
        return value
    }

    let alpha = model("Alpha")
    let zeta = model("Zeta")
    let bravo = model("Bravo")
    let historical = model("A historical print")
    let empty = model("Empty model")
    let models = [empty, historical, alpha, zeta, bravo]
    let attempts = [
        attempt(for: alpha, on: 2), attempt(for: alpha, on: 7, archived: true),
        attempt(for: zeta, on: 1), attempt(for: zeta, on: 5, material: "PETG"),
        attempt(for: bravo, on: 2), attempt(for: historical, on: nil)
    ]
    let groups = Dictionary(grouping: attempts, by: \.modelID)

    var filter = ArchiveFilter()
    #expect(filter.orderedModels(models, attemptsByModel: groups) == [zeta, alpha, bravo, historical, empty])
    filter.scope = .all
    #expect(filter.orderedModels(models, attemptsByModel: groups) == [alpha, zeta, bravo, historical, empty])
    filter.scope = .active
    filter.material = "PLA"
    #expect(filter.orderedModels(models, attemptsByModel: groups) == [alpha, bravo, zeta, historical])
    filter.scope = .archived
    #expect(filter.orderedModels(models, attemptsByModel: groups) == [alpha])
}

@Test func configurationFallbackAndInputBounds() throws {
    #expect(Configuration.load(Data("{}".utf8)).usedFallback)
    let bytes = try JSONEncoder().encode(Configuration.defaults)
    #expect(!Configuration.load(bytes).usedFallback)
    var draft = PrintAttempt(modelID: UUID())
    #expect(try draft.normalized().infillPercent == nil)
    draft.infillPercent = 101
    #expect(throws: ArchiveError.invalidEntry) { _ = try draft.normalized() }
    draft.infillPercent = 0
    #expect(try draft.normalized().infillPercent == 0)
}
