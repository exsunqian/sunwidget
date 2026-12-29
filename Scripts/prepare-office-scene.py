#!/usr/bin/env python3
"""Prepare an isolated, Debug-only SunWidget copy outside the repository.
No installers, signing, pushes, model downloads or Actions. No change to the input checkout.
"""
import argparse, hashlib, json, plistlib, re, shutil, subprocess
from pathlib import Path
from fontTools.ttLib import TTFont
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--assets',type=Path,required=True)
p.add_argument('--output',type=Path,required=True);a=p.parse_args()
out=a.output.resolve(); assets=a.assets.resolve()
if out==ROOT or ROOT in out.parents or out.exists():raise SystemExit('output must be NEW and OUTSIDE the tracked checkout')
files={'SunSceneOffice-Regular.ttf':'fontSHA256','SunSceneOfficeStill.png':'posterSHA256'}
manifest=json.loads((assets/'office-motion-manifest.json').read_text())
if manifest['identifier']!='ai.whiteDragon.office' or manifest['displayMode']!='ordinary-opaque':raise ValueError('wrong scene or material')
for f,k in files.items():
    if hashlib.sha256((assets/f).read_bytes()).hexdigest()!=manifest[k]:raise ValueError('hash mismatch for '+f)
with TTFont(assets/'SunSceneOffice-Regular.ttf') as font:
    assert font['name'].getDebugName(6)=='SunSceneOffice-Regular' and 'sbix' in font and 'GSUB' in font
with Image.open(assets/'SunSceneOfficeStill.png') as poster:
    assert poster.size==(224,224) and poster.mode=='RGB'
names=subprocess.check_output(['git','-C',str(ROOT),'ls-files','-z']).split(b'\x00')
for fn in names:
    if not fn:continue
    n=fn.decode();src=ROOT/n;dst=out/n
    if not src.is_file() or src.is_symlink():raise ValueError('expected regular tracked file: '+n)
    dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
if 'SUNWIDGET_LOCAL_OFFICE_SCENE' not in (out/'Widget/HostWidget.swift').read_text():raise ValueError('missing candidate source')
plate=out/'Private/OfficeScene';plate.mkdir(parents=True)
for f in files:shutil.copyfile(assets/f,plate/f)
pb=out/'WidgetHostMVP.xcodeproj/project.pbxproj';s=pb.read_text()
# Locate the extension's resource phase structurally. Abort on drift or ambiguity.
widget=re.findall(r'[^\n]+isa = PBXNativeTarget;[^\n]+name = WidgetHostMVPWidget;',s)
assert len(widget)==1, 'widget target changed'
ids=re.search(r'buildPhases = \(([^)]+)\)',widget[0]).group(1).split(', ')
phases=[i for i in ids if i+' = { isa = PBXResourcesBuildPhase;' in s]; assert len(phases)==1
head=phases[0]+' = { isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ('
assert s.count(head)==1
group=re.search(r'mainGroup = ([A-Fa-f0-9]{24})',s).group(1)
gh=group+' = { isa = PBXGroup; children = ('; assert s.count(gh)==1
decl=[];blds=[];refs=[]
for i,f in enumerate(files):
    ref='4F46464943454D4F5449000'+str(i);bld='4F46464943454D4F5449001'+str(i)
    assert len(ref)==len(bld)==24 and ref not in s and bld not in s
    refs.append(ref);blds.append(bld)
    typ='image.png' if f.endswith('.png') else 'file'
    decl += [f'  {ref} = {{ isa = PBXFileReference; lastKnownFileType = {typ}; path = "Private/OfficeScene/{f}"; sourceTree = "<group>"; }};',
             f'  {bld} = {{ isa = PBXBuildFile; fileRef = {ref}; }};']
s=s.replace(' objects = {',' objects = {\n'+'\n'.join(decl),1).replace(head,head+', '.join(blds)+', ').replace(gh,gh+', '.join(refs)+', ')
tag='SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;'
assert s.count(tag)>=1
s=s.replace(tag,'SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG SUNWIDGET_LOCAL_OFFICE_SCENE";')
pb.write_text(s)
info=out/'Widget/Info.plist';plist=plistlib.loads(info.read_bytes())
fonts=plist.setdefault('UIAppFonts',[]);assert 'SunSceneOffice-Regular.ttf' not in fonts
fonts.append('SunSceneOffice-Regular.ttf');info.write_bytes(plistlib.dumps(plist,sort_keys=False))
wf=out/'Widget/HostWidget.swift'
wf.write_text('#if !DEBUG || !SUNWIDGET_LOCAL_OFFICE_SCENE\n#error("Local office motion lab: Debug builds only. Never archive or distribute this copy.")\n#endif\n'+wf.read_text())
(out/'Config/Local.xcconfig').write_text('SUNWIDGET_HOST_BUNDLE_ID = org.sunwidget.privateofficelab\nSUNWIDGET_WIDGET_KIND = org.sunwidget.privateofficelab.render\nSUNWIDGET_PACKAGE_UTI = org.sunwidget.privateofficelab.wpack\nSUNWIDGET_CONFIG_PROBE_KIND = org.sunwidget.privateofficelab.debug.config\nSUNWIDGET_TEST_DISPLAY_NAME = OfficeMotionLab\n')
print('Prepared separate simulator Debug project:',pb.parent)
print('The public project is unchanged. No device build or install was performed.')
