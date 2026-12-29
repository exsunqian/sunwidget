"""No real signing identity, proof, private interfaces or installed app accessed."""
import importlib.util
import sys
sys.dont_write_bytecode=True
import copy
import itertools
import os
from pathlib import Path
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('personal',root/'Scripts/personal-formal-glass.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
local={
 'SUNWIDGET_HOST_BUNDLE_ID':'org.sample.formal',
 'SUNWIDGET_WIDGET_KIND':'org.sample.formal.original-kind',
 'SUNWIDGET_PACKAGE_UTI':'org.sample.formal.original-wpack',
 'SUNWIDGET_CONFIG_PROBE_KIND':'org.sample.formal.config-probe',
 'DEVELOPMENT_TEAM':'DEMO000001'
}
host=local['SUNWIDGET_HOST_BUNDLE_ID']; widget=host+'.widget'
kind=local['SUNWIDGET_WIDGET_KIND']; uti=local['SUNWIDGET_PACKAGE_UTI']
bridge='PREFIX0001.'+host+'.snapshotbridge'
common={name:local[k] for k,name in m.KEYS.items()}
common.update(CFBundleVersion='43',SunWidgetBridgeAccessGroup=bridge)
hi=dict(common,CFBundleIdentifier=host)
wi=dict(common,CFBundleIdentifier=widget,NSExtension={'NSExtensionPointIdentifier':'com.apple.widgetkit-extension'})
ea={'com.apple.developer.team-identifier':local['DEVELOPMENT_TEAM'],'application-identifier':'PREFIX0001.'+host,
    'keychain-access-groups':[bridge]}
ew=dict(ea,**{'application-identifier':ea['application-identifier']+'.widget'})
prior=m.plist_identity(hi,wi,ea,ew,local)
assert prior['version']=='43'
proof={'schema':1,'local':local,'priorSignature':prior,'version':'44'}
env=dict(local,CONFIGURATION='Debug',SDK_NAME='iphoneos27.3',ACTION='build',PRODUCT_BUNDLE_IDENTIFIER=widget,
         CURRENT_PROJECT_VERSION='44',SUNWIDGET_FORMAL_GLASS_APPROVAL=m.approval(local,'44'),
         CODE_SIGNING_ALLOWED='YES',CODE_SIGN_STYLE='Automatic')
m.verify_values(proof,env,local,prior)
checks=2
def denied(fn,*args):
    global checks
    try:fn(*args)
    except ValueError:
        checks+=1;return
    raise AssertionError('Unexpected acceptance')
# Proof binds both sides' signed identifiers, old shared kind and UTI, keychain,
# signing team and build. Change exactly one field at a time.
for i,original in enumerate([hi,wi,ea,ew,local]):
    for k in original:
        args=[hi,wi,ea,ew,local]
        bad=copy.deepcopy(original);bad[k]='wrong'
        args[i]=bad
        denied(m.plist_identity,*args)
# Build environment must match the exact signed artifact.
for k in env:
    bad=dict(env);bad[k]='wrong'
    denied(m.verify_values,proof,bad,local,prior)
for ver in ['43','40','44.1','-44','00044','a','','1000000000']:
    p=dict(proof,version=ver)
    denied(m.verify_values,p,env,local,prior)
for k in ['local','priorSignature','schema']:
    bad=dict(proof);bad[k]='wrong'
    denied(m.verify_values,bad,env,local,prior)
# Validate literal configuration parser without accessing actual owner settings.
with tempfile.TemporaryDirectory() as d:
    p=Path(d)/'local.xcconfig'; raw='\n'.join(k+' = '+v for k,v in local.items());p.write_text(raw+'\n')
    assert m.config(p)==local;checks+=1
    for src in [raw+'\nSUNWIDGET_WIDGET_KIND = changed',raw.replace(kind,'$(HOST).render'),
                raw.replace(host,'com.example.default'),raw.replace('DEMO000001',''),raw+'\n#include "other"']:
        p.write_text(src);denied(m.config,p)
# Actual shell entrypoint. Even a fully matching formal build environment and flags
# must be rejected without a signed local proof. Never make a synthetic proof
# accepted by the production wrapper.
shell=root/'Scripts/validate-personal-glass.sh'
base=dict(env,SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG SUNWIDGET_GLASS_FORMAL',
          GCC_PREPROCESSOR_DEFINITIONS='DEBUG=1 SUNWIDGET_GLASS_FORMAL=1',PATH='/bin:/usr/bin')
for sw,ob,cfg,sdk,action,rogue,proofpath in itertools.product(
 ['DEBUG','DEBUG SUNWIDGET_GLASS_FORMAL','DEBUG SUNWIDGET_GLASS_FORMAL SUNWIDGET_GLASS_CANDIDATE'],
 ['DEBUG=1','DEBUG=1 SUNWIDGET_GLASS_FORMAL=1','DEBUG=1 SUNWIDGET_GLASS_FORMAL=2'],
 ['Debug','Release'],['iphoneos27.3','iphoneos27.2','iphonesimulator27.3'],['build','install'],
 ['', '-DSUNWIDGET_GLASS_FORMAL=1'],['','/tmp/nonexistent-personal-proof.json']):
    fail=dict(base,SWIFT_ACTIVE_COMPILATION_CONDITIONS=sw,GCC_PREPROCESSOR_DEFINITIONS=ob,
        CONFIGURATION=cfg,SDK_NAME=sdk,ACTION=action,OTHER_CFLAGS=rogue,SUNWIDGET_FORMAL_GLASS_PROOF=proofpath)
    assert subprocess.run(['/bin/sh',shell],env=fail,capture_output=True).returncode!=0,fail
    checks+=1
print('PASS',checks,'formal identity, migration, signed-proof requirement and preflight reject checks')
