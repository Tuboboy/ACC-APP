import XCTest

/// 复现「设置 → 关于 → 返回」后列表下沉、最后一排被底部 Tab 栏遮挡的问题，
/// 并把每一步的几何数据与截图落盘，便于量化对比修复前后。
final class AboutSinkUITests: XCTestCase {

    private var shotIndex = 0
    private let shotDir: URL = {
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("acc-shots")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    override func setUp() {
        continueAfterFailure = true
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        shotIndex += 1
        let data = XCUIScreen.main.screenshot().pngRepresentation
        let url = shotDir.appendingPathComponent(String(format: "%02d-%@.png", shotIndex, name))
        try? data.write(to: url)
        print("SHOT \(url.path)")
    }

    private func dump(_ tag: String, _ app: XCUIApplication, _ element: XCUIElement?) {
        let win = app.windows.firstMatch.frame
        let bars = app.tabBars.allElementsBoundByIndex.map { "\($0.frame)" }.joined(separator: " | ")
        let cell = element.map { "\($0.frame)" } ?? "nil"
        print("PROBE \(tag) window=\(win) about=\(cell) tabBars=[\(bars)]")
    }

    func testAboutReturnDoesNotSink() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiDebug", "settings"]
        app.launch()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 10))
        sleep(1)

        // 滚到列表最底部
        for _ in 0..<3 { app.swipeUp() }
        sleep(1)

        let about = app.cells.containing(.staticText, identifier: "关于").firstMatch
        XCTAssertTrue(about.waitForExistence(timeout: 5))
        let before = about.frame
        dump("bottom-before", app, about)
        snap(app, "1-settings-bottom")

        // 进入关于
        about.tap()
        XCTAssertTrue(app.navigationBars["关于"].waitForExistence(timeout: 6))
        sleep(2)
        print("PROBE aboutPage window=\(app.windows.firstMatch.frame) tabBars=[\(app.tabBars.allElementsBoundByIndex.map { "\($0.frame)" }.joined(separator: " | "))]")
        snap(app, "2-about")

        // 返回
        let back = app.navigationBars["关于"].buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 4), "找不到返回按钮")
        back.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 6))
        sleep(2)

        let after = about.frame
        dump("after-pop", app, about)
        snap(app, "3-settings-after-pop")

        let win = app.windows.firstMatch.frame
        let tabBar = app.tabBars.firstMatch
        let barTop = tabBar.exists ? tabBar.frame.minY : win.maxY
        print("PROBE result beforeDy=\(before.minY) afterDy=\(after.minY) delta=\(after.minY - before.minY) aboutMaxY=\(after.maxY) barTop=\(barTop) covered=\(after.maxY > barTop)")

        // 再滚一下，看能否露出
        app.swipeUp()
        sleep(1)
        dump("after-pop-swiped", app, about)
        snap(app, "4-settings-after-swipe")
        XCTAssertLessThanOrEqual(after.maxY, barTop + 1, "返回后「关于」被底部 Tab 栏遮挡")
    }
}
