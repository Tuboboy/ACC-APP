# 报告取数接口 `/api/rep`（服务端统一口径）

> 目的：iOS（以及后续网页端）「一键生成报告」所需的报告要素不再由客户端逐表汇总，
> 统一由服务端按同一套口径算好返回，客户端只做展示。与 `/api/check/sheet` 同一套模式：
> 客户端上传已解析的网格，服务端算。

## 一、接口

```
POST /api/rep
Header: X-Api-Token: <站点令牌>   X-Sid: <登录会话>
Body: { "grid": { "表名": [[单元格, ...], ...] }, "codes": ["项目编码", ...] }
```

- `grid`：工作簿解析结果，表名为标准表名（与 `srv-check.js` 的 `SHEET` 一致），
  单元格为字符串/数字/null。报告取数只用其中 7 张：汇总对比表、设计费、监理费、
  审计费计算表、费用审减原因分析表、结算审核规模情况表（缺表按 0 处理）。
- `codes`：可选，项目编码清单。不传则服务端按汇总表第 2 列（第 5 行起）自行识别。

返回：

```json
{ "ok": true, "data": {
  "codes": [], "names": [], "count": 0, "firstName": "",
  "submit": 0, "audit": 0, "bear": 0,
  "designSubmit": 0, "designAudit": 0, "supSubmit": 0, "supAudit": 0,
  "cut": 0, "designCut": 0, "supCut": 0,
  "submitAll": 0, "auditAll": 0, "cutAll": 0, "finalAll": 0, "feeAll": 0,
  "parties": { "施工": [], "设计": [], "监理": [] },
  "scale": { "tr": 0, "cap": 0, "line10": 0, "cable": 0, "line04": 0,
             "tower": 0, "pile": 0, "power": 0, "area": 0, "extra": [] },
  "reasons": { "审减原因": 0 }
} }
```

## 二、服务端接入（3 处，约 15 行）

1. 把 `srv-rep.js` 放到 `server.js` 同目录。
2. `server.js` 顶部 require 区（`const srvCheck = require('./srv-check');` 下一行）加：

```js
const srvRep = require('./srv-rep');
```

3. 在 `if (p === '/api/check/sheet') {` 之前插入路由：

```js
  // ---- 报告取数（服务端统一口径）----
  // POST /api/rep { grid, codes } → { ok, data }
  if (p === '/api/rep') {
    if (req.method === 'OPTIONS') return json(res, 204, {});
    if (req.method !== 'POST') return json(res, 405, { error: 'method not allowed' });
    const me = authOf(req, u);
    if (!me) return needLogin(res);
    let d;
    try { d = await body(req); } catch (e) { return json(res, 400, { ok: false, error: e.message }); }
    let data;
    try { data = srvRep.collect(d && d.grid, d && d.codes); }
    catch (e) { return json(res, 400, { ok: false, error: e.message }); }
    return json(res, 200, { ok: true, data, ver: VER });
  }
```

4. 重启服务端。`GET /api/ping` 的 `features` 里可自行加 `'rep'` 便于排查。

`srv-rep.js` 只依赖纯网格，不 require 任何 xlsx 解析库，所以不受各版本
`srv-xlsx.js` / `srv-three.js` 差异影响，可直接放进 1.9.2xx 任意版本。

## 三、口径与验证

`server/srv-rep.js` 与下面两份实现逐项同源：

- 网页端 `acc.html` 的 `window.__repCollect`（即 `b()`，报告弹窗打开时用它填数）；
- App 侧 `ChkEngine.collectRep()`（`native-ios/Sources/ChkEngine/RepData.swift`）。

列位识别同样是「先按表头文字找列，找不到才回退模板默认列号」（`hdrKey` / `findColByHeader`）。

已验证：用两份真实报告附表（27 个项目、21 个项目各一份）分别跑 Swift 原生取数与
`node srv-rep.js`，`count / firstName / submit / audit / bear / designSubmit /
designAudit / supSubmit / supAudit / cut / designCut / supCut / submitAll / auditAll /
cutAll / finalAll / feeAll / parties / reasons / scale.*` 全部逐项相等
（27 项目样张 `feeAll = 203940.86`），只有字典键顺序不同，不影响展示。

## 四、客户端兼容

iOS 测装包在取数时先请求 `/api/rep`：

- 200 且 `data` 结构正确 → 用服务端数据，界面上附表信息下方显示「报告数据：服务端口径」；
- 404/405（服务端还没接这个接口）→ 本次运行内不再尝试，静默回退本机口径，界面显示
  「报告数据：本机口径（服务端未接入）」；
- 其它失败（未登录、网络）→ 回退本机口径，并把原因显示出来。

所以服务端没部署时 App 照常可用，部署后无需重新发版即可切到服务端口径。
