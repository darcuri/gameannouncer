import Foundation
import Security

/// A MyFantasyLeague sign-in: the username, for display, and MFL's `MFL_USER_ID` cookie. The
/// password is never kept.
struct MFLAccount: Equatable {
    let username: String
    let cookie: String
}

/// Keeps the MFL sign-in in the login keychain as one generic password item: the username as
/// its account and the cookie as its secret. Nothing here logs either value.
enum MFLKeychain {
    static let service = "GameAnnouncer.MFL"

    static func load() -> MFLAccount? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let item = result as? [String: Any],
              let username = item[kSecAttrAccount as String] as? String,
              let data = item[kSecValueData as String] as? Data,
              let cookie = String(data: data, encoding: .utf8), !cookie.isEmpty
        else { return nil }
        return MFLAccount(username: username, cookie: cookie)
    }

    /// Replaces any saved sign-in.
    static func save(_ account: MFLAccount) throws {
        delete()
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.username,
            kSecAttrLabel as String: "GameAnnouncer MyFantasyLeague sign-in",
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecValueData as String: Data(account.cookie.utf8),
        ]
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        SecItemDelete(query as CFDictionary)
    }

    struct KeychainError: Error, CustomStringConvertible {
        let status: OSStatus
        var description: String {
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
            return "Couldn't save the sign-in to the keychain: \(message)"
        }
    }
}
