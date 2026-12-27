import Foundation
import Security

struct LocalCredential {
    enum Failure: Error { case keychain }
    enum Presence: Equatable { case present, missing, unavailable }

    let service: String
    let account: String

    private var query: [String: Any] {
        let bundleID = Bundle.main.bundleIdentifier ?? "it.glaucosilvestri.filamentlab.development"
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: bundleID + "." + service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false
        ]
    }

    var exists: Bool { presence == .present }

    var presence: Presence {
        switch SecItemCopyMatching(query as CFDictionary, nil) {
        case errSecSuccess: .present
        case errSecItemNotFound: .missing
        default: .unavailable
        }
    }

    func value() throws -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = item as? Data,
              let value = String(data: bytes, encoding: .utf8) else { throw Failure.keychain }
        return value
    }

    func save(_ raw: String) throws {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...2048).contains(key.utf8.count),
              key.utf8.allSatisfy({ (33...126).contains($0) }) else { throw Failure.keychain }
        let base = query
        let fields = [kSecValueData as String: Data(key.utf8)]
        let updated = SecItemUpdate(base as CFDictionary, fields as CFDictionary)
        if updated == errSecItemNotFound {
            let item = base.merging(fields) { _, value in value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Failure.keychain }
        } else if updated != errSecSuccess { throw Failure.keychain }
    }

    func forget() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain }
    }
}
