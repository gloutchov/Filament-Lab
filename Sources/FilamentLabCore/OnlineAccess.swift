package enum OnlineAccessError: Error, Equatable, Sendable {
    case disabled
}

package struct OnlineAccess: Sendable {
    private let isAllowed: @Sendable () -> Bool

    package init(_ isAllowed: @escaping @Sendable () -> Bool) {
        self.isAllowed = isAllowed
    }

    package static let disabled = Self { false }

    package func check() throws {
        guard isAllowed() else { throw OnlineAccessError.disabled }
    }
}
