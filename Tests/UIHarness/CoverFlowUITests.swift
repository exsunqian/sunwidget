import XCTest

final class CoverFlowUITests:XCTestCase{
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    override func setUpWithError()throws{continueAfterFailure=false}
    private func capture(_ name:String){
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=name;shot.lifetime = .keepAlways;add(shot)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=name+"-ax";ax.lifetime = .keepAlways;add(ax)
        print("COVERFLOW QA "+name)
    }
    private func tap(_ e:XCUIElement,_ description:String,file:StaticString=#filePath,line:UInt=#line){
        XCTAssertTrue(e.waitForExistence(timeout:8),description,file:file,line:line)
        XCTAssertTrue(e.isHittable,description,file:file,line:line);e.tap()
    }
    private func btn(_ name:String)->XCUIElement{app.buttons[name]}
    private func label(_ text:String)->XCUIElement{app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch}
    private func page(_ n:Int,_ count:Int,file:StaticString=#filePath,line:UInt=#line){
        XCTAssertTrue(label("第 \(n) 项，共 \(count) 项").waitForExistence(timeout:8),"page \(n)/\(count)",file:file,line:line)
    }
    private func verifyPhysical(_ name:String,file:StaticString=#filePath,line:UInt=#line){
        let b=btn(name)
        XCTAssertTrue(b.waitForExistence(timeout:8),name,file:file,line:line)
        XCTAssertLessThan(abs(b.frame.midX-app.frame.midX),4.1,"center geometry: "+name,file:file,line:line)
        XCTAssertTrue(b.isSelected,"selection is physical card",file:file,line:line)
        let edit=btn("编辑"+name)
        XCTAssertTrue(edit.waitForExistence(timeout:8),"matching edit",file:file,line:line)
        let enabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:edit)
        XCTAssertEqual(XCTWaiter.wait(for:[enabled],timeout:5),.completed,"aligned edit unlocked",file:file,line:line)
    }
    private func choose(_ section:String){tap(app.segmentedControls.buttons[section],section)}
    private func search(_ value:String){
        let f=app.textFields["library.search"];tap(f,"search")
        if btn("清空搜索").exists{tap(btn("清空搜索"),"clear")}
        f.tap();f.typeText(value)
        if app.keyboards.buttons["Search"].exists{app.keyboards.buttons["Search"].tap()}
        else if app.keyboards.buttons["搜索"].exists{app.keyboards.buttons["搜索"].tap()}
        else{app.swipeUp()}
    }
    private func swipeDeck(toLeft:Bool){
        let deck=app.scrollViews["library.deck"]
        XCTAssertTrue(deck.waitForExistence(timeout:8))
        let a=deck.coordinate(withNormalizedOffset:CGVector(dx:toLeft ? 0.76:0.24,dy:0.49))
        let b=deck.coordinate(withNormalizedOffset:CGVector(dx:toLeft ? 0.24:0.76,dy:0.49))
        a.press(forDuration:0.05,thenDragTo:b)
    }
    func testExisting15CoverFlow()throws{
        app.launchArguments=["--qa-coverflow-many"];app.launch()
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:15))
        choose("我的组件")
        XCTAssertTrue(app.scrollViews["library.deck"].exists)
        page(1,15);verifyPhysical("QA-Renamed-04 副本");capture("coverflow-many-first")
        swipeDeck(toLeft:true);page(2,15);verifyPhysical("QA-Wide-14");capture("coverflow-many-second")
        tap(btn("下一项"),"next button");page(3,15);verifyPhysical("QA-Square-13");capture("coverflow-many-third")
        tap(btn("上一项"),"prev button");page(2,15)
        tap(btn("组件尺寸"),"size");tap(btn("横向"),"horizontal");page(2,8)
        capture("coverflow-many-filter")
        tap(btn("组件排序"),"sorting");tap(btn("名称排序"),"name order")
        search("QA-Renamed-04")
        XCTAssertTrue(label("2 项").waitForExistence(timeout:5))
        capture("coverflow-search-two")
        tap(btn("定位QA-Renamed-04"),"choose original search result")
        page(1,2);verifyPhysical("QA-Renamed-04")
        let first="QA-Renamed-04"
        tap(btn("编辑"+first),"edit focused")
        XCTAssertTrue(app.navigationBars[first].waitForExistence(timeout:8))
        capture("coverflow-correct-detail")
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(btn("管理"+first),"focused menu")
        XCTAssertTrue(btn("重命名").exists && btn("复制为独立组件").exists && btn("删除组件").exists)
        capture("coverflow-manage")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.20)).tap()
        tap(app.buttons["library.viewMode"],"optional grid")
        capture("coverflow-optional-grid")
        tap(app.buttons["library.viewMode"],"return deck")
        page(1,2)
        choose("内置精选");page(1,3);capture("coverflow-featured-pig")
        swipeDeck(toLeft:true);page(2,3);capture("coverflow-featured-penguin-center")
        tap(btn("下一项"),"next otter");page(3,3);capture("coverflow-featured-otter")
        XCTAssertFalse(btn("下一项").isEnabled)
        tap(btn("上一项"),"previous");page(2,3)
        tap(btn("编辑小企鹅回家"),"direct edit built-in")
        XCTAssertTrue(app.navigationBars["小企鹅回家"].waitForExistence(timeout:8))
        capture("coverflow-featured-edit")
        app.navigationBars.buttons.element(boundBy:0).tap()
        for _ in 0..<3 {
            choose("我的组件")
            XCTAssertTrue(label("2 项").waitForExistence(timeout:8))
            page(1,2);verifyPhysical("QA-Renamed-04")
            choose("内置精选")
            page(1,3);verifyPhysical("小猪存钱罐")
        }
        capture("coverflow-restored-featured-center")
        tap(btn("编辑小猪存钱罐"),"recreated deck real first selection")
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
    }
    // Continues from the 15 actual factory components already persisted.
    func testMixedContinuation()throws{
        app.launch()
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:12))
        choose("我的组件")
        tap(btn("组件尺寸"),"size");tap(btn("横向"),"horizontal")
        tap(btn("组件排序"),"sorting");tap(btn("名称排序"),"name order")
        search("QA-Renamed-04")
        XCTAssertTrue(label("2 项").waitForExistence(timeout:8))
        tap(btn("定位QA-Renamed-04"),"select actual original")
        page(1,2);verifyPhysical("QA-Renamed-04");capture("coverflow-search-original-physical")
        tap(btn("编辑QA-Renamed-04"),"open correct actual original")
        XCTAssertTrue(app.navigationBars["QA-Renamed-04"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(btn("管理QA-Renamed-04"),"manage correct card")
        XCTAssertTrue(btn("重命名").exists && btn("复制为独立组件").exists && btn("删除组件").exists)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.20)).tap()
        tap(app.buttons["library.viewMode"],"optional grid")
        tap(app.buttons["library.viewMode"],"return actual first card")
        page(1,2);verifyPhysical("QA-Renamed-04")
        for i in 0..<3 {
            choose("内置精选")
            page(1,3);verifyPhysical("小猪存钱罐")
            tap(btn("定位水獭天气日记"),"move to last before leaving")
            page(3,3);verifyPhysical("水獭天气日记")
            choose("我的组件")
            page(1,2);verifyPhysical("QA-Renamed-04")
            capture("coverflow-nonempty-source-round-\(i+1)")
        }
        choose("内置精选");page(1,3);verifyPhysical("小猪存钱罐")
        tap(btn("编辑小猪存钱罐"),"edit real restored card")
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        capture("coverflow-final-source-edit")
    }
    func testCleanFeaturedCarousel()throws{
        app.launch()
        XCTAssertTrue(label("0 个自建 · 3 个内置").waitForExistence(timeout:10))
        page(1,3);capture("coverflow-clean-first")
        swipeDeck(toLeft:true);page(2,3);capture("coverflow-clean-center")
        tap(btn("定位水獭天气日记"),"index jump");page(3,3);capture("coverflow-clean-last")
        XCTAssertFalse(btn("下一项").isEnabled)
        tap(btn("水獭天气日记"),"center card direct")
        XCTAssertTrue(app.navigationBars["水獭天气日记"].waitForExistence(timeout:8))
        capture("coverflow-clean-otter-detail")
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(btn("管理水獭天气日记"),"featured menu")
        XCTAssertTrue(btn("重置为默认设计").exists)
        XCTAssertFalse(btn("删除组件").exists)
        capture("coverflow-clean-reset-menu")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.1,dy:0.2)).tap()
        choose("我的组件");tap(btn("浏览内置精选"),"empty personalized")
        XCTAssertTrue(app.scrollViews["library.deck"].waitForExistence(timeout:8))
        page(1,3);verifyPhysical("小猪存钱罐")
        tap(btn("定位水獭天气日记"),"select last before grid")
        page(3,3);verifyPhysical("水獭天气日记")
        tap(app.buttons["library.viewMode"],"grid from last page")
        tap(app.buttons["library.viewMode"],"restore cover flow")
        page(1,3);verifyPhysical("小猪存钱罐")
        capture("coverflow-restored-final-center")
    }
}
