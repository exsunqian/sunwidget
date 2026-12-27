// Synthetic fixture for the isolated simulator harness only; never include in production.
import Foundation
@MainActor func seedCoverFlowFixture(_ store:HostStore) async{
    #if DEBUG && targetEnvironment(simulator)
    guard ProcessIdentity.hostBundleID=="com.example.sunwidget.uiqa.20261226",
          ProcessInfo.processInfo.arguments.contains("--qa-coverflow-many") else{return}
    await store.refresh()
    guard store.hasLoaded,store.packages.allSatisfy({store.isFeatured(packageID:$0.id)}) else{return}
    do{
        var original:UUID?
        for i in 1...14{
            let role:FeaturedComponent=i.isMultiple(of:2) ? .otter:(i.isMultiple(of:3) ? .penguin:.pig)
            var p=try PackageImport.featured(role)
            p.id=UUID()
            p.name=i==4 ? "QA-Renamed-04":String(format:"QA-%@-%02d",i.isMultiple(of:2) ? "Wide":"Square",i)
            try await store.importPackage(p)
            if i==4{original=p.id}
        }
        if let original{try await store.duplicatePackage(original,includeSensitivePay:false)}
    }catch{store.error="CoverFlow QA: "+error.localizedDescription}
    #endif
}
