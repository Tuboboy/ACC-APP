# iOS 版本号与命名规则（2026-12-21 起）

## 一句话
发布过的号叫「基号线」；同一条线里第一次出包就叫 25，没发布继续改就是 25-1、25-2、25-3…；正式发布时仍叫 25，然后从 26 开始下一条线。

## 两条数字各管什么

| 字段 | 位置 | 作用 | 形式 |
| --- | --- | --- | --- |
| `CURRENT_PROJECT_VERSION` | `native-ios/project.yml` → `CFBundleVersion` | 安装覆盖、更新比较（`UpdateCenter` 用 `Int` 比大小） | **纯整数，单调递增**：24 → 25 → 26 → 27… |
| `ACCBUILD_NAME` | 同上 → `Info.plist` 的 `ACCBuildName` | 人看的显示名 | `25` / `25-1` / `25-2`… |

两者由 `native-ios/version-state.json` 推导，别手改：

```json
{ "series": 25, "iter": 0, "build": 24, "releasedSeries": 24, "releasedBuild": 24 }
```

- `series`：当前这条基号线
- `iter`：这条线上已经出过几包（0 = 刚发完版，1 = 下一包就是 25）
- `build`：最后用掉的构建号

## 常用命令

```bash
bash scripts/version.sh show      # 当前号 / 下次会叫什么 / 上次发布
bash scripts/version.sh next      # 取一个新号（并写回 project.yml）
bash scripts/version.sh publish   # 标记为已发布，打印发布名、tag、附件名，推进到下一条线
```

## 出包时自动做的事

`bash scripts/build-ios.sh`（本机或云编译都走）：

1. 自动 `next` 取号 → `CURRENT_PROJECT_VERSION` 与 `ACCBUILD_NAME` 一起写回 `project.yml`
2. 文件名用显示名：`ACC-1.0.0(build 25-1)-ios-unsigned.ipa` / `-ios-trollstore.tipa`
3. 云编译会先把这两个文件提交并推送，再触发 workflow（worker 只读仓库里的号）

只想用当前号重编（排查问题）时：`bash scripts/build-ios.sh --no-bump`。

## 发布时

`bash scripts/version.sh publish` 会给出：

- 发布页标题：`ACC-1.0.0（build 25）`（固定回基号线，不带 -1 后缀，也不带 iOS）
- tag：`v1.0.0-ios.<构建号>`（用整数构建号，保证唯一；App 内 `parseTag` 依赖 `-ios.` 前缀）
- 附件名：`ACC-1.0.0-build<构建号>-ios-unsigned.ipa` / `-ios-trollstore.tipa`
- `version.json` 记得加 `"buildName": "25"`（或 `"25-2"`），App 内更新提示会优先显示它

## 一个例子

| 动作 | 显示名 | 构建号 | 文件名 |
| --- | --- | --- | --- |
| 发布 24 | 24 | 24 | `ACC-1.0.0(build 24)-ios-unsigned.ipa` |
| 改完第一次出包 | 25 | 25 | `ACC-1.0.0(build 25)-ios-unsigned.ipa` |
| 没发，继续改 | 25-1 | 26 | `ACC-1.0.0(build 25-1)-…` |
| 还没发，又改 | 25-2 | 27 | `ACC-1.0.0(build 25-2)-…` |
| 正式发布 | 25 | 27 | 同上包，发布页标题 `ACC-1.0.0（build 25）` |
| 再改 | 26 | 28 | `ACC-1.0.0(build 26)-…` |
