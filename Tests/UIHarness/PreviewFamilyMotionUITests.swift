import XCTest

/// Harness-only: exercises preview-family choices without changing saved
/// component identity, package declarations or the desktop widget family.
final class PreviewFamilyMotionUITests:XCTestCase {
    private let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.uiqa.20261226")
    private let pig="GPT 龙娘 · 今日工资"
    override func setUp(){super.setUp();continueAfterFailure=false}
    private func card(_ name:String)->XCUIElement {
        app.buttons.matching(NSPredicate(format:"label == %@",name)).firstMatch
    }
    private func focus(_ name:String,ratio:CGFloat)->CGRect{
        let b=card(name), edit=card("编辑"+name)
        let end=Date().addingTimeInterval(10)
        while Date()<end{
            if b.exists,b.isSelected,abs(b.frame.midX-app.frame.midX)<=4.1,
                b.frame.height>90,abs(b.frame.width/b.frame.height-ratio)<0.045,
               edit.exists,edit.isEnabled{return b.frame}
            Thread.sleep(forTimeInterval:0.10)
        }
        XCTFail("preview changed focus/real aspect ratio: "+app.debugDescription)
        return .zero
    }
    private func selectSize(_ id:String,_ label:String){
        let menu=app.descendants(matching:.any)["library.sizeMenu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout:8));menu.tap()
        let identified=app.buttons["library.previewSize."+id]
        let row=identified.exists ? identified:app.buttons[label].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout:6));row.tap()
    }
    private func shot(_ label:String){
        let a=XCTAttachment(screenshot:app.screenshot());a.name=label;a.lifetime = .keepAlways;add(a)
        let tree=XCTAttachment(string:app.debugDescription);tree.name=label+"-ax";tree.lifetime = .keepAlways;add(tree)
    }
    func testTemporaryLargeMediumSmallAndOriginal()throws{
        app.launch()
        let baseline=focus(pig,ratio:1)
        selectSize("large","大号")
        let large=focus(pig,ratio:338.0/354.0);shot("app-motion-large-reference")
        XCTAssertGreaterThan(large.height,baseline.height*1.45)
        // Preview mode never renames or reselects the component when editing.
        card("编辑"+pig).tap()
        XCTAssertTrue(app.navigationBars[pig].waitForExistence(timeout:8))
        app.navigationBars.buttons.element(boundBy:0).tap()
        _=focus(pig,ratio:338.0/354.0)
        selectSize("medium","中号")
        let medium=focus(pig,ratio:338.0/158.0);shot("app-motion-medium-reference")
        selectSize("small","小号")
        let small=focus(pig,ratio:1);shot("app-motion-small-reference")
        XCTAssertEqual(medium.width/small.width,338.0/158.0,accuracy:0.05)
        selectSize("designed","按设计尺寸")
        let original=focus(pig,ratio:1)
        XCTAssertEqual(baseline.width,original.width,accuracy:2)
        XCTAssertEqual(baseline.height,original.height,accuracy:2)
        XCTAssertTrue(app.descendants(matching:.any)["library.pageIndicator"].firstMatch.label.contains("第 1 项"))
        shot("app-motion-restored-reference")
    }
}
