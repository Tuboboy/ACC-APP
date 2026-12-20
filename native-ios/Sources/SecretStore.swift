import Foundation
import Security

/// 会话类小凭据（站点接口令牌、登录 sid）的钥匙串读写。
///
/// 和 `AccKeychain`（登录密码用，带异步缓存 + macOS 兜底）分开：这里走同步调用，
/// 因为它在网络请求构造路径上，不能被 0.8s 的超时等待拖慢。
///
/// 保底策略：钥匙串读不到 / 写不进去时自动回落到原来的 `UserDefaults`，
/// 保证自签、巨魔、换签名重装这些场景下不会因为钥匙串失效而丢登录态。
enum SecretStore {
    private static let service = "cn.acc.tb.secret"
    private static let lock = NSLock()
    private static var memo: [String: String] = [:]

    static func get(_ key: String, legacyDefaultsKey: String? = nil) -> String {
        lock.lock()
        if let v = memo[key] { lock.unlock(); return v }
        lock.unlock()

        var value = rawGet(key)
        if value.isEmpty, let dk = legacyDefaultsKey {
            let old = UserDefaults.standard.string(forKey: dk) ?? ""
            if !old.isEmpty {
                // 迁移：先写钥匙串并回读校验，确实写进去了才删明文副本
                if setRaw(old, key: key), rawGet(key) == old {
                    UserDefaults.standard.removeObject(forKey: dk)
                }
                value = old
            }
        }
        lock.lock(); memo[key] = value; lock.unlock()
        return value
    }

    static func set(_ value: String, key: String, legacyDefaultsKey: String? = nil) {
        lock.lock(); memo[key] = value; lock.unlock()
        if !setRaw(value, key: key), let dk = legacyDefaultsKey {
            // 钥匙串不可用：退回明文存储，行为和旧版本一致
            UserDefaults.standard.set(value, forKey: dk)
        }
    }

    static func remove(_ key: String, legacyDefaultsKey: String? = nil) {
        lock.lock(); memo.removeValue(forKey: key); lock.unlock()
        #if os(macOS)
        UserDefaults.standard.removeObject(forKey: defaultsKey(key))
        #else
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(q as CFDictionary)
        #endif
        if let dk = legacyDefaultsKey { UserDefaults.standard.removeObject(forKey: dk) }
    }

    #if os(macOS)
    /// Mac 上不走钥匙串：每次重新签名都会触发系统授权框，而这里又是在网络请求路径上同步调用，
    /// 会把主线程直接卡死。会话令牌改用本地偏好存储（与原版 UserDefaults 兜底行为一致）。
    private static func defaultsKey(_ key: String) -> String { "acc.secret." + key }
    #endif

    // MARK: 底层

    private static func rawGet(_ key: String) -> String {
        #if os(macOS)
        return UserDefaults.standard.string(forKey: defaultsKey(key)) ?? ""
        #else
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data,
              let s = String(data: d, encoding: .utf8) else { return "" }
        return s
        #endif
    }

    @discardableResult
    private static func setRaw(_ value: String, key: String) -> Bool {
        #if os(macOS)
        if value.isEmpty {
            UserDefaults.standard.removeObject(forKey: defaultsKey(key))
        } else {
            UserDefaults.standard.set(value, forKey: defaultsKey(key))
        }
        return true
        #else
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(q as CFDictionary)
        guard !value.isEmpty else { return true }
        var add = q
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        #endif
    }
}
