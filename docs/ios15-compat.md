# iOS 15 兼容层说明（单包 15 ~ 27）

## 现状

- `native-ios/project.yml` 的部署目标已从 16.0 降到 **15.0**，一份源码出**一个包**，同时能装 iOS 15 ~ 27。
- 目前版本标识：`CFBundleShortVersionString = 1.0.0`、`CFBundleVersion = 26.15`、`ACCBuildName = 26-15`、`ACCBuildNumber = 2615`。
  - 显示口径：设置页 `1.0.0（26-15）`，安装器 `1.0.0 (26.15)`。
  - 更新比较只认 `ACCBuildNumber`（纯整数），所以 `CFBundleVersion` 带小数点不会误判更新。
- 工具链要求：Xcode 27 的 SDK `MinimumDeploymentTarget = 15.0`，填 14.0 会直接编译失败；而且 iOS 14 与 15 支持的机型完全相同（iPhone 6s / SE1 起），做 14 没有收益。

## 兼容层（`Sources/Compat15.swift`）

**核心原则：iOS 16+ 一律直接调用原生 API，不额外包 `AnyView` / `Group`，保证类型树、转场动画、滚动性能与改造前一致；只有 iOS 15 走降级分支。**

| 封装 | iOS 16+ | iOS 15 降级 |
|---|---|---|
| `AccNavStack` | `NavigationStack` | `NavigationView` + `.navigationViewStyle(.stack)` |
| `.accDetents([...])` | `presentationDetents` | 无（sheet 全屏） |
| `.accDragIndicator()` | `presentationDragIndicator(.visible)` | 无 |
| `.accHideNavBar()` | `.toolbar(.hidden, for: .navigationBar)` | `.navigationBarHidden(true)` |
| `.accHideNavBarBG()` | `.toolbarBackground(.hidden, …)` | 启动时把导航条外观设透明 |
| `.accShowTabBar()` | `.toolbar(.visible, for: .tabBar)` | 无 |
| `.accClearScrollBackground()` | `scrollContentBackground(.hidden)` | 顺父视图找 `UIScrollView` 刷透明 |
| `.accHideScrollIndicators()` | `scrollIndicators(.hidden)` | 无 |
| `.accScrollDismissKeyboard()` | `scrollDismissesKeyboard(.immediately)` | 无 |
| `.accTextSelection()` | `textSelection(.enabled)` | 无 |
| `.accContentMarginsTop0()` | `contentMargins(.top, 0, …)` | 无 |
| `.accPresentationBackground { }` | `presentationBackground` | 无 |
| `.accButtonMenuStyle()` | `menuStyle(.button)` | 无 |
| `.accFontWeight(_:)` | `fontWeight(_:)` | 无（保留原字号字重） |
| `AccVertTextField` | `TextField(axis: .vertical)` + 范围 `lineLimit` | 单行 `TextField` |
| `AccLabeledContent` | `LabeledContent` | `HStack`（标签 + 右对齐次要色值） |
| `AccTopRoundedFill` | `UnevenRoundedRectangle` | 自绘上圆角路径 |

## 写新代码的硬规矩

1. **不要直接写** `NavigationStack {`、`.presentationDetents(`、`LabeledContent(`、`TextField(..., axis:)`、`.fontWeight(`、`UnevenRoundedRectangle`，一律用上表封装。
2. `ToolbarContent` 层级**不能写 if/else**（iOS 15 没有 `ToolbarContentBuilder.buildEither`）。改成「`ToolbarItem` 常在 + 内部 `View` 层条件」。
3. 新增任何 iOS 16+ API，必须自己包一层 `if #available(iOS 16.0, *)`，否则编译期就会报错（部署目标是 15.0，好在这是编译错误而不是线上崩）。
4. 改完跑一次 `bash scripts/check-ios15-compat.sh`，它会扫出裸用的 16+ API。

## 验收

- 兼容改造前后，`iPhone 17 Pro / iOS 26.2` 模拟器三张主界面截图（附表核查 / 报告核对 / 文件管理）做了像素级 diff：差异仅状态栏时钟与灵动岛，正文 0.1% 以内，即 iOS 16+ 观感未变。
- iOS 15 真机行为需装包实测：半屏 sheet 会变成全屏、滚动收键盘与文字选择不可用，其余功能一致。
