# 爱查查（ACC 核查）客户端

面向物资 / 结算核查场景的多端客户端：iOS、macOS、Android 三端原生实现，业务与核查规则以线上站点为准，
站点发版后 App 内即时生效。

> 当前版本：**1.0.0（build 29）**，三端同号同规则，构建号 `2709`。

## 一、平台清单

| 端 | 工程目录 | 技术栈 | Bundle ID / applicationId | 显示名 | 最低系统 | 版本 |
| --- | --- | --- | --- | --- | --- | --- |
| iPhone / iPad | `native-ios/` | SwiftUI + WKWebView | `com.acc.tb` | 爱查查 | iOS 15.0 | 1.0.0 (29) |
| Mac | `native-mac/` | SwiftUI（与 iOS 同一套业务代码） | `com.acc.mac` | 爱查查 | macOS 14.0 | 1.0.0 (29) |
| Android | `android-native/` | Kotlin + Jetpack Compose | `com.acc.tb` | 爱查查 | Android 9.0（minSdk 28，targetSdk 37） | 1.0.0 (29) |

Windows 版不做。

## 二、线路与服务端

启动后并发探测三条线路，第一条可达即进入，界面不暴露线路选择：

| 线路 | 地址 |
| --- | --- |
| 主站 | https://acc.240513.xyz |
| 备用 1（电信 / v4） | https://acc.v4.240513.xyz:6 |
| 备用 2（联通 / v6） | https://acc.v6.240513.xyz:8 |

## 三、目录结构

```
acc-repo/
├── native-ios/          # iOS 原生工程（SwiftUI + WKWebView、报告生成、核查引擎调用）
│   ├── project.yml       # XcodeGen 工程描述
│   ├── version.json      # 发版清单（版本、构建号、产物、大小、SHA-256）
│   ├── Sources/          # 界面、桥接、业务模型
│   └── Resources/        # 图标、启动图、报告模板
├── native-mac/          # macOS 原生工程（复用 native-ios/Sources 大部分业务代码）
├── android-native/      # Android 原生工程（Kotlin + Compose，版本号从 iOS 同步）
├── scripts/             # 三端构建、取号、校验脚本
├── docs/                # 发版说明、接口与规则文档
├── resources/           # 图标原图
└── .github/workflows/   # 云构建工作流（手动触发）
```

## 四、本地构建

```bash
bash scripts/build-ios-local.sh            # iOS：xcodegen → archive → 未签名 ipa / tipa
bash scripts/build-mac-local.sh            # Mac：Release → ad-hoc 签名 → dmg（要新号加 --bump）
bash android-native/scripts/build-apk.sh   # 安卓：同步 iOS 版本号 → Gradle assembleDebug
```

- 版本号唯一入口 `scripts/version.sh`：`show / next / publish / set`，同时写 iOS 与 Mac 的工程配置；
  安卓侧 `android-native/scripts/sync-version.py` 从 `native-mac/project.yml` 取号，三端始终同号。
- 产物命名统一：`ACC-<版本>-build<显示名>-{ios-unsigned.ipa, ios-trollstore.tipa, mac.dmg, android.apk}`。
- 前置工具：iOS / Mac 需 Xcode + XcodeGen；安卓需 JDK 17+、Android SDK（platform 37、build-tools 36/37）、Gradle 9。

## 五、开源范围

本仓库公开的是三端客户端工程、界面与构建脚本；**核查判定规则、报告取数口径等核心算法，以及涉及账号、
内部数据与隐私的实现不入库**（iOS / Mac 侧闭源文件、安卓 `chk/` 与 `rep/` 目录均在 `.gitignore` 中排除），
以编译后的安装包形式提供。单独克隆本仓库不构成可直接编译的完整工程。第三方组件与许可证见
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。

自研代码采用专有许可证：未获书面授权，不得复制、修改、分发或商用。

## 六、发版约定

- 基线版本 `1.0.0`；没发布前出包依次叫 `29-1、29-2…`，正式发布回基号线 `29`。
- Release 标题 `ACC-<版本>（build <基号线>）`，tag 用 `v<版本>-ios.<整数构建号>`，附件含 iOS / Mac / 安卓安装包。
- 发版说明只写新增功能与优化点，对比上一版，不复述实现方式。
