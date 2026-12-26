import XCTest
import UIKit

final class WorkshopCellAlignmentUITests:XCTestCase{
    func testCreateConfigurePreviewAndSave()throws{
        continueAfterFailure=false
        let app=XCUIApplication(bundleIdentifier:"com.example.sunwidget.align62.qa")
        app.launch()
        func tap(_ e:XCUIElement,file:StaticString=#filePath,line:UInt=#line){
            for _ in 0..<6 {
                if e.exists && e.isHittable{e.tap();return};app.swipeUp()
            }
            XCTFail("不可操作："+e.description+"\n"+app.debugDescription,file:file,line:line)
        }
        func button(_ name:String)->XCUIElement{app.buttons[name].firstMatch}
        XCTAssertTrue(button("新建或导入组件").waitForExistence(timeout:12))
        tap(button("新建或导入组件"));tap(button("高级编辑 · 自由组装与代码"))
        let nameField=app.textFields["组件名称"].firstMatch
        tap(nameField);nameField.typeText("QA"+UUID().uuidString.prefix(5)+"\n")
        let savedName=try XCTUnwrap(nameField.value as? String)
        tap(button("从空白进入工作台"))
        tap(button("模块库"));tap(button("workshop.add.symbol"));tap(button("workshop.edit.symbol.0"))
        let picker=app.segmentedControls["workshop.cell.alignment"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout:7))
        let sample=app.descendants(matching:.any)["workshop.cell.preview"].firstMatch
        var positions:[CGFloat]=[]
        for name in ["靠左","居中","靠右"]{
            tap(picker.buttons[name]);XCTAssertTrue(sample.exists)
            let img=sample.screenshot()
            let attachment=XCTAttachment(screenshot:img);attachment.name="单元格-"+name;attachment.lifetime = .keepAlways;add(attachment)
            positions.append(try glyphCenter(img.image))
        }
        XCTAssertLessThan(positions[0],0.30);XCTAssertTrue((0.40...0.60).contains(positions[1]));XCTAssertGreaterThan(positions[2],0.70)
        tap(button("应用"));tap(button("workshop.edit.symbol.0"))
        XCTAssertTrue(picker.buttons["靠右"].isSelected);tap(button("取消"))
        tap(button("保存"));tap(button("保存修改"));XCTAssertTrue(app.alerts["已保存到组件"].waitForExistence(timeout:8))
        tap(app.alerts["已保存到组件"].buttons["完成"])
        app.terminate();app.launch()
        let mode=app.buttons["library.viewMode"]
        XCTAssertTrue(mode.waitForExistence(timeout:10))
        if mode.label=="网格视图"{tap(mode)}
        tap(app.buttons.matching(NSPredicate(format:"label == %@",savedName)).firstMatch)
        tap(app.buttons.matching(NSPredicate(format:"label CONTAINS %@","高级编辑")).firstMatch)
        tap(button("workshop.edit.symbol.0"));XCTAssertTrue(picker.buttons["靠右"].isSelected)
        let coldCenter=try glyphCenter(sample.screenshot().image)
        XCTAssertGreaterThan(coldCenter,0.70)
    }
    // The live native cell contains only one SF Symbol. Compare its ink to the
    // sampled background, not to hard-coded light/dark colors or a static mockup.
    private func glyphCenter(_ image:UIImage)throws->CGFloat{
        let cg=try XCTUnwrap(image.cgImage),w=cg.width,h=cg.height
        let row=w*4;var pixels=[UInt8](repeating:0,count:row*h)
        return try pixels.withUnsafeMutableBytes {storage in
            let ctx=try XCTUnwrap(CGContext(data:storage.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:row,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue))
            ctx.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))
            let p=storage.bindMemory(to:UInt8.self),reference=(h/2)*row+Int(Double(w)*0.33)*4
            var sum=0,count=0
            for y in h/8..<h*7/8 {for x in w/40..<w*39/40 {
                let at=y*row+x*4
                if (0..<3).reduce(0,{$0+abs(Int(p[at+$1])-Int(p[reference+$1]))})>145 {sum+=x;count+=1}
            }}
            XCTAssertGreaterThan(count,10);return CGFloat(sum)/CGFloat(max(1,count)*w)
        }
    }
}
