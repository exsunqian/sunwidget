#if WORKSHOP_PROOF
import UIKit
import SwiftUI
@main struct WorkshopProof:App {
    @StateObject var store=HostStore()
    var body:some Scene{
        WindowGroup{Group{if let p=store.packages.first{WorkshopEditorView(store:store,componentID:p.id)}else{Text("No test component")}}.task{await run()}}
    }
    @MainActor func run() async{
        let dest=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("checks.txt")
        var lines=[String]()
        do{
            func expect(_ v:Bool,_ label:String)throws{
                guard v else{throw HostError.invalid(label)};lines.append("PASS "+label)
            }
            let initial=WidgetCompiler.example()
            var draft=try WorkshopCodec.encode(initial)
            let decoded=try WorkshopCodec.decode(draft)
            try expect(decoded==initial,"text/package round trip")
            var p=initial
            for mode in ["light","medium","heavy"]{
                WorkshopCodec.set(&p,\.intensity,.choice(mode));let plan=try WorkshopCodec.preview(p)
                try expect(plan.frames.count==16 && plan.intensity==mode,mode+" continuous rain")
            }
            WorkshopCodec.set(&p,\.metric,.string("28°"))
            let metricPlan=try WorkshopCodec.preview(p)
            try expect(metricPlan.metric=="28°","edit bound text affects native renderer")
            for name in ["Piggy","Penguin","Otter"]{
                p.poster=try PackageImport.loadSample(name).poster
                draft=try WorkshopCodec.encode(p);let out=try WorkshopCodec.decode(draft)
                try expect(p.poster != nil && out.poster==p.poster && draft.text.contains(WorkshopCodec.marker),"folded "+name+" source round trip")
            }
            for name in ["paper","ink","bloom","linen","ledger"]{
                let d=WorkshopCodec.surface(name);try SchemaValidator.image(d)
                try expect(d != nil && d!.count<HostLimits.imageBytes,"exportable "+name+" texture")
            }
            for name in ["moon.stars.fill","leaf.fill","cloud.sun.fill","heart.fill","gamecontroller.fill","cup.and.saucer.fill","books.vertical.fill","pawprint.fill","bolt.fill","mountain.2.fill"]{
                let d=WorkshopCodec.surface("ink",symbol:name);try SchemaValidator.image(d)
                try expect(UIImage(systemName:name) != nil && d != nil,"local logo "+name)
            }
            let oldDraft=try WorkshopCodec.encode(initial)
            var oldDraftObject:[String:Any]=["text":oldDraft.text]
            if let image=oldDraft.attachment{oldDraftObject["attachment"]=image.base64EncodedString()}
            let oldDraftBytes=try JSONSerialization.data(withJSONObject:oldDraftObject)
            let compatibleOld=try JSONDecoder().decode(WorkshopCodec.Snapshot.self,from:oldDraftBytes)
            try expect(compatibleOld.moduleImages==nil && (try WorkshopCodec.decode(compatibleOld))==initial,"legacy JSON draft missing moduleImages loads")
            let blank=PackageImport.blank(name:"组合测试")
            for recipe in WorkshopRecipe.allCases{
                let composed=try recipe.applying(to:blank,photo:try PackageImport.loadSample("Penguin").poster)
                let snapshot=try WorkshopCodec.encode(composed)
                try expect((try WorkshopCodec.decode(snapshot))==composed,"recipe \(recipe.rawValue) JSON/workbench parity")
                try expect((try WorkshopCodec.preview(composed)).composition != nil,"recipe \(recipe.rawValue) actual render plan")
            }
            // Exercise the same codec, commit and fresh disk read as the app, not just a fabricated chart view.
            var manual=try WorkshopRecipe.cashFlow.applying(to:PackageImport.blank(name:"数列保存检查"))
            try store.importPackage(manual)
            guard let j=manual.template.composition?.modules.firstIndex(where:{$0.kind == .barChart}) else{throw HostError.invalid("模板缺少柱图")}
            let dataPoints=try WorkshopSeriesInput.parse("0，-7.5，3")
            manual.template.composition?.modules[j].samples=dataPoints
            let prepared=try WorkshopCodec.decode(WorkshopCodec.encode(manual))
            _=try WorkshopCodec.preview(prepared)
            try store.replaceWorkshopPackage(prepared,expectedVersion:manual.version)
            let freshStore=HostStore()
            guard let refreshed=freshStore.package(for:manual.id) else{throw HostError.invalid("重开没有找到保存的组件")}
            let fresh=try WorkshopCodec.decode(WorkshopCodec.encode(refreshed))
            try expect(fresh.template.composition?.modules[j].samples==dataPoints && fresh.version==manual.version+1,"signed chart edits survive save and reopen")
            var animals=try WorkshopRecipe.weekMemo.applying(to:blank)
            for (finish,animal) in [(AnimalFinish.plush,WorkshopAnimal.pig),(.pixel,.penguin),(.anime,.otter)] {
                let bytes=try animal.imageData(finish)
                animals=try WorkshopAssembly.appending(.init(kind:.image,image:bytes),to:animals)
            }
            let object=try WorkshopCodec.encode(animals)
            let reopenedAnimals=try WorkshopCodec.decode(object)
            try expect(reopenedAnimals==animals && object.moduleImages?.count==3,"three animals in independent styles survive folded editor, local package and reopen unchanged")
            var photos=try WorkshopRecipe.photo.applying(to:blank,photo:try PackageImport.loadSample("Penguin").poster)
            let extra=ModuleSpec(kind:.image,image:try PackageImport.loadSample("Otter").poster)
            photos.template.composition?.modules.append(extra)
            let fold=try WorkshopCodec.encode(photos)
            try expect(fold.moduleImages?.count==2 && fold.text.contains("@attached/module/") && (try WorkshopCodec.decode(fold))==photos,"independent folded module photos round trip")
            var missing=fold;missing.moduleImages?.removeValue(forKey:extra.id.uuidString)
            var rejectedMissing=false;do{_=try WorkshopCodec.decode(missing)}catch{rejectedMissing=true}
            try expect(rejectedMissing,"missing module photo marker rejected")
            let bad=WorkshopCodec.Snapshot(text:"{\n \"name\": 4,\n }\n xyz",attachment:nil)
            do{_=try WorkshopCodec.decode(bad);throw NSError(domain:"test accepted malformed",code:1)}catch{if (error as NSError).domain=="test accepted malformed"{throw error};let issue=WorkshopCodec.issue(error,bad.text);try expect(!issue.message.isEmpty,"syntax diagnostic")}
            var obj=try JSONSerialization.jsonObject(with:PackageImport.encoded(initial)) as! [String:Any]
            obj["onClickJavaScript"]="ignored?"
            var blocked=false;do{_=try WorkshopCodec.decode(.init(text:try WorkshopCodec.json(obj),attachment:nil))}catch{blocked=true}
            try expect(blocked,"unknown scripts/fields rejected")
            p=PackageImport.blank(name:"测试组件");try store.importPackage(p)
            let ids=store.instances.filter{$0.packageID==p.id}.map(\.id)
            WorkshopCodec.set(&p,\.metric,.string("同一实例"));try store.replaceWorkshopPackage(p,expectedVersion:p.version)
            try expect(store.package(for:p.id)?.version==p.version+1 && ids==store.instances.filter{$0.packageID==p.id}.map(\.id),"save preserves instance UUID")
            blocked=false;do{try store.replaceWorkshopPackage(p,expectedVersion:p.version)}catch{blocked=true}
            try expect(blocked,"stale save conflict")
            let newP=store.package(for:p.id)!
            try store.setInstance(instanceID:ids[0],id:"scene.metric",value:.string("私有"))
            var malformed=newP;malformed.parameters.removeAll{$0.id=="scene.metric"};malformed.template.metric.parameterID=nil
            blocked=false;do{try store.replaceWorkshopPackage(malformed,expectedVersion:newP.version)}catch{blocked=true}
            try expect(blocked && store.package(for:p.id)?.version==newP.version,"orphaned override rejected atomically")
        }catch{lines.append("FAIL "+String(describing:error))}
        try? lines.joined(separator:"\n").write(to:dest,atomically:true,encoding:.utf8)
    }
}
#endif
