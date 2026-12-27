import Foundation
@main struct LegalNearCapFixture {
    static func main() throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let image=try Data(contentsOf:root.appendingPathComponent("synthetic-entropy.png"))
        let pixelCount=try SchemaValidator.image(image)
        precondition(pixelCount==260100)
        var state=HostState();state.singleComponentModel=true;var rows:[UUID]=[]
        let instant=Date(timeIntervalSince1970:1_800_000_000)
        for index in 0..<4 {
            var pack=WidgetCompiler.example()
            pack.name="Synthetic legal capacity "+String(index)
            pack.template.kind = .composition;pack.poster=nil
            pack.template.composition = .init(modules:(0..<(index<3 ? 3:1)).map{_ in .init(kind:.image,image:image)})
            try SchemaValidator.package(pack)
            let row=InstanceRecord(id:UUID(),packageID:pack.id,name:pack.name,overrides:[:],customDefinitions:[],revision:0)
            state.packages.append(pack);state.instances.append(row);rows.append(row.id)
        }
        state.bridgeOutbox=Set(rows);try state.validate()
        let hostBytes=try WidgetCodec.encoder().encode(state)
        try hostBytes.write(to:root.appendingPathComponent("synthetic-host-state.json"),options:.atomic)
        var stats:[[String:Any]]=[]
        for (n,id) in rows.enumerated() {
            let staged=try state.prepareBridge(id,now:instant)
            let plan=try WidgetCodec.decodePlan(staged.data)
            precondition(plan.instanceID==id && plan.composition?.modules.count==(n<3 ? 3:1))
            let r=staged.request
            let envelope=LocalBridgeEnvelope(instanceID:id,revision:r.revision,sha256:r.sha256,data:staged.data,publicationID:r.publicationID)
            try envelope.validate()
            let envelopeBytes=try WidgetCodec.encoder().encode(envelope)
            precondition(envelopeBytes.count<=HostLimits.publicationBytes*2)
            try staged.data.write(to:root.appendingPathComponent("plan-"+String(n)+".json"),options:.atomic)
            try envelopeBytes.write(to:root.appendingPathComponent("envelope-"+String(n)+".json"),options:.atomic)
            stats.append(["index":n,"instanceID":id.uuidString,"packageID":plan.packageID.uuidString,"revision":r.revision,"publicationID":r.publicationID.uuidString,"planBytes":staged.data.count,"envelopeBytes":envelopeBytes.count,"planSHA":r.sha256,"envelopeSHA":WidgetCodec.sha256(envelopeBytes),"legalRoundtrip":true])
        }
        let total=stats.prefix(3).reduce(0){$0+($1["planBytes"] as! Int)}
        let encoded=stats.prefix(3).reduce(0){$0+($1["envelopeBytes"] as! Int)}
        let post=total+(stats[3]["planBytes"] as! Int)
        precondition(total<=12*1048576 && total>11*1048576 && post>12*1048576)
        let report:[String:Any]=["fixtureOnly":true,"artwork":false,"stateBytes":hostBytes.count,"stateSHA":WidgetCodec.sha256(hostBytes),"threeRawBytes":total,"threeEncodedBytes":encoded,"threePlusFourthRawBytes":post,"rawLimit":12*1048576,"rows":stats]
        let data=try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
        try data.write(to:root.appendingPathComponent("manifest.json"),options:.atomic)
        print(String(decoding:data,as:UTF8.self))
    }
}
