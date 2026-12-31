import XCTest
import UIKit

/// Isolated, synthetic simulator fixture only, never the production phone.
/// No salary, weather location or private backup data is necessary.
final class AppMotionEditorUITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    override func setUp(){super.setUp();continueAfterFailure=false}
    private func named(_ name:String)->XCUIElement {
        app.buttons.matching(NSPredicate(format:"label == %@",name)).firstMatch
    }
    private func contains(_ name:String)->XCUIElement {
        app.buttons.matching(NSPredicate(format:"label CONTAINS %@",name)).firstMatch
    }
    private func grab(_ id:String)->XCUIElement {
        app.descendants(matching:.any).matching(identifier:id).firstMatch
    }
    private func scroll(_ upward:Bool) {
        let start=app.coordinate(withNormalizedOffset:CGVector(dx:0.52,dy:upward ? 0.88:0.62))
        let end=app.coordinate(withNormalizedOffset:CGVector(dx:0.52,dy:upward ? 0.62:0.88))
        start.press(forDuration:0.05,thenDragTo:end,withVelocity:.slow,thenHoldForDuration:0)
    }
    private func tap(_ e:XCUIElement,upward:Bool=true) {
        for _ in 0..<9 where !(e.exists && e.isHittable){scroll(upward)}
        XCTAssertTrue(e.exists && e.isHittable,"Expected actual visible target: "+e.debugDescription)
        e.tap()
    }
    private func shot(_ title:String){
        let image=XCTAttachment(screenshot:app.screenshot());image.name=title;image.lifetime = .keepAlways;add(image)
        let tree=XCTAttachment(string:app.debugDescription);tree.name=title+"-ax";tree.lifetime = .keepAlways;add(tree)
    }
    private func expand(_ title:String){
        let bar=app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout:8))
        // The actual native half sheet expands, not a second editor page.
        if bar.frame.minY>app.frame.height*0.24 {
            let from=bar.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.15))
            let to=app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.10))
            from.press(forDuration:0.06,thenDragTo:to,withVelocity:.slow,thenHoldForDuration:0)
        }
        XCTAssertTrue(grab("editor.preview.artwork").waitForExistence(timeout:5))
    }
    private func openPig(){
        let edit=named("编辑GPT 龙娘 · 今日工资")
        XCTAssertTrue(edit.waitForExistence(timeout:10));edit.tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
    }
    private func openAppearance(){
        tap(contains("外观与颜色"));expand("外观与颜色")
    }
    private func setFamily(_ title:String){
        let segment=app.segmentedControls["editor.preview.size"]
        let choice=segment.buttons[title]
        if choice.exists{choice.tap()}else{tap(named(title))}
        XCTAssertTrue(grab("editor.preview.artwork").exists)
        shot("editor-family-"+title)
    }
    private func chooseColor(_ hex:String){
        let flag=app.switches["自定义背景"]
        if !flag.isHittable{for _ in 0..<4 where !flag.isHittable{scroll(true)}}
        XCTAssertTrue(flag.exists && flag.isHittable)
        if flag.value as? String=="0"{flag.coordinate(withNormalizedOffset:CGVector(dx:0.89,dy:0.5)).tap()}
        tap(named(hex))
        let field=app.textFields["#RRGGBB"]
        for _ in 0..<4 where !field.isHittable{scroll(true)}
        XCTAssertEqual(field.value as? String,hex)
    }
    private func choosePartner(_ character:String,motion:String){
        let a=app.buttons["appearance.characters"]
        tap(a)
        tap(app.buttons["appearance.character."+character])
        XCTAssertTrue(app.buttons["appearance.character."+character].isSelected)
        XCTAssertTrue(grab("editor.preview.artwork").exists)
        let m=app.buttons["appearance.motions"]
        tap(m)
        for key in ["automatic","still","workPreview","gamingPreview"]{
            XCTAssertTrue(app.buttons["appearance.motion."+key].exists,"Missing motion option "+key)
        }
        tap(app.buttons["appearance.motion."+motion])
        XCTAssertTrue(app.buttons["appearance.motion."+motion].isSelected)
        XCTAssertTrue(grab("editor.preview.artwork").exists)
        shot("editor-partner-"+character+"-"+motion)
    }
    func testAppearanceDraftCancelThenSave(){
        // The clean fixture contains only the three featured components.
        app.launch();openPig();openAppearance()
        setFamily("小号");setFamily("中号");setFamily("大号");setFamily("小号")
        let flags=app.switches["自定义背景"]
        XCTAssertTrue(flags.waitForExistence(timeout:5));let oldColorOn=flags.value as? String
        chooseColor("#DBEAF8")
        choosePartner("claudeLady",motion:"still")
        app.navigationBars.buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
        openAppearance()
        XCTAssertEqual(app.switches["自定义背景"].value as? String,oldColorOn)
        let a=app.buttons["appearance.characters"],m=app.buttons["appearance.motions"]
        for _ in 0..<6 where !a.isHittable{scroll(true)}
        XCTAssertTrue(a.label.contains("GPT 龙娘"));XCTAssertTrue(m.label.contains("自动"))
        shot("editor-cancel-restored")
        app.navigationBars.buttons["取消"].tap()
        openAppearance()
        chooseColor("#2A5042");choosePartner("claudeLady",motion:"still")
        XCTAssertTrue(app.buttons["appearance.save"].exists)
        app.buttons["appearance.save"].tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 今日工资"].waitForExistence(timeout:8))
        shot("editor-local-save")
        openAppearance()
        let field=app.textFields["#RRGGBB"]
        for _ in 0..<6 where !field.isHittable{scroll(true)}
        XCTAssertEqual(field.value as? String,"#2A5042")
        for _ in 0..<6 where !a.isHittable{scroll(true)}
        XCTAssertTrue(a.label.contains("Claude 大小姐"));XCTAssertTrue(m.label.contains("静态"))
        shot("editor-reopened-persisted")
        app.navigationBars.buttons["取消"].tap()
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(named("编辑GPT 龙娘 · 今日工资").waitForExistence(timeout:8))
        XCTAssertTrue(named("GPT 龙娘 · 今日工资").exists)
    }

    // Use a separate clean featured component, not the user's wage,
    // location or previous appearance test state.
    private func openPenguinGrid(){
        let mode=app.buttons["library.viewMode"]
        XCTAssertTrue(mode.waitForExistence(timeout:10))
        if mode.label=="网格视图"{mode.tap()}
        visibleTap(named("GPT 龙娘 · 下班倒计时"))
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 下班倒计时"].waitForExistence(timeout:8))
    }
    private func visibleTap(_ element:XCUIElement){
        for _ in 0..<12 where !(element.exists && element.isHittable){
            let scrolls=(app.scrollViews.allElementsBoundByIndex+app.collectionViews.allElementsBoundByIndex)
                .filter{$0.exists && $0.isHittable && $0.frame.height>32}
            if let scroll=scrolls.max(by:{$0.frame.minY<$1.frame.minY}){scroll.swipeUp()}
            else{app.swipeUp()}
        }
        XCTAssertTrue(element.exists && element.isHittable,"Actual reachable AX item absent: "+element.debugDescription)
        element.tap()
    }
    private func openScenePaper(){
        visibleTap(contains("场景底色"))
        XCTAssertTrue(app.navigationBars["编辑参数"].waitForExistence(timeout:8))
        XCTAssertTrue(grab("editor.preview.artwork").waitForExistence(timeout:8))
        XCTAssertTrue(app.segmentedControls["editor.preview.size"].exists)
    }
    private func samplePixelShare(_ image:UIImage,red:Int,green:Int,blue:Int)throws->Double{
        let cg=try XCTUnwrap(image.cgImage),w=cg.width,h=cg.height
        var bytes=[UInt8](repeating:0,count:w*h*4)
        return try bytes.withUnsafeMutableBytes {storage in
            let rgb=try XCTUnwrap(CGColorSpace(name:CGColorSpace.sRGB))
            let ctx=try XCTUnwrap(CGContext(data:storage.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue))
            ctx.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))
            let p=storage.bindMemory(to:UInt8.self)
            var matching=0
            for i in 0..<(w*h){
                if abs(Int(p[i*4])-red)<=10 && abs(Int(p[i*4+1])-green)<=10 && abs(Int(p[i*4+2])-blue)<=10{matching+=1}
            }
            return Double(matching)/Double(w*h)
        }
    }
    func testParameterDraftCancelThenSave()throws{
        // Only the fixture's featured Penguin, known stable pair:
        // package B7200000-0000-4000-8000-000000000003
        // row B7200000-0000-4000-8000-000000000103
        // A genuine bound, non-private scene.paper color drives the renderer.
        // Start without a desktop appearance color override.
        app.launch();openPenguinGrid();openScenePaper()
        let field=app.textFields["#RRGGBB 或 #RRGGBBAA"]
        let artwork=grab("editor.preview.artwork")
        XCTAssertTrue(artwork.exists)
        let first=artwork.screenshot().image
        let before=try samplePixelShare(first,red:41,green:64,blue:84) // #294054
        visibleTap(named("深海 #294054"))
        XCTAssertEqual(field.value as? String,"#294054")
        XCTAssertTrue(artwork.exists)
        let after=try samplePixelShare(artwork.screenshot().image,red:41,green:64,blue:84)
        XCTAssertGreaterThan(after,before+0.02,"The actual preview must render the draft scene color; a selected swatch alone is insufficient")
        shot("parameter-paper-live-unsaved")
        app.navigationBars.buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 下班倒计时"].waitForExistence(timeout:8))
        openScenePaper()
        XCTAssertEqual(field.value as? String,"#E1EBF5") // fixture's default, not the cancelled draft
        let reverted=try samplePixelShare(artwork.screenshot().image,red:41,green:64,blue:84)
        XCTAssertLessThan(reverted,after-0.02)
        shot("parameter-paper-cancel-reverted")
        visibleTap(named("深海 #294054"))
        visibleTap(app.buttons["parameter.save"])
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 下班倒计时"].waitForExistence(timeout:8))
        shot("parameter-paper-saved-locally")
        openScenePaper()
        XCTAssertEqual(field.value as? String,"#294054")
        XCTAssertGreaterThan(try samplePixelShare(artwork.screenshot().image,red:41,green:64,blue:84),before+0.02)
        shot("parameter-paper-saved-reopened")
        app.navigationBars.buttons["取消"].tap()
        app.terminate();app.launch();openPenguinGrid();openScenePaper()
        XCTAssertEqual(field.value as? String,"#294054")
        shot("parameter-paper-cold-reopen")
        app.navigationBars.buttons["取消"].tap()
        // External isolated host-state projection checks the exact UUID after
        // these actual interactions. The test process cannot read host storage.
    }
    func testWorkbenchReferenceSizesNoWrite(){
        app.launch();openPenguinGrid()
        visibleTap(contains("高级编辑"))
        let picker=app.segmentedControls["editor.preview.size"]
        XCTAssertTrue(picker.waitForExistence(timeout:8))
        let art=grab("editor.preview.artwork")
        XCTAssertTrue(art.waitForExistence(timeout:8))
        let save=app.navigationBars.buttons["保存"]
        XCTAssertFalse(save.isEnabled,"Reference dimensions are not edits")
        for family in ["小号","中号","大号","小号"]{
            visibleTap(picker.buttons[family])
            XCTAssertTrue(picker.buttons[family].isSelected)
            XCTAssertTrue(art.exists)
            XCTAssertFalse(save.isEnabled)
            shot("workbench-reference-"+family)
        }
        let mode=app.segmentedControls.containing(.button,identifier:"JSON 代码").firstMatch
        visibleTap(mode.buttons["JSON 代码"])
        XCTAssertTrue(art.exists);XCTAssertFalse(save.isEnabled)
        shot("workbench-json-retains-preview")
        visibleTap(mode.buttons["可视组装"])
        XCTAssertTrue(art.exists);XCTAssertFalse(save.isEnabled)
        visibleTap(app.navigationBars.buttons["关闭"])
        XCTAssertTrue(app.navigationBars["GPT 龙娘 · 下班倒计时"].waitForExistence(timeout:8))
    }
}
