import XCTest

final class TrueSizeDeckUITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    override func setUp(){super.setUp();continueAfterFailure=false}
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private func btn(_ name:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",name)).firstMatch}
    private func capture(_ name:String){
        Thread.sleep(forTimeInterval:0.32)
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
        XCTAssertFalse(btn("管理小猪存钱罐").exists)
    }
    func testActualScaleAndStableTitles()throws{
        app.launch()
        focus("小猪存钱罐",1);chromeIsMinimal();capture("size-small-pig")
        tapNeighbor("小企鹅回家")
        focus("小企鹅回家",2);capture("size-small-penguin")
        drag(true,velocity:.slow,hold:0.10)
        focus("水獭天气日记",3);capture("size-medium-otter")
        // The inverse wide-to-square transition is the exact former title
        // overlap defect. Record the screen continuously during this drag.
        drag(false,velocity:.slow,hold:0.10)
        focus("小企鹅回家",2);capture("size-medium-back-small")
        drag(true,velocity:.fast)
        focus("水獭天气日记",3);capture("size-fast-small-to-medium")
        tapNeighbor("小企鹅回家")
        focus("小企鹅回家",2);capture("size-tap-medium-to-small")
        btn("编辑小企鹅回家").tap()
        XCTAssertTrue(app.navigationBars["小企鹅回家"].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        focus("小企鹅回家",2);capture("size-correct-detail-return")
    }
}
