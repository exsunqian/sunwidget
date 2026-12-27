import XCTest

// Use the isolated UIHarness test target, never the user's installed app.
final class GlobalParametersUITests:XCTestCase{
    func testGlobalCRUDThroughParameterTab()throws{
        continueAfterFailure=false
        let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.globalparams.qa")
        let key="qa"+UUID().uuidString.replacingOccurrences(of:"-",with:"").prefix(10)
        app.launch()
        func openTab(){
            let tab=app.buttons.matching(NSPredicate(format:"label == %@ OR label == %@","参数","参数中心")).firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout:8));tab.tap()
        }
        openTab()
        let add=app.buttons["global.create"];XCTAssertTrue(add.waitForExistence(timeout:6));add.tap()
        let name=app.textFields["global.name"],field=app.textFields["global.key"],save=app.buttons["global.save"]
        name.tap();name.typeText("Demo")
        field.tap();field.typeText(String(key));save.tap()
        let row=app.buttons["global.row."+key]
        XCTAssertTrue(row.waitForExistence(timeout:8));XCTAssertTrue(row.label.contains("未关联组件"))
        row.tap()
        XCTAssertFalse(field.isEnabled)
        name.tap();name.typeText(" V2");save.tap()
        XCTAssertTrue(row.waitForExistence(timeout:5)); let saved=NSPredicate(format:"label CONTAINS %@","Demo V2");XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:saved,object:row)],timeout:8),.completed);XCTAssertTrue(row.label.contains("Demo V2"))
        app.terminate();app.launch();openTab()
        XCTAssertTrue(row.waitForExistence(timeout:8));XCTAssertTrue(row.label.contains("Demo V2"))
        row.tap()
        let remove=app.buttons["global.remove"];for _ in 0..<3 where !remove.isHittable{app.swipeUp()};remove.tap()
        app.buttons["确认删除"].tap()
        XCTAssertTrue(add.waitForExistence(timeout:6));XCTAssertFalse(row.exists)
    }
}
