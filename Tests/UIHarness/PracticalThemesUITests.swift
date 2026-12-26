import XCTest

/// Synthetic simulator only: exercise the actual library and new-theme sheet.
final class PracticalThemesUITests:XCTestCase {
    let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.practical62")
    override func setUp(){super.setUp();continueAfterFailure=false;app.launch()}
    func reveal(_ e:XCUIElement){for _ in 0..<6 where !e.isHittable{app.swipeUp()};XCTAssertTrue(e.isHittable,app.debugDescription)}
    func create(_ kind:String){
        let plus=app.buttons["新建或导入组件"];XCTAssertTrue(plus.waitForExistence(timeout:10));plus.tap()
        let row=app.buttons["practical.create."+kind];XCTAssertTrue(row.waitForExistence(timeout:5));reveal(row);row.tap()
    }
    func testCounterEntry(){create("counter");let b=app.buttons["加一次"];XCTAssertTrue(b.waitForExistence(timeout:10));reveal(b);b.tap();XCTAssertEqual(app.staticTexts["practical.total"].label,"1");app.buttons["减一次"].tap();XCTAssertEqual(app.staticTexts["practical.total"].label,"0")}
    func testListEntry(){create("checklist");let f=app.textFields["practical.newItem"];XCTAssertTrue(f.waitForExistence(timeout:10));reveal(f);f.tap();f.typeText("Book");app.buttons["practical.addItem"].tap();let r=app.buttons["Book"];XCTAssertTrue(r.waitForExistence(timeout:5));r.tap();XCTAssertEqual(r.value as? String,"已完成")}
    func testHabitEntry(){create("habit");let b=app.buttons["practical.mark"];XCTAssertTrue(b.waitForExistence(timeout:10));reveal(b);XCTAssertTrue(b.isEnabled);b.tap();XCTAssertEqual(b.label,"今天已打卡");XCTAssertFalse(b.isEnabled)}
}
