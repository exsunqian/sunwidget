import Foundation

@main struct AICompanionChecks {
    static func main()throws{
        var passed=0
        func check(_ value:Bool,_ name:String){
            precondition(value,name);passed+=1
        }
        func rejects(_ name:String,_ f:()throws->Void){
            do{try f();preconditionFailure(name)}catch{passed+=1}
        }
        check(AICompanionCharacter.allCases.count==10,"all ten role identities")
        check(Set(AICompanionCharacter.allCases.map(\.rawValue)).count==10,"unique role IDs")
        check(AICompanionScene.allCases.count==6,"six distinct scenes")
        let bytes=Data(##"{"background":"#123456","material":"system","animal":"penguin","motion":"attentionPreview"}"##.utf8)
        var legacy=try JSONDecoder().decode(ComponentAppearance.self,from:bytes)
        check(legacy.background=="#123456" && legacy.material == .system && legacy.animal == .penguin && legacy.motion == .attentionPreview,"preserve legacy preferences")
        check(legacy.character == .gptDragon && !legacy.hasExplicitAICharacter,"new default without forcing custom image conversion")
        legacy.character = .claudeLady
        let round=try JSONDecoder().decode(ComponentAppearance.self,from:JSONEncoder().encode(legacy))
        check(round==legacy && round.character == .claudeLady && round.hasExplicitAICharacter,"new role roundtrip")
        check(AICompanionScene.automatic(phase:.working) == .work,"real work")
        check(AICompanionScene.automatic(phase:.afterWork) == .gaming,"after work")
        check(AICompanionScene.automatic(phase:.dayOff) == .gaming,"day off")
        check(AICompanionScene.automatic(phase:.onBreak) == .rest,"actual break")
        check(AICompanionScene.automatic(phase:.beforeWork) == .idle,"before work")
        check(AICompanionScene.automatic(phase:.unknown) == .idle,"unknown work schedule")
        check(AICompanionScene.automatic(phase:nil) == .idle,"no manufactured work")
        check(AICompanionScene.automatic(phase:nil,weather:.rain) == .rain,"observed rain")
        check(AICompanionScene.selected(phase:.afterWork,motion:.workPreview) == .work,"explicit office preview")
        check(AICompanionScene.selected(phase:.working,motion:.gamingPreview) == .gaming,"explicit gaming preview")
        let spec=CompositionSpec(layout:.aiScene,modules:[.init(kind:.earnedToday,scale:.large)])
        try CompositionValidator.spec(spec,definitions:[:])
        let resolved=try CompositionValidator.compile(spec,values:[:])
        check(AICompanionSceneEligibility.work(resolved,explicit:false),"new AI scene without old poster")
        check(resolved.modules.count==1 && resolved.modules.first?.image==nil,"one genuine business module")
        check(CompositionGeometry.fitsDesktop(resolved,width:158,height:158),"small placement")
        check(CompositionGeometry.fitsDesktop(resolved,width:338,height:158),"medium placement")
        var invalid=spec;invalid.modules.append(.init(kind:.date))
        rejects("unrelated second module in AI layout"){try CompositionValidator.spec(invalid,definitions:[:])}
        invalid=spec;invalid.modules=[.init(kind:.date)]
        rejects("no work module in AI layout"){try CompositionValidator.spec(invalid,definitions:[:])}
        let nonexistent=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        check(AICompanionAssetCatalog.clip(character:.gptDragon,scene:.work,root:nonexistent)==nil,"missing exact role/scene absent")
        check(AICompanionAssetCatalog.clip(character:.gptDragon,scene:.gaming,root:nonexistent)==nil,"no cross-scene fallback")
        print("AI COMPANION DOMAIN: \(passed) PASS")
    }
}
