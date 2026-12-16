> **当前线上 App 是原生壳**：`native-ios/`（纯 SwiftUI + WKWebView，无 Capacitor），
> 名称「爱查查」，Bundle ID `com.acc.tb`。本机一键出包：`bash scripts/build-ios-local.sh`，
> 细节见 [`native-ios/README.md`](native-ios/README.md)。下面 Capacitor 版内容仅作历史参考。

# ACC核查 · iPhone / iPad / Android App（Capacitor 壳工程）

App 本体是一个原生外壳（Capacitor 9 + WKWebView），启动后先探活三条线路，**谁最快的能通就用谁**：

| 线路 | 地址 |
| --- | --- |
| 主站 | https://acc.240513.xyz |
| 备用 1 | https://acc.v4.240513.xyz:6 |
| 备用 2 | https://acc.v6.240513.xyz:8 |

登录、数据、接口与网页端完全一致；网页端每次发版，App 里立刻生效，**不需要重新打包**。

探活规则：启动页并发请求三条约 3.5 秒（`fetch` no-cors，只看能不能拿到响应，不看状态码；
服务端没起、DNS 挂、证书挂都会判失败），第一条通的立刻进入，不等其他线路；选中的线路记进
`localStorage`，30 分钟内再打开先试它（1.5 秒内不通再重新并发探活）。三条全不通时，启动页会列出
三个地址让用户手动点，也可以点「重新尝试自动选择」。

| 项 | 值 |
| --- | --- |
| Bundle ID / applicationId | `cn.acc.aisj` |
| 显示名称 | ACC核查 |
| 版本 | 1.9.158（iOS `MARKETING_VERSION` = build 158；Android `versionName` = versionCode 158） |
| 支持机型 | iPhone + iPad（iOS 16.0 起）；Android 手机（Android 7.0 起，minSdk 24，近四年在售机型全覆盖） |
| 图标 | 蓝色渐变「审」字（1024×1024，`Assets.xcassets/AppIcon.appiconset`） |
| 启动图 | 深色底 + 图标（`Splash.imageset`） |

## 一、出安装包（三条命令之内）

```bash
cd ACC-iOS
bash scripts/build-ipa.sh                          # 不签名 → build/ACC核查-unsigned.ipa
TEAM_ID=你的团队ID bash scripts/build-ipa.sh        # 用开发者账号签名 → build/ACC核查.ipa
```

前置条件只有两个：

1. **装 Xcode**（App Store 搜 Xcode，装完打开一次，同意协议并安装附加组件），然后
   `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`。
2. Node ≥ 24（工程内 `.tools/node-v24.11.1-darwin-arm64/bin` 已带一份，可直接用）。

不签名的 ipa 用 **AltStore / AltServer**（本机已装）、爱思助手、Sideloadly 侧载到 iPhone，
AltStore 会用你的 Apple ID 重新签名；免费 Apple ID 签的 App 7 天到期，需要重签一次。

## 二、目录结构

```
ACC-iOS/
├── capacitor.config.json        # appId / 显示名 / 线上地址 / 状态栏与键盘策略
├── package.json                 # Capacitor 9 + Filesystem / Share / StatusBar / Keyboard / App
├── www/index.html               # 本地兜底页（只有线上打不开时才会出现，带「重新连接」）
├── ios/App/App.xcodeproj        # Xcode 工程（SPM 方式依赖 Capacitor）
├── ios/App/App/Info.plist       # 已加文件共享、相机/相册用途说明、中文开发语言
├── ios/App/App/Assets.xcassets  # 图标与启动图
├── android/                     # Android 工程（applicationId cn.acc.aisj，minSdk 26）
├── scripts/build-ipa.sh         # 一键编译出 ipa（需 Xcode）
├── scripts/build-apk.sh         # 一键编译出 apk（需 JDK 21 + Android SDK）
├── scripts/ExportOptions.plist   # 签名导出配置（development）
├── .github/workflows/           # 云构建：ios-ipa.yml（macos-15）／android-apk.yml（ubuntu）
└── resources/icon.png           # 图标原图（1536×1536）
```

## 三、为 App 专门做的三处改动

1. **导出改走原生保存**（站点 v1.9.157 / v1.9.158 已上线）：App 里的 WebView 没有下载管理器，
   原来点「导出记录 / 下载文件」没有反应。现在 `assets/app-16.js` 末尾一段桥接，检测到运行在
   App 内（`Capacitor.isNativePlatform()`）时接管所有导出（Word / Excel / 压缩包 / 服务端直链附件）：
   - **iOS**：写进 **「文件」App › 我的 iPhone › ACC核查**，弹窗提示路径，可直接用 WPS 打开或转发；
   - **Android**：写进应用缓存后**直接拉起系统分享面板**，可「保存到文件」或直接发微信／钉钉。
   网页端行为完全不变。
2. **全屏运行**：`ios.contentInset = never`，配合深色状态栏，不出现 Safari 地址栏和上下留白。
3. **文件与相册权限**：`UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace` 打开，
   导出的文件在「文件」App 里可见可管理；附表上传需要的相机、相册用途说明已写好，
   App Store 审核不会因为缺文案被拒。

## 四、安卓 APK

安卓和 iOS 共用同一套壳代码、同一份 `www/` 启动选路页、同一份站点，**不需要改任何业务代码**。

```bash
bash scripts/build-apk.sh          # 出 build/ACC核查-debug.apk（debug 自带签名，可直接装）
```

本机出 apk 的前置条件（两条，比 iOS 宽松——不需要证书）：

1. **JDK 21**（`brew install --cask temurin@21`，或直接装 Android Studio 自带）；
2. **Android SDK**（装 Android Studio 打开一次即可，默认在 `~/Library/Android/sdk`）。

两个都装不上的话，直接用 **GitHub Actions** 云构建（`.github/workflows/android-apk.yml`）：
Actions → Build Android APK → Run workflow，几分钟后在 Artifacts 里下 `ACC-android-apk`
（里面是 `app-debug.apk`）。runner 自带 JDK + Android SDK，本机什么都不用装。

装到手机：`adb install -r build/ACC核查-debug.apk`，或把 apk 传到手机点开安装
（需允许「安装未知来源应用」）。

几点差异：

- **导出位置**：Android 11+ 不允许别的 App 读别人写的 Documents，所以导出改为「生成后拉起分享」，
  要长期保存就在分享面板里选「保存到文件」（落到手机的 Download / 文件管理）。
- **返回键**：Capacitor 默认把物理返回键映射成 WebView 后退，页面内前进后退正常；
  退到启动页再按一次才会退出 App。
- **正式分发**：debug apk 谁都能装但会在桌面显示「调试」，要出正式包得生成 keystore
  （`keytool -genkey -v -keystore acc.jks -keyalg RSA -keysize 2048 -validity 36500 -alias acc`），
  在 `android/app/build.gradle` 里配 `signingConfigs.release`，再 `./gradlew assembleRelease`。
- **上架**：要出 `.aab`（`./gradlew bundleRelease`），国内应用商店还需要软著 + 备案。


## 六、云构建与下载（不需要 Xcode / JDK）

仓库：<https://github.com/Tuboboy/ACC-app>
发布页：<https://github.com/Tuboboy/ACC-app/releases>

- 两个工作流：`Build iOS IPA`（macos-15）、`Build Android APK`（ubuntu-latest）
- 触发：Actions 页面点 Run workflow，或往 `main` 推送改动自动跑
- 产物：Actions → 对应 run → Artifacts 下载；正式版本会挂到 Releases

已发布的安装包（v1.9.158）：

| 文件 | 说明 |
| --- | --- |
| `ACC-1.9.158-android-debug.apk` | 5.0MB，可直接安装 |
| `ACC-1.9.158-ios-unsigned.ipa` | 1.4MB，未签名，需 AltStore / Sideloadly 自签侧载 |

> 注意：GitHub 上另有一个 `Tuboboy/ACC` 仓库，它是 SHA-256 对象格式（新建时选的），
> GitHub Actions 的 checkout 无法拉取这种仓库的提交，所以构建统一放在 `ACC-app`（SHA-1）。

## 五、常见问题

- **打开是白屏**：先确认三个地址在手机浏览器都能打开；再连数据线用 Safari
  「开发 › 设备 › 检查元素」看 WKWebView 报错（`webContentsDebuggingEnabled` 已开）。
- **上传附表点不动**：iOS 的 `<input type="file">` 首次会弹「照片 / 拍照 / 选取文件」，
  必须点一次授权；如果只弹一次就消失，检查 `Info.plist` 里的用途说明是否被改过。
- **导出的文件在哪**：iPhone「文件」App → 浏览 → 我的 iPhone → ACC核查；
  Android 是在导出后弹出的分享面板里选「保存到文件」。
- **换了线路要重新登录**：登录态和本地设置按域名隔离，主站换到 v4/v6 等于换了站点，
  需要重登一次；长期用建议把人常用的那条线路做主站。
- **想改成 App Store 上架**：把 `scripts/ExportOptions.plist` 的 `method` 改成 `app-store`，
  换成付费开发者账号签名；注意 App Store 审核对「纯网站壳」有 4.2 条款限制，
  更适合内部分发（TestFlight / 侧载）。
- **增减线路**：改 `www/index.html` 顶部的 `HOSTS` 数组，同时把新域名加进
  `capacitor.config.json` 的 `allowNavigation`（不加会被当成外部链接丢给 Safari），
  然后 `npx cap sync ios` 重新打包。
