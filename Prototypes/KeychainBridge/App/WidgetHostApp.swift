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

@main struct KeychainProbeApp:App {
    var body:some Scene{WindowGroup{ProbeHome()}}
}
struct ProbeHome:View{
    @Environment(\.scenePhase) var phase
    @State private var selected=2_097_152
    @State private var random=true
    @State private var status="尚未写入"
    @State private var sent:ProbeBody?
    @State private var received:ProbeReceipt?
    var body:some View{
        Form{
            Section("独立合成数据桥，不含用户数据"){
                Picker("字节容量",selection:$selected){ForEach([16,1024,16384,65536,262144,1048576,2097152,4194304,8388608],id:\.self){Text("\($0) B").tag($0)}}
                Toggle("不可压缩随机数据",isOn:$random)
                Button("写入并请求桌面更新"){run{sent=try ProbeBridge.publish(selected,random:random);status="已写入，待扩展确认"}}
                Button("写入删除墓碑"){run{sent=try ProbeBridge.publish(nil);status="墓碑已写入，待扩展确认"}}
                Button("检查扩展回执"){run{received=try ProbeBridge.read(ProbeReceipt.self,account:"receipt")}}
                Button("清除本实验的两项数据",role:.destructive){run{
                    try ProbeBridge.delete("body");try ProbeBridge.delete("receipt");sent=nil;received=nil;status="已清除";WidgetCenter.shared.reloadTimelines(ofKind:ProbeBridge.kind)
                }}
            }
            Section("主App"){
                Text(status)
                if let s=sent{Text("R\(s.revision) · \(s.bytes?.count ?? 0) B");Text(s.nonce.uuidString).font(.caption);Text(String(s.hash.prefix(12))).font(.caption.monospaced())}
            }
            Section("扩展真正回写"){
                if let r=received{
                    Text(r.state+" · R\(r.revision) · \(r.size) B")
                    Text(r.nonce.uuidString).font(.caption);Text(String(r.hash.prefix(12))).font(.caption.monospaced());Text(r.time.formatted())
                    Text(sent?.nonce==r.nonce && sent?.hash==r.hash && sent?.revision==r.revision ? "当前一致":"旧回执/不同修订")
                }else{Text("未见回执")}
            }
            Section("实验方法"){Text("添加唯一 Keychain 数据桥小组件。生成16B，退到桌面，核对修订、容量、哈希。返回本App检查回执；逐级2/4/8MiB，随机和重复数据分别检查，再改值、飞行模式、锁屏返回和墓碑。WidgetKit实际刷新可能延迟；不得使用真实数据。")}
        }.onAppear{check()}
          .onChange(of:phase){_,new in if new == .active{check()}}
    }
    func check(){run{sent=try ProbeBridge.read(ProbeBody.self,account:"body");received=try ProbeBridge.read(ProbeReceipt.self,account:"receipt")}}
    func run(_ action:()throws->Void){do{try action()}catch{status=ProbeBridge.status(error)}}
}
