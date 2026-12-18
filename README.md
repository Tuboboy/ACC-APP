# 爱查查（ACC 核查）客户端

面向物资 / 结算核查场景的多端客户端：原生外壳承载线上站点业务，启动时对多条线路并发竞速选路，
核查规则、数据与导出以站点为准；站点发版后 App 内即时生效，无需重新打包。

> 当前基线版本：**1.0.0 beta**（各端 Marketing Version / versionName = `1.0.0`，build / versionCode = `1`）。
> 版本号自 `1.0.0` 起，后续按单一位递进（build 号 1、2、3……）。

## 一、平台清单

| 端 | 工程目录 | 技术栈 | Bundle ID / applicationId | 显示名 | 最低系统 | 版本 |
| --- | --- | --- | --- | --- | --- | --- |
| iPhone / iPad | `native-ios/` | SwiftUI + WKWebView（原生，无 Capacitor） | `com.acc.tb` | 爱查查 | iOS 16.0 | 1.0.0 (1) |
| Mac | `native-mac/` | SwiftUI + WKWebView（原生） | `com.acc.mac` | 爱查查 | macOS 13.0 | 1.0.0 (1) |
| Android | `android/` | Capacitor 9 壳 + WebView | `cn.acc.aisj` | ACC核查 | Android 7.0（minSdk 24，compileSdk 37） | 1.0.0-beta |
| Windows | `desktop-electron/` | Electron 壳 + Chromium WebView | `com.acc.desktop` | ACC核查 | Windows 10/11（x64） | 1.0.0-beta |

- `ios/` 为早期 Capacitor iOS 壳工程，仅作历史保留；当前 iOS 线上以 `native-ios/` 为准。
- `www/index.html` 是线上站点不可达时的本地兜底启动选路页。

## 二、线路与服务端

启动后并发探测以下三条线路，第一条可达即进入，不通再切换；UI 不暴露线路选择：

| 线路 | 地址 |
| --- | --- |
| 主站 | https://acc.240513.xyz |
| 备用 1（电信 / v4） | https://acc.v4.240513.xyz:6 |
| 备用 2（联通 / v6） | https://acc.v6.240513.xyz:8 |

登录、数据、接口与网页端保持一致；服务端版本、连接诊断与网络标识在「设置 / 关于」中查看。

## 三、目录结构

```
acc-repo/
├── native-ios/            # iOS 原生壳（SwiftUI + WKWebView）
│   ├── project.yml        # XcodeGen 工程描述（本机与 CI 共用）
│   ├── version.json       # 发版信息（版本、构建号、产物、校验值）
│   ├── Sources/            # 原生界面、WebView、JS 桥接、业务逻辑与报告生成
│   └── Resources/          # 图标、启动图等资源
├── native-mac/            # macOS 原生壳（复用 iOS 业务引擎与模型）
│   ├── project.yml
│   ├── Sources/
│   └── Resources/
├── android/               # Android Capacitor 9 壳工程
├── ios/                   # 早期 Capacitor iOS 壳（历史保留）
├── www/                   # 本地兜底启动选路页
├── resources/             # 图标原图
├── scripts/               # 各端一键构建、仓库同步、产物校验、启动页测试
├── .github/workflows/      # 云构建工作流（iOS 原生 / iOS 壳 / macOS / Android）
├── package.json / package-lock.json   # Capacitor 壳依赖与版本锁定
└── THIRD_PARTY_NOTICES.md # 第三方开源组件来源与许可证归属
```

## 四、本地构建

### iOS（需 macOS + Xcode + XcodeGen）

```bash
bash scripts/build-ios-local.sh            # 不签名出包，产物在 build/
bash scripts/build-ios-local.sh 1.0.0 1    # 临时指定版本号与 build 号
```

流程：`xcodegen generate` → `xcodebuild archive`（`CODE_SIGNING_ALLOWED=NO`）→ 打 `Payload/` 成 zip →
校验 zip 完整性、Info.plist 显示名 / Bundle ID / 版本，并输出大小与 SHA-256。
未签名 ipa 需经 AltStore / Sideloadly / LCSign 等自签后安装到真机。

### Mac（需 macOS + Xcode + XcodeGen）

```bash
bash scripts/build-mac-local.sh            # Release 编译 → ad-hoc 签名 → 打 dmg
```

### Android（需 JDK 21 + Android SDK + Node 24+，Gradle 可由 wrapper 提供）

```bash
# Windows 入口
scripts\build-apk.cmd
# 或 PowerShell
pwsh -File scripts\build-apk.ps1
# macOS / Linux
bash scripts/build-apk.sh
```

产物为 debug 包（自带调试签名，可直接安装）；出正式包需配置 release keystore 与签名。

### 前置条件速查

| 端 | 必需工具 |
| --- | --- |
| iOS / Mac | Xcode（含对应平台 SDK）、XcodeGen；本机无证书时按不签名 / ad-hoc 出包 |
| Android | JDK 21、Android SDK（platform 37、build-tools 36/37）、Node 24+、Gradle 9 |

## 五、云构建

`.github/workflows/` 下保留以下工作流，便于在无本地工具链时由 Runner 出包：

| 工作流 | Runner | 产物 |
| --- | --- | --- |
| `ios-native.yml` | macos-15 | 未签名 iOS 原生 ipa（artifact） |
| `ios-ipa.yml` | macos-15 | 早期 Capacitor iOS 壳 ipa（历史保留） |
| `macos.yml` | macos-15 | macOS app（zip / dmg） |
| `android-apk.yml` | ubuntu-latest | debug APK（artifact） |

本地与云端共用同一套 `project.yml` / Gradle 配置与 `scripts/` 构建脚本；编译产物与中间产物不入库。

## 六、代码开源范围与许可证

### 自有代码（专有，All Rights Reserved）

App 的原生界面、WebView / JS 桥接、壳工程、构建脚本与业务规则、报告生成逻辑，
版权归作者（TB）所有，**全部权利保留**。

- **公开仓库**仅分发壳工程、桥接、构建脚本与配置；附表核查、报告核对、规则引擎、
  报告 / 清单生成、管理员与登录等业务逻辑源码**不随公开仓库开放**，已移出跟踪并从历史中清除。
- 业务源码由作者在私有侧保留；公开壳骨架需与私有业务源码在本地合并后才能完整打包，
  单独克隆公开仓库不构成可独立编译的工程。
- 业务逻辑以编译后的安装包形式发布，源码不公开。

### 第三方开源组件

本项目使用的第三方开源组件、来源与许可证见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。
这些组件均按其原始许可协议使用，未修改协议文本；系统框架（SwiftUI、WebKit、QuickLook 等）随 Apple SDK 提供，
遵循 Apple SDK 协议，不另行列出。

### 许可证要点

- 自研客户端代码采用专有许可证：未获书面授权，不得复制、修改、分发或商用。
- 第三方组件保留各自版权与许可证；分发安装包时须随附归属声明。
- 现有第三方依赖均为 MIT / Apache-2.0 / ISC / 0BSD 类宽松许可证，无 GPL / AGPL 的 copyleft 传染要求。

## 七、版本号约定

- 基线版本：`1.0.0 beta`（Marketing Version `1.0.0`，build / versionCode `1`）。
- 后续更新按单一位递进：build / versionCode 依次为 `2、3、4……`；需要独立的次版本 / 修订号时，
  在发版说明中单独标注，不再沿用历史的多段长版本号。
- 发版信息以各端工程配置与 `native-ios/version.json` 为准；产物文件名、校验值在发布时回填。
