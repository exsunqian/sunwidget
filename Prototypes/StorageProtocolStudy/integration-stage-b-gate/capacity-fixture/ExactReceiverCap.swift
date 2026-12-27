import Foundation
@main struct ExactReceiverCap {
    static func main() throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let out=root.appendingPathComponent("exact-wire-boundary")
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        var rows:[[String:Any]]=[]
        for index in 0..<3 {
            let initial=try Data(contentsOf:root.appendingPathComponent("plan-"+String(index)+".json"))
            let model=try WidgetCodec.decodePlan(initial)
            var padded=initial
            padded.append(Data(repeating:0x20,count:HostLimits.publicationBytes-initial.count))
            let real=try WidgetCodec.decodePlan(padded)
            precondition(real==model)
            let sha=WidgetCodec.sha256(padded)
            let e=LocalBridgeEnvelope(instanceID:real.instanceID,revision:real.revision,sha256:sha,data:padded,publicationID:real.publicationID)
            try e.validate()
            let encoded=try WidgetCodec.encoder().encode(e)
            precondition(encoded.count<=HostLimits.publicationBytes*2)
            try padded.write(to:out.appendingPathComponent("plan-"+String(index)+".json"),options:.atomic)
            try encoded.write(to:out.appendingPathComponent("envelope-"+String(index)+".json"),options:.atomic)
            var refused=padded;refused.append(0x20)
            do{_=try WidgetCodec.decodePlan(refused);fatalError("oversize decode accepted")}
            catch{print("PASS exact 4MiB actual receiver validates +1 byte rejects for plan",index)}
            rows.append(["index":index,"instanceID":real.instanceID.uuidString,"publicationID":real.publicationID.uuidString,"packageID":real.packageID.uuidString,"revision":real.revision,"planBytes":padded.count,"planSHA":sha,"envelopeBytes":encoded.count,"envelopeSHA":WidgetCodec.sha256(encoded)])
        }
        let raw=rows.reduce(0){$0+($1["planBytes"] as! Int)}
        let encoded=rows.reduce(0){$0+($1["envelopeBytes"] as! Int)}
        precondition(raw==12*1048576)
        let report:[String:Any]=["scope":"Actual receiver accepts legal JSON trailing whitespace at exact wire limit. Not canonical producer output; do not combine with near-cap same identities as new revisions.", "raw":raw,"encoded":encoded,"rows":rows]
        let bytes=try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
        try bytes.write(to:out.appendingPathComponent("manifest.json"),options:.atomic)
        print(String(decoding:bytes,as:UTF8.self))
    }
}
