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
            let manualAuthority=try WorkshopSaveAuthority(package:store.package(for:manual.id)!,instanceID:store.instances.first(where:{$0.packageID==manual.id})!.id)
            try store.replaceWorkshopPackage(prepared,authority:manualAuthority)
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
            p=PackageImport.blank(name:"测试组件")
            let metricField=ParameterDefinition(id:"scene.metric",key:"metric",label:"数值",type:.text,defaultValue:.string("初始"),allowsGlobal:false,constraint:.init(maxLength:36))
            p.parameters.append(metricField);p.template.metric = .init(parameterID:metricField.id,fallback:metricField.defaultValue)
            try store.importPackage(p)
            let ids=store.instances.filter{$0.packageID==p.id}.map(\.id)
            let initialAuthority=try WorkshopSaveAuthority(package:p,instanceID:ids[0])
            WorkshopCodec.set(&p,\.metric,.string("同一实例"));try store.replaceWorkshopPackage(p,authority:initialAuthority)
            try expect(store.package(for:p.id)?.version==p.version+1 && ids==store.instances.filter{$0.packageID==p.id}.map(\.id),"save preserves instance UUID")
            blocked=false;do{try store.replaceWorkshopPackage(p,authority:initialAuthority)}catch{blocked=true}
            try expect(blocked,"stale save conflict")
            let newP=store.package(for:p.id)!
            try store.setInstance(instanceID:ids[0],id:"scene.metric",value:.string("私有"))
            var malformed=newP;malformed.parameters.removeAll{$0.id=="scene.metric"};malformed.template.metric.parameterID=nil
            blocked=false;do{try store.replaceWorkshopPackage(malformed,authority:try WorkshopSaveAuthority(package:newP,instanceID:ids[0]))}catch{blocked=true}
            try expect(blocked && store.package(for:p.id)?.version==newP.version,"orphaned override rejected atomically")
            // Equal version is not authority: the exact A draft must not
            // replace B even when its JSON ID and V1 both look valid.
            let first=PackageImport.blank(name:"身份测试 A"),second=PackageImport.blank(name:"身份测试 B")
            try store.importPackage(first);try store.importPackage(second)
            let firstRow=store.instances.first{$0.packageID==first.id}!
            let firstAuthority=try WorkshopSaveAuthority(package:first,instanceID:firstRow.id)
            var injected=first;injected.id=second.id;injected.name=second.name
            injected.template.title.fallback = .string("不得污染B")
            let beforeSwap=try HostRepository.backupSnapshot()
            blocked=false;do{try store.replaceWorkshopPackage(try WorkshopCodec.decode(WorkshopCodec.encode(injected)),authority:firstAuthority)}catch{blocked=true}
            let afterSwap=try HostRepository.backupSnapshot()
            try expect(blocked && beforeSwap==afterSwap && afterSwap.package(first.id)==first && afterSwap.package(second.id)==second,"actual repository same-version JSON ID swap denied without history/outbox mutation")
            // Draft file identity safety, using an isolated synthetic directory.
            let dir=FileManager.default.temporaryDirectory.appendingPathComponent("workshop-proof-"+UUID().uuidString)
            defer{try? FileManager.default.removeItem(at:dir)}
            let snap=try WorkshopCodec.encode(first)
            try WorkshopFile.save(snap,authority:firstAuthority,root:dir)
            let wrongOwner=try WorkshopSaveAuthority(package:first,instanceID:UUID())
            try expect(WorkshopFile.retrieve(first.id,root:dir)?.matches(firstAuthority)==true &&
                       WorkshopFile.retrieve(first.id,root:dir)?.belongs(to:wrongOwner)==false,"draft owner distinguishes UUID reuse")
            blocked=false;do{try WorkshopFile.save(snap,authority:wrongOwner,root:dir)}catch{blocked=true}
            try expect(blocked,"old/new row cannot overwrite other owner's draft")
            WorkshopFile.clear(wrongOwner,root:dir)
            try expect(WorkshopFile.retrieve(first.id,root:dir) != nil,"stale editor cannot erase current draft")
            try WorkshopFile.purgeKnownDeleted(active:[first.id],deletedOwners:[firstRow.id],root:dir)
            try expect(WorkshopFile.retrieve(first.id,root:dir) != nil,"successful refresh preserves active component draft")
            try WorkshopFile.purgeKnownDeleted(active:[],deletedOwners:[],root:dir)
            try expect(WorkshopFile.retrieve(first.id,root:dir) != nil,"missing host record alone does not delete draft")
            try WorkshopFile.purgeKnownDeleted(active:[],deletedOwners:[firstRow.id],root:dir)
            try expect(WorkshopFile.retrieve(first.id,root:dir)==nil,"post-delete crash recovery purges exact owner tombstone")
            try WorkshopFile.purge(first.id,root:dir)
            try expect(WorkshopFile.retrieve(first.id,root:dir)==nil,"idempotent deletion cleanup")
            let malformedDraft=Data("not valid JSON".utf8)
            try malformedDraft.write(to:WorkshopFile.url(first.id,root:dir,create:true))
            blocked=false;do{try WorkshopFile.save(snap,authority:firstAuthority,root:dir)}catch{blocked=true}
            try expect(blocked && (try Data(contentsOf:WorkshopFile.url(first.id,root:dir)))==malformedDraft,"invalid unverified existing draft never overwritten")
            // Actual HostStore save should reject a parameter accepted by its
            // generic constraint but impossible in the final RenderPlan.
            var footer=PackageImport.blank(name:"附注长度回归")
            let definition=ParameterDefinition(id:"qa.footer",key:"foot",label:"附注",type:.text,defaultValue:.string("saved"),allowsGlobal:true,constraint:.init(maxLength:160))
            footer.parameters.append(definition)
            footer.template.footer = .init(parameterID:definition.id,fallback:.string("saved"))
            try store.importPackage(footer)
            let footerRow=store.instances.first{$0.packageID==footer.id}!
            let before=try HostRepository.backupSnapshot()
            let overlong=ParameterValue.string(String(repeating:"x",count:101))
            blocked=false;do{_=try store.previewRenderPlan(for:footerRow.id,parameterID:definition.id,value:overlong)}catch{blocked=true}
            try expect(blocked,"parameter real instance preview rejects 101 characters")
            blocked=false;do{try store.setInstance(instanceID:footerRow.id,id:definition.id,value:overlong)}catch{blocked=true}
            let after=try HostRepository.backupSnapshot()
            try expect(blocked && before==after,"actual 101-character save rejected without state or queue mutation")
            try store.setInstance(instanceID:footerRow.id,id:definition.id,value:.string(String(repeating:"x",count:100)))
            try expect(store.renderPlan(for:footerRow.id)?.footer.count==100,"valid 100-character parameter saved")

        }catch{lines.append("FAIL "+String(describing:error))}
        try? lines.joined(separator:"\n").write(to:dest,atomically:true,encoding:.utf8)
    }
}
#endif
