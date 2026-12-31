// Use only an independently created synthetic simulator; no real device data.
import XCTest

final class AppMotion40UITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    private var deck:XCUIElement {app.scrollViews["library.deck"]}
    private var page:XCUIElement {app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    override func setUpWithError() throws {continueAfterFailure=false}
    private func exact(_ label:String)->XCUIElement {
        app.buttons.matching(NSPredicate(format:"label == %@",label)).firstMatch
    }
    private func snapshot(_ label:String) {
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=label;shot.lifetime = .keepAlways;add(shot)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=label+"-ax";ax.lifetime = .keepAlways;add(ax)
    }
    private func focus(_ label:String,_ n:Int) {
        let card=exact(label),edit=exact("编辑"+label)
        XCTAssertTrue(card.waitForExistence(timeout:10))
        let end=Date().addingTimeInterval(10)
        while Date()<end {
            if card.isHittable, card.isSelected, abs(card.frame.midX-app.frame.midX)<4.1,
               page.exists,page.label.contains("第 \(n) 项"),page.label.contains("共 3 项"),
               edit.exists,edit.isEnabled { break }
            Thread.sleep(forTimeInterval:0.1)
        }
        XCTAssertTrue(card.isHittable && card.isSelected)
        XCTAssertLessThan(abs(card.frame.midX-app.frame.midX),4.1)
        XCTAssertTrue(page.label.contains("第 \(n) 项"))
        XCTAssertTrue(page.label.contains("共 3 项"))
        XCTAssertTrue(edit.exists && edit.isEnabled)
    }
    private func drag(_ forward:Bool) {
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.8:0.2,dy:0.48))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.2:0.8,dy:0.48))
        from.press(forDuration:0.05,thenDragTo:to,withVelocity:.slow,thenHoldForDuration:0.1)
    }
    private func tab(_ label:String) -> XCUIElement {
        app.tabBars.buttons.matching(NSPredicate(format:"label CONTAINS %@",label)).firstMatch
    }
    private func open(_ label:String,card:Bool) {
        let button=exact(card ? label:"编辑"+label)
        XCTAssertTrue(button.isHittable)
        print("MOTION40 ENTER \(label) \(Date().timeIntervalSince1970)")
        button.tap()
        XCTAssertTrue(app.navigationBars[label].waitForExistence(timeout:8))
        snapshot("detail-"+label+"-"+String(card))
        print("MOTION40 RETURN \(label) \(Date().timeIntervalSince1970)")
        app.navigationBars.buttons.element(boundBy:0).tap()
    }
    func testActualNavigationAndTabContinuity() throws {
        app.launch()
        focus("GPT 龙娘 · 今日工资",1);snapshot("small-pig")
        let square=exact("GPT 龙娘 · 今日工资").frame
        open("GPT 龙娘 · 今日工资",card:true);focus("GPT 龙娘 · 今日工资",1)
        drag(true);focus("GPT 龙娘 · 下班倒计时",2);snapshot("small-penguin")
        open("GPT 龙娘 · 下班倒计时",card:false);focus("GPT 龙娘 · 下班倒计时",2)
        drag(true);focus("GPT 龙娘 · 天气",3);snapshot("wide-otter")
        let wide=exact("GPT 龙娘 · 天气").frame
        XCTAssertEqual(square.height,wide.height,accuracy:2)
        XCTAssertEqual(wide.width/square.width,338.0/158.0,accuracy:0.035)
        open("GPT 龙娘 · 天气",card:true);focus("GPT 龙娘 · 天气",3)
        let settings=tab("设置"),parameters=tab("参数"),library=tab("组件")
        XCTAssertTrue(settings.waitForExistence(timeout:5));settings.tap();snapshot("tab-settings")
        XCTAssertTrue(parameters.waitForExistence(timeout:5));parameters.tap();snapshot("tab-parameters")
        XCTAssertTrue(library.waitForExistence(timeout:5));library.tap()
        focus("GPT 龙娘 · 天气",3);snapshot("tab-return-same-object")
        XCTAssertFalse(app.segmentedControls["library.sections"].exists)
        XCTAssertFalse(app.staticTexts["待桌面接收"].exists)
        XCTAssertFalse(app.staticTexts["共享参数设置"].exists)
    }

    func testActualGridArtworkNavigation() throws {
        app.launch();focus("GPT 龙娘 · 今日工资",1)
        let mode=app.buttons["library.viewMode"]
        XCTAssertTrue(mode.waitForExistence(timeout:8));mode.tap()
        for name in ["GPT 龙娘 · 今日工资","GPT 龙娘 · 下班倒计时","GPT 龙娘 · 天气"] {
            let card=exact(name)
            for _ in 0..<5 where !card.isHittable {app.swipeUp()}
            XCTAssertTrue(card.waitForExistence(timeout:8) && card.isHittable)
            print("MOTION40 GRID ENTER \(name) \(Date().timeIntervalSince1970)")
            card.tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout:8))
            snapshot("grid-detail-"+name)
            print("MOTION40 GRID RETURN \(name) \(Date().timeIntervalSince1970)")
            app.navigationBars.buttons.element(boundBy:0).tap()
            XCTAssertTrue(card.waitForExistence(timeout:8))
            snapshot("grid-return-"+name)
        }
        XCTAssertTrue(mode.waitForExistence(timeout:8));mode.tap()
        // Grid now preserves the last actually opened component rather than
        // forcing the first card when switching back to the deck.
        focus("GPT 龙娘 · 天气",3)
    }
}
