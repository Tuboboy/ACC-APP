# 爱查查（ACC 核查）客户端

面向物资 / 结算核查场景的多端客户端：iPhone / iPad、macOS、Android 三端原生实现，业务与核查规则以线上站点为准，
站点发版后 App 内即时生效。

- 当前版本：**1.0.0（build 29）**，构建号 `2709`，三端同号同规则
- 下载页：<https://acc.240513.xyz/app>（扫码直达，自动选线路）
- 发版记录：<https://github.com/Tuboboy/ACC-APP/releases>

## 一、平台清单

| 端 | 工程目录 | 技术栈 | 标识 | 显示名 | 最低系统 | 版本 |
| --- | --- | --- | --- | --- | --- | --- |
| iPhone / iPad（自签） | `native-ios/` | SwiftUI + WKWebView | `com.acc.tb` | 爱查查 | iOS 15.0 | 1.0.0 (29) |
| iPhone / iPad（巨魔） | `native-ios/` | 同上，带 App Group 权限 | `com.acc.tb` | 爱查查 | 受 TrollStore 支持的系统版本 | 1.0.0 (29) |
| macOS | `native-mac/` | SwiftUI（与 iOS 同一套业务代码） | `com.acc.tb` | 爱查查 | macOS 14.0 | 1.0.0 (29) |
| Android | `native-android/` | Kotlin + Jetpack Compose | `com.acc.tb` | 爱查查 | Android 9.0（minSdk 28 / targetSdk 37） | 1.0.0 (29) |
| 网页端 | — | 站点前端（无需安装） | — | ACC 核查 | 现代浏览器 | 站点 `1.9.282` |

三端应用标识统一为 `com.acc.tb`；iOS 分享扩展使用 `com.acc.tb.share` 与 App Group `group.com.acc.tb`。
安卓安装包是 R8 代码压缩 + 资源收缩后的 release 变体，与历史包使用同一把调试证书签名，可直接覆盖升级。

## 二、当前版本产物

build 29（tag `v1.0.0-ios.2709`）的四份安装包均已发布在 Release 附件里：

| 产物 | 大小 | SHA-256 |
| --- | --- | --- |
| `ACC-1.0.0-build29-ios-unsigned.ipa` | 5.9 MB | `b3824382c213da6e45511af5e2f5edea950cd30d8482473cd14b50c4a9e346fa` |
| `ACC-1.0.0-build29-ios-trollstore.tipa` | 5.9 MB | `4a28a5af36c841ba8374f721eda671bd9fff2c6ccf540bce28ee58886410c6ea` |
| `ACC-1.0.0-build29-mac.dmg` | 6.2 MB | `a48e86d49c9d3bcc21fae72da5f8e7c357c6d5505c9b04cfaf0346a042b73516` |
| `ACC-1.0.0-build29-android.apk` | 5.3 MB | `4b6d0179244d352197aafb6667939d1a2e080ac91de5710a1e29bb7ff5382c72` |

发版清单同时以 `native-ios/version.json` 提供（版本、构建号、产物大小与校验值），App 内「检查更新」读这份数据。

## 三、安装

- **iOS 自签 ipa**：用爱思助手 / AltStore / SideStore / Sideloadly 重签后安装；自签证书必须勾选 App Group
  `group.com.acc.tb`，免费证书通常 7 天到期需续签。教程：<https://acc.240513.xyz/sign.html>
- **iOS tipa**：用 TrollStore 直接安装，需系统版本在支持范围内。教程：<https://acc.240513.xyz/trollstore.html>
- **macOS dmg**：打开后把「爱查查」拖进「应用程序」。首次打开若被系统拦下，右键 → 打开，或执行
  `xattr -cr /Applications/爱查查.app`。Bundle ID 已统一为 `com.acc.tb`，从旧 `com.acc.mac` 版本升级时
  请先删掉「应用程序」里的旧 App，再拖入新包，否则两份会并存。
- **Android apk**：Android 9 及以上直接安装，首次安装需允许「安装未知应用」；与旧版本签名一致，可覆盖升级。
- **网页端**：浏览器直接访问站点，功能与 App 内一致，不需要安装。

## 四、已发布版本

| build | tag | 日期 | 覆盖端 | 主要内容 |
| --- | --- | --- | --- | --- |
| 29 | `v1.0.0-ios.2709` | 2026-12-26 | iOS · macOS · Android | 安卓首个公开版；文件管理五个分类一屏排开；记住密码三端同规则；App 内更新；报告正文按网页版模板生成 Word；Mac Bundle ID 统一为 `com.acc.tb` |
| 28 | `v1.0.0-ios.2704` | 2026-12-23 | iOS · macOS | macOS 原生版首个公开版；核查判定统一走服务端，结论与网页版一致；报告正文与附件页按网页版式重写 |
| 27 | `v1.0.0-ios.2700` | 2026-12-21 | iOS | 支持 iOS 15，启动不再闪屏 |
| 26 | `v1.0.0-ios.34` | 2026-12-20 | iOS | iPad 专项适配、滚动流畅度优化 |
| 25 | `v1.0.0-ios.29` | 2026-12-20 | iOS | 底栏按 iOS 16–25 重做、iOS 26 滑动更顺；一键生成报告；版本号统一 |
| 24 | `v1.0.0-ios.24` | 2026-12-20 | iOS | 附表核查原生化、报告核对、文件管理、参数修改；登录凭据迁入钥匙串 |
| 23 | `v1.0.0-ios.23` | 2026-12-19 | iOS | 修复上一版遗留问题 |
| 22 | `v1.0.0-ios.22` | 2026-12-19 | iOS | 安装权限提示；自签证书须勾选 App Group |
| 21 | `v1.0.0-ios.21` | 2026-12-19 | iOS | 安装权限与自签说明完善 |
| 20 | `v1.0.0-ios.20` | 2026-12-19 | iOS | 结算复核申请表、建设工程造价确认表导出 |
| 19 | `v1.0.0-ios.19` | 2026-12-19 | iOS | 首个公开版本：原生 SwiftUI 外壳 + WKWebView 承载线上站点 |

## 五、线路与服务端

启动后并发探测三条线路，第一条可达即进入，界面不暴露线路选择：

| 线路 | 地址 |
| --- | --- |
| 主站 | https://acc.240513.xyz |
| 备用 1（电信 / v4） | https://acc.v4.240513.xyz:6 |
| 备用 2（联通 / v6） | https://acc.v6.240513.xyz:8 |

## 六、目录结构

```
acc-repo/
├── native-ios/          # iOS 原生工程（SwiftUI + WKWebView、报告生成、核查引擎调用）
│   ├── project.yml       # XcodeGen 工程描述
│   ├── version.json      # 发版清单（版本、构建号、产物、大小、SHA-256）
│   ├── Sources/          # 界面、桥接、业务模型
│   └── Resources/        # 图标、启动图、报告模板
├── native-mac/          # macOS 原生工程（复用 native-ios/Sources 大部分业务代码）
├── native-android/      # Android 原生工程（Kotlin + Compose，版本号从 iOS 同步）
├── scripts/             # 三端构建、取号、同步与校验脚本
├── docs/                # 发版说明、接口与规则文档
├── resources/           # 图标原图
└── .github/workflows/   # 云构建工作流（手动触发）
```

## 七、本地构建

```bash
bash scripts/build-ios-local.sh            # iOS：xcodegen → archive → 未签名 ipa / tipa
bash scripts/build-mac-local.sh            # Mac：Release → ad-hoc 签名 → dmg（要新号加 --bump）
bash native-android/scripts/build-apk.sh   # 安卓：同步 iOS 版本号 → Gradle assembleDebug
```

- 版本号唯一入口 `scripts/version.sh`：`show / next / publish / set`，同时写 iOS 与 Mac 的工程配置；
  安卓侧 `native-android/scripts/sync-version.py` 从 `native-mac/project.yml` 取号，三端始终同号。
- 产物命名统一：`ACC-<版本>-build<显示名>-{ios-unsigned.ipa, ios-trollstore.tipa, mac.dmg, android.apk}`。
- 安卓压缩包：`assembleRelease -PaccMinify=true` 开 R8 + 资源收缩（当前正式包即此变体，约 5.3 MB）。
- 前置工具：iOS / Mac 需 Xcode + XcodeGen；安卓需 JDK 17+、Android SDK（platform 37、build-tools 36/37）、Gradle 9。

## 八、开源范围

本仓库公开的是三端客户端工程、界面与构建脚本；**核查判定规则、报告取数口径等核心算法，以及涉及账号、
内部数据与隐私的实现不入库**（iOS / Mac 侧闭源文件、安卓 `chk/` 与 `rep/` 目录均在 `.gitignore` 中排除），
以编译后的安装包形式提供。单独克隆本仓库不构成可直接编译的完整工程。第三方组件与许可证见
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。

自研代码采用专有许可证：未获书面授权，不得复制、修改、分发或商用。

## 九、发版约定

- 基线版本 `1.0.0`；没发布前出包依次叫 `29-1、29-2…`，正式发布回基号线 `29`。
- Release 标题 `ACC-<版本>（build <基号线>）`，tag 用 `v<版本>-ios.<整数构建号>`，附件按端提供
  iOS 未签名 ipa、iOS tipa、macOS dmg、Android apk。
- 发版说明只写新增功能与优化点，对比上一版，不复述实现方式。
