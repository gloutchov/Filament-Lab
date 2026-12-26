import Foundation
import Security
import FilamentLabAI

enum ArticleAICredentials {
    enum Failure: Error { case keychain }

    private static func query(_ provider: DraftProvider) -> [String: Any] {
        let bundleID = Bundle.main.bundleIdentifier ?? "it.glaucosilvestri.filamentlab.development"
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: bundleID + ".editorial-ai",
            kSecAttrAccount as String: provider.rawValue,
            kSecAttrSynchronizable as String: false
        ]
    }

    static func exists(_ provider: DraftProvider) -> Bool {
        SecItemCopyMatching(query(provider) as CFDictionary, nil) == errSecSuccess
    }

    static func key(_ provider: DraftProvider) throws -> String? {
        var request = query(provider)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = item as? Data,
              let value = String(data: bytes, encoding: .utf8) else { throw Failure.keychain }
        return value
    }

    static func save(_ raw: String, for provider: DraftProvider) throws {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...2_048).contains(key.utf8.count),
              key.utf8.allSatisfy({ (33...126).contains($0) }) else { throw Failure.keychain }
        let base = query(provider)
        let fields = [kSecValueData as String: Data(key.utf8)]
        let updated = SecItemUpdate(base as CFDictionary, fields as CFDictionary)
        if updated == errSecItemNotFound {
            let item = base.merging(fields) { _, value in value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Failure.keychain }
        } else if updated != errSecSuccess { throw Failure.keychain }
    }

    static func forget(_ provider: DraftProvider) throws {
        let status = SecItemDelete(query(provider) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.keychain }
    }
}
