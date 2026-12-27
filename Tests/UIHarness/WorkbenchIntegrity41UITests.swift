// SDK27.3 actual synthetic simulator UI. Pair with temporary fixture.
import XCTest

final class WorkbenchIntegrity41UITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.workbenchqa41")
    private let a="QA-Authority-A",b="QA-Authority-B"
    private let aid="41000000-0000-4000-8000-000000000001",bid="41000000-0000-4000-8000-000000000002"
    override func setUpWithError()throws{continueAfterFailure=false}
    private func findButton(_ label:String)->XCUIElement{
        app.buttons.matching(NSPredicate(format:"label == %@",label)).firstMatch
    }
    private func shot(_ name:String){
        let image=XCTAttachment(screenshot:app.screenshot());image.name=name;image.lifetime = .keepAlways;add(image)
        let ax=XCTAttachment(string:app.debugDescription);ax.name=name+"-ax";ax.lifetime = .keepAlways;add(ax)
    }
    private func launch(){
        app.launchArguments=["--qa-workbench-integrity"];app.launch()
        let mode=app.buttons["library.viewMode"]
        XCTAssertTrue(mode.waitForExistence(timeout:12))
        let target=findButton(a)
        if !target.isHittable{mode.tap()}
        for _ in 0..<7 where !findButton(a).isHittable{app.swipeUp()}
        XCTAssertTrue(findButton(a).isHittable)
    }
    private func open(_ name:String){
        let target=findButton(name)
        for _ in 0..<8 where !target.isHittable{app.swipeDown()}
        for _ in 0..<10 where !target.isHittable{app.swipeUp()}
        XCTAssertTrue(target.waitForExistence(timeout:8) && target.isHittable)
        target.tap();XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout:8))
    }
    private func scrollTo(_ target:XCUIElement){
        for _ in 0..<9 where !target.isHittable{app.swipeUp()}
        XCTAssertTrue(target.isHittable)
    }
    private func row(_ id:String)->XCUIElement{app.buttons["parameter.row."+id]}
    private func footerEditor() -> XCUIElement{
        let target=row("qa.footer");scrollTo(target);target.tap()
        XCTAssertTrue(app.navigationBars["编辑参数"].waitForExistence(timeout:5))
        let editor=app.descendants(matching:.any).matching(identifier:"parameter.input.text").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout:6))
        return editor
    }
    private func replaceText(_ field:XCUIElement,_ value:String){
        // The short, real saved fixture text may fit on one line; UIKit's
        // long-press selection menu is not reliably presented on reopening.
        // Tap beyond its trailing characters, delete the measured text, and
        // verify actual clearance before typing. Do not weaken the value or
        // render-boundary assertions.
        let original=(field.value as? String) ?? ""
        XCTAssertEqual(original,"saved")
        field.coordinate(withNormalizedOffset:CGVector(dx:0.94,dy:0.45)).tap()
        field.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:original.count+1))
        let remaining=(field.value as? String) ?? ""
        if !(remaining.isEmpty || remaining==field.placeholderValue){shot("actual-native-parameter-clear-failed")}
        XCTAssertTrue(remaining.isEmpty || remaining==field.placeholderValue,"must clear saved text using the real editor")
        field.typeText(value)
        XCTAssertEqual(field.value as? String,value)
    }
    func testFooter101RejectedAndCancelPreservesSavedValue()throws{
        launch();open(a)
        let input=footerEditor();XCTAssertEqual(input.value as? String,"saved")
        replaceText(input,String(repeating:"x",count:101))
        XCTAssertEqual((input.value as? String)?.count,101)
        let error=app.descendants(matching:.any).matching(identifier:"parameter.draftIssue").firstMatch
        XCTAssertTrue(error.waitForExistence(timeout:7))
        let save=app.buttons["parameter.save"]
        XCTAssertTrue(save.isHittable);save.tap()
        XCTAssertTrue(app.navigationBars["编辑参数"].exists,"invalid save must not dismiss")
        XCTAssertEqual((input.value as? String)?.count,101,"rejected draft must remain editable")
        shot("footer-101-rejected")
        app.navigationBars["编辑参数"].buttons["取消"].tap()
        let reopened=footerEditor();XCTAssertEqual(reopened.value as? String,"saved","cancel/reopen reloads original")
        replaceText(reopened,String(repeating:"y",count:100))
        app.buttons["parameter.save"].tap()
        XCTAssertTrue(app.navigationBars[a].waitForExistence(timeout:8))
        let saved=footerEditor();XCTAssertEqual((saved.value as? String)?.count,100)
        XCTAssertTrue((saved.value as? String)?.allSatisfy{$0=="y"}==true)
        app.navigationBars["编辑参数"].buttons["取消"].tap()
        shot("footer-100-accepted")
        let custom=row("instance.custom.demo");scrollTo(custom)
        let trash=app.buttons["移除自定义字段"].firstMatch
        XCTAssertTrue(trash.isHittable);trash.tap()
        XCTAssertTrue(app.staticTexts["移除「QA 自定义字段」？"].waitForExistence(timeout:6),"delete names captured exact field")
        let title=app.staticTexts["移除「QA 自定义字段」？"]
        let cancel=app.buttons["取消"]
        shot("named-delete-confirmation")
        if cancel.isHittable{cancel.tap()}
        else {
            let outside=app.navigationBars[a].coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
            outside.tap()
        }
        let dismissed=NSPredicate(format:"exists == false")
        expectation(for:dismissed,evaluatedWith:title);waitForExpectations(timeout:5)
        XCTAssertTrue(custom.exists)
        XCTAssertTrue(custom.label.contains("kept"))
        shot("named-delete-cancel")
    }
    private func openCode()->XCUIElement{
        let entry=app.buttons.matching(NSPredicate(format:"label CONTAINS %@", "高级编辑")).firstMatch
        if !entry.isHittable{for _ in 0..<7 where !entry.isHittable{app.swipeUp()}}
        XCTAssertTrue(entry.isHittable);entry.tap()
        XCTAssertTrue(app.staticTexts["组件工作台"].waitForExistence(timeout:8))
        app.buttons["JSON 代码"].tap()
        let editor=app.textViews["workshop.code"]
        XCTAssertTrue(editor.waitForExistence(timeout:5));return editor
    }
    private func json(_ field:XCUIElement)throws->[String:Any]{
        let raw=try XCTUnwrap(field.value as? String)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any])
    }
    private func asciiJSON(_ object:[String:Any])throws->String{
        let data=try JSONSerialization.data(withJSONObject:object,options:[.sortedKeys,.withoutEscapingSlashes])
        let text=String(decoding:data,as:UTF8.self)
        // Escape CJK and other supplementary symbols for keyboard injection;
        // the declaration decodes to precisely the original Unicode strings.
        var out=""
        for u in text.utf16{
            if u>127{out += String(format:"\\u%04x",u)}
            else{out += String(UnicodeScalar(u)!)}
        }
        return out
    }
    func testWorkbenchIDSwapRejectedViaActualEditor()throws{
        launch();open(a)
        let editor=openCode()
        var object=try json(editor)
        XCTAssertEqual((object["id"] as? String)?.uppercased(),aid.uppercased())
        XCTAssertEqual(object["version"] as? Int,1)
        object["id"]=bid;object["name"]=b
        let replacement=try asciiJSON(object)
        editor.tap();editor.press(forDuration:0.9)
        let names=NSPredicate(format:"label IN %@",["Select All","全选"])
        let moreNames=NSPredicate(format:"label IN %@",["Show more items","More","更多","更多项目"])
        func item(_ label:NSPredicate)->XCUIElement? {
            let menu=app.menuItems.matching(label).firstMatch
            if menu.exists && menu.isHittable{return menu}
            let button=app.buttons.matching(label).firstMatch
            if button.exists && button.isHittable{return button}
            return nil
        }
        shot("actual-native-edit-menu")
        var select=item(names)
        if select==nil,let more=item(moreNames){more.tap();select=item(names)}
        guard let all=select else{XCTFail("Native text selection menu did not expose Select All");return}
        all.tap()
        editor.typeText(XCUIKeyboardKey.delete.rawValue)
        let cleared=(editor.value as? String) ?? ""
        XCTAssertTrue(cleared.isEmpty,"must really clear old JSON before a valid identity attack")
        editor.typeText(replacement)
        XCTAssertEqual(editor.value as? String,replacement)
        XCTAssertEqual((try json(editor)["id"] as? String)?.uppercased(),bid.uppercased())
        XCTAssertEqual(try json(editor)["version"] as? Int,1)
        if app.buttons["收起"].exists{app.buttons["收起"].tap()}
        let issue=app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "不能更改组件 ID")).firstMatch
        XCTAssertTrue(issue.waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["保存"].isEnabled)
        shot("wrong-owner-json-rejected")
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.navigationBars[a].waitForExistence(timeout:6))
        // The failed JSON draft is preserved under A, but never submitted.
        let draft=openCode();XCTAssertEqual((try json(draft)["id"] as? String)?.uppercased(),bid.uppercased())
        XCTAssertFalse(app.buttons["保存"].isEnabled)
        app.buttons["关闭"].tap()
        app.navigationBars[a].buttons.element(boundBy:0).tap()
        open(b)
        let untouched=openCode();XCTAssertEqual((try json(untouched)["id"] as? String)?.uppercased(),bid.uppercased())
        XCTAssertEqual(try json(untouched)["version"] as? Int,1)
        XCTAssertFalse(app.buttons["保存"].isEnabled)
        shot("actual-B-unchanged")
    }
}
