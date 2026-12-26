import Foundation
import SwiftUI
import WidgetKit
import Security
import CryptoKit

struct ProbeBody:Codable {
    let revision:Int
    let nonce:UUID
    let bytes:Data?
    let hash:String
}
struct ProbeReceipt:Codable {
    let revision:Int
    let nonce:UUID
    let size:Int
    let hash:String
    let state:String
    let time:Date
}
enum ProbeError:Error {case security(OSStatus),invalid,unavailable}
enum ProbeBridge {
    static let service="com.example.glassdescriptorlab.device20261226.keybridgeprobe"
    static let kind="KeychainBridgeProbe.Only"
    static let maxPayload=8_388_608
    static var group:String?{
        guard let g=Bundle.main.object(forInfoDictionaryKey:"ProbeKeychainGroup") as? String,!g.contains("$("),g.hasSuffix(".keybridgeprobe") else{return nil}
        return g
    }
    static func digest(_ d:Data)->String{ SHA256.hash(data:d).map{String(format:"%02x",$0)}.joined() }
    static func query(_ account:String)throws->[String:Any]{
        guard let group else{throw ProbeError.unavailable}
        return [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,
          kSecAttrAccount as String:account,kSecAttrAccessGroup as String:group,kSecAttrSynchronizable as String:false]
    }
    static func read<T:Decodable>(_ type:T.Type,account:String)throws->T?{
        var q=try query(account);q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var result:CFTypeRef?
        let status=SecItemCopyMatching(q as CFDictionary,&result)
        if status==errSecItemNotFound{return nil}
        guard status==errSecSuccess else{throw ProbeError.security(status)}
        guard let d=result as? Data,d.count<=maxPayload*2 else{throw ProbeError.invalid}
        return try JSONDecoder().decode(T.self,from:d)
    }
    static func write<T:Encodable>(_ value:T,account:String)throws {
        let d=try JSONEncoder().encode(value)
        guard d.count<=maxPayload*2 else{throw ProbeError.invalid}
        var q=try query(account)
        let updated=SecItemUpdate(q as CFDictionary,[kSecValueData as String:d] as CFDictionary)
        if updated==errSecSuccess{return}
        guard updated==errSecItemNotFound else{throw ProbeError.security(updated)}
        q[kSecValueData as String]=d
        q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added=SecItemAdd(q as CFDictionary,nil)
        guard added==errSecSuccess else{throw ProbeError.security(added)}
    }
    static func delete(_ account:String)throws{
        let status=SecItemDelete(try query(account) as CFDictionary)
        guard status==errSecSuccess || status==errSecItemNotFound else{throw ProbeError.security(status)}
    }
    static func publish(_ size:Int?,random:Bool=false)throws->ProbeBody{
        if let size{guard [16,1024,16384,65536,262144,1048576,2097152,4194304,8388608].contains(size) else{throw ProbeError.invalid}}
        let prior=try read(ProbeBody.self,account:"body")
        let rev=(prior?.revision ?? 0)+1
        let nonce=UUID()
        let data:Data?
        if let n=size{
            var bytes=Data(count:n)
            if random{
                let status:OSStatus=bytes.withUnsafeMutableBytes{buffer in
                    guard let ptr=buffer.baseAddress else{return errSecParam}
                    return SecRandomCopyBytes(kSecRandomDefault,n,ptr)
                }
                guard status==errSecSuccess else{throw ProbeError.security(status)}
            }else{
                bytes.withUnsafeMutableBytes{(buf:UnsafeMutableRawBufferPointer) in
                    for i in 0..<n{buf[i]=UInt8(truncatingIfNeeded:i &* 31 &+ rev)}
                }
            }
            data=bytes
        }else{data=nil}
        let p=ProbeBody(revision:rev,nonce:nonce,bytes:data,hash:digest(data ?? Data()))
        try write(p,account:"body")
        guard let echoed=try read(ProbeBody.self,account:"body"),echoed.nonce==nonce,echoed.revision==rev,echoed.hash==p.hash else{throw ProbeError.invalid}
        WidgetCenter.shared.reloadTimelines(ofKind:kind)
        return p
    }
    static func receive()throws->ProbeReceipt?{
        guard let p=try read(ProbeBody.self,account:"body") else{return nil}
        let bytes=p.bytes ?? Data()
        guard p.revision>0,bytes.count<=maxPayload,digest(bytes)==p.hash,p.bytes==nil || [16,1024,16384,65536,262144,1048576,2097152,4194304,8388608].contains(bytes.count) else{throw ProbeError.invalid}
        let receipt=ProbeReceipt(revision:p.revision,nonce:p.nonce,size:bytes.count,hash:p.hash,state:p.bytes==nil ? "TOMBSTONE":"PASS",time:Date())
        try write(receipt,account:"receipt")
        return receipt
    }
    static func status(_ e:Error)->String{
        if case ProbeError.security(let val)=e{return "OSStatus \(val)"}
        return "validation/unavailable"
    }
}

struct ProbeEntry:TimelineEntry{
    let date:Date
    let receipt:ProbeReceipt?
    let error:String?
}
struct ProbeTimeline:TimelineProvider{
    func placeholder(in context:Context)->ProbeEntry{.init(date:Date(),receipt:nil,error:nil)}
    func getSnapshot(in context:Context,completion:@escaping(ProbeEntry)->Void){
        // Gallery previews must not be mistaken for a real extension receipt.
        completion(context.isPreview ? .init(date:Date(),receipt:nil,error:"PREVIEW"):entry())
    }
    func getTimeline(in context:Context,completion:@escaping(Timeline<ProbeEntry>)->Void){completion(.init(entries:[entry()],policy:.never))}
    func entry()->ProbeEntry{
        do{return .init(date:Date(),receipt:try ProbeBridge.receive(),error:nil)}
        catch{return .init(date:Date(),receipt:nil,error:ProbeBridge.status(error))}
    }
}
@main struct KeychainProbeWidget:Widget{
    var body:some WidgetConfiguration{
        StaticConfiguration(kind:ProbeBridge.kind,provider:ProbeTimeline()){entry in
            VStack(alignment:.leading,spacing:4){
                Text("Keychain 实验").font(.caption.bold())
                if let r=entry.receipt{
                    Text(r.state).font(.title2.bold())
                    Text("R\(r.revision) · \(r.size) B").font(.caption)
                    Text(String(r.hash.prefix(12))).font(.caption.monospaced())
                    Text(String(r.nonce.uuidString.prefix(8))).font(.caption2.monospaced())
                    Text(r.time.formatted(date:.omitted,time:.standard)).font(.caption2)
                }else{Text(entry.error ?? "NO DATA").font(.headline)}
            }.containerBackground(for:.widget){Color.indigo.opacity(0.15)}
        }.configurationDisplayName("Keychain 数据桥实验").supportedFamilies([.systemSmall,.systemMedium])
    }
}
