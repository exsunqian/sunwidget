// Isolated simulator fixture, never included in the product target.
import Foundation
@MainActor func seedWorkbenchIntegrity41(_ store:HostStore) async{
    #if DEBUG && targetEnvironment(simulator)
    guard ProcessIdentity.hostBundleID=="com.example.sunwidget.workbenchqa41",
          ProcessInfo.processInfo.arguments.contains("--qa-workbench-integrity") else{return}
    await store.refresh()
    guard store.hasLoaded else{return}
    let names=["QA-Authority-A","QA-Authority-B"]
    let ids=["41000000-0000-4000-8000-000000000001","41000000-0000-4000-8000-000000000002"]
    do{
        for index in names.indices{
            let id=UUID(uuidString:ids[index])!
            guard store.package(for:id)==nil else{continue}
            var p=PackageImport.blank(name:names[index]);p.id=id
            p.template.kind = .metric;p.template.composition=nil
            p.template.title.fallback = .string(names[index])
            let d=ParameterDefinition(id:"qa.footer",key:"foot",label:"QA 附注",type:.text,
                defaultValue:.string("saved"),allowsGlobal:false,constraint:.init(maxLength:160))
            p.parameters.append(d);p.template.footer = .init(parameterID:d.id,fallback:d.defaultValue)
            try await store.importPackage(p)
            if index==0,let row=store.instances.first(where:{$0.packageID==id}){
                let custom=ParameterDefinition(id:"instance.custom.demo",key:"demo",label:"QA 自定义字段",type:.text,
                    defaultValue:.string("kept"),allowsGlobal:false,constraint:.init(maxLength:30))
                try await store.addCustomParameter(instanceID:row.id,definition:custom)
            }
        }
    }catch{store.error=error.localizedDescription}
    #endif
}
