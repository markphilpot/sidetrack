import Foundation
import Security

struct KeychainHelper {
    let service: String

    init(service: String = "com.daedafusion.Sidetrack") {
        self.service = service
    }

    @discardableResult
    func setString(_ value: String, key: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        var query = baseQuery(key: key)
        let status: OSStatus
        if SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess {
            status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        } else {
            query[kSecValueData as String] = data
            status = SecItemAdd(query as CFDictionary, nil)
        }
        return status == errSecSuccess
    }

    func getString(key: String) -> String? {
        var query = baseQuery(key: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    func deleteString(key: String) -> Bool {
        return SecItemDelete(baseQuery(key: key) as CFDictionary) == errSecSuccess
    }

    @discardableResult
    func setInt(_ value: Int, key: String) -> Bool {
        var int = value
        let data = Data(bytes: &int, count: MemoryLayout<Int>.size)
        var query = baseQuery(key: key)
        let status: OSStatus
        if SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess {
            status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        } else {
            query[kSecValueData as String] = data
            status = SecItemAdd(query as CFDictionary, nil)
        }
        return status == errSecSuccess
    }

    func getInt(key: String) -> Int? {
        var query = baseQuery(key: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              data.count == MemoryLayout<Int>.size else { return nil }
        return data.withUnsafeBytes { $0.load(as: Int.self) }
    }

    @discardableResult
    func deleteInt(key: String) -> Bool {
        return SecItemDelete(baseQuery(key: key) as CFDictionary) == errSecSuccess
    }

    private func baseQuery(key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }
}
