import XCTest

final class MotionDeckUITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    override func setUp(){super.setUp();continueAfterFailure=false}
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private func btn(_ name:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",name)).firstMatch}
    private func capture(_ name:String){
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=name;shot.lifetime = .keepAlways;add(shot)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=name+"-ax";ax.lifetime = .keepAlways;add(ax)
        print("MOTION QA "+name)
    }
    private func focus(_ name:String,_ p:Int,_ n:Int=3){
        let b=btn(name)
        XCTAssertTrue(b.waitForExistence(timeout:10))
        let page=app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch
        let edit=btn("编辑"+name)
        let stop=Date().addingTimeInterval(10)
        var aligned=false
        repeat{
            aligned=b.exists && b.isSelected && abs(b.frame.midX-app.frame.midX)<=4.1
                && page.exists && page.label.contains("第 \(p) 项") && page.label.contains("共 \(n) 项")
                && edit.exists && edit.isEnabled
            if !aligned{Thread.sleep(forTimeInterval:0.10)}
        }while !aligned && Date()<stop
        XCTAssertTrue(aligned,"Same real centered UUID/name/page/edit: \(name)")
        XCTAssertGreaterThan(b.frame.height,110)
        XCTAssertFalse(app.navigationBars[name].exists)
    }
    private func tapNeighbor(_ name:String){
        let b=btn(name);XCTAssertTrue(b.waitForExistence(timeout:5))
        let r=b.frame.intersection(deck.frame).intersection(app.frame)
        XCTAssertGreaterThan(r.width,15,"actual adjacent visible hit area");XCTAssertGreaterThan(r.height,30)
        let p=CGPoint(x:r.midX,y:r.midY)
        print("MOTION QA tap-neighbor \(name)")
        app.coordinate(withNormalizedOffset:CGVector(dx:(p.x-app.frame.minX)/app.frame.width,dy:(p.y-app.frame.minY)/app.frame.height)).tap()
    }
    private func drag(_ forward:Bool,velocity:XCUIGestureVelocity,hold:TimeInterval=0){
        XCTAssertTrue(deck.waitForExistence(timeout:8))
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.82:0.18,dy:0.46))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.18:0.82,dy:0.46))
        print("MOTION QA drag-forward=\(forward) speed=\(velocity) hold=\(hold)")
        from.press(forDuration:0.05,thenDragTo:to,withVelocity:velocity,thenHoldForDuration:hold)
    }
    private func chromeIsMinimal(){
        XCTAssertFalse(app.segmentedControls["library.sections"].exists)
        XCTAssertFalse(btn("上一项").exists);XCTAssertFalse(btn("下一项").exists)
        XCTAssertFalse(app.staticTexts["待桌面接收"].exists);XCTAssertFalse(app.staticTexts["待自动更新"].exists)
        XCTAssertFalse(app.staticTexts["共享参数设置"].exists)
        XCTAssertFalse(btn("管理GPT 龙娘 · 今日工资").exists)
    }
    func testContinuousTapDragBounce()throws{
        app.launch()
        focus("GPT 龙娘 · 今日工资",1);chromeIsMinimal();capture("motion-first-pig")
        // Tapping the partially visible adjacent card must scroll, not open it.
        tapNeighbor("GPT 龙娘 · 下班倒计时")
        focus("GPT 龙娘 · 下班倒计时",2);capture("motion-neighbor-tap-penguin");sleep(1)
        // A deliberate slow drag displays every intermediate geometry up to the snap.
        drag(true,velocity:.slow,hold:0.15)
        focus("GPT 龙娘 · 天气",3);capture("motion-slow-drag-wide");sleep(1)
        // At the end, no fourth item or incorrect edit may materialize.
        drag(true,velocity:.fast);focus("GPT 龙娘 · 天气",3)
        capture("motion-end-restraint")
        // Natural fast reverse movement from wide to square is distinct from slow swipe.
        drag(false,velocity:.fast)
        focus("GPT 龙娘 · 下班倒计时",2);capture("motion-quick-back-square");sleep(1)
        tapNeighbor("GPT 龙娘 · 今日工资")
        focus("GPT 龙娘 · 今日工资",1);capture("motion-neighbor-back-pig")
        btn("编辑GPT 龙娘 · 今日工资").tap();XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("GPT 龙娘 · 今日工资",1);capture("motion-correct-editor-return")
    }
    private func findSystemCell(_ settings:XCUIApplication,labels:[String])->XCUIElement{
        settings.descendants(matching:.any).matching(NSPredicate(format:"label IN %@",labels)).firstMatch
    }
    private func withReducedMotion(_ run:()throws->Void)throws{
        #if !targetEnvironment(simulator)
        throw XCTSkip("This settings mutation is permitted only in the isolated synthetic simulator")
        #endif
        // Actual system preference on a dedicated synthetic simulator.
        let settings=XCUIApplication(bundleIdentifier:"com.apple.Preferences")
        settings.launch()
        let control=settings.switches["REDUCE_MOTION"]
        if !control.waitForExistence(timeout:4){
            let accessibility=findSystemCell(settings,labels:["Accessibility","辅助功能","无障碍","無障礙","輔助使用"])
            _ = accessibility.waitForExistence(timeout:12)
            for _ in 0..<3 where !accessibility.isHittable{settings.swipeDown()}
            for _ in 0..<5 where !accessibility.isHittable{settings.swipeUp()}
            guard accessibility.waitForExistence(timeout:3),accessibility.isHittable else{
                throw XCTSkip("Unable to find actual isolated simulator Accessibility settings")
            }
            accessibility.tap()
            let motion=findSystemCell(settings,labels:["Motion","动态效果","動態效果","动态","動態"])
            for _ in 0..<4 where !motion.isHittable{settings.swipeUp()}
            guard motion.waitForExistence(timeout:3),motion.isHittable else{
                throw XCTSkip("Unable to find actual isolated simulator Motion settings")
            }
            motion.tap()
        }
        guard control.waitForExistence(timeout:8) else{throw XCTSkip("Actual system Reduce Motion switch unavailable")}
        let prior=(control.value as? String) == "1"
        func toggle(to enabled:Bool){
            // Settings accessibility element spans its whole labeled row; tap
            // the actual trailing switch, not the label at row center.
            if control.value as? String != (enabled ? "1":"0"){
                control.coordinate(withNormalizedOffset:CGVector(dx:0.92,dy:0.5)).tap()
                let w=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",enabled ? "1":"0"),object:control)
                _=XCTWaiter.wait(for:[w],timeout:4)
            }
        }
        // XCTest stops the test on fatal assertion; register actual settings
        // cleanup as teardown, not a fallthrough/defer in the failing body.
        addTeardownBlock{[app] in
            app.terminate();settings.activate()
            if control.waitForExistence(timeout:5){toggle(to:prior)}
            print("MOTION QA restored system Reduce Motion="+String(prior))
            XCTAssertEqual(control.value as? String,prior ? "1":"0")
        }
        toggle(to:true)
        XCTAssertEqual(control.value as? String,"1","system switch must actually be enabled")
        print("MOTION QA actual system Reduce Motion enabled")
        try run()
    }
    func testReducedMotionStillUsable()throws{
        try withReducedMotion {
        app.launch()
        focus("GPT 龙娘 · 今日工资",1);chromeIsMinimal();capture("motion-reduced-first")
        drag(true,velocity:.slow)
        focus("GPT 龙娘 · 下班倒计时",2);capture("motion-reduced-second")
        tapNeighbor("GPT 龙娘 · 天气")
        focus("GPT 龙娘 · 天气",3);capture("motion-reduced-wide")
        // Both directions of the original mixed family are required; the
        // initial S→M native snap failure must not be hidden by equal-width
        // previews. The M→S leading neighbor must be an operable real card.
        tapNeighbor("GPT 龙娘 · 下班倒计时");focus("GPT 龙娘 · 下班倒计时",2);capture("motion-reduced-mixed-back")
        tapNeighbor("GPT 龙娘 · 天气");focus("GPT 龙娘 · 天气",3)
        // Two actual adjacent wide cards in accessible mode need real slots,
        // not the old 0.62*viewport stride (which overlaps 90+ points).
        func choosePreview(_ id:String,_ title:String){
            let menu=app.descendants(matching:.any)["library.sizeMenu"].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout:5));menu.tap()
            let identified=app.buttons["library.previewSize."+id]
            let choice=identified.exists ? identified:btn(title)
            XCTAssertTrue(choice.waitForExistence(timeout:5));choice.tap()
        }
        for (id,title,ratio) in [("medium","中号",338.0/158.0),("large","大号",338.0/354.0)]{
            choosePreview(id,title)
            focus("GPT 龙娘 · 天气",3)
            let wide=btn("GPT 龙娘 · 天气").frame,neighbor=btn("GPT 龙娘 · 下班倒计时").frame
            XCTAssertEqual(Double(wide.width/wide.height),ratio,accuracy:0.05)
            XCTAssertLessThanOrEqual(neighbor.maxX,wide.minX+1,"untransformed accessible cards must not overlap")
            capture("motion-reduced-adjacent-"+id)
            tapNeighbor("GPT 龙娘 · 下班倒计时");focus("GPT 龙娘 · 下班倒计时",2)
            let centered=btn("GPT 龙娘 · 下班倒计时").frame
            XCTAssertLessThanOrEqual(centered.maxX,btn("GPT 龙娘 · 天气").frame.minX+1)
            tapNeighbor("GPT 龙娘 · 天气");focus("GPT 龙娘 · 天气",3)
        }
        choosePreview("designed","按设计尺寸")
        focus("GPT 龙娘 · 天气",3)
        btn("编辑GPT 龙娘 · 天气").tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 天气"].waitForExistence(timeout:8))
        }
    }
    // Run against the isolated Build40 migration fixture with the actual
    // previously-created QA-Drag-Wide, not by changing preview family.
    func testReducedMotionExistingWidePair()throws{
        try withReducedMotion {
            app.launch()
            let menu=app.descendants(matching:.any)["library.sizeMenu"].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout:8));menu.tap()
            let wideFilter=btn("横向")
            XCTAssertTrue(wideFilter.waitForExistence(timeout:5));wideFilter.tap()
            let primary=btn("GPT 龙娘 · 天气"),neighbor=btn("QA-Drag-Wide")
            XCTAssertTrue(primary.waitForExistence(timeout:8))
            guard neighbor.waitForExistence(timeout:8) else{throw XCTSkip("Requires the real isolated Build40 QA-Drag-Wide fixture")}
            focus("GPT 龙娘 · 天气",1,2)
            let first=primary.frame,second=neighbor.frame
            XCTAssertEqual(first.width/first.height,338.0/158.0,accuracy:0.05)
            XCTAssertEqual(second.width/second.height,338.0/158.0,accuracy:0.05)
            XCTAssertGreaterThanOrEqual(second.minX,first.maxX-1,"actual original M/M gaps")
            capture("motion-reduced-existing-wide-1")
            tapNeighbor("QA-Drag-Wide");focus("QA-Drag-Wide",2,2)
            XCTAssertLessThanOrEqual(primary.frame.maxX,neighbor.frame.minX+1,"actual original M/M return gap")
            neighbor.tap()
            XCTAssertTrue(app.navigationBars["QA-Drag-Wide"].waitForExistence(timeout:8))
            capture("motion-reduced-existing-wide-detail")
            app.navigationBars.buttons.element(boundBy:0).tap()
            focus("QA-Drag-Wide",2,2);capture("motion-reduced-existing-wide-detail-return")
            tapNeighbor("GPT 龙娘 · 天气");focus("GPT 龙娘 · 天气",1,2)
        }
    }
    func testZZArtworkUpdatesAfterAppearance()throws{
        app.launch()
        focus("GPT 龙娘 · 今日工资",1);capture("motion-color-before")
        btn("编辑GPT 龙娘 · 今日工资").tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
        let appearance=app.buttons.matching(NSPredicate(format:"label CONTAINS %@","外观与颜色")).firstMatch
        for _ in 0..<3 where !appearance.isHittable{app.swipeUp()}
        XCTAssertTrue(appearance.waitForExistence(timeout:5));appearance.tap()
        let flag=app.switches["自定义背景"]
        XCTAssertTrue(flag.waitForExistence(timeout:5))
        if flag.value as? String=="0"{flag.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap()}
        XCTAssertEqual(flag.value as? String,"1")
        let color=app.buttons["#2A5042"]
        for _ in 0..<3 where !color.isHittable{app.swipeUp()}
        XCTAssertTrue(color.waitForExistence(timeout:5));color.tap()
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#2A5042")
        app.navigationBars.buttons["保存"].tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("GPT 龙娘 · 今日工资",1);capture("motion-color-after")
        // Verify the setting is persisted and observed again after navigation.
        btn("编辑GPT 龙娘 · 今日工资").tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
        for _ in 0..<3 where !appearance.isHittable{app.swipeUp()}
        appearance.tap()
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#2A5042")
        capture("motion-color-persisted")
    }
}
