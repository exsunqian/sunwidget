#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <TargetConditionals.h>
#include <string.h>

#if TARGET_OS_IOS && !TARGET_OS_SIMULATOR && defined(DEBUG) && DEBUG && \
    ((defined(SUNWIDGET_GLASS_CANDIDATE) && SUNWIDGET_GLASS_CANDIDATE == 1) || \
     (defined(SUNWIDGET_GLASS_FORMAL) && SUNWIDGET_GLASS_FORMAL == 1))
// Authorized local signed extension only; public projects compile this entire
// bridge out. No XPC, Swift ABI, injection or hooks in another process.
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
static NSString *baseKind(void){return [NSBundle.mainBundle objectForInfoDictionaryKey:@"SunWidgetWidgetKind"];}
static NSString *key(NSString *prefix){
#if defined(SUNWIDGET_GLASS_FORMAL) && SUNWIDGET_GLASS_FORMAL == 1
    return [NSString stringWithFormat:@"%@.formal-v1.%@",prefix,build()];
#else
    return [NSString stringWithFormat:@"%@.%@",prefix,build()];
#endif
}
static void capability(bool value){[NSUserDefaults.standardUserDefaults setBool:value forKey:key(@"MaterialABIReady")];}
static void receipt(int64_t style,bool verified){
    NSString *name=[NSString stringWithFormat:@"%@.%lld",key(@"MaterialVerified"),(long long)style];
    [NSUserDefaults.standardUserDefaults setInteger:(verified?style:0) forKey:name];
}
static void invalidate(void) { capability(false); receipt(1,false); receipt(2,false); }
static bool validIdentityPiece(id value) {
    if (![value isKindOfClass:NSString.class] || [value length]==0 || [value length]>255) return false;
    NSCharacterSet *safe=[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.-"];
    return [value rangeOfCharacterFromSet:safe.invertedSet].location==NSNotFound;
}
static bool exactTargetProcess(void) {
    NSOperatingSystemVersion v=NSProcessInfo.processInfo.operatingSystemVersion;
    if (v.majorVersion!=27 || v.minorVersion!=3 || v.patchVersion!=0) return false;
    NSBundle *b=NSBundle.mainBundle;
    NSString *host=[b objectForInfoDictionaryKey:@"SunWidgetHostBundleID"],*kind=baseKind();
    if (!validIdentityPiece(host)||!validIdentityPiece(kind)||
        ![b.bundleIdentifier isEqualToString:[host stringByAppendingString:@".widget"]]) return false;
#if defined(SUNWIDGET_GLASS_FORMAL) && SUNWIDGET_GLASS_FORMAL == 1
    NSString *uti=[b objectForInfoDictionaryKey:@"SunWidgetPackageUTI"],*version=build();
    if (!validIdentityPiece(uti)||!validIdentityPiece(version)||
        [host hasPrefix:@"com.example."]||[kind hasPrefix:@"com.example."]||
        [uti hasPrefix:@"com.example."]||[host isEqualToString:kind]||
        [uti isEqualToString:kind]||[uti isEqualToString:host]) return false;
    NSString *expected=[@[ @"personal-formal-v1",host,kind,uti,version ] componentsJoinedByString:@"|"];
    return [[b objectForInfoDictionaryKey:@"SunWidgetFormalGlassApproval"] isEqual:expected];
#else
    return [host isEqualToString:@"com.example.glassdescriptorlab.device20261226"] &&
        [kind isEqualToString:@"com.example.glassdescriptorlab.device20261226.sunwidget07.render"];
#endif
}
static Method directlyDeclared(Class cls,SEL sel,const char *encoding) {
    unsigned n=0; Method *methods=class_copyMethodList(cls,&n); Method result=NULL;
    for (unsigned i=0;i<n;i++) if (method_getName(methods[i])==sel &&
        strcmp(method_getTypeEncoding(methods[i]),encoding)==0) {result=methods[i];break;}
    free(methods); return result;
}
static int64_t targetStyle(id object) {
    // Ordinary, unknown objects and subclasses are never mutated.
    if (!object || object_getClass(object)!=mutableDescriptorClass || !originalKind) return 0;
    id value=originalKind(object,method_getName(kindMethod));
    if (![value isKindOfClass:NSString.class]) return 0;
    if ([value isEqualToString:[baseKind() stringByAppendingString:@".clear"]]) return 1;
    if ([value isEqualToString:[baseKind() stringByAppendingString:@".refractive"]]) return 2;
    return 0;
}
static void observeStyle(id object,SEL cmd,int64_t value) {
    int64_t requested=targetStyle(object);
    if (!requested || !originalStyleGetter){originalStyle(object,cmd,value);return;}
    // Never override a non-default style established by the system or alter
    // unrelated kinds. If our attempted value fails readback, restore what
    // the caller would have passed, and revoke the receipt.
    if (value!=0) {
        originalStyle(object,cmd,value);
        receipt(requested,targetStyle(object)==requested && originalStyleGetter(object,styleGetterSelector)==requested);
        return;
    }
    originalStyle(object,cmd,requested);
    bool verified=targetStyle(object)==requested && originalStyleGetter(object,styleGetterSelector)==requested;
    if (!verified) originalStyle(object,cmd,value);
    receipt(requested,verified);
}
@interface SunWidgetMaterialCandidate:NSObject @end
@implementation SunWidgetMaterialCandidate
+ (void)load {
    // A prior receipt is scoped to the verified version+mode and may carry
    // between extension launches (descriptor and rendering requests differ).
    // Reject it if today's process has a different OS or misses any ABI check.
    capability(false);
    if (!exactTargetProcess()) {invalidate();return;}
    mutableDescriptorClass=NSClassFromString(@"CHSMutableWidgetDescriptor");
    if (!mutableDescriptorClass) {invalidate();return;}
    kindMethod=class_getInstanceMethod(mutableDescriptorClass,NSSelectorFromString(@"kind"));
    if (!kindMethod||strcmp(method_getTypeEncoding(kindMethod),"@16@0:8")) {invalidate();return;}
    styleSelector=NSSelectorFromString(@"setPreferredBackgroundStyle:");
    Method ms=directlyDeclared(mutableDescriptorClass,styleSelector,"v24@0:8q16");
    if (!ms) {invalidate();return;}
    styleGetterSelector=NSSelectorFromString(@"preferredBackgroundStyle");
    Method getter=class_getInstanceMethod(mutableDescriptorClass,styleGetterSelector);
    if (!getter || strcmp(method_getTypeEncoding(getter),"q16@0:8")) {invalidate();return;}
    originalStyleGetter=(StyleGetter)method_getImplementation(getter);
    originalKind=(KindGetter)method_getImplementation(kindMethod);
    originalStyle=(StyleSetter)method_getImplementation(ms);
    if (!originalKind || !originalStyleGetter || !originalStyle) {invalidate();return;}
    method_setImplementation(ms,(IMP)observeStyle);
    capability(true);
}
@end
#endif
