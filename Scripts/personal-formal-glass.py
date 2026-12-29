#!/usr/bin/env python3
"""Owner-local build of the existing formal SunWidget with three independent kinds.
No install, no private configuration committed, and no change to the installed app.
"""
import argparse
import json
import os
import plistlib
import re
import subprocess
import sys
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEYS = {
    'SUNWIDGET_HOST_BUNDLE_ID': 'SunWidgetHostBundleID',
    'SUNWIDGET_WIDGET_KIND': 'SunWidgetWidgetKind',
    'SUNWIDGET_PACKAGE_UTI': 'SunWidgetPackageUTI',
    'SUNWIDGET_CONFIG_PROBE_KIND': 'SunWidgetConfigProbeKind',
}
def ensure(ok, error):
    if not ok:
        raise ValueError(error)

def run(argv):
    return subprocess.run([str(v) for v in argv], check=True, capture_output=True)

def sane_id(s):
    return isinstance(s,str) and re.fullmatch(r'[A-Za-z0-9.-]{1,255}',s) and not s.startswith('com.example.')

def config(path):
    # Strictly parse the exact local values. No guessing aliases, interpolation or override.
    found={}
    for line in path.read_text().splitlines():
        line=line.split('//',1)[0].strip()
        if not line:continue
        m=re.fullmatch(r'([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)',line)
        if not m:raise ValueError('Use literal local build settings without includes/conditional assignments')
        k,v=m.groups()
        if k in KEYS or k=='DEVELOPMENT_TEAM':
            ensure(k not in found,'Duplicate local identity setting: '+k)
            found[k]=v
    ensure(all(sane_id(found.get(k)) for k in KEYS),'Missing/invalid formal local identity settings')
    ensure(re.fullmatch(r'[A-Z0-9]{10}',found.get('DEVELOPMENT_TEAM','')),'Missing formal local signing team')
    ensure(len(set(found[k] for k in KEYS))==len(KEYS),'Distinct identity fields required')
    return found

def entitlement(path):
    data=run(['/usr/bin/codesign','-d','--entitlements',':-',path]).stdout
    return plistlib.loads(data)

def plist_identity(host, widget, ea, ew, local):
    for k,p in KEYS.items():
        ensure(host.get(p)==widget.get(p)==local[k],'Prior signed host/extension and Local.xcconfig mismatch: '+k)
    hostid=local['SUNWIDGET_HOST_BUNDLE_ID']
    ensure(host.get('CFBundleIdentifier')==hostid and widget.get('CFBundleIdentifier')==hostid+'.widget',
           'Prior host or extension bundle ID mismatch')
    ensure(isinstance(widget.get('NSExtension'),dict) and widget['NSExtension'].get('NSExtensionPointIdentifier')=='com.apple.widgetkit-extension',
           'Prior extension is not WidgetKit')
    bridge=host.get('SunWidgetBridgeAccessGroup')
    ensure(isinstance(bridge,str) and bridge==widget.get('SunWidgetBridgeAccessGroup'),'Snapshot bridge mismatch')
    team=local['DEVELOPMENT_TEAM']
    ensure(ea.get('com.apple.developer.team-identifier')==ew.get('com.apple.developer.team-identifier')==team,
           'Signing team mismatch')
    # Preserve application-identifier prefix even on older team migrations.
    app=ea.get('application-identifier','')
    ensure(isinstance(app,str) and app.endswith('.'+hostid),'Signed host application identifier mismatch')
    ensure(ew.get('application-identifier')==app+'.widget','Signed extension prefix mismatch')
    for ent in [ea,ew]:
        for k in ['keychain-access-groups','com.apple.security.application-groups']:
            values=ent.get(k,[])
            ensure(isinstance(values,list) and all(isinstance(v,str) for v in values),'Invalid signed entitlement array')
    ensure(bridge==app+'.snapshotbridge' and bridge in ea.get('keychain-access-groups',[]) and
           bridge in ew.get('keychain-access-groups',[]),'Signed snapshot bridge mismatch')
    version=host.get('CFBundleVersion','')
    ensure(isinstance(version,str) and re.fullmatch(r'[1-9][0-9]{0,8}',version) and
           version==widget.get('CFBundleVersion'),'Prior build number invalid or inconsistent')
    # All persistent identity-bearing entitlements must survive.
    return dict(version=version,applicationIdentifier=app,bridge=bridge,
        hostKeychain=sorted(ea.get('keychain-access-groups',[])),widgetKeychain=sorted(ew.get('keychain-access-groups',[])),
        hostGroups=sorted(ea.get('com.apple.security.application-groups',[])),widgetGroups=sorted(ew.get('com.apple.security.application-groups',[])))

def signed_app(path,local):
    ensure(sys.platform=='darwin','Formal build must use local macOS with Xcode & signing')
    path=Path(path).resolve()
    ensure(path.is_dir() and path.suffix=='.app','Use a retained signed formal .app from the last successful install')
    run(['/usr/bin/codesign','--verify','--strict','--deep',path])
    plugins=list((path/'PlugIns').glob('*.appex'))
    ensure(len(plugins)==1,'Expected exactly one prior widget extension')
    w=plugins[0]
    hinfo=plistlib.loads((path/'Info.plist').read_bytes())
    winfo=plistlib.loads((w/'Info.plist').read_bytes())
    return plist_identity(hinfo,winfo,entitlement(path),entitlement(w),local),hinfo,winfo

def approval(local,version):
    return '|'.join(['personal-formal-v1',local['SUNWIDGET_HOST_BUNDLE_ID'],
                     local['SUNWIDGET_WIDGET_KIND'],local['SUNWIDGET_PACKAGE_UTI'],version])

def verify_values(manifest,env,local,prior):
    ensure(manifest.get('schema')==1 and manifest.get('local')==local and manifest.get('priorSignature')==prior,
           'Authorization evidence changed: use the owner-local build wrapper again')
    version=manifest.get('version','')
    ensure(isinstance(version,str) and re.fullmatch(r'[1-9][0-9]{0,8}',version) and int(version)>int(prior['version']),
           'New build number must exceed prior signed build')
    ensure(env.get('CONFIGURATION')=='Debug' and env.get('SDK_NAME')=='iphoneos27.3' and env.get('ACTION')=='build',
           'Only local Debug device build allowed')
    # No build setting for this checked-out project may drift from the signed app.
    for k,v in local.items():
        ensure(env.get(k)==v,'Live build identity mismatch: '+k)
    allowed=[local['SUNWIDGET_HOST_BUNDLE_ID'],local['SUNWIDGET_HOST_BUNDLE_ID']+'.widget']
    ensure(env.get('PRODUCT_BUNDLE_IDENTIFIER')==allowed[1], 'Preflight must run in the exact extension target')
    ensure(env.get('CURRENT_PROJECT_VERSION')==version,'Live build version mismatch')
    ensure(env.get('SUNWIDGET_FORMAL_GLASS_APPROVAL')==approval(local,version),'Live authorization mismatch')
    ensure(env.get('CODE_SIGNING_ALLOWED')=='YES' and env.get('CODE_SIGN_STYLE')=='Automatic','Expected local signed build')

def verify_build_settings():
    p=Path(os.environ.get('SUNWIDGET_FORMAL_GLASS_PROOF','')).resolve()
    ensure(ROOT/'Private' in p.parents and p.name=='authorization.json' and p.is_file(),'Missing local authorization file')
    m=json.loads(p.read_text())
    local=config(ROOT/'Config/Local.xcconfig')
    # Recheck live evidence. A forged JSON with matching literal names is not enough.
    prior,_,_=signed_app(m['previousApp'],local)
    verify_values(m,os.environ,local,prior)

def build(previous,version):
    ensure(sys.platform=='darwin','Mac unavailable; no signed personal build possible')
    local=config(ROOT/'Config/Local.xcconfig')
    previous=previous.resolve()
    prior,_,_=signed_app(previous,local)
    ensure(re.fullmatch(r'[1-9][0-9]{0,8}',version) and int(version)>int(prior['version']),
           'Choose a build number greater than the last installed signed build')
    ensure(run(['/usr/bin/xcodebuild','-version','-sdk','iphoneos27.3','SDKVersion']).stdout.decode().strip()=='27.3',
           'Exact iOS 27.3 SDK unavailable')
    out=ROOT/'Private'/'FormalGlassBuilds'/str(uuid.uuid4())
    out.mkdir(parents=True,mode=0o700)
    proof=out/'authorization.json'
    manifest=dict(schema=1,local=local,priorSignature=prior,previousApp=str(previous),version=version)
    proof.write_text(json.dumps(manifest))
    proof.chmod(0o600)
    # Explicit flags for BOTH app and extension. Do not set these in shared xcconfig.
    argv=['/usr/bin/xcodebuild','-project',str(ROOT/'WidgetHostMVP.xcodeproj'),
          '-scheme','WidgetHostMVP','-configuration','Debug','-sdk','iphoneos27.3',
          '-destination','generic/platform=iOS','-derivedDataPath',str(out/'DerivedData'),
          'build', 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG SUNWIDGET_GLASS_FORMAL',
          'GCC_PREPROCESSOR_DEFINITIONS=DEBUG=1 SUNWIDGET_GLASS_FORMAL=1',
          'SUNWIDGET_FORMAL_GLASS_PROOF='+str(proof),'SUNWIDGET_FORMAL_GLASS_APPROVAL='+approval(local,version),
          'CURRENT_PROJECT_VERSION='+version,'SUNWIDGET_TEST_DISPLAY_NAME=SunWidget']
    subprocess.run(argv,check=True)
    final=out/'DerivedData/Build/Products/Debug-iphoneos/WidgetHostMVP.app'
    fresh,hi,wi=signed_app(final,local)
    ensure(fresh==dict(prior,version=version),'New signed identity/entitlements differ! Do NOT install.')
    ensure(hi.get('SunWidgetFormalGlassApproval')==wi.get('SunWidgetFormalGlassApproval')==approval(local,version),
           'Missing opt-in in built products')
    print('Signed local build ready, NOT installed:',final)

if __name__=='__main__':
    parser=argparse.ArgumentParser();sub=parser.add_subparsers(dest='command',required=True)
    b=sub.add_parser('build');b.add_argument('--previous-app',type=Path,required=True);b.add_argument('--build-number',required=True)
    sub.add_parser('verify-build-settings');args=parser.parse_args()
    try:
        if args.command=='build':build(args.previous_app,args.build_number)
        else:verify_build_settings()
    except (OSError,ValueError,KeyError,TypeError,subprocess.SubprocessError,plistlib.InvalidFileException) as error:
        raise SystemExit('Personal glass preflight/build failed. Keep previous app unchanged. '+str(error))
