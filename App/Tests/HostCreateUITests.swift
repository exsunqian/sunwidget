import XCTest
final class HostCreateUITests:XCTestCase {
 func testBlankAutoOpensWorkbench() throws {
  continueAfterFailure=false
  let app=XCUIApplication(bundleIdentifier:ProcessInfo.processInfo.environment["SUNWIDGET_TEST_BUNDLE_ID"] ?? "com.example.sunwidget")
  app.launch()
  let plus=app.buttons["新建或导入组件"]
  XCTAssertTrue(plus.waitForExistence(timeout:10))
  plus.tap()
  let create=app.buttons["新建组件"]
  XCTAssertTrue(create.waitForExistence(timeout:5))
  if !create.isHittable {app.swipeUp()}
  create.tap()
  XCTAssertTrue(app.staticTexts["组件工作台"].waitForExistence(timeout:8))
  XCTAssertEqual(app.state,.runningForeground)
  XCTAssertTrue(app.buttons["JSON 代码"].exists)
  app.buttons["JSON 代码"].tap()
  let editor=app.textViews["workshop.code"]
  XCTAssertTrue(editor.waitForExistence(timeout:5))
  let raw=try XCTUnwrap(editor.value as? String)
  let o=try XCTUnwrap(try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any])
  XCTAssertEqual(o["name"] as? String,"我的组件")
  app.buttons["关闭"].tap()
  XCTAssertTrue(app.staticTexts["组件库"].waitForExistence(timeout:6))
  XCTAssertTrue(app.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@", "尚未发布到桌面")).firstMatch.waitForExistence(timeout:4))
  let artifact=XCTAttachment(screenshot:app.screenshot());artifact.name="Host-create-confirmed";artifact.lifetime = .keepAlways;self.add(artifact)
 }
}
