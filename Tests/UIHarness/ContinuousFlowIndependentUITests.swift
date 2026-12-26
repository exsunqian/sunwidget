import XCTest

final class ContinuousFlowIndependentUITests:XCTestCase{
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.minimalqa")
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private var page:XCUIElement{app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    private func button(_ title:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",title)).firstMatch}
    override func setUp(){super.setUp();continueAfterFailure=false}
    private func focus(_ name:String,_ n:Int,_ label:String){
        let card=button(name),edit=button("编辑"+name),deadline=Date().addingTimeInterval(15)
        while Date()<deadline{
            if card.exists && card.isHittable && card.isSelected && page.exists && page.label.contains("第 \(n) 项") && edit.exists && edit.isEnabled{break}
            Thread.sleep(forTimeInterval:0.12)
        }
        XCTAssertTrue(card.exists && card.isHittable && card.isSelected)
        XCTAssertTrue(page.label.contains("第 \(n) 项"))
        XCTAssertTrue(edit.exists && edit.isEnabled)
        XCTAssertLessThan(abs(card.frame.midX-app.frame.midX),4.1)
        let a=XCTAttachment(screenshot:app.screenshot());a.name=label;a.lifetime = .keepAlways;add(a)
    }
    private func tapSide(_ name:String,_ marker:String){
        let card=button(name)
        XCTAssertTrue(card.waitForExistence(timeout:6))
        let visible=card.frame.intersection(deck.frame).intersection(app.frame)
        XCTAssertGreaterThan(visible.width,15)
        XCTAssertGreaterThan(visible.height,28)
        let pt=CGPoint(x:visible.midX,y:visible.midY)
        print("MOTION_TAP_START",marker,Date().timeIntervalSince1970,visible)
        app.coordinate(withNormalizedOffset:CGVector(dx:(pt.x-app.frame.minX)/app.frame.width,dy:(pt.y-app.frame.minY)/app.frame.height)).tap()
        print("MOTION_TAP_RETURN",marker,Date().timeIntervalSince1970)
    }
    private func drag(_ forward:Bool,slow:Bool,marker:String){
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.78:0.22,dy:0.49))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.23:0.77,dy:0.49))
        print("MOTION_DRAG_START",marker,Date().timeIntervalSince1970)
        from.press(forDuration:0.04,thenDragTo:to,withVelocity:slow ? .slow:.fast,thenHoldForDuration:slow ? 0.15:0)
        print("MOTION_DRAG_RETURN",marker,Date().timeIntervalSince1970)
    }
    func testActualClickAndDragMotion()throws{
        app.launchArguments=["--qa-coverflow-many"];app.launch()
        XCTAssertTrue(deck.waitForExistence(timeout:15))
        focus("小猪存钱罐",1,"motion-square-first")
        sleep(1)
        tapSide("小企鹅回家","pig-to-penguin")
        focus("小企鹅回家",2,"motion-square-click")
        sleep(1)
        drag(true,slow:true,marker:"penguin-to-otter")
        focus("水獭天气日记",3,"motion-wide-slow-drag")
        sleep(1)
        tapSide("小企鹅回家","otter-back-to-penguin")
        focus("小企鹅回家",2,"motion-square-click-back")
        sleep(1)
        drag(false,slow:false,marker:"penguin-back-to-pig")
        focus("小猪存钱罐",1,"motion-square-fast-return")
        button("编辑小猪存钱罐").tap()
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("小猪存钱罐",1,"motion-return-correct-id")
        // Verify actual App data still invalidates the equatable artwork.
        button("编辑小猪存钱罐").tap()
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        let appearance=app.buttons.matching(NSPredicate(format:"label CONTAINS %@","外观与颜色")).firstMatch
        XCTAssertTrue(appearance.waitForExistence(timeout:8));appearance.tap()
        let sw=app.switches["自定义背景"]
        XCTAssertTrue(sw.waitForExistence(timeout:8))
        let old=sw.value as? String
        if old=="0"{sw.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap()}
        let green=app.buttons["#2A5042"]
        XCTAssertTrue(green.waitForExistence(timeout:8));green.tap()
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#2A5042")
        app.navigationBars.buttons["保存"].tap()
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("小猪存钱罐",1,"motion-actual-saved-green")
    }
}
