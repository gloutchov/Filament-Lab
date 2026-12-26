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
