# ACC核查 · Windows 桌面壳（Electron）

承载线上站点业务的轻量 Electron 外壳：启动后加载本地兜底选路页（`../www/index.html`），
并发探测三条线路，第一条可达即进入；核查规则、数据与导出以站点为准。

## 目录

- `main.js` 主进程：创建窗口、加载兜底页、外链交系统浏览器
- `preload.js` 预加载：隔离上下文，仅暴露最小平台标识
- `copy-www.js` 打包前把根目录 `www/` 拷入本工程
- `dist/` 构建产物（gitignore）

## 本地构建（Windows / 7000k）

前置：Node 24+、JDK 不需要（Electron 自带运行时）。

```powershell
cd desktop-electron
npm install
npm run dist        # 产出 NSIS 安装包 + 便携 exe，输出到 dist/
```

- appId：`com.acc.desktop`
- 显示名：`ACC核查`
- 版本：与仓库基线一致，`1.0.0-beta`（version 随 `package.json`）

> 说明：本工程只含壳与桥接；站点业务逻辑由服务端提供，不在本仓库内分发。
