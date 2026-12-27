import XCTest

// Copy into the existing disposable UIHarness as UIRegression.swift. Use an isolated
// simulator and this exact unique QA bundle identifier; never a personal device.
final class ProjectBackupUITests:XCTestCase{
    let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.backup36.qa")
    override func setUp(){super.setUp();continueAfterFailure=false;app.launch()}
    private func reveal(_ element:XCUIElement){
        for _ in 0..<8 where !element.isHittable{app.swipeUp()}
        XCTAssertTrue(element.isHittable,app.debugDescription)
    }
    private func openBackup(){
        let settings=app.buttons.matching(NSPredicate(format:"label == '设置' OR label == 'Settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout:12));settings.tap()
        if app.buttons["backup.private"].exists{return}
        let data=app.buttons.matching(NSPredicate(format:"label CONTAINS %@", "本地数据管理")).firstMatch
        XCTAssertTrue(data.waitForExistence(timeout:8));reveal(data);data.tap()
        let entry=app.buttons["data.backup"];XCTAssertTrue(entry.waitForExistence(timeout:8));reveal(entry);entry.tap()
    }
    private func createBackup(){
        let save=app.buttons["backup.private"]
        XCTAssertTrue(save.waitForExistence(timeout:8));reveal(save);save.tap()
        app.buttons["仅保存到这台设备"].tap()
        let local=app.buttons.matching(identifier:"backup.local").firstMatch
        // A Form may not instantiate off-screen backup rows at accessibility sizes.
        // Scrolling is allowed to select a backup, never to find modal actions.
        reveal(local)
    }
    private func waitLabel(_ e:XCUIElement,_ label:String){
        let predicate=NSPredicate(format:"label == %@",label)
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:predicate,object:e)],timeout:10),.completed)
        XCTAssertEqual(e.label,label)
    }
    private func waitEnabled(_ e:XCUIElement){
        let pred=NSPredicate(format:"enabled == true")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:pred,object:e)],timeout:10),.completed)
        XCTAssertTrue(e.isEnabled)
    }
    private func attachment(_ marker:String){
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=marker;shot.lifetime = .keepAlways;add(shot)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=marker+"-ax";ax.lifetime = .keepAlways;add(ax)
    }
    private func openPreview(expected:String,scope:String){
        let local=app.buttons.matching(identifier:"backup.local").firstMatch
        reveal(local);local.tap()
        XCTAssertTrue(app.navigationBars["恢复预览"].waitForExistence(timeout:8))
        let confirm=app.buttons["backup.review"],cancel=app.buttons["backup.preview.cancel"]
        // IMPORTANT: absolutely no swipe or reveal below. Both actions must
        // be directly hittable in the modal's top navigation chrome.
        XCTAssertTrue(confirm.waitForExistence(timeout:8));XCTAssertTrue(cancel.waitForExistence(timeout:5))
        for b in [confirm,cancel]{
            XCTAssertTrue(b.isHittable,app.debugDescription)
            XCTAssertTrue(app.frame.contains(b.frame))
            XCTAssertLessThan(b.frame.midY,app.frame.minY+app.frame.height*0.35)
        }
        XCTAssertTrue(app.staticTexts[expected].exists,app.debugDescription)
        XCTAssertTrue(app.descendants(matching:.any).matching(identifier:"backup.preview.scope").firstMatch.exists)
        XCTAssertTrue(app.staticTexts[scope].exists || app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",scope)).firstMatch.exists)
        attachment("backup36-"+scope+"-actions-visible")
    }
    private func askApply(){
        let review=app.buttons["backup.review"];XCTAssertTrue(review.isHittable);review.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout:5))
        XCTAssertTrue(app.alerts.firstMatch.buttons["应用这份备份"].isHittable)
    }
    private func apply(){
        app.alerts.firstMatch.buttons["应用这份备份"].tap()
        let modal=app.navigationBars["恢复预览"]
        XCTAssertTrue(modal.waitForNonExistence(timeout:15),app.debugDescription)
        let success=app.staticTexts["backup.status"]
        for _ in 0..<5 where !success.isHittable{app.swipeUp()}
        XCTAssertTrue(success.waitForExistence(timeout:8));XCTAssertEqual(success.label,"已恢复，未删除其他组件")
    }
    func testBackupRestoreThroughSettings()throws{
        openBackup();createBackup()
        openPreview(expected:"新增 0 个 · 已有 3 个",scope:"全部组件")
        askApply()
        let notice=app.alerts.firstMatch.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","也会影响其他引用它们的组件")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout:6));attachment("backup36-project-confirm")
        apply()
    }
    private func counter(){
        let library=app.buttons["组件"]
        XCTAssertTrue(library.waitForExistence(timeout:8));library.tap()
        let value=app.staticTexts["practical.total"]
        if !value.exists{
            let edit=app.buttons["编辑随手计数"]
            XCTAssertTrue(edit.waitForExistence(timeout:12),app.debugDescription);XCTAssertTrue(edit.isHittable);edit.tap()
        }
        XCTAssertTrue(value.waitForExistence(timeout:8));reveal(value)
    }
    func testSingleCounterRestoreAndCancellation()throws{
        let plus=app.buttons["新建或导入组件"];XCTAssertTrue(plus.waitForExistence(timeout:10));plus.tap()
        let row=app.buttons["practical.create.counter"];XCTAssertTrue(row.waitForExistence(timeout:5));reveal(row);row.tap()
        let increment=app.buttons["加一次"],total=app.staticTexts["practical.total"]
        XCTAssertTrue(increment.waitForExistence(timeout:10));reveal(increment);increment.tap()
        waitLabel(total,"1")
        openBackup()
        let scope=app.descendants(matching:.any).matching(identifier:"backup.scope").firstMatch
        XCTAssertTrue(scope.waitForExistence(timeout:6));reveal(scope);scope.tap()
        let choice=app.buttons["随手计数"]
        if choice.exists{choice.tap()}else{app.staticTexts["随手计数"].tap()}
        createBackup()
        counter();reveal(increment);waitEnabled(increment);increment.tap();waitLabel(total,"2");waitEnabled(increment);increment.tap();waitLabel(total,"3")
        openBackup();openPreview(expected:"新增 0 个 · 已有 1 个",scope:"单个组件")
        XCTAssertEqual(app.staticTexts["backup.preview.component"].label,"随手计数")
        askApply()
        app.alerts.firstMatch.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["backup.review"].isHittable)
        app.buttons["backup.preview.cancel"].tap()
        XCTAssertTrue(app.navigationBars["恢复预览"].waitForNonExistence(timeout:5))
        counter();waitLabel(total,"3") // cancelling both levels must not restore
        openBackup();openPreview(expected:"新增 0 个 · 已有 1 个",scope:"单个组件")
        askApply();apply()
        counter();waitLabel(total,"1") // confirmed backup restores the actual counter value
        attachment("backup36-counter-restored-1")
    }
}
