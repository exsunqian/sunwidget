import XCTest
final class DeskUITests:XCTestCase {
    func take(_ name:String,_ app:XCUIApplication){let a=XCTAttachment(screenshot:app.screenshot());a.name=name;a.lifetime = .keepAlways;add(a)}
    func intensity(_ e:XCUIElement)throws->String? {
        guard let json=e.value as? String, let obj=try JSONSerialization.jsonObject(with:Data(json.utf8)) as? [String:Any],let t=obj["template"] as? [String:Any],let a=t["intensity"] as? [String:Any],let v=a["fallback"] as? [String:Any] else{return nil}
        return v["text"] as? String
    }
    func testEditorRoundTrip() throws {
        continueAfterFailure=false
        let app=XCUIApplication(bundleIdentifier:ProcessInfo.processInfo.environment["SUNWIDGET_TEST_BUNDLE_ID"] ?? "com.example.sunwidget")
        app.launch()
        XCTAssertTrue(app.staticTexts["组件工作台"].waitForExistence(timeout:12))
        app.buttons["JSON 代码"].tap()
        let editor=app.textViews["workshop.code"]
        XCTAssertTrue(editor.waitForExistence(timeout:5))
        XCTAssertTrue((editor.value as? String)?.contains("\"template\"")==true)
        take("Workbench-Code",app)
        app.buttons["片段"].tap()
        XCTAssertTrue(app.navigationBars["插入声明片段"].waitForExistence(timeout:5))
        take("Workbench-Assets",app)
        app.buttons["大雨"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout:5))
        XCTAssertEqual(try intensity(editor), "heavy")
        app.buttons["可视组装"].tap()
        XCTAssertTrue(app.buttons["素材库"].waitForExistence(timeout:5))
        app.buttons["撤销"].tap()
        app.buttons["JSON 代码"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout:5))
        XCTAssertEqual(try intensity(editor), "medium")
        take("Workbench-Code-Restored",app)
        editor.tap()
        editor.typeText("{abc")
        let badDraft=editor.value as? String
        XCTAssertTrue(badDraft?.contains("{abc")==true)
        app.buttons["收起"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "JSON")).count>0)
        XCTAssertFalse(app.buttons["保存"].isEnabled)
        app.buttons["可视组装"].tap()
        XCTAssertTrue(app.buttons["返回代码修正草稿"].waitForExistence(timeout:6))
        app.buttons["返回代码修正草稿"].tap()
        XCTAssertEqual(editor.value as? String,badDraft)
    }
}
