import XCTest

// Copy into the existing disposable UIHarness as UIRegression.swift. Use an isolated
// simulator and this exact unique QA bundle identifier; never a personal device.
final class ProjectBackupUITests:XCTestCase{
    func testBackupRestoreThroughSettings()throws{
        continueAfterFailure=false
        let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.backup62.qa")
        app.launch()
        let settings=app.buttons.matching(NSPredicate(format:"label == '设置' OR label == 'Settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout:12));settings.tap()
        let data=app.buttons.matching(NSPredicate(format:"label CONTAINS %@", "本地数据管理")).firstMatch
        XCTAssertTrue(data.waitForExistence(timeout:8));data.tap()
        let entry=app.buttons["data.backup"];XCTAssertTrue(entry.waitForExistence(timeout:8));entry.tap()
        let save=app.buttons["backup.private"];XCTAssertTrue(save.waitForExistence(timeout:8));save.tap()
        app.buttons["仅保存到这台设备"].tap()
        let local=app.buttons.matching(identifier:"backup.local").firstMatch
        XCTAssertTrue(local.waitForExistence(timeout:12));local.tap()
        let confirm=app.buttons["backup.review"]
        if !confirm.isHittable{app.swipeUp()}
        XCTAssertTrue(confirm.waitForExistence(timeout:8));confirm.tap()
        let notice=app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "也会影响其他引用它们的组件")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout:6))
        let apply=app.buttons["应用这份备份"];XCTAssertTrue(apply.waitForExistence(timeout:5));apply.tap()
        let success=app.staticTexts["已恢复，未删除其他组件"]
        XCTAssertTrue(success.waitForExistence(timeout:12) || app.staticTexts["backup.status"].label=="已恢复，未删除其他组件")
    }
}
