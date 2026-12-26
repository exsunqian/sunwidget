#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <TargetConditionals.h>
#include <string.h>

#if TARGET_OS_IOS && !TARGET_OS_SIMULATOR && defined(DEBUG) && GLASS_LAB_OBSERVE && GLASS_LAB_DEVICE
// Standalone authorized device lab. Exact extension and runtime required. No XPC
// callbacks or Swift ABI. The observation build ALWAYS forwards original args.
static Class mutableDescriptorClass;
static Method kindMethod;
static SEL removableSelector, transparentSelector, styleSelector;
typedef void (*BoolSetter)(id,SEL,bool);
typedef void (*StyleSetter)(id,SEL,int64_t);
typedef id (*KindGetter)(id,SEL);
typedef int64_t (*StyleGetter)(id,SEL);
static BoolSetter originalRemovable,originalTransparent;
static StyleSetter originalStyle;
static KindGetter originalKind;
static StyleGetter originalStyleGetter;
static SEL styleGetterSelector;
static os_log_t logSink;
// Persist only this lab's own synthetic diagnostic, never user data.
static void labStatus(NSString *status) {
    [NSUserDefaults.standardUserDefaults setObject:status forKey:@"GlassLabABIStatusV4"];
}
static bool exactTargetProcess(void) {
    NSOperatingSystemVersion v=NSProcessInfo.processInfo.operatingSystemVersion;
    return v.majorVersion==27 && v.minorVersion==3 &&
        [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.example.glassdescriptorlab.device20261226.widget"];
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
    if ([value isEqualToString:@"com.example.glassdescriptorlab.device.experimental"]) return 1;
    if ([value isEqualToString:@"com.example.glassdescriptorlab.device.control"]) return 2;
    if ([value isEqualToString:@"com.example.glassdescriptorlab.device.clear"]) return 3;
    return 0;
}
static void observe(const char *setter,id object,int before,int64_t value) {
    int after=labKind(object);
    if (before||after) os_log(logSink,"%{public}s kindBefore=%{public}d kindAfter=%{public}d value=%{public}lld",setter,before,after,(long long)value);
}
static void observeRemovable(id object,SEL cmd,bool value) {
    int before=labKind(object);
    originalRemovable(object,cmd,value);
    observe("removable",object,before,value);
}
static void observeTransparent(id object,SEL cmd,bool value) {
    int before=labKind(object);
    originalTransparent(object,cmd,value);
    observe("transparent",object,before,value);
}
static void observeStyle(id object,SEL cmd,int64_t value) {
    int before=labKind(object);
    // Mutation is compiled only in the opt-in device candidate.
    // Never affect the control, unrecognized kind, or nondefault value.
    int64_t forwarded=value;
#if GLASS_LAB_MUTATE != 2
#error This isolated candidate requires explicit Style 2
#endif
#if GLASS_LAB_MUTATE == 2
    if (before==1 && value==0 && originalStyleGetter) forwarded=GLASS_LAB_MUTATE;
    if (before==3 && value==0 && originalStyleGetter) forwarded=1;
#endif
    originalStyle(object,cmd,forwarded);
    observe("style",object,before,value);
    if ((before==1 || before==2 || before==3) && labKind(object)==before && originalStyleGetter) {
        int64_t readback=originalStyleGetter(object,styleGetterSelector);
        NSString *key=before==1 ? @"GlassLabExperimentalV4" : (before==2 ? @"GlassLabControlV4" : @"GlassLabClearV4");
        [NSUserDefaults.standardUserDefaults setObject:[NSString stringWithFormat:@"Style %lld→%lld",(long long)value,(long long)readback] forKey:key];
        os_log(logSink,"style experiment requested=%{public}lld forwarded=%{public}lld readback=%{public}lld",(long long)value,(long long)forwarded,(long long)originalStyleGetter(object,styleGetterSelector));
    }
}
@interface DescriptorLifecycleObserver:NSObject @end
@implementation DescriptorLifecycleObserver
+ (void)load {
    if (!exactTargetProcess()) return;
    if (![NSUserDefaults.standardUserDefaults stringForKey:@"GlassLabABIStatusV4"]) labStatus(@"Checking ABI");
    logSink=os_log_create("com.example.glassdescriptorlab.device","lifecycle");
    mutableDescriptorClass=NSClassFromString(@"CHSMutableWidgetDescriptor");
    if (!mutableDescriptorClass) {labStatus(@"Class absent");os_log(logSink,"inactive: class not loaded");return;}
    kindMethod=class_getInstanceMethod(mutableDescriptorClass,NSSelectorFromString(@"kind"));
    if (!kindMethod||strcmp(method_getTypeEncoding(kindMethod),"@16@0:8")) {labStatus(@"Getter mismatch");os_log(logSink,"inactive: getter mismatch");return;}
    removableSelector=NSSelectorFromString(@"setBackgroundRemovable:");
    transparentSelector=NSSelectorFromString(@"setTransparent:");
    styleSelector=NSSelectorFromString(@"setPreferredBackgroundStyle:");
    Method mr=directlyDeclared(mutableDescriptorClass,removableSelector,"v20@0:8B16");
    Method mt=directlyDeclared(mutableDescriptorClass,transparentSelector,"v20@0:8B16");
    Method ms=directlyDeclared(mutableDescriptorClass,styleSelector,"v24@0:8q16");
    if (!mr||!mt||!ms) {labStatus(@"Setter mismatch");os_log(logSink,"inactive: setter ABI or class ownership mismatch");return;}
    styleGetterSelector=NSSelectorFromString(@"preferredBackgroundStyle");
    Method getter=class_getInstanceMethod(mutableDescriptorClass,styleGetterSelector);
    if (!getter || strcmp(method_getTypeEncoding(getter),"q16@0:8")) {labStatus(@"Style getter mismatch");os_log(logSink,"inactive: style getter mismatch");return;}
    originalStyleGetter=(StyleGetter)method_getImplementation(getter);
    originalKind=(KindGetter)method_getImplementation(kindMethod);
    originalRemovable=(BoolSetter)method_getImplementation(mr);
    originalTransparent=(BoolSetter)method_getImplementation(mt);
    originalStyle=(StyleSetter)method_getImplementation(ms);
    if (!originalKind||!originalRemovable||!originalTransparent||!originalStyle) {labStatus(@"Missing IMP");return;}
    method_setImplementation(mr,(IMP)observeRemovable);
    method_setImplementation(mt,(IMP)observeTransparent);
    method_setImplementation(ms,(IMP)observeStyle);
    if (![NSUserDefaults.standardUserDefaults stringForKey:@"GlassLabABIStatusV4"] || [[NSUserDefaults.standardUserDefaults stringForKey:@"GlassLabABIStatusV4"] isEqualToString:@"Checking ABI"]) labStatus(@"Ready: awaiting kind");
    os_log(logSink,"LAB installed; 1=experimental 2=control; style candidate=%{public}d",GLASS_LAB_MUTATE);
}
@end
#endif
