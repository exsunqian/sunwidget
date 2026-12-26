import XCTest

// Isolated simulator with only two synthetic self-made components and
// three fixed featured items; no real salary, city, or desktop configuration.
final class LibraryDragDeleteUITests:XCTestCase{
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.dragqa32")
    private let wide="QA-Drag-Wide",small="QA-Drag-Square"
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private var page:XCUIElement{app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    private func button(_ text:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",text)).firstMatch}
    private func label(_ text:String)->XCUIElement{app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch}
    override func setUp(){super.setUp();continueAfterFailure=false}
    private func capture(_ marker:String){
        let a=XCTAttachment(screenshot:app.screenshot());a.name=marker;a.lifetime = .keepAlways;add(a)
        let tree=XCTAttachment(string:app.debugDescription);tree.name=marker+"-ax";tree.lifetime = .keepAlways;add(tree)
        print("DRAG_DELETE",marker,Date().timeIntervalSince1970)
    }
    private func focus(_ name:String,_ n:Int)->XCUIElement{
        let card=button(name),edit=button("编辑"+name),end=Date().addingTimeInterval(12)
        while Date()<end{
            if card.exists && card.isSelected && card.isHittable &&
                abs(card.frame.midX-app.frame.midX)<=4.1 &&
                page.label.contains("第 \(n) 项") && edit.exists && edit.isEnabled{return card}
            Thread.sleep(forTimeInterval:0.1)
        }
        XCTFail("Failed centered card "+name+" "+app.debugDescription);return card
    }
    private func swipe(_ forward:Bool){
        let a=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.78:0.22,dy:0.47))
        let b=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.2:0.8,dy:0.47))
        a.press(forDuration:0.03,thenDragTo:b,withVelocity:.slow,thenHoldForDuration:0.06)
    }
    private func drag(_ card:XCUIElement,toX:Double=0.5,toY:Double=0.82){
        let point=app.coordinate(withNormalizedOffset:CGVector(dx:toX,dy:toY))
        let from=card.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        print("DRAG_BEGIN",card.label,card.frame,app.frame,point.screenPoint,Date().timeIntervalSince1970)
        from.press(forDuration:0.65,thenDragTo:point,withVelocity:.slow,thenHoldForDuration:1.1)
        print("DRAG_END",Date().timeIntervalSince1970)
    }
    private func cancelDialog(_ destructiveTitle:String="删除"){
        let cancel=button("取消")
        if cancel.exists && cancel.isHittable{cancel.tap()}
        else{
            // iOS 27 presents confirmationDialog as a popover without a
            // cancel button in portrait. The blank top stage dismisses it.
            app.coordinate(withNormalizedOffset:CGVector(dx:0.48,dy:0.235)).tap()
        }
        let end=Date().addingTimeInterval(5)
        while Date()<end && button(destructiveTitle).exists{Thread.sleep(forTimeInterval:0.10)}
        XCTAssertFalse(button(destructiveTitle).exists,"native confirmation must close on cancellation")
    }
    func testShelfAndGridDeletionSafety()throws{
        app.launchArguments=["--qa-delete-drag"];app.launch()
        XCTAssertTrue(label("2 款自建").waitForExistence(timeout:20))
        let pig=focus("小猪存钱罐",1)
        let w=pig.frame.width
        swipe(true);_ = focus("小企鹅回家",2)
        swipe(true);let otter=focus("水獭天气日记",3)
        XCTAssertEqual(otter.frame.width/w,338.0/158.0,accuracy:0.04)
        // Mixed size + navigation into the synthetic self-made components.
        swipe(true);let ownWide=focus(wide,4)
        capture("delete32-custom-wide-before")
        drag(ownWide,toX:0.49,toY:0.45)
        XCTAssertFalse(button("删除").exists);_ = focus(wide,4)
        XCTAssertTrue(label("2 款自建").exists);capture("delete32-missed-drop")
        drag(ownWide)
        XCTAssertTrue(button("删除").waitForExistence(timeout:6))
        XCTAssertTrue(label("「"+wide+"」").exists);capture("delete32-wide-dialog")
        cancelDialog();_ = focus(wide,4)
        XCTAssertTrue(label("2 款自建").exists)
        swipe(true);let ownSmall=focus(small,5)
        // A normal swipe originating inside a self-made card still navigates.
        let a=ownSmall.coordinate(withNormalizedOffset:CGVector(dx:0.09,dy:0.5))
        let b=deck.coordinate(withNormalizedOffset:CGVector(dx:0.93,dy:0.48))
        a.press(forDuration:0.03,thenDragTo:b,withVelocity:.slow,thenHoldForDuration:0.07)
        _=focus(wide,4)
        // A centered tap still opens this package, and pop keeps same identity.
        ownWide.tap();XCTAssertTrue(app.navigationBars[wide].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap();_ = focus(wide,4)
        swipe(true);let again=focus(small,5)
        drag(again)
        XCTAssertTrue(button("删除").waitForExistence(timeout:6))
        XCTAssertTrue(label("「"+small+"」").exists);capture("delete32-small-dialog")
        button("删除").tap()
        // An unsigned QA build has no real shared Keychain rights. In that
        // environment the actual repository must retain the component;
        // with working rights it must delete only this selected identity.
        let end=Date().addingTimeInterval(8)
        while Date()<end && !label("1 款自建").exists && !label("本地共享").exists{
            Thread.sleep(forTimeInterval:0.1)
        }
        if label("1 款自建").exists{
            XCTAssertFalse(button(small).exists);XCTAssertTrue(button(wide).exists)
            capture("delete32-confirmed-real-repository")
        }else{
            XCTAssertTrue(label("2 款自建").exists)
            XCTAssertTrue(label("本地共享").exists)
            capture("delete32-bridge-unavailable-retained")
        }
        let toggle=app.buttons["library.viewMode"];toggle.tap()
        let row=button(wide)
        for _ in 0..<5 where !row.isHittable{app.swipeUp()}
        XCTAssertTrue(row.waitForExistence(timeout:5) && row.isHittable)
        row.press(forDuration:0.8);XCTAssertTrue(button("删除组件").waitForExistence(timeout:5))
        button("删除组件").tap()
        XCTAssertTrue(button("删除").waitForExistence(timeout:5));XCTAssertTrue(label("「"+wide+"」").exists)
        capture("delete32-grid-confirm");cancelDialog()
        let featured=button("小猪存钱罐")
        for _ in 0..<5 where !featured.isHittable{app.swipeDown()}
        XCTAssertTrue(featured.isHittable)
        featured.press(forDuration:0.8)
        XCTAssertTrue(button("重置为默认设计").waitForExistence(timeout:5))
        XCTAssertFalse(button("删除组件").exists)
        capture("delete32-grid-protected-featured")
        button("重置为默认设计").tap()
        XCTAssertTrue(label("恢复内置组件的默认设计").waitForExistence(timeout:5))
        cancelDialog("重置为默认设计")
        app.terminate();app.launch()
        XCTAssertTrue(label("3 款内置").waitForExistence(timeout:10))
    }

    func testZOriginalPartnerNavigationAndCreatedNotice() throws {
        app.launchArguments=["--qa-delete-drag"];app.launch()
        let pig="小猪存钱罐"
        _=focus(pig,1)
        let pigCard=button(pig);pigCard.press(forDuration:0.7)
        XCTAssertFalse(button("删除").exists)
        // A protected built-in may still use the original Button activation
        // on release; never interpret normal detail navigation as deletion.
        if !app.navigationBars[pig].exists {
            _=focus(pig,1);button("编辑"+pig).tap()
        }
        XCTAssertTrue(app.navigationBars[pig].waitForExistence(timeout:8))
        capture("delete32-original-pig-detail")
        func locate(_ text:String)->XCUIElement{
            app.buttons.matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch
        }
        func tap(_ e:XCUIElement,scroll:Bool=false){
            if scroll{for _ in 0..<5 where !e.isHittable{app.swipeUp()}}
            XCTAssertTrue(e.waitForExistence(timeout:8) && e.isHittable,e.debugDescription);e.tap()
        }
        func appearance(_ animal:String,_ motion:String,_ marker:String){
            tap(locate("外观与颜色"),scroll:true);tap(locate("动物、"));tap(button(animal))
            tap(locate("动画、"));tap(button(motion))
            tap(app.navigationBars.buttons["保存"])
            XCTAssertTrue(app.navigationBars[pig].waitForExistence(timeout:8))
            capture(marker)
        }
        appearance("企鹅","静态","delete32-penguin-detail")
        app.navigationBars.buttons.element(boundBy:0).tap();_=focus(pig,1);capture("delete32-penguin-library")
        button("编辑"+pig).tap();XCTAssertTrue(app.navigationBars[pig].waitForExistence(timeout:8))
        appearance("沿用组件","自动","delete32-restored-detail")
        app.navigationBars.buttons.element(boundBy:0).tap();_=focus(pig,1);capture("delete32-restored-library")
        swipe(true);_=focus("小企鹅回家",2)
        swipe(true);let medium=focus("水獭天气日记",3);medium.tap()
        XCTAssertTrue(app.navigationBars["水獭天气日记"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap();_=focus("水獭天气日记",3)
        button("新建或导入组件").tap();tap(locate("存钱小屋"))
        tap(locate("创建并设置数据"))
        XCTAssertTrue(app.navigationBars["存钱小屋"].waitForExistence(timeout:12))
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(label("已创建「存钱小屋」").waitForExistence(timeout:10))
        _=focus("存钱小屋",1);capture("delete32-created-notice")
        // Canceling a deletion must not remove a still-existing creation notice.
        drag(button("存钱小屋"));XCTAssertTrue(button("删除").waitForExistence(timeout:8))
        XCTAssertTrue(label("「存钱小屋」").exists);cancelDialog()
        XCTAssertTrue(label("已创建「存钱小屋」").exists);_=focus("存钱小屋",1)
        capture("delete32-created-notice-after-cancel")
    }
}
