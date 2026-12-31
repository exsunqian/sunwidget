import XCTest
final class LibraryBulk43UITests:XCTestCase{
    let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.bulk43")
    func any(_ id:String)->XCUIElement{app.descendants(matching:.any).matching(identifier:id).firstMatch}
    func waitLabel(_ id:String,_ text:String,file:StaticString=#filePath,line:UInt=#line){
        let p=NSPredicate(format:"exists == true AND label == %@",text)
        let e=XCTNSPredicateExpectation(predicate:p,object:any(id))
        XCTAssertEqual(XCTWaiter.wait(for:[e],timeout:9),.completed,"\(id): \(text), \(app.debugDescription)",file:file,line:line)
    }
    func card(_ text:String)->XCUIElement{any("bulk.card."+text)}
    func point(_ e:XCUIElement)->XCUICoordinate{e.coordinate(withNormalizedOffset:.init(dx:0.5,dy:0.5))}
    func open(_ n:Int){
        app.launchArguments=["--qa-bulk43"]+(n>9 ? ["--qa-long"]:[]);app.launch()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "\(n) 款自建")).firstMatch.waitForExistence(timeout:30))
        app.buttons["library.manage"].tap()
        waitLabel("bulk.count","已选 0 个")
    }
    override func setUp(){super.setUp();continueAfterFailure=false}
    func testARealSweepAndConfirmation() {
        open(9)
        let a=card("QA-01"),c=card("QA-03")
        XCTAssertTrue(a.isHittable && c.isHittable)
        // Distinct wide/square previews in the same row.
        XCTAssertEqual(a.frame.midY,c.frame.midY,accuracy:2)
        point(a).press(forDuration:0.05,thenDragTo:point(c),withVelocity:.slow,thenHoldForDuration:0.1)
        waitLabel("bulk.count","已选 3 个")
        point(c).press(forDuration:0.05,thenDragTo:point(a),withVelocity:.slow,thenHoldForDuration:0.1)
        waitLabel("bulk.count","已选 0 个")
        // A shallow diagonal from a custom through the row of protected built-ins:
        // selection cannot include the end decoration or the skipped far custom.
        let protected=card("GPT 龙娘 · 天气")
        point(a).press(forDuration:0.05,thenDragTo:point(protected),withVelocity:.slow,thenHoldForDuration:0.06)
        XCTAssertEqual(protected.value as? String,"内置精选，不可选择")
        XCTAssertEqual(c.value as? String,"未选")
        XCTAssertEqual(a.value as? String,"已选")
        app.buttons["bulk.selectAll"].tap();waitLabel("bulk.count","已选 9 个")
        app.buttons["bulk.selectAll"].tap();waitLabel("bulk.count","已选 0 个")
        card("GPT 龙娘 · 今日工资").tap();waitLabel("bulk.count","已选 0 个")
        card("QA-02").tap();waitLabel("bulk.count","已选 1 个")
        app.buttons["bulk.cancel"].tap()
        XCTAssertTrue(app.buttons["library.manage"].waitForExistence(timeout:6))
        app.buttons["library.manage"].tap();waitLabel("bulk.count","已选 0 个")
        app.buttons["bulk.selectAll"].tap();waitLabel("bulk.count","已选 9 个")
        app.buttons["bulk.delete"].tap()
        XCTAssertTrue(app.buttons["确认删除 9 个"].waitForExistence(timeout:8))
        let image=XCTAttachment(screenshot:app.screenshot());image.name="9 widgets, one scoped confirmation";image.lifetime = .keepAlways;add(image)
        app.buttons["确认删除 9 个"].tap()
        // True extension Keychain authorization is not inferred from a simulator.
        let retained=any("bulk.result")
        if retained.waitForExistence(timeout:6){
            XCTAssertTrue(retained.label.contains("已删除 0 个") && retained.label.contains("未删除"),retained.label)
            waitLabel("bulk.count","已选 9 个")
            app.buttons["bulk.cancel"].tap()
        }else{
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS '已删除 9 个自建组件'")).firstMatch.exists)
        }
    }
    func testCLongHoldStartsSelectionWithoutOpeningEditor(){
        open(30)
        app.buttons["bulk.cancel"].tap()
        let field=app.textFields["library.search"];field.tap();field.typeText("QA-01\n")
        let card=app.buttons.matching(NSPredicate(format:"label == %@", "QA-01")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout:8))
        let stable=XCTNSPredicateExpectation(predicate:NSPredicate(format:"hittable == true AND selected == true"),object:card)
        XCTAssertEqual(XCTWaiter.wait(for:[stable],timeout:8),.completed)
        card.press(forDuration:0.65)
        waitLabel("bulk.count","已选 1 个")
        XCTAssertEqual(self.card("QA-01").value as? String,"已选")
        app.buttons["bulk.cancel"].tap()
        XCTAssertFalse(app.navigationBars["QA-01"].exists)
    }
    func testBVerticalScrollIsNotSweep(){
        open(30)
        let grid=app.collectionViews["bulk.grid"]
        XCTAssertTrue(grid.waitForExistence(timeout:6))
        XCTAssertTrue(card("QA-01").isHittable)
        let a=grid.coordinate(withNormalizedOffset:.init(dx:0.5,dy:0.74)),b=grid.coordinate(withNormalizedOffset:.init(dx:0.5,dy:0.13))
        a.press(forDuration:0.04,thenDragTo:b,withVelocity:.fast,thenHoldForDuration:0.1)
        waitLabel("bulk.count","已选 0 个")
        XCTAssertFalse(card("QA-01").exists && card("QA-01").isHittable)
        XCTAssertTrue((card("QA-28").exists && card("QA-28").isHittable) || (card("QA-19").exists && card("QA-19").isHittable))
        app.buttons["bulk.cancel"].tap()
    }
}
