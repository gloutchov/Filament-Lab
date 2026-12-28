import Foundation

package struct PrintComparisonContext: Codable, Equatable, Sendable {
    package var revision = ""
    package var part = ""
    package var plate = ""
    package var profile = ""

    package init() {}

    func normalized() throws -> Self {
        var result = self
        for field in [\Self.revision, \Self.part, \Self.plate, \Self.profile] {
            let value = try Fields.text(self[keyPath: field], limit: 200)
            guard !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
                throw ArchiveError.invalidEntry
            }
            result[keyPath: field] = value
        }
        return result
    }
}

package enum RecordedQuantityBasis: String, CaseIterable, Codable, Hashable, Sendable {
    case measured, estimated
}

package struct ComparisonNote: Codable, Equatable, Sendable {
    package static let textBytes = 32_000
    package let modelID: UUID
    // The first ID is the reference attempt. IDs remain ordered across restarts.
    package var attemptIDs: [UUID]
    package var text: String

    package init(modelID: UUID, attemptIDs: [UUID], text: String) {
        self.modelID = modelID
        self.attemptIDs = attemptIDs
        self.text = text
    }

    package func validated(attemptModels: [UUID: UUID]) throws -> Self {
        let cleaned = try Fields.text(text, limit: Self.textBytes)
        guard Set(attemptIDs).count == attemptIDs.count,
              attemptIDs.allSatisfy({ attemptModels[$0] == modelID }) else { throw ArchiveError.invalidEntry }
        return Self(modelID: modelID, attemptIDs: attemptIDs, text: cleaned)
    }
}
