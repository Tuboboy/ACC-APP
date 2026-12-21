# 网页端 1.9.232 新逻辑 → iOS 原生端 parity 审计（2026-12-22）

## 取证方式

站点静态资源在 2026-12-22 01:27 整包重发，所有分片 `Last-Modified` 相同，无法按时间戳定位改动。
改用版本基线 diff：本机 `ACC-源码存档-v1.9.215.zip`（= iOS 上次对齐的版本）对线上 `/acc.html`（v1.9.232）做行级 + token 级 diff；
线上 `assets/app-10..25.js` 全量下载后按模块比对；服务端版本以 `/api/site` 的 `ver: 1.9.232` 为准（该接口需 `X-Api-Token`，匿名 403）。

## 结论一：网页端的「判定」已经不在前端

`assets/app-13.js` 的 `analyze()` 只做一件事：

```
POST /api/check/sheet { grid, cfg, man }  →  res
```

九组核查口径（编码一致性、费用一致性、审减勾稽、审计费、审减原因、结算规模、甲供物资、废旧物资、其他事项）全部在服务端计算，
前端不再带任何判定代码（服务端 `server.js` 注释亦写明「判定内核下沉」）。

iOS 端相反：`ChkEngine/`（`ChkChecks1..2.swift`、`ChkNativeRunner.swift`）是一套**完整的本地 Swift 判定引擎**。
含义：**服务端改规则，网页端与浏览器端立即生效，iOS 不会自动跟随，必须逐条手工同步**。这是结构性的 parity 风险，不是一次性问题。

## 结论二：本轮 1.9.216 → 1.9.232 的实际变化

| 变化 | 位置 | iOS 处理 |
| --- | --- | --- |
| 逻辑06 新增「成对校验」+「变压器常规容量序列」 | 服务端判定 + 前端规则文案 | ✅ 已原生化到 `ChkChecks2.checkG6`（P0，直接影响结论） |
| 正文 docx 新增页脚「第 X 页　共 Y 页」（居中、仿宋五号） | `acc.html` 内联 docx 生成器（`w:ftr` + PAGE/SECTIONPAGES） | ✅ 已原生化到 `DocxWrite`（P0，报告成品格式） |
| 节日主题改为全站开关 `site.fx`（v1.9.218） | 前端读 `ai_site_v1.fx`，关掉即回落浅色 | ✅ 已原生化（`SeasonFx` + 启动页 + 设置页提示） |
| 生成过程浮层：第 n / 总步数 + 进度条（v1.9.227） | `#rpBusy` 居中卡片 | ✅ 已原生化（`GenHUD` 进度条 + `step()` 步进） |
| 配套文件面板：附表类分组、文案改为「已选 N 项配套文件（正文 1 份另计）」 | 报告弹窗 | ✅ 已对齐文案与分组 |
| 「客户端」下载入口 `btnClient` | 网页顶栏，给没装 App 的人 | ➖ 不需要（iOS 内就是 App 本身） |
| 操作日志按钮 `btnOpLog` 显隐同步 | 后台管理端 | ➖ 不需要（iOS 无对应入口） |
| 报告核对、三表生成、送审金额比对等 | 服务端 `/api/*` | ➖ 不需要（iOS 本来就调同一批接口） |

格式参数核对：对 `w:sz` / `w:jc` / `w:ascii` / `w:line` / `w:spacing` 做全量频次对比，215→232 只多出页脚那一组（`sz=21`、`jc=center`、`line=240`、FangSong）。
即本轮「格式优化」主要体现在页脚页码与报告弹窗 UI，正文字号、行距、缩进没有改。

## 本次改动清单

- `ChkEngine/ChkChecks2.swift`：逻辑06 增加变压器台数↔容量、充电桩数量↔总功率成对校验（计划/审定分别判断，两个口径都为 0 视为无此项），
  以及变压器容量常规序列校验（个位数、单台平均 < 30kVA、单台容量不在 30…2500kVA 序列内，均判不通过）。
- `ChkEngine/ChkSpec.swift`：`G6_CAPACITY_SERIES` 常量；逻辑06 说明文案同步网页。
- `DocxWrite.swift`：正文 docx 增加 `word/footer1.xml` + rels + Content-Types override，各节 `sectPr` 写入 `footerReference`。
- `SeasonTheme.swift`：新增 `SeasonFx`（读 `site.fx`，默认开），`gate()` 收口手动锁定与自动窗口两条路径。
- `RootView.swift`：节日启动页同样受 `fx` 约束。
- `MoreView.swift`：全站关闭时在设置页给出提示。
- `LoginInfo.swift`：`/api/site` 解析 `site.fx`（0/false/"0" 视为关）。
- `ChkToolsNative.swift`：生成浮层进度条与「第 n / 总步数」；配套文件分组与文案对齐。
