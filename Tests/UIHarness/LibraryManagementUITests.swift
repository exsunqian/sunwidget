import XCTest
final class LibraryManagementUITests:XCTestCase{
    private var app:XCUIApplication!
    override func setUpWithError() throws{
        continueAfterFailure=false
        app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    }
    private func capture(_ name:String){
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=name;shot.lifetime = .keepAlways;add(shot)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=name+"-ax";ax.lifetime = .keepAlways;add(ax)
        print("LIBRARY QA "+name)
    }
    private func button(_ name:String)->XCUIElement{app.buttons[name]}
    private func label(_ text:String)->XCUIElement{
        app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch
    }
    private func tap(_ e:XCUIElement,_ description:String,file:StaticString=#filePath,line:UInt=#line){
        XCTAssertTrue(e.waitForExistence(timeout:8),description,file:file,line:line)
        XCTAssertTrue(e.isHittable,description,file:file,line:line)
        e.tap()
    }
    private func findVisible(_ name:String)->XCUIElement{
        let row=button(name)
        for _ in 0..<8 where !row.isHittable{app.swipeUp()}
        return row
    }
    private func choose(_ section:String){
        tap(app.segmentedControls.buttons[section],section)
    }
    private func search(_ value:String){
        let field=app.textFields["library.search"]
        tap(field,"搜索")
        if let old=field.value as? String,old != "搜索组件",!old.isEmpty{
            if button("清空搜索").exists{tap(button("清空搜索"),"clear")}
        }
        field.tap();field.typeText(value)
        if app.keyboards.buttons["Search"].exists{app.keyboards.buttons["Search"].tap()}
        else if app.keyboards.buttons["搜索"].exists{app.keyboards.buttons["搜索"].tap()}
        else{app.swipeUp()}
    }
    func testCleanFeaturedFixedIdentity()throws{
        app.launch()
        XCTAssertTrue(label("0 个自建 · 3 个内置").waitForExistence(timeout:8))
        for name in ["小猪存钱罐","小企鹅回家","水獭天气日记"]{
            let b=button(name)
            XCTAssertTrue(b.exists && b.isHittable,name+" visible")
            XCTAssertTrue(b.frame.minX>=app.frame.minX-1 && b.frame.maxX<=app.frame.maxX+1)
        }
        XCTAssertFalse(button("使用小猪存钱罐").exists)
        capture("library-clean-featured")
        tap(button("小猪存钱罐"),"edit builtin directly")
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        let appearance=app.buttons.matching(NSPredicate(format:"label CONTAINS %@","外观与颜色")).firstMatch
        tap(appearance,"edit builtin ordinary color")
        let sw=app.switches["自定义背景"]
        XCTAssertTrue(sw.waitForExistence(timeout:8))
        if sw.value as? String=="0"{sw.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap()}
        tap(button("#2A5042"),"builtin custom color")
        tap(app.navigationBars.buttons["保存"],"save builtin color")
        capture("library-builtin-color-saved")
        let reset=app.buttons.matching(NSPredicate(format:"label CONTAINS %@","重置为默认设计")).firstMatch
        for _ in 0..<4 where !reset.isHittable{app.swipeUp()}
        XCTAssertTrue(reset.waitForExistence(timeout:8))
        capture("library-featured-detail-reset")
        tap(reset,"reset confirmation");XCTAssertTrue(label("恢复内置组件的默认设计").waitForExistence(timeout:5))
        capture("library-featured-reset-confirmation")
        tap(button("重置为默认设计"),"confirm reset")
        tap(appearance,"check builtin reset")
        XCTAssertEqual(app.switches["自定义背景"].value as? String,"0")
        capture("library-builtin-reset-persisted")
        tap(app.navigationBars.buttons["取消"],"close appearance")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(label("0 个自建 · 3 个内置").waitForExistence(timeout:8))
        choose("我的组件")
        capture("library-empty-personal")
        tap(button("浏览内置精选"),"empty link")
        XCTAssertTrue(button("小猪存钱罐").waitForExistence(timeout:5))
        capture("library-featured-unchanged")
    }
    func testManyMixedLibraryManagement()throws{
        app.launchArguments=["--qa-library-many"];app.launch()
        XCTAssertTrue(label("14 个自建 · 3 个内置").waitForExistence(timeout:20))
        choose("我的组件")
        XCTAssertTrue(label("14 项").waitForExistence(timeout:8))
        capture("library-14-overview")
        tap(button("横向"),"wide filter")
        XCTAssertTrue(label("7 项").waitForExistence(timeout:6))
        tap(button("组件排序"),"sort menu")
        tap(button("名称排序"),"name order")
        capture("library-filtered-sorted")
        search("QA-Wide-04")
        XCTAssertTrue(label("1 项").waitForExistence(timeout:8))
        let target=findVisible("QA-Wide-04")
        XCTAssertTrue(target.frame.minX>=app.frame.minX-1 && target.frame.maxX<=app.frame.maxX+1)
        capture("library-search-one")
        tap(target,"actual row center")
        XCTAssertTrue(app.navigationBars["QA-Wide-04"].waitForExistence(timeout:8))
        XCTAssertTrue(label("未选择城市").exists)
        capture("library-row-detail")
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(findVisible("管理QA-Wide-04"),"manage")
        capture("library-manage-menu")
        tap(button("重命名"),"rename menu")
        tap(button("清空名称"),"clear old")
        let field=app.textFields["请输入名称"]
        tap(field,"new name");field.typeText("QA-Renamed-04")
        tap(app.navigationBars.buttons["保存"],"save rename")
        search("QA-Renamed-04")
        tap(findVisible("管理QA-Renamed-04"),"manage renamed")
        tap(button("复制为独立组件"),"copy menu")
        tap(button("复制"),"copy confirm")
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:8))
        search("QA-Renamed-04")
        XCTAssertTrue(label("2 项").waitForExistence(timeout:8))
        capture("library-copied-independent")
        tap(findVisible("管理QA-Renamed-04 副本"),"copy manage")
        tap(button("删除组件"),"delete synthetic copy")
        capture("library-delete-confirmation")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.15)).tap()
        XCTAssertTrue(button("QA-Renamed-04 副本").waitForExistence(timeout:5))
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:8))
        choose("内置精选")
        XCTAssertTrue(button("小企鹅回家").waitForExistence(timeout:8))
        capture("library-featured-from-mixed")
    }
    // This scenario follows the existing-data management test.
    func testExistingDismissWeatherPreview() throws {
        app.launch()
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:12))
        choose("我的组件");search("QA-Renamed-04")
        tap(findVisible("管理QA-Renamed-04 副本"),"copy manage")
        tap(button("删除组件"),"confirm delete menu")
        capture("library-delete-no-mutation")
        app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.15)).tap()
        XCTAssertTrue(label("15 个自建 · 3 个内置").exists)
        XCTAssertTrue(button("QA-Renamed-04 副本").waitForExistence(timeout:5))
        choose("内置精选")
        capture("library-featured-from-mixed")
        tap(button("小企鹅回家"),"existing fixed penguin detail")
        XCTAssertTrue(app.navigationBars["小企鹅回家"].waitForExistence(timeout:8))
        capture("library-fixed-penguin")
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(button("水獭天气日记"),"existing fixed weather detail")
        XCTAssertTrue(app.navigationBars["水獭天气日记"].waitForExistence(timeout:8))
        let weatherButton=app.buttons.matching(NSPredicate(format:"label CONTAINS %@","真实天气")).firstMatch
        for _ in 0..<4 where !weatherButton.isHittable{app.swipeUp()}
        tap(weatherButton,"weather settings")
        let sw=app.switches["启用中央气象台数据"]
        XCTAssertTrue(sw.waitForExistence(timeout:8))
        if sw.value as? String=="0"{sw.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap()}
        tap(button("选择杭州"),"choose synthetic city, not physical location")
        sleep(10)
        capture("library-weather-settings-real")
        tap(app.navigationBars.buttons["保存"],"save synthetic city")
        sleep(5)
        capture("library-weather-detail-real")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(button("水獭天气日记").waitForExistence(timeout:8))
        sleep(5)
        capture("library-weather-thumb-real")
        XCTAssertTrue(label("15 个自建 · 3 个内置").exists)
        tap(button("水獭天气日记"),"return same weather identity")
        for _ in 0..<4 where !weatherButton.isHittable{app.swipeUp()}
        tap(weatherButton,"check selected city persisted")
        XCTAssertTrue(app.buttons["杭州"].exists || app.buttons["杭州市"].exists)
        capture("library-weather-persistence")
    }
    // Synthetic schema-24-style disk fixture; only isolated QA app.
    func testLegacyFixtureReducedMotion() throws {
        app.launchArguments=["--qa-reduce-motion"]; app.launch()
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:12))
        choose("我的组件")
        capture("library-legacy-migrated-neutral")
        tap(button("横向"),"wide filter reduced-motion")
        XCTAssertTrue(label("8 项").waitForExistence(timeout:8))
        capture("library-filter-reduced-motion")
        search("QA-Renamed-04")
        XCTAssertTrue(label("2 项").waitForExistence(timeout:8))
        tap(findVisible("QA-Renamed-04"),"legacy custom retained")
        XCTAssertTrue(app.navigationBars["QA-Renamed-04"].waitForExistence(timeout:8))
        capture("library-legacy-custom-detail")
        app.navigationBars.buttons.element(boundBy:0).tap()
        choose("内置精选")
        for name in ["小猪存钱罐","小企鹅回家","水獭天气日记"] {XCTAssertTrue(button(name).exists)}
        capture("library-migrated-featured-neutral")
        tap(button("小猪存钱罐"),"fixed migrated identity reduced-motion")
        XCTAssertTrue(app.navigationBars["小猪存钱罐"].waitForExistence(timeout:8))
        capture("library-migrated-detail-reduced-motion")
        app.terminate();app.launchArguments=[];app.launch()
        XCTAssertTrue(label("15 个自建 · 3 个内置").waitForExistence(timeout:8))
    }
}
