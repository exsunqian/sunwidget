"""Validate actual disposable harness preparation without starting Simulator."""
from pathlib import Path
import tempfile, shutil, subprocess, sys, plistlib, re
here=Path(__file__).resolve().parent
root=here.parent.parent
prepare=here/'prepare.py'
classes=("AppMotion40UITests","AppMotionEditorUITests",
         "PreviewFamilyMotionUITests","MotionDeckUITests")
with tempfile.TemporaryDirectory(prefix="sunwidget-default-harness-") as tmp:
    for scenario in ("modern","explicit"):
        qa=Path(tmp)/scenario
        qa.mkdir()
        project=qa/'WidgetHostMVP.xcodeproj'
        shutil.copytree(root/'WidgetHostMVP.xcodeproj',project)
        filename=qa/'UIRegression.swift'
        explicit=(here/'FocusRepair33UITests.swift').read_bytes()
        if scenario=="explicit":
            filename.write_bytes(explicit)
        subprocess.run([sys.executable,str(prepare),str(qa)],check=True)
        if scenario=="modern":
            source=filename.read_text()
            for name in classes:
                assert len(re.findall(r"\bclass "+name+r"\b",source))==1,name
            assert "testActualNavigationAndTabContinuity" in source
            assert "testAppearanceDraftCancelThenSave" in source
            assert "testTemporaryLargeMediumSmallAndOriginal" in source
            assert "testReducedMotionStillUsable" in source
            assert "seedDragFixture(" not in source
        else:
            assert filename.read_bytes()==explicit,"manual test replaced"
        pbx=plistlib.loads((project/'project.pbxproj').read_bytes())
        o=pbx['objects']
        target=next(t for t in o.values() if t.get('name')=='IndependentUIQA' and t.get('isa')=='PBXNativeTarget')
        phase=next(o[i] for i in target['buildPhases'] if o[i]['isa']=='PBXSourcesBuildPhase')
        assert len(phase['files'])==1 and o[o[phase['files'][0]]['fileRef']]['path']=='UIRegression.swift'
        assert (project/'xcshareddata/xcschemes/IndependentUIQA.xcscheme').is_file()
    reject=subprocess.run([sys.executable,str(prepare),str(root)],capture_output=True)
    assert reject.returncode!=0 and b"disposable copy" in reject.stderr
print("Default modern suite, explicit manual preservation and product-root refusal: PASS")
