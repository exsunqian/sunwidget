import XCTest

final class PlacementTests: XCTestCase {
    private func capture(_ label:String, _ spring: XCUIApplication) {
        let shot=XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        shot.name=label;shot.lifetime = .keepAlways;add(shot)
        print("LABUI \(label) \(spring.debugDescription)")
    }
    private func button(_ app:XCUIApplication,_ names:[String])->XCUIElement {
        app.buttons.matching(NSPredicate(format:"label IN %@",names)).firstMatch
    }
    private func gallery(_ spring:XCUIApplication) throws {
        // Long press on a blank lower part of this dedicated device home page.
        if !button(spring,["完成","Done"]).exists {
            spring.coordinate(withNormalizedOffset:CGVector(dx:0.49,dy:0.78)).press(forDuration:1.6)
        }
        let edit=button(spring,["编辑","Edit"])
        XCTAssertTrue(edit.waitForExistence(timeout:5));edit.tap()
        let menuAdd=button(spring,["添加小组件","Add Widget"])
        XCTAssertTrue(menuAdd.waitForExistence(timeout:5));menuAdd.tap()
        let search=spring.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout:8))
        search.tap();search.typeText("Descriptor")
        let lab=spring.cells.matching(NSPredicate(format:"label IN %@",["GlassDescriptorLab","Descriptor Lab"])).firstMatch
        XCTAssertTrue(lab.waitForExistence(timeout:6));lab.tap()
    }
    private func place(_ spring:XCUIApplication,_ name:String) throws {
        try gallery(spring)
        let wanted=spring.buttons.matching(NSPredicate(format:"label CONTAINS %@",name)).firstMatch
        for _ in 0..<4 {
            if wanted.exists && wanted.isHittable {break}
            spring.coordinate(withNormalizedOffset:CGVector(dx:0.76,dy:0.57)).press(forDuration:0.1,thenDragTo:spring.coordinate(withNormalizedOffset:CGVector(dx:0.22,dy:0.57)))
            sleep(1)
        }
        capture("picker-"+name,spring)
        XCTAssertTrue(wanted.exists && wanted.isHittable)
        let add=spring.buttons.matching(NSPredicate(format:"label CONTAINS %@ OR label CONTAINS %@","添加小组件","Add Widget")).firstMatch
        XCTAssertTrue(add.exists && add.isHittable);add.tap()
        sleep(2)
        let done=button(spring,["完成","Done"])
        if done.exists && done.isHittable{done.tap()}
        sleep(2)
        capture("placed-"+name,spring)
    }
    func testPlaceBoth() throws {
        let app=XCUIApplication(bundleIdentifier:"com.example.glassdescriptorlab.20261225")
        app.launch();XCUIDevice.shared.press(.home)
        let spring=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        XCTAssertTrue(spring.wait(for:.runningForeground,timeout:10))
        sleep(1)
        // App launch/home cycles close any previous widget-picker sheet.
        if button(spring,["关闭","Close"]).exists {button(spring,["关闭","Close"]).tap()}
        capture("before-placement",spring)
        try place(spring,"Control")
        try place(spring,"Experimental")
        capture("style2-home-t0",spring)
        sleep(6)
        capture("style2-home-t6",spring)
    }

    func testInspectPhotos() throws {
        let photos=XCUIApplication(bundleIdentifier:"com.apple.mobileslideshow")
        photos.launch()
        sleep(2)
        capture("photos-start",photos)
        let proceed=button(photos,["继续","Continue"])
        if proceed.exists && proceed.isHittable {proceed.tap();sleep(2)}
        capture("photos-library",photos)
        let grid=photos.cells.allElementsBoundByIndex
        print("PHOTO_CELLS "+grid.map{$0.label}.joined(separator:" | "))
    }


    func testMoveAndWallpaper() throws {
        // Move only the known experimental widget in the lab's dedicated page.
        XCUIDevice.shared.press(.home)
        let spring=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        XCTAssertTrue(spring.wait(for:.runningForeground,timeout:8))
        let exp=spring.staticTexts["Experimental"]
        if !exp.exists || !exp.isHittable {spring.swipeLeft();sleep(1)}
        XCTAssertTrue(exp.exists && exp.isHittable)
        capture("style2-before-move",spring)
        spring.coordinate(withNormalizedOffset:CGVector(dx:0.51,dy:0.79)).press(forDuration:1.5)
        sleep(1)
        let done=button(spring,["完成","Done"])
        XCTAssertTrue(done.exists)
        // The top-left known experiment is moved to a lower left grid location.
        spring.coordinate(withNormalizedOffset:CGVector(dx:0.27,dy:0.18)).press(forDuration:0.15,thenDragTo:spring.coordinate(withNormalizedOffset:CGVector(dx:0.27,dy:0.62)),withVelocity:.slow,thenHoldForDuration:0.8)
        sleep(1)
        if done.isHittable {done.tap()}
        sleep(2)
        capture("style2-after-move",spring)
        // Open solely the matching synthetic asset; never select stock or other images.
        let photos=XCUIApplication(bundleIdentifier:"com.apple.mobileslideshow")
        photos.launch()
        let proceed=button(photos,["继续","Continue"])
        if proceed.waitForExistence(timeout:4) && proceed.isHittable{proceed.tap();sleep(1)}
        let synthetic=photos.images.matching(NSPredicate(format:"identifier == %@ AND label == %@","PXGGridLayout-Info","截屏, 12月25日, 22:23")).firstMatch
        if synthetic.waitForExistence(timeout:6) && synthetic.isHittable {
            synthetic.tap();sleep(2)
            capture("synthetic-photo-open-v2",photos)
            let share=photos.buttons.matching(NSPredicate(format:"label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@","共享","分享","Share")).firstMatch
            if share.waitForExistence(timeout:4) && share.isHittable {
                share.tap();sleep(2)
                capture("share-sheet-v2",photos)
                let wallpaper=photos.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@ OR label CONTAINS %@","用作墙纸","Use as Wallpaper")).firstMatch
                if !wallpaper.exists {
                    photos.coordinate(withNormalizedOffset:CGVector(dx:0.6,dy:0.87)).press(forDuration:0.1,thenDragTo:photos.coordinate(withNormalizedOffset:CGVector(dx:0.6,dy:0.38)))
                    sleep(1)
                    capture("share-sheet-scrolled-v2",photos)
                }
                if wallpaper.exists && wallpaper.isHittable {
                    wallpaper.tap();sleep(2)
                    capture("wallpaper-editor",spring)
                    let add=button(spring,["添加","Add"])
                    if add.exists && add.isHittable {
                        add.tap();sleep(1)
                        capture("wallpaper-apply",spring)
                        let pair=button(spring,["设为墙纸对","设为墙纸组合","Set as Wallpaper Pair"])
                        if pair.exists && pair.isHittable {pair.tap();sleep(1)}
                    }
                }
            }
        }
        XCUIDevice.shared.press(.home);sleep(2)
        capture("style2-final-home",spring)
        sleep(7)
        capture("style2-final-home-t7",spring)
    }
    func testCurrentHome() throws {
        XCUIApplication(bundleIdentifier:"com.example.glassdescriptorlab.20261225").launch()
        XCUIDevice.shared.press(.home)
        let spring=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        XCTAssertTrue(spring.wait(for:.runningForeground,timeout:8));sleep(2)
        if !spring.staticTexts["Experimental"].exists {spring.swipeLeft();sleep(1)}
        capture("style1-t0",spring)
        sleep(7)
        capture("style1-t7",spring)
    }
}
