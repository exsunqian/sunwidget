import XCTest

final class MinimalIndependentUITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.minimalqa")
    override func setUp(){super.setUp();continueAfterFailure=false}
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private var page:XCUIElement{app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    private func button(_ title:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",title)).firstMatch}
    private func wait(_ predicate:@escaping ()->Bool,timeout:TimeInterval=12,message:String) {
        let end=Date().addingTimeInterval(timeout)
        while Date()<end{if predicate(){return};Thread.sleep(forTimeInterval:0.15)}
        XCTAssertTrue(predicate(),message)
    }
    private func shot(_ name:String){
        let a=XCTAttachment(screenshot:app.screenshot());a.name=name;a.lifetime = .keepAlways;add(a)
    }
    private func focus(_ name:String,page index:Int,total:Int,builtin:Bool,shotName:String?=nil){
        let b=button(name),edit=button("编辑"+name)
        wait({b.exists && b.isHittable && b.isSelected && self.page.exists &&
            self.page.label.contains("第 \(index) 项") && self.page.label.contains("共 \(total) 项") &&
            edit.exists && edit.isEnabled},message:"physical focus/editor mismatch \(name) \(index)/\(total)")
        XCTAssertLessThan(abs(b.frame.midX-app.frame.midX),4)
        XCTAssertTrue(b.frame.minX>=app.frame.minX-1 && b.frame.maxX<=app.frame.maxX+1)
        XCTAssertEqual(b.value as? String == "内置",builtin,"fixed builtin indicator")
        XCTAssertFalse((b.value as? String ?? "").contains("当前使用"),"No actual placements in this separate simulator test app.")
        if let shotName{shot(shotName)}
    }
    private func drag(_ forward:Bool){
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.77:0.23,dy:0.42))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.22:0.78,dy:0.42))
        from.press(forDuration:0.04,thenDragTo:to)
    }
    private func ensureMinimal(){
        for title in ["上一项","下一项","共享参数设置","我的组件","内置精选"]{XCTAssertFalse(button(title).exists,title)}
        XCTAssertFalse(app.segmentedControls.firstMatch.exists)
        XCTAssertFalse(app.staticTexts["待桌面接收"].exists)
        XCTAssertFalse(app.staticTexts["待自动更新"].exists)
        XCTAssertFalse(app.staticTexts["横向"].exists)
        XCTAssertFalse(app.staticTexts["方形"].exists)
        XCTAssertFalse(button("管理组件").exists)
    }
    func testUnifiedAllEighteenPhysicalPages()throws{
        app.launchArguments=["--qa-coverflow-many"];app.launch()
        XCTAssertTrue(deck.waitForExistence(timeout:12))
        let builtins=["小猪存钱罐","小企鹅回家","水獭天气日记"]
        var custom=["QA-Renamed-04 副本"]
        custom += (1...14).reversed().map{i in
            i==4 ? "QA-Renamed-04":String(format:"QA-%@-%02d",i.isMultiple(of:2) ? "Wide":"Square",i)
        }
        let all=builtins+custom
        for (i,name) in all.enumerated(){
            if i>0{drag(true)}
            let evidence=(i<4 || i==17) ? "page-\(i+1)-\(i<3 ? "builtin":"custom")":nil
            focus(name,page:i+1,total:18,builtin:i<3,shotName:evidence)
            ensureMinimal()
        }
        drag(true);focus(all.last!,page:18,total:18,builtin:false,shotName:"last-clamped")
        button("编辑"+all.last!).tap()
        XCTAssertTrue(app.navigationBars[all.last!].waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["detail.management"].waitForExistence(timeout:5))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus(all.last!,page:18,total:18,builtin:false,shotName:"return-detail-exact-id")
        ensureMinimal()
    }
}
