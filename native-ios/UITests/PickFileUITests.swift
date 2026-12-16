import XCTest

/// 复现「附表核查 → 选文件 → 在文件 App 里勾选 → 点打开没反应」的问题。
final class PickFileUITests: XCTestCase {

    private let shotDir: URL = {
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("acc-shots-pick")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private func snap(_ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        let url = shotDir.appendingPathComponent(name + ".png")
        try? data.write(to: url)
        print("SHOT \(url.path)")
    }

    func testPickAndOpen() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiDebug", "chk"]
        app.launch()
        sleep(2)
        snap("00-chk")

        let pick = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "选择附表核查")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 10), "没有找到选文件按钮")
        pick.tap()
        sleep(3)
        snap("01-picker")

        let browse = app.buttons["浏览"]
        print("PROBE browseExists=\(browse.waitForExistence(timeout: 6))")
        if browse.exists { browse.tap(); sleep(2); snap("02-browse") }

        // 左上角返回箭头：从「爱查查」文件夹回到位置列表
        let backBtn = app.navigationBars.buttons.element(boundBy: 0)
        if backBtn.exists { backBtn.tap(); sleep(2); snap("02b-locations") }

        let onMyiPhone = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "iPhone")).firstMatch
        print("PROBE onMyiPhone=\(onMyiPhone.waitForExistence(timeout: 5))")
        if onMyiPhone.exists { onMyiPhone.tap(); sleep(2); snap("03-location") }

        let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "测试附表")).firstMatch
        print("PROBE fileExists=\(file.waitForExistence(timeout: 6))")
        guard file.exists else { snap("03b-no-file"); return }
        file.tap()
        sleep(1)
        snap("04-selected")

        let open = app.buttons["打开"]
        let openExists = open.waitForExistence(timeout: 5)
        print("PROBE openExists=\(openExists) enabled=\(openExists ? open.isEnabled : false)")
        guard openExists else { snap("04b-no-open"); return }
        open.tap()
        sleep(3)
        snap("05-after-open")
        sleep(4)
        snap("06-after-wait")

        let all = app.staticTexts.allElementsBoundByIndex.prefix(40).map { $0.label }
        print("PROBE ALLTEXTS=\(all)")

        // 只看几个关键文案是否存在
        for t in ["正在准备核查引擎…", "引擎加载中", "核查引擎未就绪", "正在核查…", "正在读取文件…", "选择附表核查"] {
            print("PROBE text[\(t)]=\(app.staticTexts[t].exists)")
        }
    }
}
