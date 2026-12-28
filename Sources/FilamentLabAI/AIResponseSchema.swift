// Adapted from Dream Atlas v0.23.0 under Apache-2.0. See NOTICE.

indirect enum AIResponseSchema: Encodable, Sendable {
    case string
    case choices([String])
    case array(AIResponseSchema, maximum: Int? = nil)
    case object([String: AIResponseSchema])

    static func article(sourceIDs: [String]) -> Self {
        var paragraph: [String: Self] = ["text": .string]
        if !sourceIDs.isEmpty { paragraph["sources"] = .array(.choices(sourceIDs)) }
        return .object(["title": .string, "paragraphs": .array(.object(paragraph))])
    }

    static func correction(ids: [String]) -> Self {
        .object(["fragments": .array(.object(["id": .choices(ids), "text": .string]))])
    }

    private enum CodingKeys: String, CodingKey {
        case type, items, properties, required, additionalProperties, maxItems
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
        case let .array(items, maximum):
            try fields.encode("array", forKey: .type)
            try fields.encode(items, forKey: .items)
            try fields.encodeIfPresent(maximum, forKey: .maxItems)
        case let .object(properties):
            try fields.encode("object", forKey: .type)
            try fields.encode(properties, forKey: .properties)
            try fields.encode(properties.keys.sorted(), forKey: .required)
            try fields.encode(false, forKey: .additionalProperties)
        }
    }
}
