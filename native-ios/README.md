# 爱查查 · iOS 原生壳（SwiftUI，无 Capacitor）

纯 SwiftUI 外壳 + WKWebView 承载站点业务：App 只负责启动、登录门面、原生 Tab 与三项原生模块，
核查规则与数据全部以站点为准（站点发版 App 内即时生效，不用重新打包）。

| 项 | 值 |
| --- | --- |
| 名称 / Bundle ID | 爱查查 / `com.acc.tb` |
| 版本 | 3.3.1 (331)，见 `project.yml` |
| 最低系统 | iOS 16，iPhone + iPad 竖屏 |
| 线路 | 启动时三条并发竞速，v4 优先（`https://acc.v4.240513.xyz:6`），不通再换其它；UI 不暴露线路选择 |
| 图标 / 启动图 | `Resources/Assets.xcassets`：`AppIcon`（放大镜 + 清单对勾）、`LaunchMark`、`LaunchBG` |

## 本机出包（不需要证书，一条命令）

前置：Xcode（含 iPhoneOS SDK）+ XcodeGen。没装 brew 也能用，把 XcodeGen 解压到任意目录即可被自动发现。

```bash
bash scripts/build-ios-local.sh            # 版本号读 project.yml
bash scripts/build-ios-local.sh 3.1.1 311  # 临时指定版本 + build 号
```

产物 `out/ACC-<版本>-native-unsigned.ipa` 与同名 `.sha256`，同时刷新 `native-ios/version.json`；`out/` 与生成的 `ACCNative.xcodeproj` 不入库。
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

## 3.3.1 变更

- 设置页标题改 `.inline`：large 标题从二级页返回时会重新展开，列表 contentInset 随之变化，页面整体下沉一截、最后一排被 Tab 栏盖住；改 inline 后返回不再有回弹，尾部再补 18pt 留白，悬浮玻璃栏不会压住「关于」。
- 更新提示卡片底色 `.ignoresSafeArea(edges: .bottom)`，一路铺到屏幕底边，不再在 Home 指示条处空出一块。

## 3.3.0 变更

- 修「附表核查」选完文件不开始核查：引擎没就绪时自动重新探测并重试（最多约 4 秒），网页引擎加载完成事件也会刷新一次就绪状态；文件类型加 `.data` 兜底并校验扩展名，第三方来源的 xlsx 也能选中。
- 修「报告核对」报告正文选不到文件：同一视图上两个 `.fileImporter` 会互相覆盖，合并成一个按目标切换的选择器。
- 「送审金额一致性」「一键生成报告」从报告核对移到附表核查，新增「核查工具」卡片，点开直接进网页层并定位到对应面板；报告核对里的网页入口删掉。

## 3.2.5 变更

- iOS 26 的 Tab 栏设置 `.tabBarMinimizeBehavior(.never)`，不再随滚动收起/展开；设置页与关于页都声明 `.toolbar(.visible, for: .tabBar)`，进出二级页时栏常驻、高度不变。
- 由此修掉「点开关于再返回，设置列表整体上滑、关于被 Tab 栏盖住」的问题：原来的根因是栏收起/展开导致安全区高度变化，列表被重新夹紧了一次偏移。

## 3.2.4 变更

- iOS 26 / 27 改用系统原生 TabView，底部是透明的玻璃 Tab，内容可以滚动到 Tab 栏下方并由系统自动避让；iOS 26 以下仍用原来的自绘导航栏，界面不变。
- 修复从「关于」返回设置页后列表上滑、最后一排被遮挡的问题（26 以上交给系统处理安全区，26 以下保留显式留白）。
- 关于页版本号移到底部，并补上「Developed by TB」与「© 2026 TB.ALL rights reserved」。

## 3.2.3 变更

- 底部导航栏改为固定高度叠加显示，三个页面的内容区各自让出这段高度，设置页最后一排「关于」可以完整滚到可见，不再被导航栏压住。
- 发现新版本的提示卡片同步抬高同样的高度，不再压在导航栏上。

## 3.2.2 变更

- 下载地址改用发布接口返回的 `browser_download_url`，不再自己拼版本号与文件名，避免拼出 404。
- 下载后做完整性校验：HTTP 200、字节数与清单一致、文件头必须是 `PK`（zip/ipa），清单带 sha256 时再核一遍；任一不通过就丢弃并自动换下一个镜像。
- 全部镜像失败时在弹窗里显示具体原因（如「服务器返回 404（9 字节）」），不再把 9 字节的「Not Found」当安装包分享出去。
- 分享前再校验一次文件，异常直接丢弃并提示重新下载。

## 3.2.1 变更

- 设置页与关于页底部那几行「Version / Developed by TB / © 2026」及免责说明去掉，页面更干净（版本号在关于页顶部已显示）。
- 从「设置」进网页版全局设置（或连接诊断、更新日志等面板），关闭后回到设置页，不再跳回附表核查。

## 3.2.0 变更

- 设置页新增「关于与更新」：检查更新（显示当前版本 / 可更新 vX / 已是最新）+ 关于页。
- 登录进主页后自动检查更新，0.8 秒发起、2 秒内弹窗；弹窗提供「立即下载更新 / 跳过此版本 / 不再提示 / 稍后」。
- App 内下载 ipa（进度条、可取消）：下载地址为 GitHub Release 原始链接前加 `https://gh-proxy.com/`，失败自动换 `ghproxy.net`，再失败才直连；落盘到「文件 › 爱查查 › 更新」，可用系统分享面板交给 LCSign 签名安装。
- 关于页：图标、版本、GitHub 图标 + 仓库地址（可点开）、镜像入口、站点与账号、版权与「必须人工复核」提示。
- 设置页底部删掉「导出的 Word / Excel …」说明文案。
- 构建脚本每次出包同步刷新 `native-ios/version.json`，App 检查更新的兜底清单即来自它。

## 3.1.1 变更

- 启动页改为纯画面：只有 LOGO 与「爱查查」，不再出现「正在连接…/正在加载…」与转圈（登录中的转圈另算）。
- 页脚服务端版本号跟随真实在线状态：断网/失联显示红色「未连接」，恢复网络自动回绿，不再出现红点配绿版本号。
- 网络恢复后自动清掉上一次的「网络请求失败 / 没有网络」提示，并立即重探一次。

## 3.1.0 变更

- 启动页文案改为「正在连接…」/「正在加载…」，logo 下加「爱查查」，不再出现「正在打开工作台」。
- 新增 `NetworkMonitor`：飞行模式/断网时直接进失败页并提示「当前没有网络」，恢复网络自动回连。
- 失败页补不透明背景；「重新连接」改为原地转圈，不再闪回启动页背景。
- 登录页断网时状态点立刻变红，显示「网络未连接，请检查飞行模式」，服务端版本同步为「未连接」。
- 退出登录回到登录页不再误显示「未连接」，状态统一由 `/api/ping` 驱动。
- 启用本机编译：`scripts/build-ios-local.sh` 一键出未签名 ipa。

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

## 三方预览组件（MIT）

Office 预览走 WKWebView + 自定义 scheme（`accdoc://doc/...`），资源放在 `Resources/web/`，随包发布：

- `docx-preview.min.js` 0.3.5 — Word 分页渲染（A4 分页、页眉页脚、页边距、表格框线），MIT
- `jszip.min.js` 3.10.1 — docx-preview 依赖的 ZIP 解析，MIT
- `xlsx.min.js` 0.18.5（SheetJS）— Excel 单元格/合并/列宽/数字格式，Apache-2.0

渲染在 `Sources/OfficePageView.swift`：`docx` 用 `docx.renderAsync(..., {breakPages:true})` 后按页面宽度 `transform: scale()` 整页缩放（不用 `zoom`，避免 iOS 自动放大文字）；`xlsx` 用 SheetJS 自己拼表格 + 工作表页签。旧的 `DocxHTML.swift` / `XlsxHTML.swift` 保留作离线兜底代码，不再参与预览。
