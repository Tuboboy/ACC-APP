# 第三方开源组件与许可证归属

本文件列出爱查查（ACC 核查）客户端所采用的第三方开源组件、来源仓库与许可证。
自研客户端代码为专有版权（见 `LICENSE`）；下列组件均按其原始许可协议使用，未修改协议文本。

> 说明：下表“运行时”指进入安装包 / 在 WebView 内运行的组件；“构建期”指仅在打包脚本、CLI 中使用、
> 不随安装包分发的工具链依赖。构建期依赖的完整版本与许可证以 `package-lock.json` 为准。

## 一、壳工程运行时组件（Capacitor 9 全家桶 · MIT）

来源：Ionic Team — <https://github.com/ionic-team/capacitor>，官网 <https://capacitorjs.dev>
许可证：MIT License（Copyright © Ionic Inc. 及贡献者）

| 组件 | 版本 | 用途 |
| --- | --- | --- |
| `@capacitor/core` | 9.2.0 | 跨端核心运行时、桥接与 WebView 基座 |
| `@capacitor/ios` | 9.2.0 | iOS 原生壳集成 |
| `@capacitor/android` | 9.2.0 | Android 原生壳集成 |
| `@capacitor/app` | 9.0.2 | 应用前后台、返回行为桥接 |
| `@capacitor/filesystem` | 9.0.0 | 文件读写与导出落盘 |
| `@capacitor/keyboard` | 9.0.0 | 键盘样式与尺寸处理 |
| `@capacitor/share` | 9.0.2 | 系统分享面板 |
| `@capacitor/status-bar` | 9.0.2 | 状态栏样式 |

MIT 许可证要点：版权与许可声明须随副本保留；按“现状”提供，不提供担保；可自由使用、修改、分发与再许可。
许可证全文：<https://opensource.org/licenses/MIT>

## 二、WebView 内文档解析组件（随站点前端分发）

这些组件在 App 内嵌网页 / 预览页中用于解析 Word、Excel 与压缩包结构。

| 组件 | 版本 | 来源仓库 | 许可证 | 用途 |
| --- | --- | --- | --- | --- |
| docx-preview（docxjs） | 0.4.x | <https://github.com/VolodymyrBaydalka/docxjs> | Apache License 2.0 | Word（.docx）解析与按页渲染 |
| JSZip | 3.10.1 | <https://github.com/Stuk/jszip> | MIT License（亦可按 GPLv3 使用，本项目按 MIT） | 解压 .docx / .xlsx 的 zip 包结构 |
| pako | 2.x | <https://github.com/nodeca/pako> | MIT License | JSZip 内部使用的 zlib/deflate 解压实现 |
| SheetJS Community Edition（xlsx.js） | 0.18.5 | <https://sheetjs.com/> | Apache License 2.0 | Excel（.xlsx / .xls）表格读取与预览 |

许可证全文：
- Apache License 2.0：<https://www.apache.org/licenses/LICENSE-2.0>
- MIT License：<https://opensource.org/licenses/MIT>

## 三、构建期工具链依赖（不进入安装包）

以下组件仅在本地 / 云端打包脚本、Capacitor CLI 与构建工具链中使用，不随 APK / IPA / DMG 分发。
其许可证以 `package-lock.json` 记录为准，主要类别包括：

- **MIT**：commander、debug、fs-extra、ms、plist、yargs、xml2js、node-fetch、node-html-parser 等；
- **Apache-2.0**：sharp（及 `@img/sharp-*`）、xcode、chevrotain、@xml-tools/parser、detect-libc 等；
- **ISC**：@capacitor/synapse、semver、which、ini、signal-exit 等；
- **0BSD**：tslib；
- **BSD-2-Clause / BSD-3-Clause**：css-select、domhandler、domutils、entities、diff 等；
- **BlueOak-1.0.0**：glob、rimraf、tar、sax、minimatch、graceful-fs 等；
- **Unlicense**：big-integer、stream-buffers；
- **LGPL-3.0-or-later**：`@img/sharp-libvips-*`（sharp 图像库的原生依赖，仅构建期使用）；
- **SEE LICENSE**：@trapezedev/gradle-parse、@trapezedev/project（Capacitor 内部 Gradle 工程解析）。

构建期依赖不构成对最终安装包的再分发义务；如另行分发 CLI 或工具链源码，需保留其许可证与归属声明。

## 四、Electron 运行时（Windows 桌面壳 · MIT）

来源：OpenJS Foundation — <https://github.com/electron/electron>，官网 <https://electronjs.org>
许可证：MIT License（Copyright © Electron contributors；内含 Chromium 与 Node.js，分别遵循其各自许可证）

| 组件 | 用途 |
| --- | --- |
| `electron` | Windows 桌面壳运行时、窗口与 Chromium 渲染基座 |
| `electron-builder` | 打包 NSIS 安装包与便携 exe（构建期工具） |

Electron MIT 要点：版权与许可声明须随副本保留；按“现状”提供，不提供担保。Chromium 采用 BSD 类宽松许可证，Node.js 采用 MIT 许可证，其归属声明随运行时分发。

## 五、Apple 系统框架

iOS / macOS 客户端使用的系统框架（SwiftUI、WebKit、WKWebView、QuickLook、Foundation、Network 等）
随 Apple SDK 提供，遵循 Apple SDK License Agreement，不在本文件单独列示。

## 五、归属与合规说明

1. 本项目未修改上述第三方组件的许可证文本；App 内“开源许可”页展示的是各许可证全文与用途说明。
2. 分发安装包时，应随附本归属声明与适用的第三方许可证副本。
3. 如未来引入 GPL / AGPL 等 copyleft 组件，需单独评估其对衍生作品的开源约束；当前直接依赖均为宽松许可证，无传染要求。
