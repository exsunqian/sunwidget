import plistlib, pathlib, subprocess, sys, json

# A current checkout defaults to the verified modern standalone suites.
# Explicit pre-copied UIRegression.swift remains the historical/custom
# workflow (including fixture scenarios); never mix duplicate XCTest classes.
source_dir=pathlib.Path(__file__).resolve().parent
qa=pathlib.Path(sys.argv[1]).resolve()
default_sources=("AppMotion40UITests.swift","AppMotionEditorUITests.swift",
                 "PreviewFamilyMotionUITests.swift","MotionDeckUITests.swift")
test_source=qa/'UIRegression.swift'
p=qa/'WidgetHostMVP.xcodeproj'; f=p/'project.pbxproj'
if qa==source_dir.parent.parent:
    raise SystemExit("Prepare only a disposable copy, never the source/product project")
if not test_source.exists():
    test_source.write_text("\n\n".join((source_dir/name).read_text() for name in default_sources))
    print("Default modern UI harness:",", ".join(default_sources))
else:
    print("Using explicitly copied standalone UIRegression.swift")
proj=json.loads(subprocess.check_output(['plutil','-convert','json','-o','-',str(f)])); o=proj['objects']; root=o[proj['rootObject']]; host=next(k for k,v in o.items() if v.get('isa')=='PBXNativeTarget' and v.get('productType')=='com.apple.product-type.application')
ids={v:'C970000000000000000000%02X'%i for i,v in enumerate(['file','buildfile','product','sources','frameworks','resources','config','configlist','target','dep','proxy'],1)}
assert all(len(v)==24 for v in ids.values()); I=ids
o[I['file']]={'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'UIRegression.swift','sourceTree':'<group>'}
o[I['buildfile']]={'isa':'PBXBuildFile','fileRef':I['file']}
o[I['product']]={'isa':'PBXFileReference','explicitFileType':'wrapper.cfbundle','includeInIndex':'0','path':'IndependentUIQA.xctest','sourceTree':'BUILT_PRODUCTS_DIR'}
for key,isa in [('sources','PBXSourcesBuildPhase'),('frameworks','PBXFrameworksBuildPhase'),('resources','PBXResourcesBuildPhase')]:
 o[I[key]]={'isa':isa,'buildActionMask':'2147483647','files':[I['buildfile']] if key=='sources' else [], 'runOnlyForDeploymentPostprocessing':'0'}
o[I['config']]={'isa':'XCBuildConfiguration','name':'Debug','buildSettings':{'GENERATE_INFOPLIST_FILE':'YES','PRODUCT_BUNDLE_IDENTIFIER':'com.example.sunwidget.uiqa.20261226.tests','PRODUCT_NAME':'$(TARGET_NAME)','SWIFT_VERSION':'5.0','IPHONEOS_DEPLOYMENT_TARGET':'27.0','SDKROOT':'iphonesimulator','SUPPORTED_PLATFORMS':'iphonesimulator','TARGETED_DEVICE_FAMILY':'1,2','CODE_SIGN_STYLE':'Automatic','TEST_TARGET_NAME':'WidgetHostMVP','SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG','LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks','@loader_path/Frameworks'],'SKIP_INSTALL':'YES'}}
o[I['configlist']]={'isa':'XCConfigurationList','buildConfigurations':[I['config']],'defaultConfigurationIsVisible':'0','defaultConfigurationName':'Debug'}
o[I['proxy']]={'isa':'PBXContainerItemProxy','containerPortal':proj['rootObject'],'proxyType':'1','remoteGlobalIDString':host,'remoteInfo':'WidgetHostMVP'}
o[I['dep']]={'isa':'PBXTargetDependency','target':host,'targetProxy':I['proxy']}
o[I['target']]={'isa':'PBXNativeTarget','name':'IndependentUIQA','productName':'IndependentUIQA','productType':'com.apple.product-type.bundle.ui-testing','productReference':I['product'],'buildConfigurationList':I['configlist'],'buildPhases':[I['sources'],I['frameworks'],I['resources']],'buildRules':[],'dependencies':[I['dep']]}
o[root['mainGroup']]['children'].append(I['file']);o[root['productRefGroup']]['children'].append(I['product']);root['targets'].append(I['target']);root['attributes']['TargetAttributes'][I['target']]={'CreatedOnToolsVersion':'27.3','TestTargetID':host}
f.write_bytes(plistlib.dumps(proj,sort_keys=False))
scheme=p/'xcshareddata/xcschemes/IndependentUIQA.xcscheme';scheme.parent.mkdir(parents=True,exist_ok=True)
ref=lambda target,product,name:f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:WidgetHostMVP.xcodeproj"/>'
hr=ref(host,'WidgetHostMVP.app','WidgetHostMVP');tr=ref(I['target'],'IndependentUIQA.xctest','IndependentUIQA')
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2730" version="1.7"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES">{hr}</BuildActionEntry><BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES">{tr}</BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{tr}</TestableReference></Testables></TestAction><LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0"><BuildableProductRunnable runnableDebuggingMode="0">{hr}</BuildableProductRunnable></LaunchAction></Scheme>''')
