# 爱查查（ACC 核查）客户端

面向物资 / 结算核查场景的多端客户端：原生外壳承载线上站点业务，启动时对多条线路并发竞速选路，
核查规则、数据与导出以站点为准；站点发版后 App 内即时生效，无需重新打包。

> 当前基线版本：**1.0.0 beta**（各端 Marketing Version / versionName = `1.0.0`，build / versionCode = `1`）。
> 版本号自 `1.0.0` 起，后续按单一位递进（build 号 1、2、3……）。

## 一、平台清单

| 端 | 工程目录 | 技术栈 | Bundle ID / applicationId | 显示名 | 最低系统 | 版本 |
| --- | --- | --- | --- | --- | --- | --- |
| iPhone / iPad | `native-ios/` | SwiftUI + WKWebView（原生，无 Capacitor） | `com.acc.tb` | 爱查查 | iOS 15.0 | 1.0.0 (29) |
| Mac | `native-mac/` | SwiftUI + WKWebView（原生，与 iOS 同一套业务代码） | `com.acc.mac` | 爱查查 | macOS 14.0 | 1.0.0 (29) |
| Android | `android/` | Capacitor 9 壳 + WebView | `cn.acc.aisj` | ACC核查 | Android 7.0（minSdk 24，compileSdk 37） | 计划中 |
| Windows | `desktop-electron/` | Electron 壳 + Chromium WebView | `com.acc.desktop` | ACC核查 | Windows 10/11（x64） | 开发中 |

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
bash scripts/build-mac-local.sh            # Release 编译 → ad-hoc 签名 → 打 dmg（out/ACC-1.0.0-build28-3-mac.dmg）
bash scripts/build-mac-local.sh --bump     # 单独给 Mac 取一个新号（两端 project.yml 一起写）
```

Mac 版与 iOS 共用 `native-ios/Sources` 一套业务代码（`native-mac/project.yml` 把该目录整体编入，
再用 `excludes` 换掉 `ACCNativeApp / RootView / FilePicker / DocPicker / SharedInbox / Info.plist` 等 iOS 专属文件），
Mac 侧只额外提供窗口、自绘窗顶、登录小窗、文件面板与弹层样式。
Mac 的版本号与 iOS **同号同规则**：都由 `scripts/version.sh` 管理 `native-ios/project.yml` 与 `native-mac/project.yml` 的
`CURRENT_PROJECT_VERSION`（纯整数构建号）和 `ACCBUILD_NAME`（显示名 28 / 28-1 / 28-2…），没发布前都用内部构建号。
出包顺序：先 `build-ios-local.sh` 取号，再 `build-mac-local.sh`（默认沿用当前号，不另取）；只有单独重打 Mac 且要新号时才加 `--bump`。
产物命名与 iOS 对齐：`ACC-<版本>-build<显示名>-mac.dmg`（例 `ACC-1.0.0-build28-3-mac.dmg`），发布时改名成 `ACC-<版本>-build<基号线>-mac.dmg`。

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

- 基线版本：`1.0.0`（Marketing Version `1.0.0`）；iOS 首个公开版 build 号为 `19`。
- 后续更新按单一位递进：build / versionCode 依次为 `2、3、4……`；需要独立的次版本 / 修订号时，
  在发版说明中单独标注，不再沿用历史的多段长版本号。
- 发版信息以各端工程配置与 `native-ios/version.json` 为准；产物文件名、校验值在发布时回填。

## 八、iOS 1.0.0 首版功能

首版 iOS 客户端为原生 SwiftUI 外壳 + WKWebView 承载线上站点，站点发版后 App 内即时生效；
核查规则与数据以站点为准，安装包只负责界面、桥接与本机计算、导出。

### 1. 启动与网络

- 主站 / 电信 v4 / 联通 v6 三条线路并发竞速，先通先用，失败自动切换，界面不暴露线路选择。
- 断线自动重连；连接诊断列出各线路耗时与结果；启动、登录、加载分阶段提示，失败有明确原因与重试入口。

### 2. 登录与账号

- 账号密码登录、图形验证码、记住密码；登录状态在 App 端不设有效期，只有主动退出或服务端重启才失效。
- 账号页可修改密码、修改用户名；退出登录前居中二次确认。

### 3. 附表核查

- 一次可选多份 `.xlsx / .xlsm / .xls`，解析与规则核查在本机完成，原文件自动存档到服务器。
- 覆盖审计费计取、送审金额一致性、项目层级（省级 / 市级）费率等检查项，输出逐项结论与问题清单。
- 核查记录本地留存，可按项目查看历史、批量管理，并导出 Word / Excel 结果。
- 载入过程有进度浮窗，完成后结果收起进「核查记录」，下拉刷新有明确反馈。

### 4. 报告核对

- 选定报告正文与报告附表后交叉核对：审减原因、金额合计、逐项数量与措辞差异一并列出。
- 识别区域与附表同类核减金额互相反查，措辞相近（如地形 / 地质、中标优惠 / 未响应中标折扣）按同义归并。
- 结果分「一致 / 措辞不同需确认 / 不一致」，可导出 Word 问题清单与 Excel 明细。

### 5. 一键生成报告

- 生成正式竣工结算审核报告 Word：封面、正文、附表引用按站点模板排版，正文与数字统一仿宋。
- 可同时勾选审计报告接收函、审计结果回执，排版与上传附件一致，随报告一起 ZIP 打包。
- 可同时生成三张附表：审减原因分析表、发现问题台账、三级复核表；台账需填发现问题人员名单，
  复核表需填项目经理，县公司 / 地市公司按代建单位行政区划自动推导。
- 另可勾选结算复核申请表（填项目安排时间、预计复核时间、访客人员）与建设工程造价确认表
  （按参建单位逐家生成，施工一家一张、监理 / 设计各一张），配套文件区支持全选。
- 生成期间按钮置灰、步骤提示逐条更新；导出文件名前自动带报告名。

### 6. 文件管理

- 按「附表 / 核查结果 / 报告 / 安装包」分类管理，支持导入、预览、分享、删除与批量操作。
- 文件在本机 AES-GCM 加密落盘，按账号隔离；Word / Excel 预览默认分页，尽量还原网页端版式。
- 其他 App 分享进来的 Word 默认进「报告」，Excel 默认进「附表」。

### 7. 全局设置（仅管理员）

- 用户管理：账号列表（账号 / 密码 / 权限 / 有效期 / 状态）、搜索与状态筛选、排序；
  一键生成临时账号（含随机账号密码与有效期）、复制账号信息、延期、锁定、改名、改账号、重置密码、删除。
- 账号记录：汇总附表核查、金额一致性、报告核对、报告生成四类操作记录，支持按账号筛选、查看详情与导出。
- 文件管理、报告模板、回收站（恢复 / 彻底删除）、水印、访问与登录策略、公告管理。
- 诊断与记录：连接诊断、更新日志、操作日志、留言板（发帖、回复、编辑、删除、恢复）。
- 所有管理入口进入前做一次管理员校验，验证只在本次操作内有效，不额外保存密码。

### 8. 关于与更新

- App 内检查更新：读取 GitHub Releases 最新版本，展示更新说明与体积，下载走代理加速并校验 SHA-256。
- 关于页列出版本、开源组件与许可证清单，可联系作者。

### 9. 交付形态

- XcodeGen 工程 + 一键脚本出包：未签名 IPA 与 TrollStore 用 `.tipa`，包内版本与显示名、Bundle ID 由脚本校验。
- 最低 iOS 16.0，兼容 iPhone / iPad；系统分享面板内置「爱查查」分享扩展（`com.acc.tb.share`），Word 进报告、Excel 进附表、其他文件与文字/链接进附表。
- **安装权限**：分享扩展依赖 App Group `group.com.acc.tb`。巨魔版已写入该权限；自签 / 侧载时必须在描述文件里勾选 App Group，否则扩展不可用（安装也可能失败）。每次发布的说明里都会重复这条。
- 检查更新会按安装形态选包：带 `embedded.mobileprovision` 的自签版下载 unsigned ipa；巨魔版下载 tipa。
- 发布附件命名统一风格：`ACC-<版本>-build<构建号>-ios-unsigned.ipa` / `ACC-<版本>-build<构建号>-ios-trollstore.tipa` / `ACC-<版本>-build<构建号>-mac.dmg`。
- 发布记录见 GitHub Releases，标题统一按 `ACC-<版本>（build <基号线>）` 命名、tag 用 `v<版本>-ios.<整数构建号>`（当前最新 `v1.0.0-ios.2705`，同页同时挂 iOS 与 macOS 产物）。
- macOS 产物：`ACC-<版本>-build<构建号>-mac.dmg`（ad-hoc 签名，未公证；首次打开若被拦，右键 → 打开或 `xattr -cr`）。Mac 与 iOS 同号发布，包里同样显示 `29` 这类显示名。
- Mac 端支持 App 内更新：设置 › 关于与更新 › 检查更新会读 `version.json` 的 `mac` 块，下载 dmg 并校验 SHA-256，点「立即安装并重启」自动挂载、替换当前 App（保留登录）后重启；替换失败会自动用访达打开 dmg 手动安装。
- `native-ios/version.json` 除 iOS 的 `asset / url / sha256 / tipa` 外，新增 `mac` 块记录 dmg 的名称、地址、大小与校验值；Mac 端自身不读该文件做更新（Mac 按 dmg 手动升级），因此不会弹 iOS 更新提示。
