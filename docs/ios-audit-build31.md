# ACC-iOS 源码审计报告（build 31）

审计对象：`native-ios/Sources`（66 个 .swift 文件，24,112 行）
审计方式：全量 clean build 抓告警 + 死代码静态扫描 + 风险模式扫描（`try!` / `as!` / 强制解包 / 数组下标 / 并发 / 凭据存储）+ 人工逐项核对
结论：代码整体健康（`try!` 0 处、`as!` 0 处、`fatalError` 仅 1 处标准写法、KVO 配平、耗时解析均在后台线程），本轮清掉 620 行死代码、修掉 3 类真实隐患，编译告警从约 96 条降到 49 条。

## 一、已删除的无用代码（共 620 行 + 2 个整文件）

| 位置 | 内容 | 判定依据 |
|---|---|---|
| `Sources/XlsxHTML.swift` | 整个文件（130 行，`enum XlsxHTML`） | 全仓仅定义处出现一次 |
| `Sources/ChkEngine/DocxReader.swift` | 整个文件（96 行，`struct DocxReader`） | 同上 |
| `ACCTheme.swift` | `ACCIconButton` / `ACCPill` / `ACPPrimaryButton` | 旧版按钮组件，全部被 ACCGlass 体系取代后无人引用 |
| `AboutView.swift` | `AboutInline` | 关于页改卡片框架后废弃 |
| `AdminCenter.swift` | `AdminTrashView` | 回收站已并入新管理页，旧视图残留 |
| `RootView.swift` | `SkeletonView` | 骨架屏方案弃用后的残留 |
| `LocalPackages.swift` | `LocalPackagesView` | 页面已重做，旧视图残留 |
| `ChkEngine/XLSX.swift` | `XLSXSheet` | 解析层旧结构体，被 `CmpCols` 取代 |

> 删除后已重跑 xcodegen 生成工程并全量编译通过，模拟器实际启动核对无异常。仓库有 git（基线 commit `1a5432c`），如需回退可随时取回。

## 二、已修复的真实隐患

1. **文件加密密钥可能变成全 0（等于不加密）** — `FileStore.swift`
   原写法 `SecRandomCopyBytes(kSecRandomDefault, 32, &bytes)` 未检查返回码；系统 CSPRNG 调用失败时 `bytes` 保持全 0，仍会被写成"密钥"，所有本地加密文件形同明文。
   已改为 `SystemRandomNumberGenerator` 逐字节生成 32 字节（系统级 CSPRNG，无失败分支），并保留原有 `secretKey` 读取逻辑，老数据继续可读。

2. **`Error` 转字符串的恒真判断（16 处）** — 多处 `ChkToolsNative`、`ChkNativeRunner` 等
   原写法 `(error as? CustomStringConvertible)?.description ?? "\(error)"`，`Error` 本身必然可转 `CustomStringConvertible`，条件转换恒成功，拼出来的反而是 `Optional("...")` 之类的调试描述。
   已统一改为 `String(describing: error)`，报错文案干净。

3. **`?? ""` 用在非可选值上（7 处）** — `ChkToolsNative.swift` 报告取数块等
   `r.input.map { ... } ?? ""` 左侧已是 `String`，右侧永不生效，属于重构时遗留的死分支，已清理。

4. **主线程隔离常量被后台线程直接读取（`v4Host` / `v6Host` / `anyHost`）** — `AppModel.swift`
   这三个是 `@MainActor` 类里的 `static let`，Swift 6 语义下从非隔离上下文读取是编译错误，当前 Swift 5 只是告警但确实存在跨线程访问。已加 `nonisolated` 标注（纯常量，无状态，安全），告警清零。

5. **未使用的局部变量（3 处）** — `DocxHTML.swift` 的 `pgH` / `marT` / `marB`，赋值后从未使用且无副作用，已改为 `_ =` 丢弃。

## 三、剩余问题与建议（按优先级，未擅自改动）

| 优先级 | 问题 | 位置 | 建议 |
|---|---|---|---|
| 中 | 文件加密密钥、会话 token 存在 `UserDefaults`（明文 plist，越狱或备份可读） | `FileStore.swift:118`、`AdminAPI.swift:18-28` | 迁 Keychain，需做"先读 Keychain → 回退旧 UserDefaults → 写回迁移"，否则老用户已加密附件会读不出。涉及数据兼容，建议单独一轮做并做回滚预案 |
| 中 | 动态拼接的 `URL(string:)!`（13 处，其中 4 处基底来自用户可改的服务器地址） | `AdminTools.swift:89`、`CaptchaView.swift:39/67`、`AdminRecords.swift:299` | 服务器地址里多一个空格或中文就会崩。改成 `guard let url = URL(string:) else` 返回错误提示 |
| 中 | Swift 6 `Sendable` 捕获告警约 36 条（`why`/`typeGuess`/`placeGuess`/`scale`/`rep`/`annexList`） | `ChkToolsNative.swift:160`、`946` 等 | 实测逻辑安全（局部变量在闭包内产生，最后 `await MainActor.run` 回主线程赋值），但升级 Swift 6 会直接编译失败。建议把结果收进一个 `struct LoadResult: Sendable` 一次性传出 |
| 低 | 字符串插值里塞可选值（12 处）会打印 `Optional("x")` | 分散 | 多数是日志；建议 `?? "-"` 显式兜底，顺便让日志可读 |
| 低 | `print(` 29 处未包 `#if DEBUG` | `AppModel` 8、`ChkToolsNative` 7、`AdminRecords` 4、`RootView` 4、`MoreView` 3 | Release 包仍在打日志，建议统一收进 `#if DEBUG` 或换成统一 logger |
| 低 | 数组 `[0]` 取值 39 处 | 已抽查 | 关键处（`ChkModel:429/579`、`RepData:283`）都有 `isEmpty` 前置保护；`ReportAnnex:92` 的 `p.vals[0/1]` 与 `OfficePageView:405` 的 `names[0]` 依赖上游数据形状，异常工作簿仍可能崩，建议加 `count >= 2` 保护 |
| 低 | `TARGETED_DEVICE_FAMILY` 仍为 `1,2` | `project.yml` | 若确定只做 iPhone，改 `1` 可再省 0.7–0.9MB；iPad 会转兼容模式运行 |

## 四、安全性核对（正常项）

- `Info.plist` 未开启 `NSAllowsArbitraryLoads`，ATS 默认开启，全部走 https。
- WebView KVO 观察在 `WebController.deinit` 正确 `removeObserver`，无泄漏。
- 附表解析、报告生成等重活均走 `Task.detached(priority: .userInitiated)`，不阻塞主线程。
- 无 `try!`、无 `as!`、无 `fatalError` 业务路径（仅 `required init?(coder:)` 标准写法）。

## 五、本轮产物

- 源码：删除 620 行死代码 + 2 个无用文件，修复 5 类隐患，全量编译 0 error。
- 安装包：`build/ACC-1.0.0(build 31)-ios-unsigned.ipa`、`build/ACC-1.0.0(build 31)-ios-trollstore.tipa`（各 5.8MB）。

---

## 六、build 32 追加修复（按建议继续做的一档）

1. **线路诊断的地址拼接待强制解包** — `AdminTools.swift`
   `URL(string: base + "/api/ping")!` 中 `base` 来自线路列表，地址里只要夹一个空格或中文就崩溃。已改为 `guard let`，非法地址时该行直接标记"地址无效"并继续下一条线路。
2. **图形验证码两处取地址** — `CaptchaView.swift`
   `/api/captcha/new`、`/api/captcha/check` 同为动态拼接，已改安全解包：加载失败提示"服务器地址无效，请检查线路设置"，校验失败返回同一句错误而不是崩溃。
3. **报告原件下载的 id 编码** — `AdminRecords.swift`
   `id.addingPercentEncoding(...)!` 失败时（极少数非法字符）会崩，已改为 `?? id` 兜底，外层 URL 解包失败则跳过该线路。
4. **`ReportAnnex` 的 `vals[0]/[1]`、`feeAnnex` 的 `v[0..5]`/`t[0..5]`** — 逐处核查后确认**结构上安全**：`projectRows` 的 `vals` 长度等于传入 `cols` 个数（调用处固定 2 列或 9 列），费用表的数组固定 6 列，`total` 缺省时回退到 `rep` 的 6 个字段。未加冗余判空，避免给纯函数塞噪音。

剩余两项较大改动仍按原计划单独排期：Keychain 迁移（涉及老数据兼容）、Swift 6 `Sendable` 结果结构体重构。build 32 包体 5.8MB，未变化。

---

## 七、build 33：凭据迁移钥匙串 + Swift 6 并发治理

### 1. 会话凭据迁 Keychain（新增 `Sources/SecretStore.swift`）

- 迁的对象：`acc.sid`（登录会话 id）、`acc.apiToken`（站点接口令牌）。两者原来都是 `UserDefaults` 明文，iTunes/Finder 备份、越狱环境可直接读。
- 实现：同步钥匙串读写 + 进程内缓存（`NSLock` 保护），不走 `AccKeychain` 那条 0.8s 超时通道——它挂在网络请求构造路径上，不能被拖慢。
- **兼容与回滚**：首次读不到钥匙串值时读旧 `UserDefaults`，写进钥匙串并**回读校验**，确认写成功才删除明文副本；钥匙串若不可用（自签/巨魔换签名重装会触发 `errSecMissingEntitlement`），自动回落到原来的明文存储，行为和旧版一致，不会因为迁移丢登录态。
- 明确**不迁**文件加密密钥（`acc.deviceSecret`）：它的用途是解密本机历史核查结果与报告，一旦钥匙串失效就永久读不出。当前 iOS 沙盒 plist 本身受数据保护，迁移收益远小于丢数据的风险，保留现状并在此记录决策。

### 2. Swift 6 并发告警清零

`ChkToolsNative.load()` 原来在 `Task.detached` 里声明 `rep / annexList / scale / typeGuess / placeGuess / why` 六个 `var`，再被 `MainActor.run` 闭包捕获，Swift 6 会直接判编译错误。改法：

- 新增 `private struct LoadPayload: @unchecked Sendable` 一次性承载解析结果；
- 后台闭包内先组装 `p`，再 `let payload = p` 用不可变值传回主线程；
- 原 `MainActor.run` 里约 40 行赋值逻辑抽成 `@MainActor private func apply(_:)`。

`Sendable` 捕获告警 40 条 → 0。真机验证：`-repAuto` 实跑"从服务器取附表原件 → 解析 → 预填 → 生成报告"，送审 4,239,234.31 / 审定 3,778,595.74 / 核减 460,638.57 与线上一致，链路正常。

### 3. 顺手修出的两个真 bug

- **CSV 导出会写出 `Optional("123.45")`**：`ChkToolsNative.csv()` 里三个可选金额直接插值，导出的送审金额一致性表格里金额列全是 `Optional(...)`。已改 `?? ""`。这也是那 12 条"可选值插值"告警里唯一影响用户可见输出的地方。
- **编审依据默认值失效**：`quota = last.quota.isEmpty ? (RepGuess.quota(for: type) ?? ReportDoc.defaultQuota) : last.quota`，而 `RepGuess.quota` 早已改成返回非可选 `String`，`??` 右侧永远不生效，类型认不出时编审依据会是空串。已改为显式判断 `q.isEmpty` 才落 `ReportDoc.defaultQuota`。

### 4. 本轮结束后告警状态

全量 clean build 仅剩：`A 1024x1024 app store icon is required`（上架用 marketing 图标已挪到 `DesignAssets/marketing-icons/`，侧载包不需要）、`Metadata extraction skipped, no AppIntents`（无 AppIntents 依赖，属正常提示）。业务代码告警 0 条。

## 八、build 34：关于页对齐 + iOS 16 状态栏遮挡

### 1. 关于页与设置页框架不一致（问题回归）
现象：设置 / 文件管理已是「滚动卡栈」，关于页仍是系统 List，行内边距 20pt、分组标题缩进与卡片栈（横向 16pt + 标题 leading 4pt）不同轨，观感"文字和上面不齐"。

处理：`AboutView.swift` 整体改写为 `ScrollView + VStack(spacing: 14)`：
- 品牌卡 `heroCard`：84pt 图标 + 爱查查 + 副标题，`.accGlass(radius: 22)`；
- `group("开源")`：GitHub 仓库 / 镜像访问（国内加速）/ 开源许可，行组件与设置页同参（`.padding(.horizontal, 16).padding(.vertical, 13)`），分隔线 `.padding(.leading, 52)`；
- `group("版本")`：版本号 / 开发者 / 版权。

同类仍是系统 List 的页面（AccountSelfView、AdminCenter、AdminRecords、GlobalSettingsView、LocalPackages、LicensesView）本轮未动，属后续统一项。

### 2. iOS 16–25 滚动内容顶进状态栏
根因：四个 Tab 页都 `.toolbar(.hidden)`，`ACCHeader` 放在 ScrollView 内容里。iOS 26 由系统提供滚动边缘模糊，滚动时标题会被柔化淡出；iOS 16–25 没有这层处理，文字直接压在时间 / 电量上。

处理：新增 `TopStatusScrim`，仅在 `#available(iOS 26.0, *)` 为假时渲染：
- `.ultraThinMaterial` 矩形，高度取 key window `safeAreaInsets.top`（兜底 47），旋转时重读；
- `.offset(y: -height)` + `.frame(maxHeight: .infinity, alignment: .top)` 贴到屏幕物理顶端，`.allowsHitTesting(false)`；
- 底部 0.78 处开始渐隐的 mask，让磨砂条与内容衔接无硬边。
iOS 26/27 分支完全不渲染，观感零变化（已用默认启动对照截图确认）。

调试钩子（DEBUG 专用，Release 不生效）：`-forceScrim` 在 iOS 26 上强制显示该条，`-scrimTint` 把它染成 35% 红以便验证位置与层级。

### 3. 事故披露：RootView.swift 尾部误截断
改 `TopStatusScrim` 时脚本用切片拼接写入，把 `RootView.swift` 尾部整体截掉，`MainTabBar`、`FailView`、`SplashView` 三个结构体丢失，编译报 `cannot find 'MainTabBar' / 'SplashView' in scope`。本地无快照、全盘只有旧版副本，最终以 `git show HEAD` 的原文为基底重建，并补回本轮改动（底栏玻璃分支、FailView 节日背景、SplashView 节日版）。`SkeletonView` 属已批准的删除项，未恢复。重建后编译通过，四页 + 启动页 + 关于页截图复核正常。

### 4. 产物
- `ACC-1.0.0(build 34)-ios-unsigned.ipa` / `-ios-trollstore.tipa`，各 5.8MB；
- 复核截图：关于页卡片版、春节启动页、圣诞启动页、常规启动页、磨砂条染色（红色仅覆盖状态栏高度）。

---

## build 35（2026-12-20）：一键生成报告产出修正 + 生成过程浮窗

### 1. 勾选配套文件却得到一个「大体积乱码 Word」
根因两层，缺一层都不会复现：

1. **预览 / 分享拿到的是磁盘密文。** `.reports`、`.checks` 分类在 `FileStore.save` 里走 AES-GCM 加密落盘（文件头 4 字节 `ACCE` + 12 字节 nonce + 密文 + 16 字节 tag）；旧的 `finish()` 直接把 `FileStore` 返回的磁盘 URL 交给 `PreviewHub.open`。于是 QuickLook、WPS、微信收到的都是加密二进制，外观就是乱码。文件管理里点开是正常的，因为它走的是 `decryptedURL`，两条路径不一致才让问题看起来只出现在「刚生成完」。
2. **手机上从来没有打包逻辑。** 网页版勾配套文件是产出一个 zip，`generate()` 只是把正文 / 接收函 / 回执 / 各表逐份保存（一次 9~10 个散文件）。再加上 `ReportDoc.build` 把附件表整表嵌进正文、`ZipWrite` 只 store 不压缩，正文单文件就 1.2MB，观感上就是「一个很大的 Word」。

修复：
- `FileStore.plainURL(_ url: URL)`：读文件判断 `ACCE` 魔数，是密文就解密、以原文件名写进 `tmp/acc-preview/`，明文则原样返回原路径；`decryptedURL` 与它共用新增的私有 `plainCopy(_:name:)`，两条预览路径不再各写一套解密。
- `generate()` 同时维护 `packItems`（正文 + 接收函 + 回执 + 各表去前缀名 + `建设工程确认表/<名>`），逐份仍存「报告」分类（文件管理可用性不变）。
- `ReportPack.stripBase(_:_:)`：配套文件名去掉「报告名-」前缀，与网页导出口径一致。
- `finish()`：`packItems.count > 1` 时打成 `<报告名>.zip` 存进「报告」，Toast 追加「配套文件已打包成 zip（147 KB）」；只生成正文则不打包。
- `ZipWrite` 升级：`import Compression`，`compression_encode_buffer` + `COMPRESSION_ZLIB` 输出裸 deflate，条目 >256 字节且能压就 method 8；文件名非 ASCII 置 general purpose flag `0x0800`（本地头与中央目录一致），`version needed` 随 method 取 10 / 20。

效果：正文 1.2MB → 28KB，整套 zip 147KB。解密后用 Python `zipfile` 校验：`flag_bits=0x800`、全条目 `compress_type=8`、`testzip()=None`，条目名与网页版一致（含 `建设工程确认表/` 子目录）。注意 macOS 自带 `unzip` 不认 bit 11，中文名显示乱码属工具限制，Finder / 7-Zip / Windows 正常。

### 2. 生成完预览不弹
`PreviewHub.open` 在生成页 sheet 仍打开时调用，`fullScreenCover` 与 sheet 抢同一个 presenter 被系统拒绝，表现为「什么也没弹」。改为 `finish()` 先算明文，再 `post(.accReportDone, object: plain)`；`ReportGenView` 收到后先 `dismiss()` 关自己，0.45s 后 `PreviewHub.open(url)`。

### 3. 生成过程文字搬进浮窗
`ReportFormModel.progress: String` → `steps: [String]`（保留 `var progress { steps.last ?? "" }` 兼容读法）+ `push(_:)`（去重、最多 8 条）。沿途推入：报告正文…／已生成（28 KB）／接收函…／回执…／读取附表原件…／服务端回调的「正在生成X表…」／打包配套文件…／生成完成。新增 `GenHUD`：顶部 `ProgressView` + 标题 + 副标题（文件名）+ 分隔线 + 可滚动步骤日志，完成项绿勾、当前项主题色虚线圈，`ScrollViewReader` 随 `steps.count` 自动滚到最新，高度上限 128；列表里原来那行进度文字删除。

踩坑：步骤文字用 `Color.secondary` 在 `.regularMaterial` 玻璃卡里**完全不可见**（只剩勾号），已改 `Color.primary.opacity(0.62)` 并在代码处留注释；此坑用红/绿染色截图定位确认过是颜色而非布局问题。

### 4. 调试钩子（均在 `#if DEBUG` 内，Release 不生效）
- `-repAuto`：打开生成页 → 选第一条通过记录 → 勾全 7 项 → 生成；并自动补必填（建设投资 1000、开工 2026-1-10、竣工 2026-11-20、作业 2026-11-21~12-18）。
- `-hudDemo`：直接灌 4 条 steps 并置 `busy=true`，用于截浮窗（真生成 2~4 秒完成，连拍常抓不到）。

### 5. 产物
- `ACC-1.0.0(build 35)-ios-unsigned.ipa` / `-ios-trollstore.tipa`，各 5.8MB；
- 复核截图：浮窗步骤日志（终版配色）、生成结束自动弹出的明文正文预览（标题栏 `…算审核报告.docx 28 KB`）、报告目录 10 份文件 + 147KB zip。

---

## build 36（2026-12-20）：生成页滚动白带 / 取数栏精简 / 压缩包分类 / 不再自动预览

### 1. 生成页上滑时顶部出现白色横条（用户反馈“输入框背景变白”）
排查：逐层 dump 了窗口里的 `UITextField`（`backgroundColor=nil`、`borderStyle=0`，父链 `UIKitPlatformViewHost / CellHostingView / ListCollectionViewCell` 底色全为 nil），确认不是输入框自己画的白底。把 List 滚到中间（`setContentOffset` 到 560、到底）后截图，白色块稳定出现在导航标题下方，底边是硬边——是 iOS 26/27 给列表加的**滚动边缘效果**（`scrollEdgeEffect`）：它按导航栏底色取白，页面本身是渐变玻璃，于是滑到中间就压出一条白带，卡片/输入行滚到这条带下面就被涂成白色。

处理：`ACCTheme` 新增 `accNoTopScrollEdge()`，iOS 26+ 走 `scrollEdgeEffectStyle(.soft, for: .top)`（旧系统无此 API 且没有白带，直接跳过）。硬边白带变成跟随内容渐隐的软过渡，静止状态观感不变。已在 iOS 26.2 与 iOS 27.3 两个运行时滚动截图比对。

### 2. 「附表取数」数据栏下线
生成页里“项目数 / 送审合计 / 审定合计 / 核减合计 / 应扣审核费 / 审核费”六行属于只读回显，生成并不需要，删掉；“项目名称”并入上方记录卡片的说明行，页面少一整块卡片，直接进“报告编号与落款”。

### 3. 文件管理新增「压缩包」分类
`AccCat` 增加 `zips = "压缩包"`，位置在「报告」与「安装包」之间；目录 `Documents/爱查查/压缩包/`，同样加密落盘（`encrypted` 含 `.zips`），图标 `doc.zipper`。一键生成报告勾了任意配套文件时打的 zip 从「报告」改存这一栏；正文与各表仍逐份留在「报告」。文件管理顶部总数改为 `AccCat.allCases` 求和，不再漏算。

### 4. 生成完不再自动弹正文预览
`finish()` 里删掉解密 + `PreviewHub.open` 的自动弹出，只发 `.accReportDone` 让生成页自己关闭；成果统一落在「文件管理」，要看再点开。原“sheet 与 fullScreenCover 抢 presenter”的历史问题一并消失。

### 5. 调试钩子（DEBUG，Release 不生效）
`-repOpen`（只打开生成页载入记录、不生成，用于核对排版）、`-fileCat 压缩包`（文件管理直接落在指定分类）。排查白带时临时加的 `TFDebug`（输入框底色 dump、`setContentOffset` 滚动、`-genY`）与焦点复现代码已全部删除。

### 6. 产物
`ACC-1.0.0(build 36)-ios-unsigned.ipa` / `-ios-trollstore.tipa`，各 5.8MB。复核截图：26.2 与 27.3 滚动后的顶部过渡、取数栏删除后的生成页、文件管理五栏与「压缩包」列表（147 KB zip）、生成结束后回到附表核查（无预览弹出）。

---

## build 37（2026-12-20）：一键生成报告弹窗「半屏发灰 / 上滑变白」

### 1. 现象
用户同一台手机两张截图：刚点开「一键生成报告」时 sheet 停在 74% 高度，卡片与文字整体蒙一层灰；上滑展开到接近全屏后，同一批卡片变纯白。问是不是 bug。

### 2. 根因
`CardSheet` 用的是 `presentationDetents([.fraction(0.74), .large])` 两档。iOS 26/27 把**非全屏高度的 sheet** 交给玻璃合成层处理：列表单元格（`insetGrouped` 的系统玻璃行底）取的是该 sheet 背后被 dim 的父页作为采样底，于是半屏时行底呈灰紫；同一批内容在 `.large` 时铺满屏幕、采样底换成 sheet 自己的浅色渐变，行底恢复纯白。所以不是输入框自己画的底，也不是 `ACCModalBackground` 不生效。

逐项排除（都只改一处再截图取色）：
- 采样数值：`.fraction(0.74)` 下行底 `(222,224,239)`，`.large` 下 `(255,255,255)`；
- 去掉 `ACCGlass` 的 `.ultraThinMaterial`（改纯色渐变）→ 观感不变，证明不是卡片材质；
- 去掉 `.accSheetBackground()`（不设 `presentationBackground`）→ 观感不变，证明也不是弹窗底色层。

### 3. 处理
`CardSheet` 的 detent 收敛为单档 `.presentationDetents([.large])`：弹窗一打开就是全屏高度，卡片从第一帧起就是白色，不再出现「半屏一套、全屏另一套」。下拉仍可关闭，顶部拖动条保留。历史记录 / 送审 / 生成三个 sheet 同一套逻辑，一并统一。

### 4. 验证
- iOS 26.2（iPhone 17 Pro 模拟器）与 iOS 27.3（Pro Max 模拟器）：`-repOpen` 打开即为全屏，行底取色 `(255,255,255)`，无灰雾；
- `-repAuto` 跑完整轮：7 项配套全勾 → 报告目录写入 docx/xlsx → 「压缩包」写入 2 个 zip → 生成页自动关闭回到附表核查，无预览弹窗（确认 `dismiss` 在 `CardSheet` 包裹下仍正常）。

### 5. 调试钩子变化
`RootView` 的 `-repOpen` 调试入口改成直接走 `CardSheet { ReportGenView() }`，与线上点「一键生成报告」的承载方式一致，便于以后复现弹窗层问题。

### 6. 产物
`ACC-1.0.0(build 37)-ios-unsigned.ipa` / `-ios-trollstore.tipa`，各 5.8MB。

---

## build 39（2026-12-20）：附表核查参数同步网页版 v1.9.215 + 设置/关于页行对齐

### 1. 对照基准
网页版线上包（`2026-12-10/new-chat-1` 的 `assets`，改到 20:10）与 `ACC-源码存档-v1.9.215.zip` 逐字一致；`v1.9.212 → v1.9.215` 关于「参数」的差异只有三处：
① 核查参数导出新增「审计费最低收费（元）」行；② 最低收费支持填 0（不设下限），层级提示行随之改写；③ 关窗（✕／Esc／重算后自动关）把「审计费最低收费」输入框与层级提示行拉回真正生效的参数。
其中 ① 的数值口径 iOS 端早已有（`ChkCfg.minFee`、`ChkChecks` 里 0 即不设下限），本次补的是 ② 的展示口径与 ③ 的「草稿」语义。

### 2. 层级提示行：两档同时显示，只切高亮
原来是「当前档一行」（`最低收费 1500 × 86.8% = 1302 元`），切层级时这一行整句换掉。改为网页版口径：省级 86.8% 与武汉市级 90% 两行常在，当前档加 ● 前缀、主题色加粗，另一档灰色；数值随「审计费最低收费」「收费折扣」实时重算（当前档用实际折扣，另一档用该层级默认折扣，便于对照），填 0 时两行都写「未设最低收费（填 0），按公式测算」；下面补一行说明「切换后「收费折扣」自动同步，实际折扣不同可在「参数修改」中手工调整」。金额格式与网页版一致：最低收费整数不带小数、折扣一位小数、金额两位并带千分位（新增 `ChkNum`）。

### 3. 参数弹窗改为草稿制（关窗即作废）
原来六个输入框直接绑 `ChkModel` 的生效值：改了不点「重新核查」，值也已经写进模型，主页面提示行跟着变，但实际核查口径没变——正是网页版 v1.9.215 要修的那种「改了没生效、界面却像生效」的错位。现在弹窗内是 `@State` 草稿（`onAppear` 从生效值载入），只有点「重新核查」才 `commitDraft()`：按网页版 `readParams` 的口径规范化（容差补两位小数、最低收费整数化、非法值回落生效值）后写回、推给网页引擎、关窗并按需重跑上一份表；✕ 或下滑关闭一律作废。最低收费行下方新增「预演：1500×86.8%＝1,302.00 元」，边改边看下限。副标题也改成「改完点「重新核查」才生效，直接关闭不改动参数」。

### 4. 参数弹窗同样收敛为单档全屏
`ChkParamsSheet` 原来也是 `[.fraction(0.74), .large]`，与 build 37 修的生成页白灰问题同源，一并改成 `.large`。

### 5. 设置页 / 关于页行对齐
- 设置页「外观 → App 图标」那行用 28pt 图标，图标列比别的行宽 4pt，文字整体右移；改成 24pt 后与「修改密码 / 全局设置 / 联系作者 / 关于」同列（取色扫描：改前三行文字起点 206px，「App 图标」212px；改后全部 206px）。
- 关于页「版本」组（版本号 / 开发者 / 版权）没有图标，标签贴在卡片左缘；补 24pt 占位后与上面「开源」组（GitHub 仓库等）同列。

### 6. 调试钩子
新增 `-setBottom`（DEBUG）：进设置页后把列表滚到底，用于截图核对最后几行的对齐；配套 `ScrollViewReader` + `#if DEBUG` 判定，Release 不生效。

### 7. 产物
`ACC-1.0.0(build 39)-ios-unsigned.ipa` / `-ios-trollstore.tipa`，各 5.8MB。复核截图：附表核查层级卡（两档提示 + 说明行）、参数弹窗（六项 + 预演 + 重新核查）、设置页底部三行与 App 图标行同列、关于页版本组同列。

## build 40 — 设置页「关于」按字位排（关=第1字位，于=第4字位）

用户口径（逐字）：设置页面「关于」两个字，关字放在第一个字位，把于字放到第四个字位，就是与第四个字位与上面的「联系作者」的者字对齐。

之前两轮误解：build 39 当成「行内左对齐」问题处理（App 图标 28→24、关于页版本组占位），用户否决——三行文字起点本来就同为 206px，问题不在行首列。

实现（`native-ios/Sources/MoreView.swift`「关于与更新」组第三行）：

```swift
(Text("关") + Text("\u{3000}\u{3000}") + Text("于"))
    .foregroundStyle(ACCTheme.ink)
```

- 单个全角空格 U+3000 的字宽 = 一个汉字格，两个即把第二个字推到第 3→4 格位置，等价于「关于」拆开占 1、2、3、4 格，于落在第 4 格。
- 改动只作用于文本，不动图标列宽（24pt）与 HStack spacing（12），因此行首「关」仍与「检查更新」「联系作者」同列。

像素核验（1206×2622 全分辨率，CoreGraphics 扫亮列）：
- 「联系作者」：联 206-248、系 254-294、作 301-342、者 348-389（字距 47.5px ≈ 字宽）。
- 「关于」：关 215-238（中心 226.5，联中心 227 → 第 1 格）、于 351-386（中心 368.5，者中心 368.5 → 第 4 格，完全同列）。

产物：`build/ACC-1.0.0(build 40)-ios-unsigned.ipa`、`build/ACC-1.0.0(build 40)-ios-trollstore.tipa`（各 5.8MB）。

## build 41 — 关于页去掉分组小标题、版本落款回归旧样式

用户口径：①「关于界面，第一个页面中的开源版本的文字不要」→ 确认指「开源」「版本」两个分组小标题；②「下面的版本号的显示怎么变成这样了呀？回归之前的样式」。

根因：build 39/40 期间把 AboutView 从系统 `List` 改成与设置页统一的「卡片 + 分组标题 + label/value 信息行」框架，于是多出「开源」「版本」两个标题，版本信息也从居中的三行小字变成「版本号 / 开发者 / 版权」三行 label-value。用户要的是卡片保留、标题与信息行不要。

改动（`native-ios/Sources/AboutView.swift`）：
- `group(_:content:)` → `card(content:)`，去掉标题 `Text`；「开源」卡调用点同步改为 `card { }`，卡片本体（三行、分隔线、24pt 图标列）不变。
- 删除「版本」卡与其 `infoRow("版本号"/"开发者"/"版权")`，改为 `footNote`：`Version 1.0.0（41）` 等宽 12pt + `Developed by TB` + `© 2026 TB.ALL rights reserved`，居中、间距 6，颜色 `ACCTheme.muted`（后两行 0.75 透明度），即改造前的样子。
- 清掉不再引用的 `infoRow(_:_:mono:)`。

核验：iOS 26.2 模拟器 `-about` 截图，卡上方无标题、底部为居中三行落款。

产物：`build/ACC-1.0.0(build 41)-ios-unsigned.ipa`、`build/ACC-1.0.0(build 41)-ios-trollstore.tipa`。

## build 42 · 二级卡片弹层高度跟着内容走

**用户口径**：「优化二级卡片式弹出菜单的话，高度按照内容调整一下，下面不要空太多，如果是那种生成式的上拖的话，根据拖动的内容直接拉高。」

**结论**：short 卡片不再死撑全屏。

改动：
- `ACCTheme.swift` 新增 `ACSheetFitKey` + `ACAutoSheetMod` + `.accAutoSheet(minHeight:topGap:)`：用一份隐藏探针量出内容自然高度，据此给 `.height(h)`；内容超过上限时额外挂 `.large`，继续上拖能放到全屏；探针量不到（内容里带 NavigationStack/List）时退回 `.large`，宁可铺满也不压成一条。
- `ChkView.swift` · `ChkParamsSheet`（参数修改）→ `.accAutoSheet(minHeight: 320)`，卡片高度 600 左右，底部的空白没了，「重新核查」紧贴内容。
- `ContactAuthorSheet.swift`：NavigationStack 里的偏好传不出来，改为在内容 VStack 上量真实高度（`hugH`），detent = `hugH + 30`（实测 568 → 598），二维码和说明完整露出。
- `AboutView.swift` 加可选 `hug: Binding<CGFloat>?`；`MoreView.swift` 的「关于」sheet 用 `.height(aboutHug + 24)`（实测 543 → 567）。
- 未动：`CardSheet`（核查记录／送审金额／一键生成报告，List 型内容本来就铺满）、设置页 `SheetHost` 各二级页、`CmpView`/`AdminTools` 的 medium+large。
- DEBUG 调试钩子：新增 `-contact`（打开联系作者）、`-about` 改走设置页真实入口、`-sheetProbe`（左上角显示量得的高度）。

**验证**：iOS 26.2 模拟器（iPhone 17 Pro）截图 `final_params_s.png` / `contact3_s.png` / `about_real_s.png` / `final_rep_s.png`；参数卡 600pt、联系作者 598pt、关于 567pt，均无裁切、无大片留白；生成页维持全屏。

**产物**：`ACC-1.0.0(build 42)-ios-unsigned.ipa`、`ACC-1.0.0(build 42)-ios-trollstore.tipa`（各 5.8MB，entitlements 含 `group.com.acc.tb`）。

## build 43 · iOS 16 自绘底栏加渐隐磨砂（页面不再被硬切）

**用户口径**：「在 iOS 16 上面这个底部的 Tab 栏往下滑的时候，页面切割的太突兀了，能不能和上部通知栏一样搞个渐变或者模糊？」

**根因**：iOS 26 以下走自绘底栏（`legacyTabs`），内容区用 `.padding(.bottom, MainTabBar.height)` 让出 82pt，ScrollView 就在这条线上**硬裁**，最后一行被切一半、下面再接一条页面底色，观感是“一刀切”。iOS 26 由系统 TabBar 自己做滚动边缘模糊，所以只有 16–25 有这个问题。

**改法**：加 `BottomScrim`（`RootView.swift`），叠在内容之上、TabBar 之下：
- 高度 = 底栏 82 + 底部安全区 + 16（羽化），底对齐；
- `.ultraThinMaterial` + 竖向 `mask` 渐变：上沿透明、26pt 内到满，把最后一行“糊”掉；
- 和顶部 `TopStatusScrim` 同一套思路与材质，两端口径一致；
- `WindowSafeArea` 补 `bottom`，旋屏后重读。

**排查过程里试过又回退的**：把 `.padding` 改成 `safeAreaInset{Color.clear}` 让内容从底栏后面掠过——硬切线确实没了，但内容会从底栏下方的 8pt 缝隙和 Home 指示条区域漏出来（材质是半透明的，糊不住），所以回到 padding + 羽化磨砂。

DEBUG：新增 `-legacyTabs`，可在 iOS 26/27 模拟器上强制走 16 的自绘底栏来核对观感（`TabsHost.forceLegacy`）。

**验证**：iOS 26.2 模拟器 + `-legacyTabs -festival=normal` 截图 `legacy_normal_s.png` / 底部特写 `legacy_normal_bottom.png`：最后一行渐隐进磨砂带，底栏浮在上面，无横切线；节日皮肤 `legacy_c.png` 同样成立。

**产物**：`ACC-1.0.0(build 43)-ios-unsigned.ipa`、`ACC-1.0.0(build 43)-ios-trollstore.tipa`。

**已知取舍**：核查记录进入选择模式时，ChkView 自己的操作条贴在最底部，会被那 16pt 羽化轻微罩到；日常滚动不受影响。

## build 24 · 更新日志（对比线上 build 23）

> 只对比线上 23 版，列用户能感知的变化；代码层面的清理与内部重构不列入。

### 一、整体：三个业务页从网页壳换成原生

23 版的附表核查 / 报告核对 / 文件管理仍然是网页承载，24 版全部改成原生实现：

- 冷启动直接进页面，不再先转圈加载网页；切 Tab 不再白屏，也不再出现「正在重新连接」
- 列表、弹窗、输入框换成系统原生控件，滚动惯性与键盘避让是 iOS 手感
- 断网也能翻本机已保存的核查记录与报告（23 版需先连上站点）

### 二、新增功能

1. **附表核查原生核查**：`.xlsx / .xlsm / .xls` 一次多选导入，解析与判定全在本机完成，不再上传解析；核查记录、选择模式、结果导出、送审金额一致性都在原生页面里。
2. **报告核对**原生页：报告与附表逐项比对、问题清单、结果落文件管理。
3. **文件管理**独立成页：报告 / 附表 / 压缩包 / 安装包分类，本地加密落盘，Word / Excel / PDF 原生分页预览。
4. **一键生成报告**全流程在 App 内完成：正文 + 接收函 + 回执 + 各附表逐份产出；勾选配套文件时自动打成 zip 存进「压缩包」，正文与各表仍留在「报告」。
5. **参数修改**（附表核查内）：六项参数 + 审计费最低收费，项目层级省级 / 武汉市级两档同时对照，改完点「重新核查」才生效。
6. **设置页新增「外观」**：
   - App 图标 6 套随时切换 —— 液态玻璃、品牌蓝、深蓝·调浅、原版深蓝、圣诞、羊年春节；
   - 节日皮肤开关：圣诞（松绿 + 红柄）、春节（中国红 + 烫金），页面底色、卡片、文字、强调色、启动页一起变。
7. **登录凭据迁钥匙串**：会话 id 与接口令牌从明文 plist 移到 Keychain，备份和越狱环境读不到；换签名重装读不到时自动回退，不会丢登录态。

### 三、修复

1. **生成出来的报告是「大体积乱码 Word」**：预览/分享拿到的是磁盘密文。改为先解密再交给系统预览；勾配套文件时打 zip，正文 1.2MB → 28KB，整套 147KB。
2. **生成完不弹预览**：生成页 sheet 与全屏预览抢同一个 presenter，被系统拒绝。改为先关生成页再弹预览；后续版本进一步改成生成完只落文件管理、不自动弹。
3. **生成页上滑出现白色横条**：iOS 26/27 给列表加的滚动边缘效果按导航栏底色取白，压在渐变页面上就是一条白带。改成软过渡。
4. **一键生成报告弹窗半屏发灰、上滑变白**：0.74 高度那一档把背后被压暗的页面当成玻璃采样底。统一收敛为全屏单档，一打开就是白的。
5. **CSV 导出的金额列写成 `Optional("123.45")`**：可选值直接插值，已改。
6. **编审依据默认值失效**：认不出项目类型时编审依据是空串，已改回落默认依据。
7. **文件加密密钥极端情况下可能全 0**（等于不加密）：随机数生成未检查返回码，已换成系统 CSPRNG。
8. **iOS 16–25 滚动内容顶进状态栏**、**底栏处页面被硬切一条横线**：分别补顶部磨砂与底部渐隐磨砂。
9. **动态拼地址的崩溃点**（线路诊断、验证码、报告原件下载）：非法地址不再崩，改提示「地址无效」。

### 四、美化

1. **设置页「关于」按字位排**：`关` 落第 1 字位（与上方「联」同列）、`于` 落第 4 字位（与「联系作者」的「者」同列）。
2. **关于页重做**：与设置页同一套卡片框架 —— 品牌卡 + 开源卡（GitHub 仓库 / 镜像访问 / 开源许可，24pt 图标列）+ 居中三行落款（`Version 1.0.0（24）` / `Developed by TB` / `© 2026 TB.ALL rights reserved`）。
3. **行对齐**：设置页「App 图标」行图标 28→24pt，与其他行同列；关于页版本组补占位后与开源组同列。
4. **二级卡片弹层高度跟内容走**：参数弹窗 600pt、联系作者 598pt、关于 567pt，下面不再留一大片空白；列表类页面仍全屏。
5. **顶部 / 底部磨砂**：iOS 16–25 补上与 iOS 26 一致的滚动边缘处理，列表滚到底不再一刀切。
6. **图标全量重绘**：并新增 6 套可选图标与对应预览图，节日款与皮肤联动。
7. **节日启动页**：圣诞、春节各一套，与皮肤开关同步。

### 五、版本与安装

- 版本号 `1.0.0`，构建号 `24`；更新检测与安装形态（未签名 / 巨魔）匹配规则不变。
- 产物：`ACC-1.0.0(build 24)-ios-unsigned.ipa`（6,081,719 B）、`ACC-1.0.0(build 24)-ios-trollstore.tipa`（6,115,157 B，entitlements 含 `group.com.acc.tb`）。

## build 25 · 底栏去遮罩 + 草稿原地更新（对齐网页版 v1.9.208）

1. **iOS 16–25 底栏去掉磨砂遮罩**：删掉 `BottomScrim`（整段结构体一并移除，含旋屏重读安全区的逻辑），列表滚到底不再有那条渐隐带，只留底栏本体。
2. **底栏改不透明实色**：`MainTabBar` 在 iOS 26 以下从「白色 0.98 半透明」改为纯实色 `#FDFEFF`；节日皮肤用压暗实色 `#1C2126`，滚到栏后的内容整块被挡住，不再透出。
3. **草稿「更新当前草稿」**：对齐网页版 v1.9.208 —— 下拉框先选中一份草稿，再用当前填写内容原地覆盖它（`POST /api/drafts` 带 `id`，服务端校验归属、刷新时间戳），不新增、不占 3 份名额、不挤掉其它草稿；未选中时按钮置灰并提示「先在下拉框选中一份草稿」。服务器不通时同样按 id 更新本机那一份。
4. **草稿动作拆行**：下拉框 + 计数一行，「存为新草稿 / 更新当前草稿」单独一行，避免 iPhone 上挤成一团；原「存草稿」文案改为「存为新草稿」以区分两种语义。

**验证**：Debug 编译通过；iOS 26.2 模拟器 `-legacyTabs` 下附表核查页底栏为实色、无渐隐遮罩（截图 `/tmp/prev_tab0_s.png`）。产物 `ACC-1.0.0(build 25)-ios-unsigned.ipa`（5.8MB，sha256 `f2de0694…`）、`-ios-trollstore.tipa`（sha256 `cd52f6af…`），包内 `CFBundleVersion=25`、`ACCBuildName=25`。

## build 25-1 · 底栏只留描边、去掉底色

- 用户口径：`iOS 26` 上底栏是系统玻璃，16–25 没有；要「跟 26 一样，只是别做透明玻璃」——**栏本体（圆角描边 + 四个图标）保留，把下面那层底色/遮罩去掉**，让页面底色直接透上来。
- 实现：`MainTabBar` 在 iOS 26 以下（含 `-legacyTabs` 调试态）底色改为 `Color.clear`，描边从 0.75 降到 0.45 更轻；阴影由 20pt 厚投影换成 8pt/5% 的极轻一层（无底色时厚投影会在栏下糊出暗斑）。iOS 26 起仍走系统玻璃原样。
- 已知取舍：内容区仍按底栏高度留白，滚到底最后一行会在栏上沿被切一刀（无遮罩后是硬边，不再是渐隐）；若要消掉，需要让内容滚到栏后（文字会从图标下面穿过），等确认要做再改。

## build 25-2 · 底栏让内容滚到卡后 + 去掉大块实时模糊（提帧）

**底栏（用户口径修正）**：白卡本体保留，要消掉的是「内容在卡片上沿被切一刀」。

- `TabsHost.legacyTabs`：四个 tab 不再 `.padding(.bottom, MainTabBar.height)`。各页滚动内容本来就留了 `.padding(.bottom, 104)`，去掉外层留白后内容可以一直滚到卡片后面，`104 > 82+8` 保证最后一行仍能滚到卡片上方，不再被硬切。
- `MainTabBar`：底色从 `Color.clear`（25-1）改回**不透明**白卡（`#FFFFFF → #F8FBFF` 竖向渐变，节日皮肤用压暗实色），内容从卡后穿过时被整块挡住；描边 0.45、阴影 8pt/5% 保持轻量。顺手删掉失效的 `underlineOnly` 开关与「有底色」那条厚投影分支。
- 取舍（已知并接受）：内容会从卡片后面经过，卡片两侧 8pt 与 Home 条区域能看到内容流动；卡片本体不透明，所以图标下不会出现文字。

**滑动掉帧**：iOS 26 上每张卡都叠了 `.ultraThinMaterial`，材质下面又压着 `0.72/0.40/0.56` 的白——实拍几乎看不出模糊，但每张卡在滚动时都要逐帧重算背板（首屏 18 张 `accGlass` + 选择卡片 + 参数分组卡）。

- `ACCGlass`：iOS 26 分支去掉 `.ultraThinMaterial`，改用合成后的等效白度渐变（`0.86 / 0.70 / 0.78`）。数学上等价于「材质 0.5 白 + 原渐变」叠加结果，静态观感一致，成本从实时模糊降为一次静态填充。
- `ChkView` 选择附表核查卡、参数弹窗分组卡：同样去掉材质，按合成色补偿。
- `ACCSoftFill`（小面积按钮/分段底）保留材质不动，避免影响观感，面积小、代价可忽略。

**验证**：Debug 编译通过；iOS 26.2 模拟器 `-legacyTabs` 下附表核查页内容可滚到白卡后、设置页同样（截图 `/tmp/after1s.png`、`/tmp/after_set_s.png`）。产物 `ACC-1.0.0(build 25-2)-ios-unsigned.ipa` / `-ios-trollstore.tipa`，包内 `CFBundleVersion=27`、`ACCBuildName=25-2`。

## build 25-3 · 包名 / 内部版本号 / 显示名三处对齐

- 现象：包名是 `25-2`，但包内 `CFBundleVersion` 还是纯整数 `27`，设置页脚、更新提示、检查更新行都直接把它显示出来，看着像「版本号没跟上」。
- 原因：为了更新比较（只认递增整数），打包时一直把 `CURRENT_PROJECT_VERSION`（27）写进 `CFBundleVersion`，显示名另放在 `ACCBuildName`；但四处 UI 里有三处仍读 `CFBundleVersion`。
- 改法：
  1. `build-ios-local.sh` 归档后统一改写 Info.plist：`CFBundleVersion = 25-3`（主 App 与 `ACCShare.appex` 都改），纯整数另存 `ACCBuildNumber = 28` 供更新比较。
  2. `UpdateCenter.currentBuild` 改读 `ACCBuildNumber`（缺省回退旧字段），`isUpdateAvailable` 的整数比较逻辑不变。
  3. `AppModel.versionText`（设置页脚）、`UpdatePromptView`（更新提示「当前版本」）、`MoreView.updateStateText`（检查更新行）统一显示 `currentBuildName`。
- 结果：包名 `ACC-1.0.0(build 25-3)-ios-*`、包内 `CFBundleVersion=25-3`、`ACCBuildName=25-3`、设置页显示 `1.0.0（25-3）`，四处完全一致。

## 正式发布 · build 25（内部 28）

- 发布页：`ACC-1.0.0（build 25）`，tag `v1.0.0-ios.28`，release id `490302262`，已置顶为 latest。
- 附件：`ACC-1.0.0-build28-ios-unsigned.ipa`（6081904B / `7390d68b…`）、`ACC-1.0.0-build28-ios-trollstore.tipa`（6115237B / `6598148e…`），内容即 25-3 产物，仅改名。
- `native-ios/version.json` → `build: "28"`、`buildName: "25"`；`version-state.json` → `{series:26, iter:0, build:28, releasedSeries:25, releasedBuild:28}`，下一条线从构建号 29 起。
- 顺带修掉 `scripts/version.sh` 在 bash 3.2 下的 `$VER（` 变量名粘连问题（改成 `${VER}`），否则 `publish` 直接报 unbound variable。
- 升级路径：25-3（28）与发布包同号，不提示更新（内容一致，正常）；25-2（27）及更早会提示。

### 发布附件命名修正（build 25 发布当天）

- 附件名跟**发布名**走，不用内部构建号：`ACC-1.0.0-build25-ios-unsigned.ipa` / `ACC-1.0.0-build25-ios-trollstore.tipa`。原来按内部号 28 命名，出现「标题 build 25、文件 build 28」错位。
- `scripts/version.sh publish` 改为用 `${SERIES}` 命名附件，并在标记发布时自动从 `build/ACC-<ver>(build <显示名>)-ios-*` 复制出发布名副本。
- tag 仍保留内部号 `v1.0.0-ios.28`：`parseTag` 会在 GitHub API 分支里把 tag 末尾数字当构建号，tag 写小会让老包误判「已是最新」。
- `version.json` 的 `asset` / `url` / `tipa.*` 同步改为 build25 文件名。

### build 25 正式版重出（构建号 29）

- 原因：25-3 的包（28）直接挂成正式版，装 25-3 的人判不出更新、设置页还显示 25-3。重出一版 `显示名 25 / 构建号 29`，包内 `CFBundleVersion=25`、`ACCBuildName=25`、`ACCBuildNumber=29`（主 App 与 ACCShare.appex 一致）。
- Release `490302262` 的 tag 从 `v1.0.0-ios.28` 改为 `v1.0.0-ios.29`：客户端 `releases/latest` 分支是用 tag 末尾数字当构建号（`parseTag`），tag 与包内 `ACCBuildNumber` 必须相等，否则会「提示更新 → 装完还是旧号 → 反复提示」。
- 附件替换为 29 号包，文件名仍按发布名：`ACC-1.0.0-build25-ios-unsigned.ipa`（6081901B / `c8971805…`）、`-ios-trollstore.tipa`（6115234B / `ee36b277…`）。
- `version.json` → `build: "29"`、`buildName: "25"`；`version-state.json` → `{series:26, iter:0, build:29, releasedSeries:25, releasedBuild:29}`。

## 26-1（构建号 31）：iPad 专项适配

### 问题与根因
- **附表核查选文件闪一下**：原实现把 `UIDocumentPickerViewController` 再套进 SwiftUI `.sheet`，iPad 上出现两次呈现动画（背景先暗+出卡片，选择器再走一次），整页闪白/闪暗。报告核对不闪是因为它本就在卡片里，暗底已存在。
- **弹窗过小、内容被裁**：全工程没有 iPad 分支，沿用 iPhone 的固定 detent 高度和单列满宽。

### 改法
- 新增 `DocPickerLauncher`（`FilePicker.swift`）：从 `connectedScenes` 取最上层控制器直接 `present` 系统选择器，iPad 设 `.pageSheet`；附表核查、送审金额选附表、报告生成选计划表三处全部改为直连 present，删掉外层 sheet。
- `ACCTheme.swift` 新增 `ACCDevice.isPad`、`accPadPageSheet()`（iOS 18+ 用 `.presentationSizing(.page)`）、`accPadContentWidth(760)`、`accFixedDetent()`：iPad 弹窗按整页呈现、内容 760 居中；iPhone 分支保持原样。
- 关于、联系作者弹窗改用 `accFixedDetent`。

### 结果
- iPad Pro 13"(M5)：一键生成报告、联系作者、关于等二级弹窗整页呈现、内容居中可一次看全；iPhone 17 Pro 同页结构与此前一致，手机端零改动。

## 26-2（构建号 32）：iPad 流畅度 + 弹窗宽度收窄

### 流畅度（只对 iPad 生效，iPhone 一行不动）
- **取色缓存**：`SeasonTheme.kind/palette` 原来每次取值都要读 UserDefaults、建 Calendar 比对日期、再拼二十来个 Color；
  卡片一多，滚动时每个 body 取一次色就是一笔真实开销。改为缓存皮肤与调色板（十分钟校时一次，切皮肤时清缓存）。
- **卡片阴影降档**：iPad 卡片比 iPhone 宽一倍多，同半径高斯模糊要盖两倍多像素。`accShadow` 在 iPad 上半径 ×0.6、位移 ×0.75。
- **弹层不再二次渲染**：`ACCAutoSheetMod` 的隐藏探针原本会把整个弹层内容再渲染一遍（用户管理、记录列表这类大弹层等于白跑一次 body + 布局）；
  iPad 固定整页呈现，探针直接跳过。
- **WebView 不透明**：iPad 上 `isOpaque = true`（网页自身底色本就不透明），省掉全屏 WebView 与底图的逐帧混合。

### 尺寸
- iPad 弹窗内容宽度 760 → **730** 居中（`accPadContentWidth` 默认值），二级/三级弹层统一走 `accModalSurface`，一处改动全生效；iPhone 仍满宽。

### 核验
- iPad Pro 13"：一键生成报告、关于、联系作者均整页呈现、内容 730 居中；圣诞皮肤切换正常（缓存生效后仍需立即换肤）。
- iPhone 17 Pro：一键生成报告弹层与旧版逐像素一致（满宽、detent 不变）。

## 26-3（构建号 33）：iPad 上「关于」「联系作者」改成按内容收的卡片

### 之前为什么整页铺满
- 这两个弹窗被统一改成了 iPad 整页呈现（`presentationSizing(.page)`），内容又不长，下半截空一大片。
- 试过 `presentationSizing(.fitted)`：无效。内容里是 `NavigationStack` + 吃空间的 `ScrollView`，量出来的「理想高度」永远是整屏。

### 改法
- `accUnifiedSheet(pageOnPad:)`：默认整页；「关于」「联系作者」传 `false`，iPad 上不参与整页 sizing。
- `accFixedDetent` 在 iPad 上恢复按内容高度给 detent：`min(max(内容高 + 42, 500), 1040)`，+42 是导航标题条与上下留白的余量（不留会裁掉最后一行脚注）。
- iPhone 完全不变：仍是原来的 `.height(hug + 24 / hugH + 30)`。
- 调试壳 `aboutsheet` 改成绑真实高度（`DebugAboutSheetHost`），和线上路径一致，避免拿假常量验收。

### 结果（iPad Pro 13"）
- 关于：约 500 高的居中卡片，全部内容（含版本号脚注）完整显示，不再空半屏。
- 联系作者：卡片贴合内容，二维码区与提示语完整。
- 一键生成报告、用户管理等长内容弹窗仍是整页呈现。

## 26（构建号 34）正式发布

- Release id `490362114`，tag `v1.0.0-ios.34`，标题 `ACC-1.0.0（build 26）`，已设为 latest。
- 附件：`ACC-1.0.0-build26-ios-unsigned.ipa`（6094070B / `e2dcd01a…1199`）、`ACC-1.0.0-build26-ios-trollstore.tipa`（6127925B / `dd24e2ad…7abc`）。
- 包内 `CFBundleVersion` / `ACCBuildName` 均为 `26`，`ACCBuildNumber` = 34，与 tag 末尾数字一致（否则会无限提示更新）。
- 构建号从 33 抬到 34 再发布：已在 26-3（33）上的设备能正常检测到更新，装完设置页显示 26，不会停在 26-3。
- `version-state.json` 已推进到下一条线 27（构建号从 35 起）。

## 27（构建号 2700）正式发布

- Release id `490776465`，tag `v1.0.0-ios.2700`，标题 `ACC-1.0.0（build 27）`，已设为 latest。
- 附件：`ACC-1.0.0-build27-ios-unsigned.ipa`（6110046B / `5d97be80…9bf4`）、`ACC-1.0.0-build27-ios-trollstore.tipa`（6143990B / `136108be…1471`）。
- 包内 `CFBundleVersion` / `ACCBuildName` 均为 `27`，`ACCBuildNumber` = `2700`，`MinimumOSVersion` = 15.0（主包与 `ACCShare.appex` 一致）。
- 构建号从 34 直接抬到 2700：中途发过 iOS 15 试验包（构建号 `2615`），按「基号线 × 100 + 序号」排，2615 之后就是 2700；若只写 35，装过试验包的设备会被判成"已是最新"，永远收不到更新。
- 内容两条主线：iOS 15 单包兼容（详见 `docs/ios15-compat.md`）、启动闪烁修复（详见 `docs/ios-splash-fix.md`）。
- 发版前做了 Release 冒烟：Release 配置编到模拟器，冷启动到登录页正常，无崩溃。
- `version-state.json` 已推进到下一条线 28（构建号从 2701 起）。
