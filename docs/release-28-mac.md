# 发布记录：ACC 1.0.0（build 28）+ Mac 首个公开版（build 36）

- 发布页：<https://github.com/Tuboboy/ACC-APP/releases/tag/v1.0.0-ios.2704>
- tag：`v1.0.0-ios.2704`（iOS 整数构建号 2704，包内显示名 `28-3`）
- 发布标题：`ACC-1.0.0（build 28）`
- 构建时间：2026-12-23

## 产物

| 端 | 附件 | 大小 | SHA-256 |
| --- | --- | --- | --- |
| iOS（未签名 ipa） | `ACC-1.0.0-build28-ios-unsigned.ipa` | 6,151,408 | `b92074cde6adc7d0991e2a2d02f435c201a2ea9b0d218772a5dfbde8daea2666` |
| iOS（巨魔 tipa） | `ACC-1.0.0-build28-ios-trollstore.tipa` | 6,186,005 | `06d0613ec1b10646bfce423219eb0bb0fdb98e01d379551a6e170cb6c5c7366a` |
| macOS | `ACC-Mac-1.0.0-build36.dmg` | 6,496,849 | `b4be38d3b79b0d6a2690d29914b94fa850e79bfb596581b49225d435375775a7` |

## iOS 侧更新（27 → 28）

- 核查判定改走服务端 `/api/check/sheet`：App 只导入与展示，结论与网页版一致，服务端改规则不用重装。
- 报告正文按网页版式重写（仿宋 14pt、行距 28pt、封面表格、页脚页码）；报告数据走 `/api/rep`；配套文件新增「废旧物资回收估算表」。
- 对齐网页 v1.9.232：节日全站开关、报告进度条、配套文件分组。
- 附件页表格改网页样式（`#666` 细框、`EDEDED` 表头、跨页重复表头）。
- 源码审计：清掉 620 行死代码；本地文件加密密钥改用系统 CSPRNG；16 处报错文案统一。

## Mac 首个公开版（build 36）

与 iOS 同一套业务代码，Mac 侧只多壳层：

- 登录小窗（像微信），登录成功后展开主窗口；点关闭只收起，程序继续后台运行。
- 侧栏与主界面共用一张 `ACCBackground`，窗顶自绘（红绿灯 + 刷新）且透明，没有系统标题栏分割线。
- 二级弹层不画右上角 ×，只用 `Esc` 与点弹层外暗色区两种关闭方式；弹层统一隐藏系统标题栏文字。
- 文件选择按 Mac 习惯：报告正文直接弹 `NSOpenPanel`；报告附表/附表核查走 App 内卡片式列表（也可「从「文件」App 选择」）。
- 列表型弹层统一走 `MacPickSheet`（宽 700、高 460–560），`MacSheetKit.ensureUsableSize` 兜底防塌。
- 设置里换 App 图标时，同一张图会写回 `.app` 的自定义图标，启动图标与运行图标一致。
- 系统文件面板、`另存为` 面板语言跟随系统中文。

## 出包命令（可复现）

```bash
# iOS（自动取号，产出未签名 ipa 与 trollstore tipa）
bash scripts/build-ios-local.sh

# macOS（Release → ad-hoc 签名 → dmg）
bash scripts/build-mac-local.sh

# 标记发布并生成发布用文件名（ACC-1.0.0-build28-ios-*.ipa/.tipa）
bash scripts/version.sh publish
```

## 已知限制

- 两端产物均未签名 / 未公证：iOS 需自签或巨魔安装，macOS 首次打开需右键 → 打开或 `xattr -cr /Applications/爱查查.app`。
- 自签 iOS 包必须使用带 App Group `group.com.acc.tb` 的证书，否则分享扩展不可用。
