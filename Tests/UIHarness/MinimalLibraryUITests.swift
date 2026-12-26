import XCTest

final class MinimalLibraryUITests:XCTestCase{
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    override func setUpWithError()throws{continueAfterFailure=false}
    private func capture(_ name:String){
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=name;shot.lifetime = .keepAlways;add(shot)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=name+"-ax";ax.lifetime = .keepAlways;add(ax)
        print("MINIMAL QA "+name)
    }
    private func btn(_ name:String)->XCUIElement{app.buttons[name]}
    private func label(_ text:String)->XCUIElement{app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch}
    private func tap(_ e:XCUIElement,_ description:String,file:StaticString=#filePath,line:UInt=#line){
        XCTAssertTrue(e.waitForExistence(timeout:8),description,file:file,line:line)
        XCTAssertTrue(e.isHittable,description,file:file,line:line);e.tap()
    }
    private func page(_ n:Int,_ count:Int,file:StaticString=#filePath,line:UInt=#line){
        XCTAssertTrue(label("第 \(n) 项，共 \(count) 项").waitForExistence(timeout:8),"page \(n)/\(count)",file:file,line:line)
    }
    private func physical(_ name:String,file:StaticString=#filePath,line:UInt=#line){
        let b=btn(name);XCTAssertTrue(b.waitForExistence(timeout:8),name,file:file,line:line)
        XCTAssertLessThan(abs(b.frame.midX-app.frame.midX),4.1,"physical "+name,file:file,line:line)
        XCTAssertTrue(b.isSelected,"selected "+name,file:file,line:line)
        let edit=btn("编辑"+name)
        XCTAssertTrue(edit.waitForExistence(timeout:8),"matching edit",file:file,line:line)
        let enabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:edit)
        XCTAssertEqual(XCTWaiter.wait(for:[enabled],timeout:5),.completed,"aligned edit unlocked",file:file,line:line)
    }
    private func swipe(_ left:Bool){
        let deck=app.scrollViews["library.deck"]
        XCTAssertTrue(deck.waitForExistence(timeout:8))
        let a=deck.coordinate(withNormalizedOffset:CGVector(dx:left ? 0.77:0.23,dy:0.49))
        let b=deck.coordinate(withNormalizedOffset:CGVector(dx:left ? 0.23:0.77,dy:0.49))
        a.press(forDuration:0.05,thenDragTo:b)
    }
    private func search(_ value:String){
        let f=app.textFields["library.search"];tap(f,"search")
        if btn("清空搜索").exists{tap(btn("清空搜索"),"clear")}
        f.tap();f.typeText(value)
        if app.keyboards.buttons["Search"].exists{app.keyboards.buttons["Search"].tap()}
        else if app.keyboards.buttons["搜索"].exists{app.keyboards.buttons["搜索"].tap()}
        else{app.swipeUp()}
    }
    private func noLegacyChrome(){
        XCTAssertFalse(app.segmentedControls["library.sections"].exists)
        XCTAssertFalse(btn("上一项").exists);XCTAssertFalse(btn("下一项").exists)
        XCTAssertFalse(label("左右滑动切换").exists)
        XCTAssertFalse(label("共享参数设置").exists)
        XCTAssertFalse(label("待桌面接收").exists)
        XCTAssertFalse(label("待自动更新").exists)
        XCTAssertFalse(app.staticTexts["方形"].exists);XCTAssertFalse(app.staticTexts["横向"].exists)
        XCTAssertFalse(btn("管理小猪存钱罐").exists)
        XCTAssertFalse(btn("定位小猪存钱罐").exists)
        // The dedicated QA simulator has not installed any widget of this
        // unique app. Never mark a focused card as "currently in use".
        XCTAssertFalse(app.staticTexts["当前使用"].exists)
    }
    func testExistingMixedMinimalLibrary()throws{
        app.launchArguments=["--qa-coverflow-many"];app.launch()
        page(1,18);physical("小猪存钱罐");noLegacyChrome()
        capture("minimal-many-first")
        swipe(true);page(2,18);physical("小企鹅回家");capture("minimal-many-center")
        swipe(true);page(3,18);physical("水獭天气日记");capture("minimal-many-wide")
        swipe(true);page(4,18);physical("QA-Renamed-04 副本");capture("minimal-many-custom")
        tap(btn("组件尺寸"),"choose size");tap(btn("横向"),"wide filter")
        XCTAssertTrue(label("共 9 项").waitForExistence(timeout:8))
        tap(btn("组件排序"),"sort menu");tap(btn("名称排序"),"sort all names")
        search("QA-Renamed-04")
        XCTAssertTrue(label("共 2 项").waitForExistence(timeout:8))
        if label("第 2 项，共 2 项").exists{swipe(false)}
        page(1,2);physical("QA-Renamed-04");capture("minimal-search-original")
        tap(btn("编辑QA-Renamed-04"),"single edit entry")
        XCTAssertTrue(app.navigationBars["QA-Renamed-04"].waitForExistence(timeout:8))
        tap(app.buttons["detail.management"],"detail management")
        XCTAssertTrue(btn("重命名").exists && btn("复制为独立组件").exists && btn("删除组件").exists)
        capture("minimal-detail-management")
        tap(btn("删除组件"),"delete confirmation only")
        XCTAssertTrue(label("删除组件？").waitForExistence(timeout:5));capture("minimal-detail-delete-confirmation")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.22)).tap()
        XCTAssertTrue(app.navigationBars["QA-Renamed-04"].exists)
        app.navigationBars.buttons.element(boundBy:0).tap()
        page(1,2);physical("QA-Renamed-04")
        tap(app.buttons["library.viewMode"],"optional grid");capture("minimal-search-grid")
        tap(btn("QA-Renamed-04 副本"),"real grid detail")
        XCTAssertTrue(app.navigationBars["QA-Renamed-04 副本"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(app.buttons["library.viewMode"],"return bare deck")
        page(1,2);physical("QA-Renamed-04")
        tap(btn("清空搜索"),"clear search")
        tap(btn("组件尺寸"),"clear filter");tap(btn("全部"),"all sizes")
        tap(btn("组件排序"),"default sorting");tap(btn("内置优先"),"builtin priority")
        tap(app.buttons["library.viewMode"],"all-component grid")
        XCTAssertTrue(btn("小猪存钱罐").waitForExistence(timeout:8))
        XCTAssertTrue(btn("小企鹅回家").exists && btn("水獭天气日记").exists)
        capture("minimal-all-grid")
        tap(app.buttons["library.viewMode"],"unified carousel")
        page(1,18);physical("小猪存钱罐");noLegacyChrome();capture("minimal-many-restored")
    }
    func testCleanMinimalLibrary()throws{
        app.launch()
        page(1,3);physical("小猪存钱罐");noLegacyChrome();capture("minimal-clean-first")
        swipe(true);page(2,3);physical("小企鹅回家");capture("minimal-clean-center")
        swipe(true);page(3,3);physical("水獭天气日记");capture("minimal-clean-wide")
        tap(btn("水獭天气日记"),"center widget direct editor")
        XCTAssertTrue(app.navigationBars["水獭天气日记"].waitForExistence(timeout:8))
        tap(app.buttons["detail.management"],"single detail management")
        XCTAssertTrue(btn("重命名").exists && btn("复制为独立组件").exists && btn("重置为默认设计").exists)
        XCTAssertFalse(btn("删除组件").exists)
        capture("minimal-clean-builtin-menu")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.22)).tap()
        app.navigationBars.buttons.element(boundBy:0).tap()
        page(3,3);physical("水獭天气日记")
        tap(app.buttons["library.viewMode"],"grid")
        capture("minimal-clean-grid")
        tap(app.buttons["library.viewMode"],"back to bare cards");page(1,3);physical("小猪存钱罐")
        capture("minimal-clean-restored")
    }
}
