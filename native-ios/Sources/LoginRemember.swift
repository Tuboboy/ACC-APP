import Foundation

/// 「记住密码」的唯一真源。
///
/// 登录页勾选状态落在这里，AppModel 保存 / 清理凭据时按它决定：
/// - 勾选：登录成功后把密码存进钥匙串，重开 App 静默重登（本机长期保持登录）；
/// - 未勾选：登录成功后不存密码，顺手清掉此前存的，每次打开都要手动登录；
/// - 主动退出登录：只关掉免登录，已勾选保存的账号密码保留，回登录页直接回填、点一下就能登。
///
/// 默认不勾（与安卓端 Prefs.remember 口径一致）。老版本没有这个键（当时默认勾选且总是保存），
/// 登录页首次出现时会按「钥匙串里已有密码」迁移成勾选，避免把老用户的长期登录悄悄降级。
enum LoginRemember {
    static let key = "acc.remember"

    /// 是否勾选「记住密码」；没有记录时默认不勾
    static var isOn: Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? false
    }

    /// 本地是否已存过密码（用来判断要不要迁移成勾选状态）
    static var hasSavedPwd: Bool {
        !(UserDefaults.standard.string(forKey: "acc.rememberAccount") ?? "").isEmpty
            && !AccKeychain.get("pwd").isEmpty
    }

    /// 写入勾选状态；取消勾选时顺手把已存的密码清掉（不记密码就不留）
    static func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: key)
        if !on {
            AccKeychain.remove("pwd")
            UserDefaults.standard.removeObject(forKey: "acc.rememberAccount")
            UserDefaults.standard.set(false, forKey: "acc.autologin")
        }
    }
}
