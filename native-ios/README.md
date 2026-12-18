# 爱查查 · iOS 原生壳（SwiftUI，无 Capacitor）

纯 SwiftUI 外壳 + WKWebView 承载站点业务：App 只负责启动、登录门面、原生 Tab 与原生模块，
核查规则与数据以站点 / 本地业务引擎为准（站点发版后 App 内即时生效，无需重新打包）。

| 项 | 值 |
| --- | --- |
| 名称 / Bundle ID | 爱查查 / `com.acc.tb` |
| 版本 | 1.0.0 beta（Marketing `1.0.0`，build `1`），见 `project.yml` |
| 最低系统 | iOS 16，iPhone + iPad 竖屏 |
| 线路 | 启动时三条并发竞速，v4 优先（`https://acc.v4.240513.xyz:6`），不通再换其它；UI 不暴露线路选择 |
| 图标 / 启动图 | `Resources/Assets.xcassets`：`AppIcon`、`LaunchMark`、`LaunchBG` |

## 本机出包（不需要证书，一条命令）

前置：Xcode（含 iPhoneOS SDK）+ XcodeGen。没装 brew 也能用，把 XcodeGen 解压到任意目录即可被自动发现。

```bash
bash scripts/build-ios-local.sh            # 版本号读 project.yml
bash scripts/build-ios-local.sh 1.0.0 1    # 临时指定版本 + build 号
```

产物 `out/ACC-<版本>-native-unsigned.ipa` 与同名 `.sha256`，同时刷新 `native-ios/version.json`；
`out/` 与生成的 `ACCNative.xcodeproj` 不入库。
装到手机：ipa 先传到 iPhone，再用 LCSign / Sideloadly 自签安装（未签名 ipa 直接装会报 `openFailed`）。

脚本流程：`xcodegen generate` → `xcodebuild archive`（`CODE_SIGNING_ALLOWED=NO`）→ 打 `Payload/` 成 zip →
python 校验 zip 完整性及 Info.plist 的显示名、Bundle ID、版本，并打印大小与 SHA-256。

真机调试：`xcodegen generate && open ACCNative.xcodeproj`，选设备 Run。

## 云构建（兜底）

推 `native-ios/**` 到 main 会跑 `.github/workflows/ios-native.yml`（macOS runner + XcodeGen），
上传未签名 `ACC-native-unsigned.ipa` artifact。runner 排队久了会被 cancelled，重试即可；本地构建更稳。

## 目录

```
native-ios/
├── project.yml                  # XcodeGen 工程描述（本机与 CI 共用）
├── version.json                 # 发版信息（版本、构建号、产物、校验值）
├── Sources/
│   ├── ACCNativeApp.swift       # @main
│   ├── AppModel.swift           # 启动探活 / 失败重试 / 网络恢复自动回连 / 登录
│   ├── NetworkMonitor.swift     # NWPathMonitor：飞行模式与断网即时感知
│   ├── LoginInfo.swift          # 登录页品牌、服务端版本、安全运行时长
│   ├── LoginView.swift          # 原生登录页
│   ├── RootView.swift           # 启动页 / 失败页 / TabBar
│   ├── ChkView.swift            # 附表核查（原生）
│   ├── CmpView.swift            # 报告核对（原生）
│   ├── GlobalSettingsView.swift # 全局设置（原生）
│   ├── MoreView.swift           # 更多页
│   ├── WebController.swift      # WebView、JS 桥、导出落盘、分享
│   ├── Bridge.swift             # 注入 JS：Capacitor shim + 隐藏网页顶栏
│   └── Info.plist
└── Resources/Assets.xcassets
```

## 1.0.0 beta 基线

- 附表核查、报告核对、全局设置、文件管理、登录与验证码、连接诊断、公告 / 模板 / 水印管理等模块就位。
- Word / Excel 解析与报告导出落盘；更新提示、跳过此版本、不再提示等交互按原生实现。
- 版本号自 `1.0.0` 起，后续 build / versionCode 按单一位递进。

## 出包策略（默认约定）

**优先本机编译，Mac 不在线才走云编译。**

```bash
bash scripts/build-ios.sh            # 自动：macOS + Xcode → 本地；否则 → GitHub Actions
bash scripts/build-ios.sh --local    # 强制本地
bash scripts/build-ios.sh --cloud    # 强制云编译
```

- 本地：`scripts/build-ios-local.sh`（xcodegen → xcodebuild archive → 打包 ipa），几十秒出包，产物在 `build/`。
  必须在普通终端跑，受限沙箱里 Xcode 会卡住不产出。
- 云：触发 `.github/workflows/ios-native.yml`（macos-15 runner），轮询到完成后自动下载产物并按 `project.yml` 版本改名。
- 两条路都会核对包内 `CFBundleShortVersionString` 必须等于 `project.yml` 的 `MARKETING_VERSION`，不一致直接报错，不发包。

## 三方预览组件（许可证见顶层 THIRD_PARTY_NOTICES.md）

Office 预览走 WKWebView + 自定义 scheme（`accdoc://doc/...`），资源放在 `Resources/web/`，随包发布：

- `docx-preview.min.js` 0.3.5 — Word 分页渲染（A4 分页、页眉页脚、页边距、表格框线），Apache-2.0
- `jszip.min.js` 3.10.1 — docx-preview 依赖的 ZIP 解析，MIT
- `xlsx.min.js` 0.18.5（SheetJS）— Excel 单元格/合并/列宽/数字格式，Apache-2.0

渲染在 `Sources/OfficePageView.swift`：`docx` 用 `docx.renderAsync(..., {breakPages:true})` 后按页面宽度 `transform: scale()` 整页缩放；
`xlsx` 用 SheetJS 拼表格 + 工作表页签。`DocxHTML.swift` / `XlsxHTML.swift` 保留作离线兜底代码。
