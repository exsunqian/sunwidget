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
      let stride=LibraryMotionGeometry.slotWidth(viewportWidth:view.width,reduced:reduce)+8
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
            // Analytical peek estimate, not an accessibility hit-test. The
            // real UI test checks actual transformed AX/hittable geometry.
            let projected=nw*t.scale*cos(CGFloat(t.yaw)*CGFloat.pi/180)
            let sideCenter=stride+t.x
            let peek=max(0,min(view.width/2,sideCenter+projected/2)-max(cw/2,sideCenter-projected/2))
            expect(peek>=15,"side neighbor visible on actual family geometry: \(view), \(center), \(neighbor), \(reduce), peek=\(peek)")
        }
      }
    }
}
let a=UUID(),b=UUID(),c=UUID(),d=UUID()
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
                 'library.previewSize.','libraryDialogIdle','confirmDeletion','store.deletePackage(live.id)',
                 'store.isFeatured','confirmationDialog("删除组件？"','LibraryDeckIdentity',
                 'activeDeckMount?.preview==previewFamily','zoomNamespace:zoomNamespace',
                 'art.matchedTransitionSource(id:zoomID,in:zoomNamespace)',
                 'navigationTransition(.zoom(sourceID:p.id,in:editZoom))',
                 'tabBarMinimizeBehavior(.never)','forceStill:true,refreshWeather:refreshWeather']:
    assert required in lib,required
assert lib.count('accessibilityIdentifier("library.pageIndicator")')==1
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
