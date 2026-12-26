# 版本号与命名规则（iOS / Mac 通用，2026-12-21 起；2026-12-23 打通 Mac）

> 文件名保留 `ios-version-rule.md` 是为了不打断既有链接，内容现在同时管 iOS 和 Mac。

## 一句话
发布过的号叫「基号线」；同一条线里第一次出包就叫 28，没发布继续改就是 28-1、28-2、28-3…；正式发布时仍叫 28，然后从 29 开始下一条线。
**iOS 和 Mac 共用同一个号**：同一个构建号、同一个显示名，一起出包、一起发布。

## 两条数字各管什么

| 字段 | iOS 位置 | Mac 位置 | 作用 | 形式 |
| --- | --- | --- | --- | --- |
| `CURRENT_PROJECT_VERSION` | `native-ios/project.yml` → `CFBundleVersion` | `native-mac/project.yml` → `CFBundleVersion` | 安装覆盖、更新比较（`UpdateCenter` 用 `Int` 比大小） | **纯整数，单调递增**：2703 → 2704 → 2705… |
| `ACCBUILD_NAME` | 同上 → `Info.plist` 的 `ACCBuildName` | 同上 → `Info.plist` 的 `ACCBuildName` | 人看的显示名（两端界面都读它） | `28` / `28-1` / `28-2`… |

两者由**同一个** `native-ios/version-state.json` 推导，别手改任一端的 `project.yml`：

```json
{ "series": 29, "iter": 0, "build": 2704, "releasedSeries": 28, "releasedBuild": 2704 }
```

- `series`：当前这条基号线
- `iter`：这条线上已经出过几包（0 = 刚发完版，1 = 下一包就是 29）
- `build`：最后用掉的构建号

## 常用命令

```bash
bash scripts/version.sh show      # 当前号 / 下次会叫什么 / 上次发布 / Mac 同步情况
bash scripts/version.sh next      # 取一个新号（同时写 iOS 与 Mac 的 project.yml）
bash scripts/version.sh publish   # 标记为已发布，打印发布名、tag、三端附件名，推进到下一条线
```

## 出包顺序（两端同号的关键）

1. `bash scripts/build-ios-local.sh` —— 自动 `next` 取号，iOS 与 Mac 的 `project.yml` 一起被写；
2. `bash scripts/build-mac-local.sh` —— **默认沿用当前号**，不另取号，于是 dmg 与 ipa 同号；
3. `bash scripts/version.sh publish` —— 回填发布用文件名。

只想用当前号重编某一端：iOS 用 `--no-bump`，Mac 默认就是（要新号才加 `--bump`）。

## 文件名

| 端 | 本地出包 | 发布附件 |
| --- | --- | --- |
| iOS 未签名 | `ACC-1.0.0(build 28-3)-ios-unsigned.ipa` | `ACC-1.0.0-build28-ios-unsigned.ipa` |
| iOS 巨魔 | `ACC-1.0.0(build 28-3)-ios-trollstore.tipa` | `ACC-1.0.0-build28-ios-trollstore.tipa` |
| macOS | `ACC-1.0.0-build28-3-mac.dmg` | `ACC-1.0.0-build28-mac.dmg` |

统一风格：`ACC-<版本>-build<显示名>-<端>.<ext>`；发布时显示名换成基号线，dmg 卷内 app 固定叫「爱查查.app」。

## 一个例子

| 动作 | 显示名 | 构建号 | iOS 产物 | Mac 产物 |
| --- | --- | --- | --- | --- |
| 发布 28 | 28 | 2704 | `ACC-1.0.0-build28-ios-unsigned.ipa` | `ACC-1.0.0-build28-mac.dmg` |
| 改完第一次出包 | 29 | 2705 | `ACC-1.0.0(build 29)-ios-unsigned.ipa` | `ACC-1.0.0-build29-mac.dmg` |
| 没发，继续改 | 29-1 | 2706 | `ACC-1.0.0(build 29-1)-…` | `ACC-1.0.0-build29-1-mac.dmg` |
| 正式发布 | 29 | 2706 | 同上包，改名 `ACC-1.0.0-build29-…` | 同上包，改名 `ACC-1.0.0-build29-mac.dmg` |
| 再改 | 30 | 2707 | `ACC-1.0.0(build 30)-…` | `ACC-1.0.0-build30-mac.dmg` |

## 界面显示

- iOS 设置页页脚：`1.0.0（28-3）`（`AppModel.versionText` 读 `ACCBuildName`）。
- Mac 登录小窗页脚与侧栏页脚：`v1.0.0（28-3）`（`AppInfo.buildName` 读 `ACCBuildName`）。

## 发布时

`bash scripts/version.sh publish` 会给出：

- 发布页标题：`ACC-1.0.0（build 28）`（固定回基号线，不带 -3 后缀，也不带平台名）
- tag：`v1.0.0-ios.<构建号>`（用整数构建号，保证唯一；App 内 `parseTag` 依赖 `-ios.` 前缀）
- 附件名：`ACC-1.0.0-build28-ios-unsigned.ipa` / `-ios-trollstore.tipa` / `-mac.dmg`
- `version.json` 记得 `build` 写整数构建号、`buildName` 写显示名（`28-3`），Mac 块同理

## 安卓端也走这条线（不再自行编号）

安卓不维护自己的 1/2/3… 序号，构建号与显示名一律沿用 iOS 当前号：

- `acc-android/scripts/build-apk.sh` 编译前读 `native-mac/project.yml` 的
  `CURRENT_PROJECT_VERSION` / `ACCBUILD_NAME` / `MARKETING_VERSION`，
  写进 `acc-android/version.json`；`app/build.gradle.kts` 从它取
  `versionCode`（= 构建号整数，如 2709）与 `ACCBUILD_NAME`（如 `29-4`）。
- 默认沿用当前号；要给安卓单独取新号用 `bash scripts/build-apk.sh --bump`
  （内部调用 iOS 的 `version.sh next`，会同时改 iOS/Mac 的 project.yml）。
- 常规顺序：`build-ios-local.sh`（取号）→ `build-apk.sh`（沿用）→ `build-mac-local.sh`（沿用）。
  同一批三端产物共用 `29-4 / 2709` 这一套号。
- 产物名：`ACC-1.0.0-build29-4-android.apk`。
