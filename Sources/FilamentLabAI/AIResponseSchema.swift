// Adapted from Dream Atlas v0.23.0 under Apache-2.0. See NOTICE.

indirect enum AIResponseSchema: Encodable, Sendable {
    case string
    case choices([String])
    case array(AIResponseSchema)
    case emptyArray
    case object([String: AIResponseSchema])
    case oneOf([AIResponseSchema])

    static func article(photoIDs: [String], sourceIDs: [String]) -> Self {
        let paragraph = Self.object([
            "kind": .choices(["paragraph"]),
            "text": .string,
            "photo": .choices([""]),
            "sources": sourceIDs.isEmpty ? .emptyArray : .array(.choices(sourceIDs))
        ])
        let photo = Self.object([
            "kind": .choices(["photo"]),
            "text": .choices([""]),
            "photo": .choices(photoIDs),
            "sources": .emptyArray
        ])
        let blocks = photoIDs.isEmpty ? paragraph : .oneOf([paragraph, photo])
        return .object(["title": .string, "blocks": .array(blocks)])
    }

    private enum CodingKeys: String, CodingKey {
        case type, items, properties, required, additionalProperties, maxItems, oneOf
        case enumeration = "enum"
    }

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .string:
            try fields.encode("string", forKey: .type)
        case let .choices(values):
            try fields.encode("string", forKey: .type)
            try fields.encode(values, forKey: .enumeration)
        case .emptyArray:
            try fields.encode("array", forKey: .type)
            try fields.encode(Self.string, forKey: .items)
            try fields.encode(0, forKey: .maxItems)
        case let .array(items):
            try fields.encode("array", forKey: .type)
            try fields.encode(items, forKey: .items)
        case let .oneOf(schemas):
            try fields.encode(schemas, forKey: .oneOf)
        case let .object(properties):
            try fields.encode("object", forKey: .type)
            try fields.encode(properties, forKey: .properties)
            try fields.encode(properties.keys.sorted(), forKey: .required)
            try fields.encode(false, forKey: .additionalProperties)
        }
    }
}
