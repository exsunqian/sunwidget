import XCTest
final class PartnerNavigation30UITests:XCTestCase{
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    private var deck:XCUIElement{app.scrollViews["library.deck"]}
    private var page:XCUIElement{app.descendants(matching:.any).matching(identifier:"library.pageIndicator").firstMatch}
    override func setUpWithError()throws{continueAfterFailure=false}
    private func b(_ name:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label CONTAINS %@",name)).firstMatch}
    private func exact(_ name:String)->XCUIElement{app.buttons.matching(NSPredicate(format:"label == %@",name)).firstMatch}
    private func l(_ text:String)->XCUIElement{app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch}
    private func tap(_ e:XCUIElement,_ desc:String,scroll:Bool=false,file:StaticString=#filePath,line:UInt=#line){
        if scroll{for _ in 0..<6{if e.exists && e.isHittable{break};app.swipeUp()}}
        XCTAssertTrue(e.waitForExistence(timeout:8),desc,file:file,line:line)
        XCTAssertTrue(e.isHittable,desc,file:file,line:line);e.tap()
    }
    private func shot(_ label:String){
        Thread.sleep(forTimeInterval:0.24)
        let sh=XCTAttachment(screenshot:app.screenshot());sh.name=label;sh.lifetime = .keepAlways;add(sh)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=label+"-ax";ax.lifetime = .keepAlways;add(ax)
        print("BUILD30 QA "+label)
    }
    private func focus(_ name:String,_ n:Int){
        let card=exact(name),edit=exact("编辑"+name),deadline=Date().addingTimeInterval(10)
        while Date()<deadline{
            if card.exists && card.isHittable && card.isSelected && page.exists && page.label.contains("第 \(n) 项") && edit.exists && edit.isEnabled{break}
            Thread.sleep(forTimeInterval:0.1)
        }
        XCTAssertTrue(card.exists && card.isHittable && card.isSelected)
        XCTAssertLessThan(abs(card.frame.midX-app.frame.midX),4.1)
        XCTAssertTrue(page.label.contains("第 \(n) 项"))
        XCTAssertTrue(edit.exists && edit.isEnabled)
    }
    private func drag(_ forward:Bool){
        let from=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.78:0.22,dy:0.49))
        let to=deck.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.22:0.78,dy:0.49))
        from.press(forDuration:0.04,thenDragTo:to,withVelocity:.slow,thenHoldForDuration:0.10)
    }
    private func grid(){
        let t=app.buttons["library.viewMode"];XCTAssertTrue(t.waitForExistence(timeout:8))
        if t.label=="网格视图"{t.tap()}
    }
    private func openGrid(_ name:String){
        grid();tap(exact(name),"open "+name,scroll:true)
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout:8))
    }
    private func openFlow(_ name:String,_ n:Int,viaCard:Bool=false){
        focus(name,n);tap(exact(viaCard ? name:"编辑"+name),"open "+name)
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout:8))
    }
    private func back(){app.navigationBars.buttons.element(boundBy:0).tap()}
    private func appearance(_ name:String,animal:String,motion:String,marker:String){
        tap(b("外观与颜色"),"partner appearance",scroll:true)
        tap(b("动物、"),"animal picker",scroll:true);tap(exact(animal),"choose "+animal)
        tap(b("动画、"),"motion picker",scroll:true);tap(exact(motion),"choose "+motion)
        shot(marker+"-selected")
        tap(app.navigationBars.buttons["保存"],"save partner")
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout:8))
        shot(marker+"-detail")
    }
    func testAOriginalPigAndPenguinSwitch()throws{
        app.launch();focus("小猪存钱罐",1);shot("30-pig-original-library")
        openFlow("小猪存钱罐",1);shot("30-pig-original-detail")
        appearance("小猪存钱罐",animal:"企鹅",motion:"静态",marker:"30-pig-to-penguin")
        back();focus("小猪存钱罐",1);shot("30-pig-to-penguin-library")
        openFlow("小猪存钱罐",1);appearance("小猪存钱罐",animal:"沿用组件",motion:"自动",marker:"30-pig-restore")
        back();focus("小猪存钱罐",1);shot("30-pig-restore-library")
        drag(true);focus("小企鹅回家",2)
        openFlow("小企鹅回家",2);shot("30-penguin-original-detail")
        appearance("小企鹅回家",animal:"小猪",motion:"自动",marker:"30-penguin-to-pig")
        back();focus("小企鹅回家",2);shot("30-penguin-to-pig-library")
        openFlow("小企鹅回家",2);appearance("小企鹅回家",animal:"水獭",motion:"静态",marker:"30-penguin-to-otter")
        back();focus("小企鹅回家",2);shot("30-penguin-to-otter-library")
        openFlow("小企鹅回家",2);appearance("小企鹅回家",animal:"沿用组件",motion:"自动",marker:"30-penguin-restore")
        back();focus("小企鹅回家",2);shot("30-penguin-restore-library")
    }
    func testBApprovedPixelAndAnimeBoundary()throws{
        // Prior synthetic user-path test creates QA-Daily and an independent
        // copy from an approved pixel tiger package; no customer data.
        app.launch();openGrid("QA-Daily");shot("30-pixel-tiger-before")
        appearance("QA-Daily",animal:"企鹅",motion:"静态",marker:"30-pixel-penguin")
        back();shot("30-pixel-penguin-library")
        tap(exact("QA-Daily"),"pixel component")
        appearance("QA-Daily",animal:"沿用组件",motion:"自动",marker:"30-pixel-restore")
        back();tap(exact("QA-Daily 副本"),"independent synthetic copy")
        XCTAssertTrue(app.navigationBars["QA-Daily 副本"].waitForExistence(timeout:8))
        tap(b("主题设置"),"change only copy theme finish",scroll:true)
        tap(exact("动漫"),"anime finish",scroll:true);tap(exact("动漫 虎"),"approved anime tiger",scroll:true)
        tap(b("保存主题设置"),"save anime theme",scroll:true)
        XCTAssertTrue(app.navigationBars["QA-Daily 副本"].waitForExistence(timeout:8));shot("30-anime-tiger-before")
        appearance("QA-Daily 副本",animal:"水獭",motion:"静态",marker:"30-anime-otter")
        back();shot("30-anime-otter-library")
        tap(exact("QA-Daily 副本"),"same copy")
        appearance("QA-Daily 副本",animal:"沿用组件",motion:"自动",marker:"30-anime-restore")
    }
    func testCNavigationNoFlashActualUserLoop()throws{
        app.launch();focus("小猪存钱罐",1)
        func loop(_ name:String,_ n:Int,_ id:String,viaCard:Bool){
            print("NAV30 START push "+id+" "+String(Date().timeIntervalSince1970))
            openFlow(name,n,viaCard:viaCard)
            print("NAV30 END push "+id+" "+String(Date().timeIntervalSince1970))
            shot("30-nav-"+id+"-detail")
            print("NAV30 START pop "+id+" "+String(Date().timeIntervalSince1970))
            back();focus(name,n)
            print("NAV30 END pop "+id+" "+String(Date().timeIntervalSince1970))
            shot("30-nav-"+id+"-library")
        }
        loop("小猪存钱罐",1,"small-pig-center",viaCard:true)
        loop("小猪存钱罐",1,"small-pig-edit",viaCard:false)
        drag(true);loop("小企鹅回家",2,"small-penguin",viaCard:true)
        drag(true);loop("水獭天气日记",3,"medium-otter-center",viaCard:true)
        loop("水獭天气日记",3,"medium-otter-edit",viaCard:false)
        drag(false);focus("小企鹅回家",2);shot("30-nav-return-and-swipe")
    }
}

// Use the isolated UIHarness test target, never the user's installed app.
final class GlobalParametersUITests:XCTestCase{
    func testGlobalCRUDThroughParameterTab()throws{
        continueAfterFailure=false
        let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
        let key="qa"+UUID().uuidString.replacingOccurrences(of:"-",with:"").prefix(10)
        app.launch()
        func openTab(){
            let tab=app.buttons.matching(NSPredicate(format:"label == %@ OR label == %@","参数","参数中心")).firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout:8));tab.tap()
        }
        openTab()
        let add=app.buttons["global.create"];XCTAssertTrue(add.waitForExistence(timeout:6));add.tap()
        let name=app.textFields["global.name"],field=app.textFields["global.key"],save=app.buttons["global.save"]
        name.tap();name.typeText("Demo")
        field.tap();field.typeText(String(key));save.tap()
        let row=app.buttons["global.row."+key]
        XCTAssertTrue(row.waitForExistence(timeout:8));XCTAssertTrue(row.label.contains("未关联组件"))
        row.tap()
        XCTAssertFalse(field.isEnabled)
        name.tap();name.typeText(" V2");save.tap()
        XCTAssertTrue(row.waitForExistence(timeout:5));XCTAssertTrue(row.label.contains("Demo V2"))
        app.terminate();app.launch();openTab()
        XCTAssertTrue(row.waitForExistence(timeout:8));XCTAssertTrue(row.label.contains("Demo V2"))
        row.tap()
        let remove=app.buttons["global.remove"];for _ in 0..<3 where !remove.isHittable{app.swipeUp()};remove.tap()
        app.buttons["确认删除"].tap()
        XCTAssertTrue(add.waitForExistence(timeout:6));XCTAssertFalse(row.exists)
    }
}
extension PartnerNavigation30UITests {
    private var edition:XCUIElement { app.descendants(matching:.any).matching(identifier:"library.editionNote").firstMatch }
    private func checkEdition(_ title:String,_ count:Int=5){
        XCTAssertTrue(edition.waitForExistence(timeout:8));XCTAssertTrue(edition.label.contains(title),edition.label)
        XCTAssertTrue(page.label.contains("共 \(count) 项"),page.label)
        XCTAssertFalse(app.staticTexts["当前使用"].exists,"do not imply unplaced component is in use")
    }
    func test31HomeDayAndNavigation()throws{
        app.launch();focus("小猪存钱罐",1);checkEdition("收入跟着工作时间走");shot("31-day-pig-home")
        openFlow("小猪存钱罐",1,viaCard:true)
        appearance("小猪存钱罐",animal:"企鹅",motion:"静态",marker:"31-pig-partner")
        back();focus("小猪存钱罐",1);checkEdition("收入跟着工作时间走");shot("31-day-partner-library")
        openFlow("小猪存钱罐",1);appearance("小猪存钱罐",animal:"沿用组件",motion:"自动",marker:"31-pig-restored")
        back();focus("小猪存钱罐",1);drag(true);focus("小企鹅回家",2);checkEdition("看看还有多久下班");shot("31-day-penguin-home")
        drag(true);focus("水獭天气日记",3);checkEdition("把当地天气放在桌面");shot("31-day-otter-home")
        openFlow("水獭天气日记",3);shot("31-day-wide-detail");back();focus("水獭天气日记",3);checkEdition("把当地天气放在桌面");shot("31-day-wide-return")
        grid();XCTAssertTrue(exact("水獭天气日记").waitForExistence(timeout:8));XCTAssertTrue(exact("QA-Daily").exists);shot("31-day-grid")
        let mode=app.buttons["library.viewMode"];XCTAssertEqual(mode.label,"卡片视图");mode.tap();focus("小猪存钱罐",1);checkEdition("收入跟着工作时间走");shot("31-day-grid-return")
    }
    func test31HomeDark()throws{
        app.launch();focus("小猪存钱罐",1);checkEdition("收入跟着工作时间走");shot("31-dark-pig-home")
        drag(true);focus("小企鹅回家",2);checkEdition("看看还有多久下班");shot("31-dark-penguin-home")
        drag(true);focus("水獭天气日记",3);checkEdition("把当地天气放在桌面");shot("31-dark-otter-home")
    }
}
