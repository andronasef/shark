#if Sparkle
import Foundation
import Security

/// Where remembered secrets live. The broker only needs these three.
protocol SecretStoring: Sendable {
    func secret(account: String) -> String?
    func save(_ secret: String, account: String) throws
    func delete(account: String)
}

struct KeychainError: Error, Equatable { let status: OSStatus }

/// Generic-password items in the login Keychain. Secrets are never logged.
struct KeychainStore: SecretStoring {
    static let shared = KeychainStore()
    /// Tests pass their own service name so they never touch the real items.
    var service = "Shark SFTP"

    private func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    func secret(account: String) -> String? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Updates the item when it exists, adds it otherwise.
    func save(_ secret: String, account: String) throws {
        let data = Data(secret.utf8)
        var status = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(account)
            item[kSecValueData as String] = data
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete(account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }

    /// Every account of this service, for forgetting one server's passphrases.
    func accounts() -> [String] {
        var request: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                      kSecReturnAttributes as String: true, kSecMatchLimit as String: kSecMatchLimitAll]
        request[kSecReturnData as String] = false
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return [] }
        return items.compactMap { $0[kSecAttrAccount as String] as? String }
    }

    /// Remove from Servers: the password and every key passphrase typed for this server.
    func deleteAll(for server: SFTPServer) {
        let label = server.askpassLabel
        delete(account: AskpassAccount.password(server: label))
        for account in accounts() where account.hasPrefix("passphrase:") && account.hasSuffix("@" + label) {
            delete(account: account)
        }
    }
}
#endif
