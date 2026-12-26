import XCTest

final class CommonScaleIndependentUITests:XCTestCase{
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.minimalqa")
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private var page:XCUIElement{app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    private func button(_ title:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",title)).firstMatch}
    override func setUp(){super.setUp();continueAfterFailure=false}
    private func focus(_ name:String,_ n:Int,_ label:String)->CGRect{
        let card=button(name),edit=button("编辑"+name),deadline=Date().addingTimeInterval(15)
        while Date()<deadline{
            if card.exists && card.isHittable && card.isSelected && page.exists && page.label.contains("第 \(n) 项") && edit.exists && edit.isEnabled{break}
            Thread.sleep(forTimeInterval:0.12)
        }
        XCTAssertTrue(card.exists && card.isHittable && card.isSelected)
        XCTAssertTrue(page.label.contains("第 \(n) 项"))
        XCTAssertTrue(edit.exists && edit.isEnabled)
        XCTAssertLessThan(abs(card.frame.midX-app.frame.midX),4.1)
        Thread.sleep(forTimeInterval:0.35)
        let a=XCTAttachment(screenshot:app.screenshot());a.name=label;a.lifetime = .keepAlways;add(a)
        print("SCALE_FOCUS",name,card.frame,"screen",app.frame)
        return card.frame
    }
    private func tapSide(_ name:String,_ marker:String){
        let card=button(name)
        XCTAssertTrue(card.waitForExistence(timeout:6))
        let visible=card.frame.intersection(deck.frame).intersection(app.frame)
        XCTAssertGreaterThan(visible.width,15)
        XCTAssertGreaterThan(visible.height,28)
        let pt=CGPoint(x:visible.midX,y:visible.midY)
        print("SCALE_TAP_START",marker,Date().timeIntervalSince1970,visible)
        app.coordinate(withNormalizedOffset:CGVector(dx:(pt.x-app.frame.minX)/app.frame.width,dy:(pt.y-app.frame.minY)/app.frame.height)).tap()
        print("SCALE_TAP_RETURN",marker,Date().timeIntervalSince1970)
    }
    private func drag(_ forward:Bool,slow:Bool,marker:String){
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.78:0.22,dy:0.49))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.23:0.77,dy:0.49))
        print("SCALE_DRAG_START",marker,Date().timeIntervalSince1970)
        from.press(forDuration:0.04,thenDragTo:to,withVelocity:slow ? .slow:.fast,thenHoldForDuration:slow ? 0.15:0)
        print("SCALE_DRAG_RETURN",marker,Date().timeIntervalSince1970)
    }
    func testCommonWidgetScaleAndTitleTransition()throws{
        app.launchArguments=["--qa-coverflow-many"];app.launch()
        XCTAssertTrue(deck.waitForExistence(timeout:15))
        let small=focus("小猪存钱罐",1,"scale-small-center")
        sleep(1)
        tapSide("小企鹅回家","pig-to-penguin")
        let small2=focus("小企鹅回家",2,"scale-second-small")
        XCTAssertLessThan(abs(small2.width-small.width),3)
        sleep(1)
        drag(true,slow:true,marker:"penguin-to-otter")
        let medium=focus("水獭天气日记",3,"scale-medium-center")
        XCTAssertEqual(medium.height,small.height,accuracy:3)
        XCTAssertEqual(medium.width/small.width,338.0/158.0,accuracy:0.04)
        XCTAssertGreaterThan(medium.width/app.frame.width,0.84)
        XCTAssertLessThan(medium.width/app.frame.width,0.91)
        sleep(1)
        tapSide("小企鹅回家","medium-to-small-title")
        _=focus("小企鹅回家",2,"scale-return-small-title")
        sleep(1)
        drag(false,slow:false,marker:"penguin-back-to-pig")
        _=focus("小猪存钱罐",1,"scale-first-return")
        button("编辑小猪存钱罐").tap()
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        _=focus("小猪存钱罐",1,"scale-edit-return")
    }
}
