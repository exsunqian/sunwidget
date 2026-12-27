// TEMPORARY simulator UI fixture; never include in the product target.
import Foundation
@MainActor func seedLibraryManagementFixture(_ store:HostStore) async{
    #if DEBUG && targetEnvironment(simulator)
    guard ProcessIdentity.hostBundleID=="com.example.sunwidget.uiqa.20261226",
          ProcessInfo.processInfo.arguments.contains("--qa-library-many") else{return}
    await store.refresh()
    guard store.hasLoaded,store.packages.allSatisfy({store.isFeatured(packageID:$0.id)}) else{return}
    do{
        for i in 1...14 {
            let role:FeaturedComponent = i.isMultiple(of:2) ? .otter:(i.isMultiple(of:3) ? .penguin:.pig)
            var p=try PackageImport.featured(role)
            p.id=UUID()
            p.name=String(format:"QA-%@-%02d",i.isMultiple(of:2) ? "Wide":"Square",i)
            // Actual package factory. No personal work values, salary, city, or invented weather.
            try await store.importPackage(p)
        }
    }catch{store.error="QA fixture: "+error.localizedDescription}
    #endif
}
