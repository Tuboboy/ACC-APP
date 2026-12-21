# iOS 启动闪烁（启动页 → 主界面）排查与修复

> 记录于 2026-12-21，随 27 版（构建号 2700）发布。

## 一、现象

冷启动时从系统启动屏 → 启动页 → 主界面，屏幕会明显“闪几下”，圣诞季（12/20–26，节日皮肤强制深色）尤其明显。

## 二、取证

iPhone 17 Pro 模拟器 / iOS 26.2，Debug 包，`simctl io recordVideo` 录屏后按 0.05s 抽帧（147 帧），逐帧算全屏平均色与帧差：

| 时间 | 画面 | 全屏平均色 | 帧差 |
| --- | --- | --- | --- |
| 0–2.2s | 系统启动屏（纯色，无 logo） | (242,244,248) | — |
| 2.25–2.5s | 系统屏淡出到启动页 | — | 84–97% |
| 2.5–3.15s | 节日启动页（整幅雪景照片） | (49,70,84) | 12–27%（第二跳） |
| 3.2–3.4s | 主界面 / 登录页 | (33,56,56) | 13–31% |
| 3.4s 后 | 静止 | — | 0 |

即三段不同的全屏底色，中间各夹一次 0.2s 交叉溶解，肉眼就是“闪几下”。

## 三、成因

1. **系统启动屏颜色写死为常规季浅色**。`LaunchBG` 浅色值 `0.973/0.980/0.992` 等于常规皮肤的浅底，而圣诞调色板 `SeasonTheme.palette.isDark = true`，`RootView` 用 `.preferredColorScheme(.dark)` 强制深色。`UILaunchScreen` 只认静态颜色名，没法跟着皮肤走，冷启动必然“白 → 深绿”一大跳。`UILaunchScreen` 也只配了 `UIColorName`、没配图，那两秒是纯白空屏。
2. **启动页与主界面不同底**。启动页用整幅节日照片（平均 (49,70,84)），主界面用季节渐变 (33,56,56)，0.2s 内整屏色阶平移。
3. **启动流程多个整屏视图轮换**。`SplashView()` 原来挂在 `.probing` 与 `.loading` 两个独立 `if` 分支里，identity 不同，切换会整页销毁重建（雪景、logo 动画重来）；登录态还有 `login` → `loginBusy` 的紧凑启动页再遮一层；`ready` 后 `WKWebView` 以 `.systemBackground`（浅色外观解析为白）打底、`opacity 0→1` 淡入，真机上还会泛白一次。

## 四、改法

- **启动页与主界面同底**：`SplashView.festivalBody` 底层换成 `ACCBackground()`（季节渐变），节日照片以 55% 叠加，上下再压一层底色渐变。启动页平均色从 (49,70,84) 降到 (32,57,64)，与主界面 (33,56,56) 只差 8 个色阶。
- **冷启动只做一次柔和过渡**：`SplashView` 首帧盖一层与 `LaunchBG` 同色的白纱，`onAppear` 用 0.4s easeInOut 淡出。用 `SplashView.coldStartVeilDone` 静态标记保证**每个进程只做一次**，登录成功后的二次 `loading` 不会再闪白。
- **启动页单实例**：`AppModel.showsSplash`（probing / loading 合并）+ `.id("acc-splash")`，探路切加载不再重建；退出用 `transition(.opacity.animation(.easeInOut(duration: 0.45)))`，`phase` 动画同步放慢到 0.35s。
- **少叠一层**：`loginBusy` 为真时不再插入 `LoginView`。
- **WebView 底色跟随皮肤**：深色皮肤下 `webView.backgroundColor` / `scrollView.backgroundColor` 改用深色值，不再用 `.systemBackground`。

## 五、验收

同一机型同样抽帧（210 帧）：

| | 改前 | 改后 |
| --- | --- | --- |
| 底色阶数 | 244 → 69 → 55，两次跳变 | 244 → 63 一次连续淡出，其后 Δ≈8 |
| 启动页 → 主界面帧差 | 13–31% 的整屏平移 | 3 → 12 → 0 平滑渐隐 |

复现/复核用：`xcrun simctl io <UDID> recordVideo --codec=h264 --force /tmp/launch.mp4` → `xcrun simctl launch <UDID> com.acc.tb` → `pkill -INT -f "simctl io"`，再用 AVAssetImageGenerator 0.05s 抽帧算平均色与帧差。

## 六、遗留

系统启动屏仍是 `LaunchBG` 近白色。iOS 的启动屏资源不能随运行时状态变化，所以系统屏 → 启动页那一下只能靠白纱淡出接住；若要彻底消除，需把 `UILaunchScreen` 换成静态启动图，代价是常规季（浅色界面）会反过来出现暗屏，暂未采用。
