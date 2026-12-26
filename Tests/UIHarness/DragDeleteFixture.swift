// Isolated UI harness only. Never add to the product target.
import Foundation
@MainActor func seedDragFixture(_ store:HostStore){
    #if DEBUG && targetEnvironment(simulator)
    guard ProcessIdentity.hostBundleID=="com.example.sunwidget.dragqa32",
          ProcessInfo.processInfo.arguments.contains("--qa-delete-drag"),
          store.packages.allSatisfy({store.isFeatured(packageID:$0.id)}) else{return}
    do{
        var small=try PackageImport.featured(.pig)
        small.id=UUID();small.name="QA-Drag-Square";try store.importPackage(small)
        var wide=try PackageImport.featured(.otter)
        wide.id=UUID();wide.name="QA-Drag-Wide";try store.importPackage(wide)
    }catch{store.error=error.localizedDescription}
    #endif
}
