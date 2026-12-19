import SwiftUI

// MARK: - 模块权限未开通时的整页占位
//
// 与网页版口径一致：没开通的模块不隐藏入口，而是整块置灰/挡住并提示「请联系管理员开通」，
// 管理员在「设置 · 全局设置 · 用户管理」里勾「附表核查 / 报告核对 / 生成报告 / 生成配套附表」。

struct ModuleLockedView: View {
    let module: String
    var hint: String = "如需使用，请联系管理员在「用户管理」里为这个账号开通权限。"

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.tertiary)
                Text("当前账号未开通「" + module + "」权限")
                    .font(.system(size: 16, weight: .medium))
                Text(hint)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
        }
        .contentShape(Rectangle())
    }
}
