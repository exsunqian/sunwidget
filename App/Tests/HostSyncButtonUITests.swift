import XCTest
final class HostSyncButtonUITests:XCTestCase {
 func testSystemSyncButton() throws{
  continueAfterFailure=false
  let app=XCUIApplication(bundleIdentifier:ProcessInfo.processInfo.environment["SUNWIDGET_TEST_BUNDLE_ID"] ?? "com.example.sunwidget")
  app.launchArguments=["--preview-instance"]
  app.launch()
  let b=app.buttons["同步到桌面"]
  XCTAssertTrue(b.waitForExistence(timeout:10))
  if !b.isHittable{app.swipeUp()}
  b.tap()
  let a=XCTAttachment(screenshot:app.screenshot());a.name="App-sync-request";a.lifetime = .keepAlways;add(a)
 }
}
