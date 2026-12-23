# 发布记录：ACC 1.0.0（build 29）— Mac 接入 App 内更新

- 发布页：<https://github.com/Tuboboy/ACC-APP/releases/tag/v1.0.0-ios.2705>
- tag：`v1.0.0-ios.2705`（整数构建号 2705，包内显示名 `29`）
- 发布标题：`ACC-1.0.0（build 29）`
- 构建时间：2026-12-24

## 产物

| 端 | 附件 | 大小 | SHA-256 |
| --- | --- | --- | --- |
| iOS（未签名 ipa） | `ACC-1.0.0-build29-ios-unsigned.ipa` | 6,152,639 | `ad798c03d20974d1a43e1cf2ff085ab95c9079cda787e2ccfa3e1814f16fc026` |
| iOS（巨魔 tipa） | `ACC-1.0.0-build29-ios-trollstore.tipa` | 6,187,402 | `bb07b4a3af330e65c858a6aea5748afc34b73ee4a051fc0eb494af27022083b0` |
| macOS | `ACC-1.0.0-build29-mac.dmg` | 6,512,001 | `a65b753984817ee52fd1b8f8513ae4d05cec3b384afe8221e86e64e1858c126f` |

## Mac 端 App 内更新

以前「检查更新」直接跳 GitHub 发布页，现在是完整闭环：

1. **检查**：设置 › 关于与更新 › 检查更新（登录后也会自动查一次，结果在底部弹卡片）。
   读 `version.json` 的 `mac` 块，比较整数构建号；GitHub API 兜底时挑 `.dmg` 附件。
2. **下载**：`ReleaseDownloader` 落到 `~/Library/Application Support/ACCUpdate/`，带进度、大小与 SHA-256 校验；
   dmg 走 `koly` 尾部块校验（ipa 仍走 `PK` 头校验），校验不过自动换镜像重试。
3. **安装**：`UpdateCenter.installDownloaded()` → `hdiutil attach` 到临时挂载点 → 找卷内 `.app` →
   `ditto` 到暂存目录 → 卸载 dmg → 把当前 App 改名成 `.old` 腾位置 → 放入新包 → `xattr -cr` + ad-hoc 重签 →
   `open -n` 拉起新版本 → 原进程 0.6 秒后 `NSApp.terminate`。
4. **兜底**：任一步失败（如 `/Applications` 没有写权限）会恢复旧包，并用访达打开 dmg，让用户手动拖进「应用程序」。

文案与状态：下载中显示百分比可取消；下载完成显示「更新包已下载并通过校验」+「立即安装并重启」；
安装中显示「正在挂载更新包 / 正在复制新版本 / 正在安装并重启」；失败给出原因。

调试：DEBUG 构建可用环境变量 `ACC_UPDATE_FEED=http://127.0.0.1:8899/version.json` 指定自建清单，
本地带 `mac.build` 调高即可完整走一遍下载→安装→重启。

## 版本号打通（本版生效）

- 一个号管两端：`scripts/version.sh` 同时写 `native-ios/project.yml` 与 `native-mac/project.yml` 的
  `CURRENT_PROJECT_VERSION`（2705）和 `ACCBUILD_NAME`（`29`）。
- 未发布都是内部构建号（29 → 29-1 → 29-2…），发布回基号线；下一条线从 30 / 2706 起。
- 界面：Mac 登录页与侧栏页脚 `v1.0.0（29）`，iOS 设置页 `1.0.0（29）`。
- 附件命名：`ACC-1.0.0-build29-ios-unsigned.ipa` / `-ios-trollstore.tipa` / `-mac.dmg`。

## 出包命令（可复现）

```bash
bash scripts/build-ios-local.sh --no-bump   # 沿用当前号出 iOS 包
bash scripts/build-mac-local.sh             # Mac 沿用同号出 dmg
bash scripts/version.sh publish             # 回填发布用文件名（build29）
```

## 已知限制

- 两端均未签名 / 未公证：iOS 需自签或巨魔安装；macOS 首次打开需右键 → 打开或 `xattr -cr /Applications/爱查查.app`。
- 装到 `/Applications` 需要当前用户对该目录有写权限（管理员默认有）；否则走「访达手动拖入」兜底。
- Mac 更新只替换 App 本体，不动 `~/Library/Application Support` 与钥匙串，登录状态保留。
