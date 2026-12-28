#!/usr/bin/env python3
"""Isolated public WidgetKit color-font laboratory. No signing or deployment."""
import argparse, hashlib, json, plistlib, re, shutil
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
p=argparse.ArgumentParser()
p.add_argument('--repo',type=Path,required=True)
p.add_argument('--lab',type=Path,required=True)
p.add_argument('--out',type=Path,required=True)
a=p.parse_args(); R=a.repo.resolve(); L=a.lab.resolve(); Q=a.out.resolve()
assert not Q.exists() and not Q.is_relative_to(R) and not Q.is_relative_to(L)
Q.mkdir(parents=True)
for d in ['App','Widget','Shared','Resources']:(Q/d).mkdir()
sha=lambda b:hashlib.sha256(b).hexdigest()
put=lambda f,s:(Q/f).write_text(s,encoding='utf-8')
HOST='com.sunqian.sunwidget.nativeglyphlab20261228'; EXT=HOST+'.widget'
APP='SWNativeRainLab'; WIDGET='SWNativeRainLabWidget'
proof=json.loads((L/'lab-proofs.json').read_text()); rows={x['postscript']:x for x in proof['fonts']}
names={'a':'SWLabSheepRainOrdinary160Png-Regular','b':'SWLabSheepRainForeground320Png-Regular','c':'SWLabSheepRainForeground320Dup-Regular','d':'SWLabSheepRainForeground160320Dup-Regular'}
labels={'a':'A · 160 full PNG','b':'B · 320 foreground PNG','c':'C · 320 foreground dupe','d':'D · 160+320 foreground dupe'}
resources=[]; fontCases=[]; shaCases=[]; sizeCases=[]; descCases=[]
for k,ps in names.items():
 row=rows[ps]; fn=ps+'.ttf'; b=(L/fn).read_bytes(); assert sha(b)==row['sha256'] and len(b)==row['bytes'] and len(b)<=4*1024*1024
 assert all(x['slotCount']==20 and x['standaloneAliasOK']==10 and x['timeBoundaryOK']==40 for x in row['checks'])
 (Q/'Resources'/fn).write_bytes(b);resources.append(fn)
 fontCases.append(f'case .{k}:return "{ps}"');shaCases.append(f'case .{k}:return "{row["sha256"]}"')
 sizeCases.append(f'case .{k}:return [{",".join(map(str,row["strikes"]))}]');descCases.append(f'case .{k}:return "{labels[k]}"')
cat=R/'App/Resources/LivingPets/Episodes/catalog.json'
rec=next(x for x in json.loads(cat.read_text())['episodes'] if (x['role'],x['context'],x['episode'])==('sheep','weather','rainListen'))
assert rec['sourcePoseCount']==12 and not rec.get('native') and rec['stillIndex']==0
D=cat.parent/'v2/sheep/weather/rainListen/frames';imageSHAs={}
for sf in ('ordinary','foreground'):
 raw=(D/f'000-{sf}.png').read_bytes();assert sha(raw)==rec['frames'][0][sf+'SHA']==proof['sourcePNG_SHA256'][sf][0]
 fn='Still'+sf.title()+'.png';(Q/'Resources'/fn).write_bytes(raw);resources.append(fn);imageSHAs[fn]=sha(raw)
fn='OrdinaryBackdrop-448.png';raw=(L/fn).read_bytes();assert sha(raw)==next(x['backgroundSHA256'] for x in proof['backdrop']['checks'] if x['size']==448)
(Q/'Resources'/fn).write_bytes(raw);resources.append(fn);imageSHAs[fn]=sha(raw)
icons=Q/'App/Assets.xcassets';iset=icons/'AppIcon.appiconset';iset.mkdir(parents=True)
(icons/'Contents.json').write_text(json.dumps({'info':{'author':'xcode','version':1}}))
(iset/'Contents.json').write_text(json.dumps({'images':[{'filename':'Icon.png','idiom':'universal','platform':'ios','size':'1024x1024'}],'info':{'author':'xcode','version':1}}))
icon=Image.open(Q/'Resources/StillOrdinary.png').convert('RGB').resize((1024,1024),Image.Resampling.LANCZOS)
dd=ImageDraw.Draw(icon);dd.rounded_rectangle((128,800,896,970),radius=60,fill='#33475a');dd.text((512,885),'LAB',font=ImageFont.load_default(size=98),anchor='mm',fill='white');icon.save(iset/'Icon.png')
common=r'''
import SwiftUI
import UIKit
import CoreText
import CoreGraphics
import CryptoKit
import Foundation
enum LabVariant:String,CaseIterable,Identifiable,Hashable {
 case a,b,c,d
 var id:String{rawValue}
 var kind:String{"__HOST__.rain."+rawValue}
 var fontPS:String{switch self{__FONTCASES__}}
 var fontSHA:String{switch self{__SHACASES__}}
 var strikeSizes:[Int]{switch self{__SIZECASES__}}
 var title:String{switch self{__DESCCASES__}}
 var fullFrame:Bool{self == .a}
}
enum LabAssets {
 static let hostID="__HOST__",extID="__EXT__"
 private static let imageHashes:[String:String]=[__IMAGEHASHES__]
 static let bundle:Bundle?={
  let main=Bundle.main
  if main.bundleIdentifier==extID{return main}
  guard main.bundleIdentifier==hostID,let url=main.builtInPlugInsURL?.appendingPathComponent("__WIDGET__.appex",isDirectory:true),let b=Bundle(url:url),b.bundleIdentifier==extID else{return nil}
  return b
 }()
 static func digest(_ d:Data)->String{SHA256.hash(data:d).map{String(format:"%02x",$0)}.joined()}
 static func checked(_ filename:String,sha:String,max:Int)->(URL,Data)?{
  guard let root=bundle?.resourceURL,let bytes=try? Data(contentsOf:root.appendingPathComponent(filename),options:.mappedIfSafe),bytes.count>0,bytes.count<=max,digest(bytes)==sha else{return nil}
  return (root.appendingPathComponent(filename),bytes)
 }
 static func font(_ v:LabVariant)->URL?{checked(v.fontPS+".ttf",sha:v.fontSHA,max:4*1024*1024)?.0}
 static func image(_ name:String)->UIImage?{
  guard let hash=imageHashes[name],let (_,data)=checked(name,sha:hash,max:512*1024) else{return nil}
  return UIImage(data:data)
 }
}
enum LabFontGate {
 private static let lock=NSLock()
 private static var cache:[LabVariant:Bool]=[:]
 static func ready(_ v:LabVariant)->Bool {
  lock.lock();defer{lock.unlock()}
  if let prior=cache[v]{return prior}
  guard let url=LabAssets.font(v) else{cache[v]=false;return false}
  _=CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
  let face=CTFontCreateWithName(v.fontPS as CFString,18,nil)
  let ok=(CTFontCopyPostScriptName(face) as String)==v.fontPS && CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs)
  cache[v]=ok;return ok
 }
}
enum LabCoreTextProbe {
 static func glyphs(_ text:String,face:CTFont)->[CGGlyph]{
  let attr=NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):face])
  let line=CTLineCreateWithAttributedString(attr)
  let runs=CTLineGetGlyphRuns(line) as! [CTRun];var result=[CGGlyph]()
  for run in runs{var codes=[CGGlyph](repeating:0,count:CTRunGetGlyphCount(run));CTRunGetGlyphs(run,CFRange(location:0,length:0),&codes);result+=codes}
  return result
 }
 static func rgba(_ face:CTFont,glyph:CGGlyph,side:Int)->Data? {
  var bytes=[UInt8](repeating:0,count:side*side*4)
  let ok=bytes.withUnsafeMutableBytes{raw -> Bool in
   guard let space=CGColorSpace(name:CGColorSpace.sRGB),let c=CGContext(data:raw.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
   c.clear(CGRect(x:0,y:0,width:side,height:side));c.setFillColor(CGColor(red:1,green:1,blue:1,alpha:1));var g=glyph,pos=CGPoint.zero;CTFontDrawGlyphs(face,&g,&pos,1,c);return true
  }
  return ok ? Data(bytes):nil
 }
 static func nonemptyColor(_ bytes:Data)->Bool{
  var colored=0;let a=[UInt8](bytes)
  for i in stride(from:0,to:a.count,by:4){if a[i+3]>64 && Int(max(a[i],max(a[i+1],a[i+2])))-Int(min(a[i],min(a[i+1],a[i+2])))>12{colored+=1}}
  return colored>100
 }
 static func run(_ v:LabVariant)->String{
  guard LabFontGate.ready(v) else{return "FAIL: resource SHA / actual face / color trait"}
  var rows=[String]()
  for n in v.strikeSizes{
   let face=CTFontCreateWithName(v.fontPS as CFString,CGFloat(n),nil)
   guard (CTFontCopyPostScriptName(face) as String)==v.fontPS,CTFontGetSymbolicTraits(face).contains(.traitColorGlyphs) else{return "FAIL: requested CoreText face"}
   var temporal=0
   for(h,m,s) in [(10,59,58),(10,59,59),(11,0,0),(11,0,1)]{
    for t in 0..<10{let label=String(format:"%02d:%02d:%02d.%d",h,m,s,t);if glyphs(label,face:face).last==CGGlyph(14+(s%2)*10+t){temporal+=1}}
   }
   let poses=(0..<20).compactMap{rgba(face,glyph:CGGlyph(14+$0),side:n)}
   guard poses.count==20 else{return "FAIL: CoreText missing rasters"}
   let distinct=Set(poses).count;let visible=poses.filter{nonemptyColor($0)}.count
   var fallback=0
   for i in 0..<10{if let b=rgba(face,glyph:CGGlyph(3+i),side:n),b==poses[i]{fallback+=1}}
   let ok=temporal==40&&distinct==20&&visible==20&&fallback==10
   rows.append("\(ok ? "PASS" : "FAIL") \(n): glyph \(temporal)/40 · distinct \(distinct)/20 · color \(visible)/20 · alias \(fallback)/10")
  }
  return rows.joined(separator:"\n")+"\nCoreText host/simulator only; not WidgetKit animation proof"
 }
}
'''
for k,v in {'__HOST__':HOST,'__EXT__':EXT,'__WIDGET__':WIDGET,'__FONTCASES__':';'.join(fontCases),'__SHACASES__':';'.join(shaCases),'__SIZECASES__':';'.join(sizeCases),'__DESCCASES__':';'.join(descCases),'__IMAGEHASHES__':','.join(f'"{k}":"{v}"' for k,v in imageSHAs.items())}.items():common=common.replace(k,v)
put('Shared/LabCommon.swift',common)
put('App/LabApp.swift',r'''
import SwiftUI
@main struct LabApp:App{var body:some Scene{WindowGroup{LabHome()}}}
struct LabHome:View{
 @State private var results:[String:String]=[:]
 var body:some View{
  NavigationStack{
   List{
    Section("隔离实验 · 非 SunWidget 正式版"){
     Text("四种公开 WidgetKit 普通背景实验。12份真实羊体态 / 20个连续雨显示槽；不访问原App数据。")
     Text("桌面添加 A、B、C、D，小号或中号。系统染色/透明外观一律静态安全回退；无私有接口。")
    }
    Section("CoreText host probe"){
     ForEach(LabVariant.allCases){v in
      VStack(alignment:.leading,spacing:5){
       Text(v.title).font(.headline)
       Button("检查实际字形"){results[v.id]=LabCoreTextProbe.run(v)}
       if let s=results[v.id]{Text(s).font(.caption.monospaced()).textSelection(.enabled)}
      }
     }
    }
    Section("真实设备"){Text("尚待独立真机验证，不承诺100ms每槽都在桌面呈现。")}
   }.navigationTitle("Rain Font Lab")
  }
 }
}
''')
put('Widget/LabWidget.swift',r'''
import SwiftUI
import WidgetKit
import Foundation
import UIKit
struct RainLabEntry:TimelineEntry{
 let date:Date,anchor:Date
 let allowMotion:Bool
 static func make(_ allow:Bool)->Self{
  let now=Date(),anchor=Calendar(identifier:.gregorian).startOfDay(for:now).addingTimeInterval(-60)
  return .init(date:now,anchor:anchor,allowMotion:allow)
 }
}
struct RainLabProvider:TimelineProvider{
 typealias Entry=RainLabEntry
 func placeholder(in context:Context)->RainLabEntry{.make(false)}
 func getSnapshot(in context:Context,completion:@escaping (RainLabEntry)->Void){completion(.make(false))}
 func getTimeline(in context:Context,completion:@escaping (Timeline<RainLabEntry>)->Void){completion(Timeline(entries:[.make(true)],policy:.never))}
}
private struct RainGlyph:View{
 let ps:String,anchor:Date,side:CGFloat
 var body:some View{
  Text(.currentDate,format:.stopwatch(startingAt:anchor,maxPrecision:.milliseconds(100)))
   .font(.custom(ps,fixedSize:side)).foregroundStyle(Color.primary)
   .lineLimit(1).frame(width:side*17,height:side,alignment:.trailing)
   .multilineTextAlignment(.trailing).offset(x:-side*8)
   .frame(width:side,height:side).clipped()
   .environment(\.locale,Locale(identifier:"en_US_POSIX"))
   .widgetAccentable(false)
 }
}
struct RainLabView:View{
 let variant:LabVariant,entry:RainLabEntry
 @Environment(\.widgetRenderingMode) private var renderingMode
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 @ViewBuilder private func photo(_ image:UIImage?,side:CGFloat)->some View{
  if let image{Image(uiImage:image).renderingMode(.original).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width:side,height:side)}else{Text("asset rejected").font(.caption).frame(width:side,height:side)}
 }
 var body:some View{
  let full=renderingMode == .fullColor
  let bg=variant.fullFrame ? nil:LabAssets.image("OrdinaryBackdrop-448.png")
  let active=entry.allowMotion && full && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled && LabFontGate.ready(variant) && (variant.fullFrame || bg != nil)
  GeometryReader{geo in
   let side=max(1,min(240,min(geo.size.width-8,geo.size.height-37)))
   VStack(spacing:2){
    if active{
     ZStack{if !variant.fullFrame{photo(bg,side:side)};RainGlyph(ps:variant.fontPS,anchor:entry.anchor,side:side)}.frame(width:side,height:side).clipped()
    }else{photo(LabAssets.image(full ? "StillOrdinary.png":"StillForeground.png"),side:side)}
    Text(variant.title).font(.caption2.weight(.medium)).lineLimit(1)
    HStack(spacing:4){Text(active ? "Glyph requested":"Static fallback").font(.system(size:8));Text(entry.anchor,style:.timer).font(.system(size:9,design:.monospaced)).lineLimit(1)}
   }.frame(maxWidth:.infinity,maxHeight:.infinity)
  }.containerBackground(for:.widget){Color(uiColor:.systemBackground)}
 }
}
struct RainLabWidget:Widget{
 let variant:LabVariant
 init(){self.variant = .a}
 init(variant:LabVariant){self.variant=variant}
 var body:some WidgetConfiguration{
  StaticConfiguration(kind:variant.kind,provider:RainLabProvider()){RainLabView(variant:variant,entry:$0)}
   .configurationDisplayName(Text(verbatim:variant.title)).description(Text(verbatim:"Independent public rain font lab — not SunWidget"))
   .supportedFamilies([.systemSmall,.systemMedium]).containerBackgroundRemovable(false).contentMarginsDisabled()
 }
}
// Separate, unmasked public dynamic-date control. No custom font, image,
 // clipping, foreground effect or animation modifier on either live clock.
struct RainClockControl:Widget {
 var body:some WidgetConfiguration {
  StaticConfiguration(kind:"com.sunqian.sunwidget.nativeglyphlab20261228.clock",provider:RainLabProvider()){entry in
   VStack(alignment:.leading,spacing:4){
    Text("Clock control").font(.caption.weight(.medium))
    Text(entry.allowMotion ? "Timeline entry" : "Snapshot entry").font(.caption2)
    Text(entry.date,format:.dateTime.hour().minute().second()).font(.caption2)
    Text("Timer").font(.caption2)
    Text(entry.anchor,style:.timer).font(.system(size:18,design:.monospaced))
    Text("Stopwatch").font(.caption2)
    Text(.currentDate,format:.stopwatch(startingAt:entry.anchor,maxPrecision:.milliseconds(100)))
     .font(.system(size:15,design:.monospaced))
     .lineLimit(1).minimumScaleFactor(0.65)
   }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
    .containerBackground(for:.widget){Color(uiColor:.systemBackground)}
    .environment(\.locale,Locale(identifier:"en_US_POSIX"))
  }
  .configurationDisplayName("Clock control (no artwork)")
  .description("Public dynamic dates only — simulator control")
  .supportedFamilies([.systemSmall,.systemMedium])
 }
}
@main struct RainLabBundle:WidgetBundle{
 var body:some Widget {
  RainLabWidget(variant:.a);RainLabWidget(variant:.b);RainLabWidget(variant:.c);RainLabWidget(variant:.d)
  RainClockControl()
 }
}
''')
def plist(path,display,package,extra):
 d={'CFBundleDevelopmentRegion':'$(DEVELOPMENT_LANGUAGE)','CFBundleDisplayName':display,'CFBundleExecutable':'$(EXECUTABLE_NAME)','CFBundleIdentifier':'$(PRODUCT_BUNDLE_IDENTIFIER)','CFBundleInfoDictionaryVersion':'6.0','CFBundleName':'$(PRODUCT_NAME)','CFBundlePackageType':package,'CFBundleShortVersionString':'1.0','CFBundleVersion':'1'};d.update(extra);(Q/path).write_bytes(plistlib.dumps(d,sort_keys=False))
plist('App/Info.plist','Rain Font Lab','APPL',{'UILaunchScreen':{}})
plist('Widget/Info.plist','Rain Font Lab Widget','XPC!',{'NSExtension':{'NSExtensionPointIdentifier':'com.apple.widgetkit-extension'},'UIAppFonts':[ps+'.ttf' for ps in names.values()]})
# Deterministic OpenStep project. Only public WidgetKit and CoreText.
class Ref(str):pass
objects={}
def ref(key):return Ref(hashlib.sha1(('isolated-native-rain-lab/'+key).encode()).hexdigest()[:24].upper())
def obj(key,isa,**attrs):
 ident=ref(key);assert ident not in objects;objects[ident]={'isa':isa,**attrs};return ident
def fref(key,path,kind,source='<group>'):return obj('f.'+key,'PBXFileReference',lastKnownFileType=kind,path=path,sourceTree=source)
def bf(key,fr,settings=None):
 attrs={'fileRef':fr}
 if settings is not None:attrs['settings']=settings
 return obj('bf.'+key,'PBXBuildFile',**attrs)
commonRef=fref('common','Shared/LabCommon.swift','sourcecode.swift');appRef=fref('app','App/LabApp.swift','sourcecode.swift');widgetRef=fref('widget','Widget/LabWidget.swift','sourcecode.swift')
appPl=fref('appplist','App/Info.plist','text.plist.xml');widgetPl=fref('widgetplist','Widget/Info.plist','text.plist.xml');assets=fref('appassets','App/Assets.xcassets','folder.assetcatalog')
resRefs=[fref('resource.'+x,'Resources/'+x,'image.png' if x.endswith('.png') else 'file') for x in resources]
appProduct=obj('prod.app','PBXFileReference',explicitFileType='wrapper.application',includeInIndex=0,path=APP+'.app',sourceTree='BUILT_PRODUCTS_DIR')
widgetProduct=obj('prod.widget','PBXFileReference',explicitFileType='wrapper.app-extension',includeInIndex=0,path=WIDGET+'.appex',sourceTree='BUILT_PRODUCTS_DIR')
products=obj('grp.products','PBXGroup',name='Products',children=[appProduct,widgetProduct],sourceTree='<group>')
rootGroup=obj('grp.root','PBXGroup',children=[commonRef,appRef,widgetRef,appPl,widgetPl,assets]+resRefs+[products],sourceTree='<group>')
def phase(key,isa,files):return obj('phase.'+key,isa,buildActionMask=2147483647,files=files,runOnlyForDeploymentPostprocessing=0)
appSrc=phase('app.sources','PBXSourcesBuildPhase',[bf('app.common',commonRef),bf('app.swift',appRef)])
widgetSrc=phase('widget.sources','PBXSourcesBuildPhase',[bf('widget.common',commonRef),bf('widget.swift',widgetRef)])
appRes=phase('app.resources','PBXResourcesBuildPhase',[bf('app.icon',assets)])
widgetRes=phase('widget.resources','PBXResourcesBuildPhase',[bf('widget.resource.'+str(i),r) for i,r in enumerate(resRefs)])
appFw=phase('app.frameworks','PBXFrameworksBuildPhase',[]);widgetFw=phase('widget.frameworks','PBXFrameworksBuildPhase',[])
embedBuild=bf('app.embedwidget',widgetProduct,{'ATTRIBUTES':['RemoveHeadersOnCopy']})
embed=obj('phase.app.embed','PBXCopyFilesBuildPhase',buildActionMask=2147483647,dstPath='',dstSubfolderSpec=13,files=[embedBuild],name='Embed App Extensions',runOnlyForDeploymentPostprocessing=0)
projectRef=ref('project');at=ref('target.app');wt=ref('target.widget')
proxy=obj('dep.proxy','PBXContainerItemProxy',containerPortal=projectRef,proxyType=1,remoteGlobalIDString=wt,remoteInfo=WIDGET)
dep=obj('dep.widget','PBXTargetDependency',target=wt,targetProxy=proxy)
def configlist(key,settings):
 cs=[]
 for cfg in ['Debug','Release']:
  st=dict(settings);st.update({'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if cfg=='Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf' if cfg=='Debug' else 'dwarf-with-dsym'})
  if cfg=='Debug':st.update({'ENABLE_TESTABILITY':'YES','SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG'})
  cs.append(obj('cfg.'+key+'.'+cfg,'XCBuildConfiguration',buildSettings=st,name=cfg))
 return obj('cfglist.'+key,'XCConfigurationList',buildConfigurations=cs,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
base={'CLANG_ENABLE_MODULES':'YES','IPHONEOS_DEPLOYMENT_TARGET':'27.0','SDKROOT':'iphoneos','SWIFT_VERSION':'5.0','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','TARGETED_DEVICE_FAMILY':'1,2','SWIFT_STRICT_CONCURRENCY':'minimal','ENABLE_USER_SCRIPT_SANDBOXING':'YES'}
prjCfg=configlist('project',base)
appCfg=configlist('app',{**base,'PRODUCT_NAME':'$(TARGET_NAME)','PRODUCT_BUNDLE_IDENTIFIER':HOST,'CODE_SIGN_STYLE':'Automatic','CURRENT_PROJECT_VERSION':'1','MARKETING_VERSION':'1.0','INFOPLIST_FILE':'App/Info.plist','GENERATE_INFOPLIST_FILE':'YES','INFOPLIST_KEY_UIApplicationSceneManifest_Generation':'YES','INFOPLIST_KEY_UILaunchScreen_Generation':'YES','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','SKIP_INSTALL':'NO','LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks']})
widgetCfg=configlist('widget',{**base,'COMPRESS_PNG_FILES':'NO','STRIP_PNG_TEXT':'NO','PRODUCT_NAME':'$(TARGET_NAME)','PRODUCT_BUNDLE_IDENTIFIER':EXT,'CODE_SIGN_STYLE':'Automatic','CURRENT_PROJECT_VERSION':'1','MARKETING_VERSION':'1.0','INFOPLIST_FILE':'Widget/Info.plist','GENERATE_INFOPLIST_FILE':'NO','SKIP_INSTALL':'YES','APPLICATION_EXTENSION_API_ONLY':'YES','LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks','@executable_path/../../Frameworks']})
assert obj('target.app','PBXNativeTarget',buildConfigurationList=appCfg,buildPhases=[appSrc,appFw,appRes,embed],buildRules=[],dependencies=[dep],name=APP,productName=APP,productReference=appProduct,productType='com.apple.product-type.application')==at
assert obj('target.widget','PBXNativeTarget',buildConfigurationList=widgetCfg,buildPhases=[widgetSrc,widgetFw,widgetRes],buildRules=[],dependencies=[],name=WIDGET,productName=WIDGET,productReference=widgetProduct,productType='com.apple.product-type.app-extension')==wt
assert obj('project','PBXProject',attributes={'LastSwiftUpdateCheck':2730,'LastUpgradeCheck':2730,'BuildIndependentTargetsInParallel':'YES','TargetAttributes':{str(at):{'CreatedOnToolsVersion':'27.3','ProvisioningStyle':'Automatic'},str(wt):{'CreatedOnToolsVersion':'27.3','ProvisioningStyle':'Automatic'}}},buildConfigurationList=prjCfg,compatibilityVersion='Xcode 14.0',developmentRegion='en',hasScannedForEncodings=0,knownRegions=['en','Base','zh-Hans'],mainGroup=rootGroup,productRefGroup=products,projectDirPath='',projectRoot='',targets=[at,wt])==projectRef
def emit(v):
 if isinstance(v,Ref):return str(v)
 if isinstance(v,int):return str(v)
 if isinstance(v,str):return json.dumps(v,ensure_ascii=True)
 if isinstance(v,list):return '('+', '.join(emit(x) for x in v)+(',' if v else '')+')'
 if isinstance(v,dict):return '{ '+' '.join((str(k) if isinstance(k,Ref) or re.fullmatch(r'[A-Za-z0-9_]+',str(k)) else json.dumps(k))+' = '+emit(x)+';' for k,x in v.items())+' }'
 raise TypeError(v)
def refs(v):
 if isinstance(v,Ref):yield v
 elif isinstance(v,list):
  for x in v:yield from refs(x)
 elif isinstance(v,dict):
  for x in v.values():yield from refs(x)
assert all(k in objects for o in objects.values() for k in refs(o))
archive={'archiveVersion':1,'classes':{},'objectVersion':56,'objects':objects,'rootObject':projectRef}
project=Q/(APP+'.xcodeproj');project.mkdir();data='// !$*UTF8*$!\n'+emit(archive)+'\n'
assert 'CODE_SIGN_ENTITLEMENTS' not in data and 'SUNWIDGET_GLASS' not in data and 'com.sunqian.rainwidgetlab.p0verify' not in data
(project/'project.pbxproj').write_text(data)
shared=project/'xcshareddata/xcschemes';shared.mkdir(parents=True)
def buildable(t,name,suffix):return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{t}" BuildableName="{name}.{suffix}" BlueprintName="{name}" ReferencedContainer="container:{APP}.xcodeproj"/>'
Aref=buildable(at,APP,'app');Wref=buildable(wt,WIDGET,'appex')
(shared/(APP+'.xcscheme')).write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2730" version="1.7">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
  <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{Wref}</BuildActionEntry>
  <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{Aref}</BuildActionEntry>
 </BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables/></TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="NO"><BuildableProductRunnable runnableDebuggingMode="0">{Aref}</BuildableProductRunnable></LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" debugDocumentVersioning="YES" useCustomWorkingDirectory="NO"><BuildableProductRunnable runnableDebuggingMode="0">{Aref}</BuildableProductRunnable></ProfileAction>
 <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
shutil.copy2(L/'lab-proofs.json',Q/'OFFLINE-FONT-PROOF.json')
put('README.md',f'''# Native rain glyph isolated lab

Four variants; no private glass descriptors, no production target, no AppGroups, no Keychain, no app data, no networking or background loops. Source images are approved v2 sheep rain 12 actual body poses and 20 display slots, NOT 20 new body poses.

- A: complete ordinary 160 px original single PNG strike (baseline)
- B: 320 foreground, full PNG fallback glyphs + one verified static ordinary backdrop
- C: 320 foreground with sbix dupe alias + same background
- D: 160+320 foreground dupe, same background

The widget displays only after checksum and actual color font verification, fullColor and accessible motion gates. "Glyph requested" is NOT live proof. On other rendering modes/failure, use the exact approved static image. No special glass support is included here.

Build without signing or installing (Xcode iOS SDK 27.x):
    xcodebuild -project {APP}.xcodeproj -list
    xcodebuild -project {APP}.xcodeproj -scheme {APP} -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/rain-font-lab-derived CODE_SIGNING_ALLOWED=NO build

Only after explicit permission to install this isolated experimental app, compare 30 seconds of each variant at matched sizes/wallpaper on actual iPhone. Observe actual distinct slots and frame interval, lock/unlock, Low Power, Reduce Motion, memory, ordinary mode; do not claim transparent/refractive.

## Apple SDK result and byte-preserving resource retry

Grok #18, commit e86ae52: Xcode 27.2 built the isolated app and embedded extension; Apple CoreText actually verified 40/40 temporal glyphs, 20/20 distinct color poses and 10/10 fallback aliases for A/B/C and both D strikes. Four real Simulator Home Screen widgets appeared without a placeholder, but all art and ordinary timers remained static for 33.51 seconds. Xcode copypng rewrote all three loose PNGs, and the foreground had 16,291 differing decoded pixels. Thus B/C/D did not reach the tested glyph path. A's font passed the gate but did not move. No native motion or physical device proof.

Disable PNG compression and text stripping explicitly in both widget build configurations; the strict original file SHA and image size gate are unchanged. Check all seven extension resources byte for byte after a clean build before claiming the A/B/C/D path is active. Do not accept converted PNGs or substitute their new hashes. Use new public Clock control (no artwork, no custom font, same .never entry provider) to distinguish Simulator live-date scheduling from font playback. It reports timeline vs snapshot, entry time, a standard timer and a system-font stopwatch. Compare actual changing regions separately. If both stock clocks freeze, the experiment cannot establish a font playback failure; if stock clocks tick but only art is frozen, investigate the system glyph path. Do not infer actual iPhone behavior from either result. No private API, fallback policy or production settings changed.
''')
import xml.etree.ElementTree as ET
ET.parse(shared/(APP+'.xcscheme'))
for f in ('App/Info.plist','Widget/Info.plist'):plistlib.loads((Q/f).read_bytes())
print('Generated isolated project',Q, 'objects',len(objects),'extension bytes',sum((Q/'Resources'/name).stat().st_size for name in resources))
print('Xcode build not executed; no signing, install or production mutation.')
