import Foundation
import LocalAuthentication
import Security

/// Thin wrapper over the login keychain for the app's secrets (local API
/// token, assistant API key). Secrets never touch UserDefaults or the
/// workspace state file, and export/import deliberately omits them.
enum KeychainStore {
    static let service = "com.jupiterjvck.iterminal"
    static let apiSharedAccount = "local-api-token"

    static func apiClientAccount(_ id: UUID) -> String { "local-api-client." + id.uuidString }

    private static let interactionLock = NSLock()

    /// These are login Keychain items. The legacy Keychain can still prompt
    /// for an item's access controls even with kSecUseAuthenticationUIFail.
    private static func perform(
        allowInteraction: Bool, _ operation: () -> OSStatus
    ) -> OSStatus {
        interactionLock.lock()
        defer { interactionLock.unlock() }
        if allowInteraction { return operation() }

        var previous: DarwinBoolean = false
        let readStatus = SecKeychainGetUserInteractionAllowed(&previous)
        guard readStatus == errSecSuccess else { return readStatus }
        let setStatus = SecKeychainSetUserInteractionAllowed(false)
        guard setStatus == errSecSuccess else { return setStatus }
        defer { _ = SecKeychainSetUserInteractionAllowed(previous.boolValue) }
        return operation()
    }

    private static func query(_ attributes: [String: Any], allowInteraction: Bool) -> CFDictionary {
        if allowInteraction { return attributes as CFDictionary }
        var attributes = attributes
        let context = LAContext()
        context.interactionNotAllowed = true
        attributes[kSecUseAuthenticationContext as String] = context
        return attributes as CFDictionary
    }

    @discardableResult
    static func set(_ value: String, for account: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        // Update in place when the item already exists, otherwise insert.
        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = perform(allowInteraction: true) {
            SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }
        if updateStatus == errSecSuccess { return true }

        guard updateStatus == errSecItemNotFound else {
            NSLog("Keychain update failed: \(updateStatus)")
            return false
        }

        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = perform(allowInteraction: true) { SecItemAdd(insert as CFDictionary, nil) }
        if addStatus != errSecSuccess {
            NSLog("Keychain insert failed: \(addStatus)")
            return false
        }
        return true
    }

    static func get(_ account: String, allowInteraction: Bool = true) -> String? {
        read(account, allowInteraction: allowInteraction).value
    }

    static func read(_ account: String, allowInteraction: Bool) -> (status: OSStatus, value: String?) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = perform(allowInteraction: allowInteraction) {
            SecItemCopyMatching(Self.query(query, allowInteraction: allowInteraction), &item)
        }
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return (status, nil) }
        return (status, value)
    }

    @discardableResult
    static func delete(_ account: String, allowInteraction: Bool = true) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = perform(allowInteraction: allowInteraction) { SecItemDelete(Self.query(query, allowInteraction: allowInteraction)) }
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
