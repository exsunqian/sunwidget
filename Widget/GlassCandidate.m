#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <TargetConditionals.h>
#include <string.h>

#if TARGET_OS_IOS && !TARGET_OS_SIMULATOR && defined(DEBUG) && DEBUG && defined(SUNWIDGET_GLASS_CANDIDATE) && (SUNWIDGET_GLASS_CANDIDATE == 1)
// Standalone authorized device lab. Exact extension and runtime required. No XPC
// callbacks or Swift ABI. This local extension only changes two designated material kinds.
static Class mutableDescriptorClass;
static Method kindMethod;
static SEL styleSelector;
typedef void (*StyleSetter)(id,SEL,int64_t);
typedef id (*KindGetter)(id,SEL);
typedef int64_t (*StyleGetter)(id,SEL);
static StyleSetter originalStyle;
static KindGetter originalKind;
static StyleGetter originalStyleGetter;
static SEL styleGetterSelector;
static NSString *build(void){return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"unknown";}
static void capability(bool value){[NSUserDefaults.standardUserDefaults setBool:value forKey:[@"MaterialABIReady." stringByAppendingString:build()]];}
static bool exactTargetProcess(void) {
    NSOperatingSystemVersion v=NSProcessInfo.processInfo.operatingSystemVersion;
    return v.majorVersion==27 && v.minorVersion==3 && v.patchVersion==0 &&
        [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.example.glassdescriptorlab.device20261226.widget"] &&
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"SunWidgetHostBundleID"] isEqual:@"com.example.glassdescriptorlab.device20261226"] &&
        [[NSBundle.mainBundle objectForInfoDictionaryKey:@"SunWidgetWidgetKind"] isEqual:@"com.example.glassdescriptorlab.device20261226.sunwidget07.render"];
}
static Method directlyDeclared(Class cls,SEL sel,const char *encoding) {
    unsigned n=0;
    Method *methods=class_copyMethodList(cls,&n);
    Method result=NULL;
    for (unsigned i=0;i<n;i++) if (method_getName(methods[i])==sel &&
        strcmp(method_getTypeEncoding(methods[i]),encoding)==0) {result=methods[i];break;}
    free(methods);
    return result;
}
static int labKind(id object) {
    // Do not query or log objects outside the exact mutable class.
    if (!object || object_getClass(object)!=mutableDescriptorClass || !originalKind) return 0;
    id value=originalKind(object,method_getName(kindMethod));
    if (![value isKindOfClass:NSString.class]) return 0;
    if ([value isEqualToString:@"com.example.glassdescriptorlab.device20261226.sunwidget07.render.refractive"]) return 1;
    if ([value isEqualToString:@"com.example.glassdescriptorlab.device20261226.sunwidget07.render"]) return 2;
    if ([value isEqualToString:@"com.example.glassdescriptorlab.device20261226.sunwidget07.render.clear"]) return 3;
    return 0;
}
static void observeStyle(id object,SEL cmd,int64_t value) {
    int before=labKind(object);
    // Mutation is compiled only in the opt-in device candidate.
    // Never affect the control, unrecognized kind, or nondefault value.
    int64_t forwarded=value;
    if (before==1 && value==0 && originalStyleGetter) forwarded=2;
    if (before==3 && value==0 && originalStyleGetter) forwarded=1;
    originalStyle(object,cmd,forwarded);
    if ((before==1 || before==3) && labKind(object)==before && originalStyleGetter) {
        int64_t requested=(before==1?2:1);
        int64_t readback=originalStyleGetter(object,styleGetterSelector);
        NSString *key=[NSString stringWithFormat:@"MaterialVerified.%@.%lld",build(),(long long)requested];
        [NSUserDefaults.standardUserDefaults setInteger:((value==0 && readback==requested)?requested:0) forKey:key];
    }
}
@interface SunWidgetMaterialCandidate:NSObject @end
@implementation SunWidgetMaterialCandidate
+ (void)load {
    if (!exactTargetProcess()) return;
    capability(false);
    mutableDescriptorClass=NSClassFromString(@"CHSMutableWidgetDescriptor");
    if (!mutableDescriptorClass) return;
    kindMethod=class_getInstanceMethod(mutableDescriptorClass,NSSelectorFromString(@"kind"));
    if (!kindMethod||strcmp(method_getTypeEncoding(kindMethod),"@16@0:8")) return;
    styleSelector=NSSelectorFromString(@"setPreferredBackgroundStyle:");
    Method ms=directlyDeclared(mutableDescriptorClass,styleSelector,"v24@0:8q16");
    if (!ms) return;
    styleGetterSelector=NSSelectorFromString(@"preferredBackgroundStyle");
    Method getter=class_getInstanceMethod(mutableDescriptorClass,styleGetterSelector);
    if (!getter || strcmp(method_getTypeEncoding(getter),"q16@0:8")) return;
    originalStyleGetter=(StyleGetter)method_getImplementation(getter);
    originalKind=(KindGetter)method_getImplementation(kindMethod);
    originalStyle=(StyleSetter)method_getImplementation(ms);
    if (!originalKind || !originalStyleGetter || !originalStyle) return;
    // Only the dedicated developer extension process is affected; never attach
    // to SpringBoard, other apps, or other processes. All other kinds/values pass through.
    method_setImplementation(ms,(IMP)observeStyle);
    capability(true);
}
@end
#endif
