import SwiftUI

@main
struct MemosTVApp: App {
    @State private var isConfigured = AppConfig.isConfigured

    var body: some Scene {
        WindowGroup {
            if isConfigured {
                NotesView()
            } else {
                SettingsView(onSave: { isConfigured = true })
            }
        }
    }
}

// MARK: - Configuration

enum AppConfig {
    private static let serverKey = "memos.serverURL"
    private static let tokenService = "com.ozan.memostv.token"

    /// Server address is not secret, so it lives in UserDefaults.
    static var serverURL: String? {
        get { UserDefaults.standard.string(forKey: serverKey) }
        set { UserDefaults.standard.set(newValue, forKey: serverKey) }
    }

    /// The access token is a credential, so it lives in the Keychain.
    static var token: String? {
        get { Keychain.read(service: tokenService) }
        set {
            if let newValue {
                Keychain.write(newValue, service: tokenService)
            } else {
                Keychain.delete(service: tokenService)
            }
        }
    }

    static var isConfigured: Bool {
        serverURL != nil && token != nil
    }
}

// MARK: - Keychain

enum Keychain {
    static func write(_ value: String, service: String) {
        delete(service: service)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecValueData as String: Data(value.utf8)
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func read(service: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(service: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)
    }
}
