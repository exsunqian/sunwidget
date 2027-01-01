import Foundation

@main struct GPTDayArtworkGeometryChecks {
    static func main() throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1])
        let app=GPTDaySceneAssets.catalog(rootOverride:root.appendingPathComponent("App/Resources/GPTDayScenesPrivate/gptDragon"))
        let widget=GPTDaySceneAssets.catalog(rootOverride:root.appendingPathComponent("Widget/Resources/GPTDayScenesPrivate/gptDragon"))
        precondition(app.count==20 && widget.count==20)
        var checks=0
        for id in GPTDayArtworkGeometry.approvedBounds.keys.sorted() {
            let a=app[id]!,b=widget[id]!, bounds=GPTDayArtworkGeometry.approvedBounds[id]!
            precondition(a.artworkBounds==bounds && b.artworkBounds==bounds)
            for size in [(102.0,58.0),(158,111),(169,118),(172,121),(160,158),(338,252)] {
                for topInset in [2.0,12.0] {
                    let (w,h)=size, fit=GPTDayArtworkGeometry.fit(bounds,width:w,height:h,topInset:topInset)
                    let x0=w/2-fit.side/2+fit.offsetX, y0=h/2-fit.side/2+fit.offsetY
                    let left=x0+bounds.left*fit.side/320, right=x0+bounds.right*fit.side/320
                    let top=y0+bounds.top*fit.side/320, bottom=y0+bounds.bottom*fit.side/320
                    precondition(left>=0 && right<=w+0.0001 && top>=0 && bottom<=h+0.0001)
                    precondition(abs((right-left)/(bottom-top)-(bounds.right-bounds.left)/(bounds.bottom-bounds.top))<0.00001)
                    precondition(right-left >= w-4.0001 || bottom-top >= h-min(max(2,topInset),h*0.25)-2.0001)
                    checks+=1
                }
            }
        }
        for size in [(158.0,111.0),(169,118),(160,158)] {
            let a=GPTDayArtworkGeometry.fit(app["19"]!.artworkBounds,width:size.0,height:size.1)
            let b=GPTDayArtworkGeometry.fit(app["20"]!.artworkBounds,width:size.0,height:size.1)
            precondition(a==b && b.side/min(size.0,size.1)>1.30)
            checks+=1
        }
        precondition(GPTDayArtworkGeometry.bounds(id:"20",catalogSHA:"unknown") == .full)
        print("PASS \(checks+1) complete scene bounds, exact proportions, fit, sleep handoff and unknown-pack fallback")
    }
}
