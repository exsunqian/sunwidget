import XCTest
final class IndependentUIQA: XCTestCase {
    var app:XCUIApplication!
    override func setUpWithError() throws {continueAfterFailure=false;app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")}
    func capture(_ label:String) {
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=label;shot.lifetime = .keepAlways;add(shot)
        let dump=XCTAttachment(string:app.debugDescription);dump.name=label+"-ax";dump.lifetime = .keepAlways;add(dump)
        print("QA "+label)
    }
    func byLabel(_ text:String)->XCUIElement {app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch}
    func b(_ text:String)->XCUIElement {app.buttons.matching(NSPredicate(format:"label CONTAINS %@",text)).firstMatch}
    func tap(_ e:XCUIElement,_ label:String,scroll:Bool=false,file:StaticString=#filePath,line:UInt=#line) {
        if scroll {for _ in 0..<6 {if e.exists && e.isHittable{break};app.swipeUp()}}
        XCTAssertTrue(e.waitForExistence(timeout:8),label,file:file,line:line)
        XCTAssertTrue(e.isHittable,label,file:file,line:line)
        e.tap()
    }
    func testRealCreationAppearanceCopy() throws {
        app.launch()
        capture("01-library-initial")
        XCTAssertTrue(byLabel("独立组件").exists)
        tap(app.buttons["新建或导入组件"],"new")
        capture("02-themes")
        tap(b("存钱小屋"),"savings")
        capture("03-wizard")
        tap(b("创建并设置数据"),"create")
        capture("04-new-detail")
        XCTAssertTrue(byLabel("桌面自动更新").waitForExistence(timeout:8))
        tap(b("外观与颜色"),"appearance")
        capture("05-appearance")
        let check=app.switches["自定义背景"]
        XCTAssertTrue(check.waitForExistence(timeout:5)); check.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap(); XCTAssertEqual(check.value as? String,"1")
        tap(b("#DBEAF8"),"preset color",scroll:true)
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#DBEAF8")
        capture("06-color")
        tap(b("系统材质"),"material",scroll:true)
        tap(b("跟随系统外观"),"system choice")
        tap(b("系统材质"),"material back")
        tap(app.buttons["普通"],"ordinary")
        tap(b("动画、"),"motion",scroll:true)
        tap(b("静态"),"still")
        capture("06b-four-preferences")
        tap(app.navigationBars.buttons["保存"],"save appearance")
        tap(b("班表与收入"),"work settings")
        capture("07-work")
        let own=app.switches["单独设置这个组件的班表"]; XCTAssertTrue(own.waitForExistence(timeout:5)); own.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap(); XCTAssertEqual(own.value as? String,"1")
        tap(b("填入冬夏作息"),"schedule preset")
        tap(b("填入预设"),"confirm preset")
        capture("08-work-preset")
        tap(b("上班 / 起始"),"time picker",scroll:true)
        capture("09-clock-wheel")
        XCTAssertGreaterThanOrEqual(app.pickerWheels.count,2)
        app.pickerWheels.element(boundBy:0).adjust(toPickerWheelValue:"09")
        app.pickerWheels.element(boundBy:1).adjust(toPickerWheelValue:"00")
        tap(b("确定"),"confirm time")
        capture("10-time-set")
        tap(app.navigationBars.buttons["保存"],"save work")
        capture("11-work-saved")
        XCTAssertFalse(byLabel("暂时无法预览").exists)
        // Actual ellipsis is a navigation-bar menu with a stable image accessibility name.
        let menu=app.navigationBars.buttons.matching(NSPredicate(format:"label CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS %@", "More","ellipsis","更多")).firstMatch
        if menu.exists {tap(menu,"component menu")} else {app.navigationBars.buttons.element(boundBy:app.navigationBars.buttons.count-1).tap()}
        capture("12-component-menu")
        tap(b("重命名"),"rename")
        tap(b("清空名称"),"clear name")
        let name=app.textFields["请输入名称"]
        tap(name,"new name");name.typeText("QA-Savings")
        tap(app.navigationBars.buttons["保存"],"rename save")
        capture("12b-renamed")
        tap(b("组件版本"),"history",scroll:true)
        capture("12c-version-history")
        tap(b("V1"),"restore old version")
        tap(app.buttons["恢复"],"confirm restore")
        capture("12d-version-restored")
        tap(b("完成"),"close history")
        if menu.exists {tap(menu,"component menu")} else {app.navigationBars.buttons.element(boundBy:app.navigationBars.buttons.count-1).tap()}
        tap(b("复制为独立组件"),"copy")
        capture("13-copy-confirmation")
        tap(app.buttons["复制"],"copy confirm")
        capture("14-library-copy")
        XCTAssertTrue(byLabel("2 个独立组件").waitForExistence(timeout:8))
        // Reopen app; actual persistence not merely transient UI.
        app.terminate();app.launch()
        capture("15-library-relaunch")
        XCTAssertTrue(byLabel("2 个独立组件").waitForExistence(timeout:8))
        XCTAssertFalse(byLabel("实例").exists)
    }
    func testCopyIndependentAppearance() throws {
        app.launch()
        capture("16-existing-two")
        XCTAssertTrue(byLabel("2 个独立组件").waitForExistence(timeout:8))
        // Preview descendants inflate parent AX hit frame beyond the visible card; tap actual on-screen title.
        let copyCard=app.buttons["QA-Savings 副本"]
        if copyCard.exists && copyCard.frame.minX>=app.frame.minX && copyCard.frame.maxX<=app.frame.maxX {
            tap(copyCard,"copy detail center")
        } else {
            let copyTitle=app.staticTexts["QA-Savings 副本"]
            XCTAssertTrue(copyTitle.waitForExistence(timeout:5))
            app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:copyTitle.frame.midX,dy:copyTitle.frame.midY)).tap()
            if !b("外观与颜色").waitForExistence(timeout:3) {
                // Same visible card, safely inside its preview tile rather than the oversized AX frame.
                app.coordinate(withNormalizedOffset:CGVector(dx:0.74,dy:0.48)).tap()
            }
        }
        capture("17-copy-detail")
        tap(b("外观与颜色"),"copy appearance")
        let color=app.switches["自定义背景"];XCTAssertEqual(color.value as? String,"1")
        tap(b("#2A5042"),"copy distinct color",scroll:true)
        tap(b("系统材质"),"copy material",scroll:true)
        tap(b("跟随系统外观"),"system")
        tap(b("动物、"),"animal",scroll:true)
        tap(app.buttons["企鹅"],"penguin")
        tap(b("动画、"),"animation",scroll:true)
        tap(b("动作预览"),"motion preview")
        capture("18-copy-independent-appearance")
        tap(app.navigationBars.buttons["保存"],"save copy")
        capture("19-copy-save-preview")
        app.terminate();app.launch()
        XCTAssertTrue(byLabel("2 个独立组件").waitForExistence(timeout:8))
        capture("20-copy-relaunch")
    }
    func testPatchedCardHitTargets() throws {
        app.launch()
        capture("22-library")
        XCTAssertTrue(byLabel("2 个独立组件").waitForExistence(timeout:8))
        func card(_ name:String,scroll:Bool=false) {
            let card=app.buttons[name]
            if scroll {for _ in 0..<5 where !card.isHittable {app.swipeUp()}}
            XCTAssertTrue(card.waitForExistence(timeout:8))
            let box=card.frame,screen=app.frame
            print("AX BOUNDS "+name+" "+String(describing:box))
            XCTAssertTrue(box.width>44 && box.height>44)
            XCTAssertTrue(box.minX>=screen.minX-1 && box.maxX<=screen.maxX+1)
            XCTAssertTrue(box.width<=screen.width)
            XCTAssertFalse(card.label.contains("桌面尺寸示意"));XCTAssertFalse(card.label.contains("实例"))
            tap(card,name+" center")
            XCTAssertTrue(b("外观与颜色").waitForExistence(timeout:8))
            capture("22-detail-"+name)
            app.navigationBars.buttons.element(boundBy:0).tap()
            XCTAssertTrue(byLabel("独立组件").waitForExistence(timeout:5))
        }
        card("QA-Savings")
        card("QA-Savings 副本")
        tap(app.buttons["新建或导入组件"],"new wide")
        tap(b("旧版示例"),"legacy examples",scroll:true)
        tap(b("雨窗 · 原生动画演示"),"wide sample",scroll:true)
        tap(b("仅导入项目"),"import wide")
        XCTAssertTrue(b("外观与颜色").waitForExistence(timeout:8))
        capture("22-new-wide-detail")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(byLabel("3 个独立组件").waitForExistence(timeout:8))
        capture("22-library-wide")
        card("窗边听雨")
        capture("22-final-library")
    }
    func testPublicMaterialRegression() throws {
        app.launch()
        capture("23-public-library")
        XCTAssertTrue(byLabel("3 个独立组件").waitForExistence(timeout:8))
        let original=app.buttons["QA-Savings"]
        for _ in 0..<6 where !original.isHittable{app.swipeUp()}
        tap(original,"previous original")
        tap(b("外观与颜色"),"public appearance")
        capture("23-public-material")
        XCTAssertTrue(b("系统材质").exists)
        XCTAssertFalse(byLabel("普通 / 透明玻璃 / 折射玻璃").exists)
        XCTAssertEqual(app.switches["自定义背景"].value as? String,"1")
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#DBEAF8")
        tap(b("#FFF2DD"),"ordinary custom preset",scroll:true)
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#FFF2DD")
        tap(app.navigationBars.buttons["保存"],"save ordinary")
        capture("23-public-color-saved")
        app.terminate();app.launch()
        XCTAssertTrue(byLabel("3 个独立组件").waitForExistence(timeout:8))
        capture("23-public-relaunch")
    }
    func featured(_ role:String,scroll:Bool=true) {
        let card=app.buttons["使用"+role]
        if scroll {
            if !card.isHittable && app.buttons["浏览内置精选"].exists {app.buttons["浏览内置精选"].tap()}
            for _ in 0..<10 where !card.isHittable{app.swipeUp()}
        }
        capture("24-shelf-before-"+role)
        XCTAssertTrue(card.waitForExistence(timeout:8))
        XCTAssertTrue(card.isHittable)
        let frame=card.frame
        print("FEATURED BOUNDS "+role+" "+String(describing:frame))
        XCTAssertTrue(frame.width>=44 && frame.height>=44)
        XCTAssertGreaterThanOrEqual(frame.minX,app.frame.minX-1)
        XCTAssertLessThanOrEqual(frame.maxX,app.frame.maxX+1)
        tap(card,"actual featured center")
        XCTAssertTrue(app.navigationBars[role].waitForExistence(timeout:8))
        XCTAssertFalse(app.navigationBars["设置主题"].exists)
        capture("24-detail-"+role)
    }
    func testFeaturedExistingComponents() throws {
        app.launch()
        XCTAssertTrue(byLabel("3 个独立组件").waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["QA-Savings"].exists)
        XCTAssertTrue(app.buttons["QA-Savings 副本"].exists)
        capture("24-existing-initial")
        featured("小猪存钱罐")
        XCTAssertFalse(byLabel("434.78").exists)
        tap(b("班表与收入"),"pig work setup")
        capture("24-pig-work-settings")
        XCTAssertEqual(app.switches["单独设置这个组件的班表"].value as? String,"0")
        tap(app.navigationBars.buttons["取消"],"close work")
        tap(b("外观与颜色"),"pig color")
        let toggle=app.switches["自定义背景"]
        XCTAssertTrue(toggle.exists)
        if toggle.value as? String=="0"{toggle.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap()}
        tap(b("#2A5042"),"set pigment",scroll:true)
        XCTAssertEqual(app.textFields["#RRGGBB"].value as? String,"#2A5042")
        tap(app.navigationBars.buttons["保存"],"save color")
        capture("24-pig-color-saved")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(byLabel("4 个独立组件").waitForExistence(timeout:8))
        featured("小企鹅回家")
        tap(b("班表与收入"),"penguin work setup")
        capture("24-penguin-work-settings")
        XCTAssertEqual(app.switches["单独设置这个组件的班表"].value as? String,"0")
        tap(app.navigationBars.buttons["取消"],"close penguin work")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(byLabel("5 个独立组件").waitForExistence(timeout:8))
        featured("水獭天气日记")
        XCTAssertFalse(byLabel("示例城市").exists)
        tap(b("真实天气"),"otter weather settings")
        capture("24-otter-weather-settings")
        XCTAssertEqual(app.switches["启用中央气象台数据"].value as? String,"0")
        tap(app.navigationBars.buttons["取消"],"close weather")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(byLabel("6 个独立组件").waitForExistence(timeout:8))
        app.terminate();app.launch()
        XCTAssertTrue(byLabel("6 个独立组件").waitForExistence(timeout:8))
        capture("24-six-components-relaunch")
    }
    func testFeaturedEmptyFirstScreen() throws {
        app.launch()
        XCTAssertTrue(byLabel("0 个独立组件").waitForExistence(timeout:8))
        XCTAssertTrue(byLabel("内置精选").exists)
        for role in ["小猪存钱罐","小企鹅回家","水獭天气日记"] {
            let card=app.buttons["使用"+role]
            XCTAssertTrue(card.exists && card.isHittable,role+" visible immediately")
        }
        capture("24-clean-initial")
        featured("小猪存钱罐",scroll:false)
        XCTAssertTrue(b("班表与收入").exists)
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(byLabel("1 个独立组件").waitForExistence(timeout:8))
        capture("24-clean-first-created")
    }
}
