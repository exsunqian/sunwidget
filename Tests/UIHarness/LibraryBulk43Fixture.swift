// Only compiled into the isolated simulator harness, never the product target.
import Foundation
@MainActor func seedBulk43(_ store:HostStore)async{
    #if DEBUG && targetEnvironment(simulator)
    guard ProcessIdentity.hostBundleID=="com.example.sunwidget.bulk43",ProcessInfo.processInfo.arguments.contains("--qa-bulk43") else{return}
    let amount=ProcessInfo.processInfo.arguments.contains("--qa-long") ? 30:9
    await store.refresh()
    guard store.hasLoaded else{return}
    for number in 1...amount{
        let name=String(format:"QA-%02d",number)
        if store.packages.contains(where:{$0.name==name}){continue}
        do{var p=try PackageImport.featured(number.isMultiple(of:2) ? .otter:.pig);p.id=UUID();p.name=name;try await store.importPackage(p)}catch{store.error=error.localizedDescription;return}
    }
    #endif
}
