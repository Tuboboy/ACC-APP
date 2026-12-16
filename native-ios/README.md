# ACC核查 · iOS 原生壳（SwiftUI）

不依赖 Capacitor，纯原生外壳 + WKWebView 承载站点业务。目标是解决「界面不像原生 App、手感差」：

| 原生能力 | 实现 |
| --- | --- |
| 底部 Tab（核查 / 记录 / 更多） | SwiftUI 自绘 TabBar + 触感反馈 |
| 启动骨架屏 | 原生骨架 + 0.9s 呼吸动画，页面加载完成后淡出 |
| 三条线路自动选通 | URLSession 并发竞速，第一条通就进，30 分钟内复用上次线路 |
| 下拉刷新 | WKWebView 的 `refreshControl` |
| 侧滑返回 | `allowsBackForwardNavigationGestures` |
| 网页顶栏隐藏 | 注入 CSS 隐藏 `.topbar`，导航改由原生底部 Tab 承担 |
| 导出落盘 | 注入 Capacitor 兼容层，站点 `app-16.js` 的原生保存桥零改动生效 |
| 原生分享 | `UIActivityViewController` |
| 「更多」页 | 原生 List：全局设置/改名/改密/连接诊断/更新日志/操作日志/留言板/线路/退出 |

## 目录

```
native-ios/
├── project.yml                     # XcodeGen 工程描述（CI 与本机都用它生成 .xcodeproj）
├── Sources/
│   ├── ACCNativeApp.swift          # @main
│   ├── AppModel.swift              # 三条线路探活 + 状态
│   ├── WebController.swift         # WebView、桥接、导航策略、分享
│   ├── Bridge.swift                # 注入 JS：Capacitor shim + 顶栏隐藏 + 打开记录
│   ├── RootView.swift              # 骨架屏 / TabBar / 全线路不通
│   ├── MoreView.swift              # 原生「更多」页
│   └── Info.plist
└── Resources/Assets.xcassets       # 图标
```

## 本机构建（需要 Xcode 15+ 与 XcodeGen）

```bash
brew install xcodegen
cd native-ios
xcodegen generate
open ACCNative.xcodeproj        # 选真机 → Run
```

## 云构建

推送 `native-ios/**` 到 main 会自动跑 `Build iOS Native IPA`（macOS runner + XcodeGen），
产物是 `ACC-native-unsigned.ipa`（未签名，AltStore / Sideloadly 自签后装）。

## 与 Capacitor 版的关系

- 两者共用 Bundle ID `cn.acc.aisj`，装新的会把旧的覆盖掉
- 原生壳不包含 Capacitor 运行时，包体更小，启动少一层 JS 初始化
- 站点侧不需要任何改动：注入的 shim 提供了 `Capacitor.isNativePlatform()`、
  `Plugins.Filesystem.writeFile`、`Plugins.Share.share` 等站点用到的接口
