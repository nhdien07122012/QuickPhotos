import Foundation
import Security

enum KeychainTokenError: LocalizedError {
    case saveFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let status):
            return "Không thể lưu khóa API vào Keychain (mã \(status))."
        }
    }
}

/// Lưu khóa API Google Gemini an toàn trong Keychain (chỉ trên thiết bị này).
struct KeychainTokenStore: Sendable {
    static let shared = KeychainTokenStore()

    static let defaultService = "com.nhdien.quickphotos.gemini"
    static let defaultAccount = "api_key"

    let service: String
    let account: String

    init(service: String = KeychainTokenStore.defaultService, account: String = KeychainTokenStore.defaultAccount) {
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    func saveToken(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else { return }

        SecItemDelete(baseQuery as CFDictionary)

        var attributes = baseQuery
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainTokenError.saveFailed(status)
        }
    }

    func loadToken() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty else {
            return nil
        }
        return token
    }

    func deleteToken() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    static func isPlausibleToken(_ token: String) -> Bool {
        token.trimmingCharacters(in: .whitespacesAndNewlines).count >= 8
    }

    static func maskToken(_ token: String) -> String {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.count >= 10 {
            let prefix = trimmed.prefix(4)
            let suffix = trimmed.suffix(4)
            return "\(prefix)****\(suffix)"
        }
        if trimmed.count >= 8 {
            let prefix = trimmed.prefix(3)
            let suffix = trimmed.suffix(4)
            return "\(prefix)****\(suffix)"
        }
        return "****"
    }
}
