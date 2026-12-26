import XCTest

/// Dedicated synthetic simulator identity; never run against a real phone.
/// Run after the Build32 shelf/grid safety regression with only its two
/// synthetic self-made components and the three seeded built-ins.
final class FocusRepair33UITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.dragqa32")
    private let pig="小猪存钱罐",penguin="小企鹅回家",otter="水獭天气日记"
    private let wide="QA-Drag-Wide",small="QA-Drag-Square",created="存钱小屋"
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private var page:XCUIElement{app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    private func b(_ name:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",name)).firstMatch}
    private func contains(_ name:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label CONTAINS %@",name)).firstMatch}
    private func text(_ name:String)->XCUIElement{app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",name)).firstMatch}
    override func setUp(){super.setUp();continueAfterFailure=false}
    private func shot(_ marker:String){
        Thread.sleep(forTimeInterval:0.30)
        let a=XCTAttachment(screenshot:app.screenshot());a.name=marker;a.lifetime = .keepAlways;add(a)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=marker+"-ax";ax.lifetime = .keepAlways;add(ax)
        print("FOCUS33",marker,Date().timeIntervalSince1970)
    }
    private func tap(_ e:XCUIElement,_ note:String){
        XCTAssertTrue(e.waitForExistence(timeout:8),note);XCTAssertTrue(e.isHittable,note);e.tap()
    }
    private func aligned(_ name:String,index:Int,count:Int)->Bool{
        let c=b(name),e=b("编辑"+name)
        return c.exists && c.isSelected && c.isHittable &&
            abs(c.frame.midX-app.frame.midX)<=4.1 &&
            page.exists && page.label.contains("第 \(index) 项") && page.label.contains("共 \(count) 项") &&
            e.exists && e.isEnabled
    }
    @discardableResult private func focus(_ order:[String],expected:String?=nil,marker:String?=nil)->String{
        let until=Date().addingTimeInterval(13)
        repeat{
            if let match=order.enumerated().first(where:{(expected==nil || $0.element==expected!) &&
                aligned($0.element,index:$0.offset+1,count:order.count)}){
                guard expected==nil || match.element==expected else{
                    XCTFail("Expected \(expected!) but got \(match.element)");return match.element
                }
                if let marker{shot(marker)}
                return match.element
            }
            Thread.sleep(forTimeInterval:0.1)
        }while Date()<until
        shot(marker.map{$0+"-FAILED"} ?? "center-FAILED")
        XCTFail("No physically aligned actual UUID/page/Edit: order \(order), expected \(expected ?? "any")\n"+app.debugDescription)
        return expected ?? order[0]
    }
    private func swipe(_ forward:Bool,inside:XCUIElement?=nil){
        let a=inside?.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.92:0.09,dy:0.5))
            ?? deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.78:0.22,dy:0.47))
        let z=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.07:0.93,dy:0.47))
        a.press(forDuration:0.03,thenDragTo:z,withVelocity:.slow,thenHoldForDuration:0.07)
    }
    private func sort(_ name:String){tap(b("组件排序"),"open sort");tap(b(name),"sort "+name)}
    private func size(_ name:String){tap(b("组件尺寸"),"open size");tap(b(name),"filter "+name)}
    private func hideKeyboard(){
        if app.keyboards.count>0{
            let k=app.keyboards.buttons["Search"]
            if k.exists{k.tap()}
            else if app.keyboards.buttons["搜索"].exists{app.keyboards.buttons["搜索"].tap()}
            if app.keyboards.count>0{
                // Re-select the existing size only to clear the FocusState.
                // This does not alter membership or ordering.
                let filter=b("组件尺寸").value as? String ?? "全部"
                size(filter)
            }
        }
    }
    private func query(_ q:String){
        let clear=b("清空搜索")
        if clear.exists{tap(clear,"clear previous query")}
        let field=app.textFields["library.search"]
        tap(field,"search field");field.typeText(q);hideKeyboard()
    }
    private func clearQuery(){
        let clear=b("清空搜索")
        if clear.exists{tap(clear,"clear search")}
        hideKeyboard()
    }
    private func openBack(_ n:String,order:[String]){
        tap(b("编辑"+n),"edit exact "+n)
        XCTAssertTrue(app.navigationBars[n].waitForExistence(timeout:8))
        shot("33-detail-"+n)
        app.navigationBars.buttons.element(boundBy:0).tap()
        _=focus(order,expected:n,marker:"33-return-"+n)
    }
    private func drop(_ card:XCUIElement,x:Double=0.5,y:Double=0.82){
        card.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
            .press(forDuration:0.65,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:x,dy:y)),withVelocity:.slow,thenHoldForDuration:0.8)
    }
    private func cancel(){
        let c=b("取消")
        if c.exists && c.isHittable{c.tap()}
        else{app.coordinate(withNormalizedOffset:CGVector(dx:0.48,dy:0.235)).tap()}
        let end=Date().addingTimeInterval(5)
        while Date()<end && b("删除").exists{Thread.sleep(forTimeInterval:0.1)}
        XCTAssertFalse(b("删除").exists)
    }
    func testInventoryReplacementAndPhysicalIdentity()throws{
        app.launchArguments=["--qa-delete-drag"];app.launch()
        let initial=[pig,penguin,otter,wide,small]
        XCTAssertTrue(text("2 款自建").waitForExistence(timeout:20))
        _=focus(initial,expected:pig,marker:"33-start")
        swipe(true);_=focus(initial,expected:penguin)
        swipe(true);_=focus(initial,expected:otter)
        swipe(true);_=focus(initial,expected:wide,marker:"33-create-from-nonfirst-wide")
        tap(b("新建或导入组件"),"new sheet");tap(contains("存钱小屋"),"theme")
        tap(contains("创建并设置数据"),"create synthetic component")
        XCTAssertTrue(app.navigationBars[created].waitForExistence(timeout:12))
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(text("已创建「"+created+"」").waitForExistence(timeout:10))
        let recent=[created,wide,small,otter,penguin,pig]
        _=focus(recent,expected:created,marker:"33-created-real-first")
        openBack(created,order:recent)

        // The offset can stay zero while the unique UUID changes. Both
        // old geometry callback and stale selected ID were suspect.
        query(wide);_=focus([wide],expected:wide,marker:"33-unique-wide")
        openBack(wide,order:[wide])
        query(small);_=focus([small],expected:small,marker:"33-unique-square")
        query("NO-MATCH-FOCUS33")
        XCTAssertTrue(text("没有匹配的组件").waitForExistence(timeout:8))
        XCTAssertFalse(page.exists);XCTAssertFalse(b("编辑组件").exists);shot("33-empty")
        query(created);_=focus([created],expected:created,marker:"33-empty-to-unique")
        clearQuery();_=focus(recent,marker:"33-cleared-to-six")

        let names=recent.sorted{$0.localizedStandardCompare($1) == .orderedAscending}
        sort("名称排序");_=focus(names,marker:"33-name-sort")
        size("横向");let widths=names.filter{$0==wide || $0==otter}
        _=focus(widths,marker:"33-two-wide")
        query(wide);_=focus([wide],expected:wide,marker:"33-filter-unique-wide")
        size("方形");XCTAssertTrue(text("没有匹配的组件").waitForExistence(timeout:8))
        size("全部");_=focus([wide],expected:wide,marker:"33-size-empty-recover")
        clearQuery();_=focus(names,marker:"33-clear-filtered-query")

        sort("内置优先")
        let featured=[pig,penguin,otter,created,wide,small]
        _=focus(featured,marker:"33-featured-sort")
        query("QA-Drag")
        let two=[wide,small]
        let current=focus(two,marker:"33-two-custom")
        // Normal horizontal flick originating inside the current custom
        // card must not accidentally lift/deletes the card.
        swipe(current==wide,inside:b(current))
        let other=current==wide ? small:wide
        _=focus(two,expected:other,marker:"33-inside-card-horizontal")
        XCTAssertFalse(b("删除").exists)
        // Long press a visible side card rather than the centered card.
        let neighbor=b(current),central=b(other).frame
        var area=neighbor.frame.intersection(deck.frame).intersection(app.frame)
        // The centered card may overlap the neighboring transformed AX
        // bounds. Use only the genuinely exposed nonoverlapping part.
        if area.intersects(central){
            if area.midX<central.midX{area.size.width=max(0,central.minX-area.minX)}
            else{let end=area.maxX;area.origin.x=max(area.minX,central.maxX);area.size.width=max(0,end-area.minX)}
        }
        XCTAssertGreaterThan(area.width,15)
        let from=app.coordinate(withNormalizedOffset:CGVector(dx:area.midX/app.frame.width,dy:area.midY/app.frame.height))
        from.press(forDuration:0.65,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.82)),withVelocity:.slow,thenHoldForDuration:0.45)
        XCTAssertFalse(b("删除").exists,"non-centered hold cannot authorize deletion")
        let actual=focus(two,marker:"33-side-hold-safe")
        drop(b(actual),x:0.5,y:0.44);XCTAssertFalse(b("删除").exists)
        _=focus(two,expected:actual,marker:"33-drop-outside-safe")
        drop(b(actual));XCTAssertTrue(b("删除").waitForExistence(timeout:8))
        XCTAssertTrue(text("「"+actual+"」").exists);shot("33-confirm-actual-centered")
        cancel();_=focus(two,expected:actual,marker:"33-confirm-cancel-retains")
        XCTAssertTrue(text("3 款自建").exists)

        tap(app.buttons["library.viewMode"],"grid")
        tap(b(wide),"actual grid detail")
        XCTAssertTrue(app.navigationBars[wide].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        tap(app.buttons["library.viewMode"],"back to deck")
        _=focus(two,marker:"33-grid-to-deck")
        tap(b("参数"),"leave library tab")
        tap(b("组件"),"return library tab")
        _=focus(two,marker:"33-tab-return")
        clearQuery();_=focus(featured,marker:"33-final-clear")
        XCTAssertTrue(text("3 款自建").exists)
    }
}
