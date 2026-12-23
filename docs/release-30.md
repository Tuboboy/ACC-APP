# 发布记录：ACC 1.0.0（build 30）— Mac 更新提示改居中弹窗

- 发布页：<https://github.com/Tuboboy/ACC-APP/releases/tag/v1.0.0-ios.2706>
- tag：`v1.0.0-ios.2706`（整数构建号 2706，包内显示名 `30`）
- 发布标题：`ACC-1.0.0（build 30）`
- 构建时间：2026-12-24

## 产物

| 端 | 附件 | 大小 | SHA-256 |
| --- | --- | --- | --- |
| iOS（未签名 ipa） | `ACC-1.0.0-build30-ios-unsigned.ipa` | 6,152,639 | `1b822c6e886bc988a92ec35985db33e8f96f667e0ed1278848cb97e058dac565` |
| iOS（巨魔 tipa） | `ACC-1.0.0-build30-ios-trollstore.tipa` | 6,187,398 | `8679c36929ed96f05d1ca80048e464e95eb0cbacd05a2056941baba0106fe2da` |
| macOS | `ACC-1.0.0-build30-mac.dmg` | 6,514,162 | `3b8e4b741c3a58c101700862bfe15e4518640ef2c36f5e3281ffc705d15a9ee0` |

## 这版改了什么

### 1. Mac 更新提示：底部大卡片 → 居中弹窗

上一版 Mac 直接复用了 iOS 的 `UpdatePromptView`（`ZStack(alignment: .bottom)` 整条底部卡片），在 1600pt 宽的窗口里铺满下半屏，太占地方。
现在 `UpdatePromptView` 用 `#if os(macOS)` 分成两套：

- **macOS**：`macBody` 居中弹窗，固定 460pt 宽，高度随内容走 ——
  头部（图标 + 「发现新版本」+ 版本号/包大小/当前版本）→ 分隔线 → 更新说明（12pt 灰字，最多 9 行，超长自动截断）→
  主按钮（立即下载更新 / 下载进度 / 立即安装并重启）→ 分隔线 → 底栏（跳过此版本 · 不再提示 · 稍后）。
  背景 `.regularMaterial` + 0.8pt 描边 + 投影，底下压 0.28 黑色暗幕；**没有右上角 ×**，只按 Esc 或点暗色区域关闭（与 Mac 其它二级弹层一致）。
- **iOS**：原 `phoneBody` 未改，仍是底部卡片。

下载/校验/安装/重启逻辑完全沿用上一版的 `UpdateCenter`（dmg `koly` 校验、`hdiutil` 挂载、`ditto` 替换、ad-hoc 重签、访达兜底）。

### 2. 打包脚本：dmg 打不出来

`build-mac-local.sh` 偶尔在 `codesign` 报 `resource fork, Finder information, or similar detritus not allowed` 并中断，导致没有 dmg。
修法：签名前 `xattr -cr "$APP"`，打包前 `dot_clean "$STAGE"`。

## 版本号

- `scripts/version.sh` 一个号管两端：本次 `CURRENT_PROJECT_VERSION` 2706、`ACCBUILD_NAME` `30`。
- 出包顺序：`version.sh next` → `build-mac-local.sh` → `build-ios-local.sh --no-bump`；发布时 `version.sh publish` 把内部名改成基号线。
- 下一条线从 31 / 2707 起。

## 复现

```bash
cd acc-repo
bash scripts/version.sh next                 # 30 / 2706
bash scripts/build-mac-local.sh              # out/ACC-1.0.0-build30-mac.dmg
bash scripts/build-ios-local.sh --no-bump    # build/ACC-1.0.0(build 30)-ios-unsigned.ipa
```
