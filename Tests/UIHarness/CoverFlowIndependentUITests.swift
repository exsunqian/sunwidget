import XCTest

final class CoverFlowIndependentUITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.coverflowqa")
    override func setUp(){super.setUp();continueAfterFailure=false}
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private func button(_ title:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",title)).firstMatch}
    private func wait(_ predicate:@escaping ()->Bool,timeout:TimeInterval=10,message:String){
        let end=Date().addingTimeInterval(timeout)
        while Date()<end{if predicate(){return};Thread.sleep(forTimeInterval:0.15)}
        XCTAssertTrue(predicate(),message)
    }
    private func shot(_ name:String){
        let attachment=XCTAttachment(screenshot:app.screenshot());attachment.name=name;attachment.lifetime = .keepAlways;add(attachment)
    }
    private func focus(_ name:String,page:Int,total:Int,_ phase:String){
        let b=button(name),indicator=app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch
        wait({b.exists && b.isHittable && b.isSelected && indicator.exists && indicator.label.contains("第 \(page) 项") && indicator.label.contains("共 \(total) 项")},message:"focus \(name) page \(page)/\(total): \(phase)")
        let mid=app.frame.midX
        XCTAssertLessThan(abs(b.frame.midX-mid),4,"center card must align with viewport center")
        XCTAssertTrue(b.frame.minX>=app.frame.minX-1 && b.frame.maxX<=app.frame.maxX+1,"bounded actual card hit box")
        shot(phase)
    }
    private func drag(_ advance:Bool){
        XCTAssertTrue(deck.waitForExistence(timeout:8))
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:advance ? 0.76:0.24,dy:0.46))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:advance ? 0.22:0.78,dy:0.46))
        from.press(forDuration:0.04,thenDragTo:to)
    }
    func testCenteredFeaturedDeckAndActualGestures()throws{
        app.launch()
        XCTAssertTrue(deck.waitForExistence(timeout:12))
        focus("小猪存钱罐",page:1,total:3,"first-center")
        XCTAssertFalse(button("上一项").isEnabled)
        drag(true)
        focus("小企鹅回家",page:2,total:3,"second-gesture-center")
        // A visible adjacent card can focus, never directly navigate away.
        let near=button("水獭天气日记")
        XCTAssertTrue(near.waitForExistence(timeout:5))
        let visible=near.frame.intersection(deck.frame).intersection(app.frame)
        XCTAssertGreaterThan(visible.width,15,"adjacent card must actually be visible")
        XCTAssertGreaterThan(visible.height,30)
        let pt=CGPoint(x:visible.midX,y:visible.midY)
        app.coordinate(withNormalizedOffset:CGVector(dx:(pt.x-app.frame.minX)/app.frame.width,dy:(pt.y-app.frame.minY)/app.frame.height)).tap()
        focus("水獭天气日记",page:3,total:3,"last-center")
        XCTAssertFalse(button("下一项").isEnabled)
        drag(true)
        focus("水獭天气日记",page:3,total:3,"last-edge-bounded")
        button("水獭天气日记").tap()
        XCTAssertTrue(app.navigationBars["水獭天气日记"].waitForExistence(timeout:8))
        shot("real-otter-detail")
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("水獭天气日记",page:3,total:3,"return-keeps-focus")
        button("上一项").tap()
        focus("小企鹅回家",page:2,total:3,"previous-arrow-center")
        button("管理小企鹅回家").tap()
        XCTAssertTrue(button("重置为默认设计").waitForExistence(timeout:5))
        XCTAssertFalse(button("删除组件").exists)
        shot("original-featured-management")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.10,dy:0.12)).tap()
        focus("小企鹅回家",page:2,total:3,"cancel-menu-keeps-focus")
        app.segmentedControls.buttons["我的组件"].tap()
        XCTAssertTrue(button("浏览内置精选").waitForExistence(timeout:5))
        button("浏览内置精选").tap()
        focus("小猪存钱罐",page:1,total:3,"source-return-physical-first")
        XCTAssertTrue(button("编辑小猪存钱罐").isEnabled)
        XCTAssertFalse(button("编辑小企鹅回家").exists)
        button("编辑小猪存钱罐").tap()
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("小猪存钱罐",page:1,total:3,"source-return-correct-edit")
        button("下一项").tap()
        focus("小企鹅回家",page:2,total:3,"grid-toggle-before")
        app.buttons["library.viewMode"].tap()
        app.buttons["library.viewMode"].tap()
        focus("小猪存钱罐",page:1,total:3,"grid-return-physical-first")
        for n in 2...3{
            button("下一项").tap()
            focus("小企鹅回家",page:2,total:3,"source-repeat-before-\(n)")
            app.segmentedControls.buttons["我的组件"].tap()
            XCTAssertTrue(button("浏览内置精选").waitForExistence(timeout:5))
            button("浏览内置精选").tap()
            focus("小猪存钱罐",page:1,total:3,"source-repeat-physical-first-\(n)")
            XCTAssertTrue(button("编辑小猪存钱罐").isEnabled)
            XCTAssertFalse(button("编辑小企鹅回家").exists)
        }
    }
}
