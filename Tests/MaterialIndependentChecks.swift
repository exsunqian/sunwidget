import Foundation
@main struct MaterialIndependentChecks {
 static func main(){
    var n=0
    func check(_ condition:Bool,_ label:String){precondition(condition,label);n+=1}
    let host="com.example.glassdescriptorlab.device20261226",kind=host+".sunwidget07.render"
    let os=[OperatingSystemVersion(majorVersion:27,minorVersion:3,patchVersion:0),.init(majorVersion:27,minorVersion:3,patchVersion:1),.init(majorVersion:27,minorVersion:2,patchVersion:0),.init(majorVersion:28,minorVersion:3,patchVersion:0)]
    for h in [host,"com.example.sunwidget","com.example.sunwidget.materialcandidate.20261226",""]{
     for k in [kind,kind+".clear",kind+".refractive",host+".render","com.example.sunwidget.render",""]{
      for p in [host,host+".widget","com.example.sunwidget","com.example.sunwidget.materialcandidate.20261226.widget",""]{
       for widget in [true,false] {
        for v in os {
         for opt in [true,false] {
          let match=opt && h==host && k==kind && p==(widget ? host+".widget":host) && v.majorVersion==27 && v.minorVersion==3 && v.patchVersion==0
          check(PersonalGlassPolicy.authorized(hostID:h,kind:k,processID:p,widget:widget,os:v,optIn:opt)==match,"exact candidate gate")
         }
        }
       }
      }
     }
    }
    for request in DesktopMaterial.allCases {
      for authorized in [true,false] {
       for abi in [true,false] {
        for readback in -1...5 {
            let expected:DesktopMaterial=request != .ordinary && authorized && abi && readback==request.rawValue ? request:.ordinary
            check(PersonalGlassPolicy.verified(request,authorized:authorized,abi:abi,readback:readback)==expected,"style requires correct independently verified readback")
        }
       }
      }
    }
    check(DesktopMaterial.ordinary.kind(base:kind)==kind,"old ordinary kind retained")
    check(DesktopMaterial.clear.kind(base:kind)==kind+".clear","clear kind")
    check(DesktopMaterial.refractive.kind(base:kind)==kind+".refractive","refractive kind")
    for explicit:ComponentMaterialPreference? in [nil,.ordinary,.system]{
      for component:ComponentMaterialPreference? in [nil,.ordinary,.system]{
       for personal in [true,false] {
        let expected:ComponentMaterialPreference=personal ? .ordinary : (explicit ?? component ?? .ordinary)
        check(PersonalGlassPolicy.ordinaryPreference(explicit:explicit,component:component,personalThreeKinds:personal)==expected,"ordinary preference")
       }
      }
    }
    let formal="org.sample.formal", formalKind="org.sample.formal.original-kind", uti="org.sample.formal.original-wpack", version="44"
    let approval=["personal-formal-v1",formal,formalKind,uti,version].joined(separator:"|")
    for h in [formal,host,"com.example.sunwidget",""]{
     for k in [formalKind,formalKind+".clear",formalKind+".refractive",""]{
      for u in [uti,"org.sample.other","com.example.sunwidget.wpack",""]{
       for p in [formal,formal+".widget","org.sample.other.widget",""]{
        for w in [true,false]{
         for b in [version,"45",""]{
          for a in [approval,"disabled","",approval+"|extra"]{
            let expected=h==formal && k==formalKind && u==uti && p==(w ? formal+".widget":formal) && b==version && a==approval
            check(PersonalGlassPolicy.formalIdentity(hostID:h,kind:k,uti:u,processID:p,widget:w,build:b,approval:a)==expected,"formal exact identity proof")
          }
         }
        }
       }
      }
     }
    }
    check(DesktopMaterial.ordinary.kind(base:formalKind)==formalKind,"formal old kind byte-for-byte unchanged")
    for v in os {
        check(PersonalGlassPolicy.testedOS(v)==(v.majorVersion==27 && v.minorVersion==3 && v.patchVersion==0),"formal runtime OS gate")
    }
    check(!PersonalGlassDeployment.authorized,"public Mac build must deny private deployment")
    print("PASS \(n) independent gate, kind, and appearance preference checks")
 }
}
