#!/usr/bin/env python3
"""Run the exact App-only family/geometry logic with Foundation on macOS.

Extract the pure implementation from HostUI.swift, not a rewritten copy.
This does not start the simulator, change app state, or claim visual QA.
"""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
source=(root/'App'/'HostUI.swift').read_text()
family=source[source.index('private func hostSampleSize('):source.index('// BEGIN_LIBRARY_MOTION_GEOMETRY')]
geometry=source.split('// BEGIN_LIBRARY_MOTION_GEOMETRY',1)[1].split('// END_LIBRARY_MOTION_GEOMETRY',1)[0]
checks=r'''
var checks=0
func expect(_ condition: @autoclosure () -> Bool,_ label:String){
    guard condition() else{fatalError(label)}
    checks+=1
}
func close(_ a:CGFloat,_ b:CGFloat,_ tolerance:CGFloat=0.0001)->Bool{abs(a-b)<tolerance}
func same(_ a:CGSize,_ b:CGSize)->Bool{a.width==b.width && a.height==b.height}
let small=LibraryPreviewFamily.small.logicalSize(wide:true),
    medium=LibraryPreviewFamily.medium.logicalSize(wide:false),
    large=LibraryPreviewFamily.large.logicalSize(wide:false)
expect(same(small,CGSize(width:158,height:158)),"S correct")
expect(same(medium,CGSize(width:338,height:158)),"M correct")
expect(same(large,CGSize(width:338,height:354)),"L actual representative logical size")
expect(same(LibraryPreviewFamily.designed.logicalSize(wide:false),small),"designed square unchanged")
expect(same(LibraryPreviewFamily.designed.logicalSize(wide:true),medium),"designed wide unchanged")
for view in [CGSize(width:320,height:600),CGSize(width:375,height:667),CGSize(width:390,height:844),CGSize(width:430,height:932),CGSize(width:844,height:390)] {
    let s=LibraryMotionGeometry.magnification(viewport:view,maximumLogicalHeight:158)
    let l=LibraryMotionGeometry.magnification(viewport:view,maximumLogicalHeight:354)
    expect(close((medium.width*s)/(small.width*s),338/158),"same S/M scale")
    expect(medium.width*s<=view.width*0.88+0.001,"real wide fits viewport")
    expect(large.height*l<=view.height*0.48+0.001,"L constrained only in L")
    expect(close(large.width*l/(large.height*l),338/354),"L never squashed")
    for reduce in [false,true] {
      let stride=LibraryMotionGeometry.slotWidth(viewportWidth:view.width)+LibraryMotionGeometry.spacing(reduced:reduce)
      for center in [small,medium,large]{
        for neighbor in [small,medium,large]{
            let factor=same(center,large) || same(neighbor,large) ? l:s
            let cw=center.width*factor,nw=neighbor.width*factor
            for raw in [-1.25,-1,-0.75,-0.5,-0.01,0,0.01,0.5,0.75,1,1.25] as [CGFloat]{
                let t=LibraryMotionGeometry.transform(raw:raw,stride:stride,artWidth:nw,neighboringWidth:cw,viewportWidth:view.width,reduced:reduce)
                expect(t.scale.isFinite && t.yaw.isFinite && t.x.isFinite && t.y.isFinite && t.opacity.isFinite,"finite transform")
                expect(t.scale>=0.8599 && t.scale<=1.0001 && abs(t.yaw)<=16.0001,"no excessive tilt or resize")
                expect(t.opacity>=0.8999 && t.opacity<=1.0001,"bounded opacity")
                if reduce || raw==0{
                    expect(t.scale==1 && t.yaw==0 && t.x==0 && t.y==0 && t.opacity==1,"no spatial effects at center/reduced motion")
                }
                let mirror=LibraryMotionGeometry.transform(raw:-raw,stride:stride,artWidth:nw,neighboringWidth:cw,viewportWidth:view.width,reduced:reduce)
                expect(close(mirror.x,-t.x) && abs(mirror.yaw+t.yaw)<0.0001 && close(mirror.scale,t.scale),"left/right continuous symmetric")
            }
            let t=LibraryMotionGeometry.transform(raw:1,stride:stride,artWidth:nw,neighboringWidth:cw,viewportWidth:view.width,reduced:reduce)
            // The accessible deck uses actual variable slot widths:
            // geometrically adjacent surfaces never overlap, even M/M L/L.
            let accessibleStride=(LibraryMotionGeometry.slotWidth(viewportWidth:view.width,artWidth:cw,reduced:true)+LibraryMotionGeometry.slotWidth(viewportWidth:view.width,artWidth:nw,reduced:true))/2+LibraryMotionGeometry.spacing(reduced:true)
            if reduce{
                expect(close(accessibleStride-(cw+nw)/2,4),"accessible physical gap")
                expect(close(LibraryMotionGeometry.endInset(viewportWidth:view.width,slotWidth:cw)+cw/2,view.width/2),"first endpoint centered")
                expect(close(LibraryMotionGeometry.endInset(viewportWidth:view.width,slotWidth:nw)+nw/2,view.width/2),"last endpoint centered")
                // Absolute x targets for heterogeneous slots with physical
                // edge padding; native ID anchor formerly moved only part way.
                let widths:[CGFloat]=[CGFloat(cw),CGFloat(nw),CGFloat(cw),CGFloat(nw)]
                let spacing=LibraryMotionGeometry.spacing(reduced:true)
                let lead=LibraryMotionGeometry.endInset(viewportWidth:view.width,slotWidth:widths[0])
                let trail=LibraryMotionGeometry.endInset(viewportWidth:view.width,slotWidth:widths.last!)
                let total=lead+widths.reduce(0,+)+CGFloat(widths.count-1)*spacing+trail
                for i in widths.indices{
                    let offset=LibraryMotionGeometry.accessibleOffset(index:i,widths:widths,spacing:spacing)!
                    let physical=lead+widths[..<i].reduce(0,+)+CGFloat(i)*spacing+widths[i]/2
                    expect(close(physical-offset,view.width/2),"exact heterogeneous absolute center")
                    expect(offset>=0 && offset<=total-view.width+0.001,"target inside bounded real content")
                }
                expect(close(LibraryMotionGeometry.accessibleOffset(index:widths.count-1,widths:widths,spacing:spacing)!,total-view.width),"last content endpoint")

            }
            // Analytical peek estimate, not an accessibility hit-test. The
            // real UI test checks actual transformed AX/hittable geometry.
            let projected=nw*t.scale*cos(CGFloat(t.yaw)*CGFloat.pi/180)
            let sideCenter=reduce ? accessibleStride:stride+t.x
            let peek=max(0,min(view.width/2,sideCenter+projected/2)-max(cw/2,sideCenter-projected/2))
            expect(peek>=15-0.001,"side neighbor visible on actual family geometry: \(view), \(center), \(neighbor), \(reduce), peek=\(peek)")
        }
      }
    }
}
let a=UUID(),b=UUID(),c=UUID(),d=UUID()
private let stalled=LibraryMotionGeometry.recoveryAfterTimeout(physical:nil,nearest:a,order:[a,b])
expect(stalled.exhausted && stalled.requested==nil,"timeout with no physical center releases stale request")
expect(!LibraryMotionGeometry.canSnap(mounted:true,scrolling:false,requested:stalled.requested,physical:nil,nearest:a,order:[a,b],exhausted:stalled.exhausted),"cannot retry itself forever")
expect(!LibraryMotionGeometry.canEdit(mounted:true,scrolling:false,requested:stalled.requested,selection:a,physical:nil,nearest:a),"requested selection is not actual geometry proof")
expect(LibraryMotionGeometry.canSnap(mounted:true,scrolling:false,requested:nil,physical:nil,nearest:a,order:[a,b],exhausted:false),"manual re-align or new swipe re-arms finite retry")
private let mismatch=LibraryMotionGeometry.recoveryAfterTimeout(physical:b,nearest:a,order:[a,b])
expect(mismatch.exhausted && mismatch.requested==nil,"unmatched proof cannot unlock")
private let stale=LibraryMotionGeometry.recoveryAfterTimeout(physical:c,nearest:c,order:[a,b])
expect(stale.exhausted,"stale physical sample cannot unlock")
private let valid=LibraryMotionGeometry.recoveryAfterTimeout(physical:b,nearest:b,order:[a,b])
expect(!valid.exhausted && valid.requested==nil,"fresh matching proof usable")
expect(!LibraryMotionGeometry.canEdit(mounted:true,scrolling:false,requested:valid.requested,selection:a,physical:b,nearest:b),"different physical item remains locked until proven selection publication")
expect(LibraryMotionGeometry.canEdit(mounted:true,scrolling:false,requested:valid.requested,selection:b,physical:b,nearest:b),"fresh aligned proof and selection enable editor")
expect(!LibraryMotionGeometry.canEdit(mounted:false,scrolling:false,requested:nil,selection:b,physical:b,nearest:b),"old epoch cannot unlock")
expect(!LibraryMotionGeometry.canEdit(mounted:true,scrolling:true,requested:nil,selection:b,physical:b,nearest:b),"move phase cannot unlock")
expect(LibraryMotionGeometry.focusAfterDeletion(removed:b,previous:b,old:[a,b,c,d],remaining:[a,c,d])==c,"remove center -> successor")
expect(LibraryMotionGeometry.focusAfterDeletion(removed:d,previous:d,old:[a,b,c,d],remaining:[a,b,c])==c,"remove last -> predecessor")
expect(LibraryMotionGeometry.focusAfterDeletion(removed:a,previous:a,old:[a,b,c,d],remaining:[b,c,d])==b,"remove first -> next")
expect(LibraryMotionGeometry.focusAfterDeletion(removed:a,previous:d,old:[a,b,c,d],remaining:[b,c,d])==d,"grid delete off-focus preserves focus")
expect(LibraryMotionGeometry.focusAfterDeletion(removed:c,previous:c,old:[a,b,c,d],remaining:[a,b])==b,"filtered/reordered predecessor")
expect(LibraryMotionGeometry.focusAfterDeletion(removed:a,previous:a,old:[a],remaining:[])==nil,"empty safe")
print("Library family + continuous geometry + delete identity: \(checks) passed")
'''
# Structural regression gates: no extra paging, no source composite, no
# destructive drag without the real confirmation, and existing accessibility.
lib=source[:source.index('private struct ErrorBanner: View')]
for required in ['library.deck','library.pageIndicator','library.viewMode','library.deleteTarget',
                 'library.previewSize.','libraryDialogIdle','confirmDeletion','try await store.deletePackage(live.id,expectedOwner:target.owner)',
                 'store.isFeatured','confirmationDialog("删除组件？"','LibraryDeckIdentity',
                 'activeDeckMount?.preview==previewFamily','zoomNamespace:zoomNamespace',
                 'art.matchedTransitionSource(id:zoomID,in:zoomNamespace)',
                 'navigationTransition(.zoom(sourceID:p.id,in:editZoom))',
                 'tabBarMinimizeBehavior(.never)','forceStill:true,refreshWeather:refreshWeather']:
    assert required in lib,required
assert lib.count('accessibilityIdentifier("library.pageIndicator")')==1
# Async confirmation must still freeze the actual owner/version and update focus only after successful await.
confirmation=lib[lib.index('private func confirmDeletion('):lib.index('private func askReset(')]
assert 'live.version==p.version' in confirmation and 'target.owner.instanceID' in confirmation
assert confirmation.index('try await store.deletePackage(live.id,expectedOwner:target.owner)') < confirmation.index('LibraryMotionGeometry.focusAfterDeletion(')
assert 'catch{store.error=error.localizedDescription}' in confirmation
assert 'outcome=LibraryMotionGeometry.recoveryAfterTimeout(' in lib
assert 'requestedID=outcome.requested\n                        updateInteraction()' in lib
assert 'exhausted:proof.exhausted' in lib and 'accessibilityIdentifier("library.realign")' in lib
assert '.frame(width:slotWidths[i],height:geometryHeight)' in lib
assert '.contentMargins(.leading,reduce ? 0:leadingInset,for:.scrollContent)' in lib
assert 'Color.clear.frame(width:max(0,leadingInset-slotSpacing)' in lib
assert 'Color.clear.frame(width:max(0,trailingInset-slotSpacing)' in lib
assert 'accessiblePosition=ScrollPosition(x:offset)' in lib
assert '.scrollTargetLayout(isEnabled:!reduce)' in lib
assert 'content.scrollPosition($accessible)' in lib
assert 'content.scrollTargetBehavior(.viewAligned(limitBehavior:.alwaysByOne,anchor:.center))' in lib
assert not any(x in lib for x in ['.navigationTransition(.zoom(sourceID:scrollID','ScrollView.matchedTransitionSource'])
assert 'zoomOpenID = grid &&' in lib
assert 'if grid,!reducedMotion,zoomOpenID==p.id' in lib
deck=lib[lib.index('private struct LibraryCoverFlow:View'):lib.index('private struct LibraryBareCard:View')]
assert 'stableSource' not in deck and 'zoomNamespace' not in deck and 'retainedZoomID' not in deck
assert 'LibraryFlowArtwork(store:store,package:p,logicalSize:logical,artSize:artSize,' in deck
assert 'Color.clear.frame(width:artWidth,height:artSize.height)' not in deck
with tempfile.TemporaryDirectory(prefix='library-motion-check-') as d:
    f=Path(d)/'main.swift'
    f.write_text('import Foundation\n'+family+'\n'+geometry+'\n'+checks)
    exe=Path(d)/'library-motion'
    subprocess.run(['xcrun','swiftc','-swift-version','5',str(f),'-o',str(exe)],check=True)
    subprocess.run([str(exe)],check=True)
print("App-only source structural gates passed; simulator/device animation not claimed.")
